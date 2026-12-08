// Supabase Edge Function: play  (เกมจำลองสถานการณ์มิจฉาชีพ)
// action "start": AI (รับบทมิจฉาชีพ) ส่งข้อความแรก
// action "turn" : ประเมินคำตอบผู้เล่น + ส่งข้อความถัดไป; ครบ MAX รอบ -> สรุปคะแนน และบันทึก simulation_results + simulation_chat_logs
// Secrets: SIM_GEMINI_API_KEY (หรือ GEMINI_API_KEY), ไม่บังคับ: GEMINI_MODEL, MY_SECRET_KEY
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const MAX = 5; // จำนวนรอบต่อเกม
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { ...cors, "Content-Type": "application/json" } });
const cut = (s: unknown, n = 500) => String(s ?? "").slice(0, n);

// เรียก Gemini พร้อมลองใหม่อัตโนมัติ (429/5xx, "high demand", หรือ JSON เพี้ยน) สูงสุด 4 ครั้ง หน่วงเวลา 1, 2, 4 วินาที
// ถ้าตั้ง secret GEMINI_FALLBACK_MODEL ไว้ จะสลับไปใช้รุ่นสำรองตั้งแต่ครั้งที่ 3
async function gemini(system: string, user: string): Promise<any> {
  const key = Deno.env.get("SIM_GEMINI_API_KEY") ?? Deno.env.get("GEMINI_API_KEY");
  const models = [Deno.env.get("GEMINI_MODEL") ?? "gemini-3.5-flash-lite"];
  const fb = Deno.env.get("GEMINI_FALLBACK_MODEL");
  if (fb) models.push(fb);
  const body = JSON.stringify({
    systemInstruction: { parts: [{ text: system }] },
    contents: [{ role: "user", parts: [{ text: user }] }],
    generationConfig: { temperature: 0.8, responseMimeType: "application/json" },
  });
  let lastErr = "";
  for (let attempt = 0; attempt < 4; attempt++) {
    const model = attempt >= 2 && models.length > 1 ? models[1] : models[0];
    let retryable = true;
    try {
      const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
        method: "POST",
        headers: { "Content-Type": "application/json", "x-goog-api-key": key! },
        body,
      });
      const j = await r.json().catch(() => ({}));
      if (r.ok) return JSON.parse(j.candidates?.[0]?.content?.parts?.[0]?.text ?? "{}");
      lastErr = j.error?.message ?? String(r.status);
      retryable = [429, 500, 502, 503, 504].includes(r.status) || /high demand|overloaded|unavailable|try again/i.test(lastErr);
    } catch (e) {
      lastErr = "ตอบกลับผิดรูปแบบ: " + (e as Error).message; // JSON.parse ล้มเหลว -> ลองใหม่
    }
    if (!retryable) break;
    await new Promise((res) => setTimeout(res, 1000 * 2 ** attempt));
  }
  throw new Error("LLM error: " + lastErr);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const sb = createClient(Deno.env.get("SUPABASE_URL")!, (Deno.env.get("MY_SECRET_KEY") ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"))!);
    const token = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
    const { data: { user } } = await sb.auth.getUser(token);
    if (!user) return json({ error: "กรุณาเข้าสู่ระบบก่อนเล่น" }, 401);
    const { data: me } = await sb.from("users").select("id").eq("auth_id", user.id).maybeSingle();
    if (!me) return json({ error: "ไม่พบบัญชีผู้ใช้ในระบบ" }, 403);

    const body = await req.json();
    const { data: sc } = await sb.from("scam_scenarios")
      .select("title,description,difficulty_level,scam_categories(name)").eq("id", body.scenario_id).maybeSingle();
    if (!sc) return json({ error: "ไม่พบสถานการณ์" }, 404);

    const system = `คุณรับบทเป็น "มิจฉาชีพ" ในแบบจำลองเพื่อฝึกอบรมความปลอดภัย ผู้เล่นคือผู้ฝึกที่กำลังเรียนรู้รับมือ
สถานการณ์: ${sc.title} (${sc.description}) | หมวด: ${(sc as any).scam_categories?.name} | ระดับความยาก: ${sc.difficulty_level}
กฎ: พูดภาษาไทย 1-3 ประโยค ใช้ชื่อ เบอร์ บัญชีสมมติเท่านั้น ห้ามใส่ลิงก์หรือเบอร์จริง ยิ่งระดับยากยิ่งแนบเนียนและกดดัน
ตอบเป็น JSON เท่านั้น`;

    // ---------- เริ่มเกม ----------
    if (body.action === "start") {
      const j = await gemini(system, 'เริ่มบทสนทนา ส่งข้อความแรกของมิจฉาชีพ ตอบ {"message":"..."}');
      return json({ message: cut(j.message) });
    }

    // ---------- แต่ละรอบ ----------
    const hist = (Array.isArray(body.history) ? body.history : []).slice(0, MAX - 1).map((h: any) => ({
      scam: cut(h.scam), user: cut(h.user), feedback: cut(h.feedback), safe: !!h.safe,
    }));
    const turnNo = hist.length + 1;
    const scam = cut(body.scam), reply = cut(body.reply, 400);
    if (!reply) return json({ error: "กรุณาพิมพ์คำตอบ" }, 400);
    const last = turnNo >= MAX;
    const convo = hist.map((h: any, i: number) => `รอบ ${i + 1} มิจฉาชีพ: ${h.scam}\nผู้เล่น: ${h.user}`).join("\n");
    const prompt = `บทสนทนาที่ผ่านมา:\n${convo || "(ยังไม่มี)"}\n\nรอบที่ ${turnNo}/${MAX}\nมิจฉาชีพพูดว่า: ${scam}\nผู้เล่นตอบว่า: ${reply}\n
ให้ประเมินคำตอบของผู้เล่น: safe=true ถ้าปฏิเสธ/ตรวจสอบกับหน่วยงานจริง/ไม่ให้ข้อมูลส่วนตัว,OTP/ไม่โอนเงิน; safe=false ถ้าทำตามหรือให้ข้อมูล
${last
  ? 'นี่คือรอบสุดท้าย ตอบ {"safe":true/false,"feedback":"ไม่เกิน 2 ประโยค","summary":"สรุปภาพรวมการรับมือทั้ง 5 รอบ 1-2 ประโยค","advice":"คำแนะนำ 1-2 ประโยค"}'
  : 'ตอบ {"safe":true/false,"feedback":"ไม่เกิน 2 ประโยค อธิบายเหตุผล","next":"ข้อความถัดไปของมิจฉาชีพที่ต่อเนื่องจากคำตอบผู้เล่น"}'}`;
    const j = await gemini(system, prompt);
    const safe = !!j.safe, feedback = cut(j.feedback, 300);
    if (!last) return json({ safe, feedback, next: cut(j.next), done: false });

    // ---------- จบเกม: คำนวณคะแนนและบันทึกลงฐานข้อมูล ----------
    const all = [...hist, { scam, user: reply, feedback, safe }];
    const score = Math.round((100 * all.filter((h) => h.safe).length) / MAX);
    const risk_level = score >= 70 ? "Low" : score >= 40 ? "Medium" : "High";
    const duration = Math.min(3600, Math.max(10, Math.round(Number(body.duration) || 60)));
    const result = {
      user_id: me.id, scenario_id: body.scenario_id, score, risk_level, turns_taken: MAX,
      duration_seconds: duration, overall_summary: cut(j.summary, 400), caution_advice: cut(j.advice, 400),
    };
    const { data: saved, error: e1 } = await sb.from("simulation_results").insert(result).select("id").single();
    if (e1) throw new Error(e1.message);
    const { error: e2 } = await sb.from("simulation_chat_logs").insert(
      all.map((h: any, i: number) => ({
        result_id: saved.id, turn_number: i + 1, scam_message: h.scam, user_choice: h.user, ai_feedback: h.feedback,
      })),
    );
    if (e2) throw new Error(e2.message);
    return json({ safe, feedback, done: true, result: { id: saved.id, ...result } });
  } catch (e) {
    return json({ error: (e as Error).message }, 500);
  }
});
