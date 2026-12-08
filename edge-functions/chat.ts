// Supabase Edge Function: chat  (AGENT แบบ tool calling + วนลูป)
// Web -> Edge Function -> Gemini (เลือกเรียก tool เอง วนได้หลายรอบ) -> tools: get_schema / run_sql / recall_history -> Supabase
// Secrets: SIM_GEMINI_API_KEY (หรือ GEMINI_API_KEY), ไม่บังคับ: GEMINI_MODEL, MY_SECRET_KEY
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const MAX_STEPS = 5; // จำนวนรอบสูงสุดที่ agent วนเรียก tool ต่อ 1 คำถาม
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { ...cors, "Content-Type": "application/json" } });

// ---------- Tools ที่เปิดให้ LLM เรียก ----------
const TOOLS = [{
  functionDeclarations: [
    { name: "get_schema", description: "ดูรายชื่อ View และคอลัมน์ทั้งหมดที่ query ได้ ควรเรียกก่อนเขียน SQL ครั้งแรกเสมอ" },
    {
      name: "run_sql",
      description: "รันคำสั่ง SELECT เดียวบน View (PostgreSQL) คืนแถวข้อมูล หรือข้อความ error ถ้า SQL ผิด (แก้แล้วเรียกใหม่ได้)",
      parameters: {
        type: "OBJECT",
        properties: { sql: { type: "STRING", description: "คำสั่ง SELECT เดียว ไม่ใส่ ; ท้าย ใส่ LIMIT ไม่เกิน 50" } },
        required: ["sql"],
      },
    },
    {
      name: "recall_history",
      description: "ดูบทสนทนาก่อนหน้าของผู้ใช้คนนี้ ใช้เมื่อผู้ใช้ถามถึงสิ่งที่เคยคุย หรือถามต่อเนื่องเช่น 'แล้วหมวดนั้นล่ะ'",
      parameters: { type: "OBJECT", properties: { limit: { type: "INTEGER", description: "จำนวนรอบย้อนหลัง 1-10" } } },
    },
  ],
}];

// เครื่องมือร่างสถานการณ์: เปิดให้เฉพาะ role admin และ "ไม่เขียนฐานข้อมูล" แค่คืนร่างให้หน้าเว็บแสดงปุ่มยืนยัน
const DRAFT_TOOL = {
  name: "draft_scenario",
  description: "ร่างสถานการณ์มิจฉาชีพใหม่ให้ admin ตรวจก่อนบันทึก (ยังไม่บันทึกลงฐานข้อมูล admin ต้องกดยืนยันเอง) ใช้เมื่อ admin ขอให้เพิ่ม/สร้างสถานการณ์",
  parameters: {
    type: "OBJECT",
    properties: {
      title: { type: "STRING", description: "ชื่อสถานการณ์สั้นๆ ภาษาไทย" },
      category_id: { type: "INTEGER", description: "รหัสหมวดจากรายการหมวดที่ให้ไว้" },
      difficulty_level: { type: "STRING", description: "Easy, Medium หรือ Hard" },
      description: { type: "STRING", description: "รายละเอียดสถานการณ์ 1-3 ประโยค" },
    },
    required: ["title", "category_id", "difficulty_level", "description"],
  },
};

// เรียก Gemini พร้อมลองใหม่อัตโนมัติ (429/5xx หรือข้อความ "high demand") สูงสุด 4 ครั้ง หน่วงเวลา 1, 2, 4 วินาที
// ถ้าตั้ง secret GEMINI_FALLBACK_MODEL ไว้ จะสลับไปใช้รุ่นสำรองตั้งแต่ครั้งที่ 3
async function callGemini(system: string, contents: unknown[], withTools = true, tools: unknown[] = TOOLS): Promise<any> {
  const key = Deno.env.get("SIM_GEMINI_API_KEY") ?? Deno.env.get("GEMINI_API_KEY");
  const models = [Deno.env.get("GEMINI_MODEL") ?? "gemini-3.5-flash-lite"];
  const fb = Deno.env.get("GEMINI_FALLBACK_MODEL");
  if (fb) models.push(fb);
  const body: any = { systemInstruction: { parts: [{ text: system }] }, contents, generationConfig: { temperature: 0 } };
  if (withTools) body.tools = tools;
  let lastErr = "";
  for (let attempt = 0; attempt < 4; attempt++) {
    const model = attempt >= 2 && models.length > 1 ? models[1] : models[0];
    const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-goog-api-key": key! },
      body: JSON.stringify(body),
    });
    const j = await r.json().catch(() => ({}));
    if (r.ok) return j;
    lastErr = j.error?.message ?? String(r.status);
    const retryable = [429, 500, 502, 503, 504].includes(r.status) || /high demand|overloaded|unavailable|try again/i.test(lastErr);
    if (!retryable) break;
    await new Promise((res) => setTimeout(res, 1000 * 2 ** attempt));
  }
  throw new Error("LLM error: " + lastErr);
}

const AGENT_RULES = `คุณคือ AI Agent ผู้ช่วยวิเคราะห์ข้อมูลของระบบจำลองและวิเคราะห์ข้อมูลมิจฉาชีพ ตอบเป็นภาษาเดียวกับผู้ใช้ กระชับ
วิธีทำงาน:
- ถ้าคำถามต้องใช้ข้อมูล: เรียก get_schema ก่อน แล้วเขียน SQL เรียก run_sql ถ้า error ให้แก้แล้วเรียกใหม่ ถ้าคำถามซับซ้อนให้แตกเป็นหลาย query แล้วรวมผลเอง
- ห้ามเดาตัวเลข ใช้เฉพาะข้อมูลที่ได้จาก run_sql เท่านั้น ถ้าไม่พบข้อมูลให้บอกตรงๆ
- ใช้ได้เฉพาะ View ที่ get_schema แสดง สร้างเฉพาะ SELECT เดียว ไม่ใส่ ; และใส่ LIMIT ไม่เกิน 50 ใช้ COUNT/SUM/AVG/GROUP BY เมื่อต้องสรุป
- ถ้าผู้ใช้ถามถึงบทสนทนาก่อนหน้าหรือถามต่อเนื่อง ให้เรียก recall_history
- ถ้าเป็นการทักทายหรือคำถามที่ไม่เกี่ยวกับข้อมูล ตอบตรงๆ โดยไม่ต้องเรียก tool
- ถ้า run_sql คืนแถวข้อมูลมากกว่า 0 แถว ห้ามตอบว่า "ไม่พบข้อมูล" หรือ "ไม่มี" ให้สรุปจากแถวที่ได้
- ห้ามหาค่าเฉลี่ยซ้อน: อย่าใช้ AVG() กับคอลัมน์ที่เป็นค่าเฉลี่ยอยู่แล้ว (เช่น avg_score ใน view สรุป) เพราะตัวเลขจะคลาดเคลื่อน ถ้าถามค่าเฉลี่ยตามหมวด/ระดับความยาก/สถานการณ์ ให้ใช้ view ระดับรายครั้ง v_play_results แล้ว AVG(score) ถ้าไม่มี view นั้นให้ใช้ค่าเฉลี่ยถ่วงน้ำหนัก SUM(avg_score * total_plays) / SUM(total_plays)
- ตัวเลขทุกตัวในคำตอบต้องมาจากผล run_sql เท่านั้น ห้ามบวกลบคูณหารเองในข้อความ
- คุณลบหรือแก้ไขข้อมูลไม่ได้ ถ้าผู้ใช้ขอให้ลบ/แก้ไข/เพิ่มข้อมูล ให้ปฏิเสธสั้นๆ และบอกให้ไปทำที่แท็บ "สถานการณ์ (CRUD)" (เฉพาะ admin)
- เมื่อได้ข้อมูลครบแล้ว ตอบสรุปเป็นข้อความ 1-4 ประโยค (ตารางผลลัพธ์จะแสดงแยกให้ผู้ใช้อยู่แล้ว)`;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const sb = createClient(Deno.env.get("SUPABASE_URL")!, (Deno.env.get("MY_SECRET_KEY") ?? Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"))!);
  let userId: number | null = null, question = "", sourceApp = "simulation";
  const allSql: string[] = [];
  const steps: any[] = [];
  let lastRows: any[] = [];
  let draft: any = null;
  let isAdmin = false;

  const log = async (status: string, answer: string | null, rowCount: number | null) => {
    await sb.from("chat_logs").insert({
      user_id: userId, source_app: sourceApp, question,
      generated_sql: allSql.length ? allSql.join("\n-- ขั้นถัดไป --\n") : null,
      answer, row_count: rowCount, status,
    });
  };

  // ---------- ตัวรัน tool ----------
  const runTool = async (name: string, args: any): Promise<Record<string, unknown>> => {
    if (name === "get_schema") {
      const { data } = await sb.rpc("get_chat_schema");
      steps.push({ tool: name });
      return { schema: data ?? "(ไม่มี View)" };
    }
    if (name === "run_sql") {
      const sql = String(args?.sql ?? "").trim().replace(/;+\s*$/, "");
      allSql.push(sql);
      const { data, error } = await sb.rpc("run_readonly_query", { q: sql });
      if (error) {
        steps.push({ tool: name, sql, error: error.message });
        return { error: error.message };
      }
      lastRows = data ?? [];
      steps.push({ tool: name, sql, rows: lastRows.length });
      return { row_count: lastRows.length, rows: lastRows.slice(0, 30) };
    }
    if (name === "recall_history") {
      const n = Math.min(10, Math.max(1, Number(args?.limit) || 6));
      const { data } = userId
        ? await sb.from("chat_logs").select("question,answer").eq("user_id", userId)
            .in("status", ["success", "rejected"]).order("id", { ascending: false }).limit(n)
        : { data: [] };
      steps.push({ tool: name, n });
      return { history: (data ?? []).reverse().map((p: any) => ({ question: p.question, answer: String(p.answer ?? "").slice(0, 300) })) };
    }
    if (name === "draft_scenario") {
      if (!isAdmin) return { error: "เฉพาะ admin เท่านั้น" };
      const dif = ["Easy", "Medium", "Hard"].includes(args?.difficulty_level) ? args.difficulty_level : "Medium";
      draft = {
        title: String(args?.title ?? "").trim().slice(0, 150),
        category_id: Number(args?.category_id) || null,
        difficulty_level: dif,
        description: String(args?.description ?? "").trim().slice(0, 600),
      };
      steps.push({ tool: name });
      return { ok: true, note: "ร่างถูกส่งให้ admin แล้ว ยังไม่ได้บันทึก ให้บอก admin ว่าตรวจร่างแล้วกดปุ่มยืนยันบันทึก" };
    }
    return { error: "ไม่รู้จัก tool นี้" };
  };

  try {
    // 1) ตรวจว่าผู้ใช้ล็อกอิน
    const token = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
    const { data: { user } } = await sb.auth.getUser(token);
    if (!user) return json({ error: "กรุณาเข้าสู่ระบบก่อนใช้งานแชท" }, 401);
    const { data: u } = await sb.from("users").select("id,full_name,role").eq("auth_id", user.id).maybeSingle();
    userId = u?.id ?? null;
    isAdmin = u?.role === "admin";

    const body = await req.json();
    question = String(body.question ?? "").trim().slice(0, 500);
    sourceApp = String(body.source_app ?? "simulation");
    if (!question) return json({ error: "กรุณาพิมพ์คำถาม" }, 400);

    const who = userId
      ? `\nผู้ที่กำลังถามคือ user_id = ${userId} (ชื่อ: ${String(u?.full_name ?? "").replace(/[^\p{L}\p{N} ._-]/gu, "").slice(0, 60)}) ถ้าคำถามกล่าวถึง "ฉัน" หรือ "ของฉัน" ให้กรองข้อมูลด้วย user_id = ${userId}`
      : "";
    let system = AGENT_RULES + who;
    let tools: unknown[] = TOOLS;
    if (isAdmin) {
      const { data: cs } = await sb.from("scam_categories").select("id,name").order("id");
      system += `\nผู้ถามเป็น admin: ถ้าขอให้เพิ่ม/สร้างสถานการณ์ใหม่ ให้เรียก draft_scenario เพื่อร่างให้ตรวจ (ไม่บันทึกเอง) หมวดที่เลือกได้: ${JSON.stringify(cs ?? [])} การลบทำไม่ได้ผ่านแชท`;
      tools = [{ functionDeclarations: [...(TOOLS[0] as any).functionDeclarations, DRAFT_TOOL] }];
    }

    // 2) ลูป agent: LLM เลือกเรียก tool -> เรา execute -> ส่งผลกลับ -> จนกว่าจะตอบเป็นข้อความ
    const contents: any[] = [{ role: "user", parts: [{ text: question }] }];
    let final = "";
    for (let i = 0; i < MAX_STEPS; i++) {
      const res = await callGemini(system, contents, true, tools);
      const content = res.candidates?.[0]?.content;
      const parts = content?.parts ?? [];
      const calls = parts.filter((p: any) => p.functionCall);
      if (!calls.length) { final = parts.map((p: any) => p.text ?? "").join("").trim(); break; }
      contents.push(content); // ส่งกลับทั้งก้อน (รวม thought signature ของโมเดล)
      const responses = [];
      for (const c of calls) {
        const out = await runTool(c.functionCall.name, c.functionCall.args);
        responses.push({ functionResponse: { name: c.functionCall.name, response: out } });
      }
      contents.push({ role: "user", parts: responses });
    }
    // ครบจำนวนรอบแล้วยังไม่ตอบ -> บังคับให้สรุปจากข้อมูลที่มี
    if (!final) {
      contents.push({ role: "user", parts: [{ text: "สรุปคำตอบจากข้อมูลที่ได้มาแล้วตอนนี้เลย" }] });
      const res = await callGemini(system, contents, false);
      final = (res.candidates?.[0]?.content?.parts ?? []).map((p: any) => p.text ?? "").join("").trim();
    }
    // กันกรณี LLM สรุปว่า "ไม่พบ" ทั้งที่ query ได้แถวข้อมูล -> ให้สรุปใหม่จากแถวจริง
    if (lastRows.length > 0 && /ไม่พบ|ไม่มีข้อมูล|ไม่มีผลลัพธ์|no data|not found/i.test(final)) {
      try {
        const fix = await callGemini(
          "สรุปคำตอบจากข้อมูลที่ให้มาเท่านั้น ภาษาเดียวกับคำถาม 1-4 ประโยค ห้ามบอกว่าไม่พบข้อมูล ตัวเลขต้องคัดลอกจากข้อมูลโดยตรง",
          [{ role: "user", parts: [{ text: `คำถาม: ${question}\nผลลัพธ์จากฐานข้อมูล (${lastRows.length} แถว): ${JSON.stringify(lastRows.slice(0, 30))}` }] }],
          false,
        );
        const t = (fix.candidates?.[0]?.content?.parts ?? []).map((p: any) => p.text ?? "").join("").trim();
        if (t) final = t;
      } catch { /* ใช้คำตอบเดิม */ }
    }
    if (!final) final = lastRows.length ? "ดูผลลัพธ์ในตารางด้านล่างได้เลยครับ" : "ขออภัย ไม่พบข้อมูลที่ตรงกับคำถาม";

    await log(allSql.length ? "success" : "rejected", final, allSql.length ? lastRows.length : 0);
    return json({ answer: final, sql: allSql.length ? allSql[allSql.length - 1] : "-", rows: lastRows, steps, draft });
  } catch (e) {
    await log("error", String((e as Error).message), null).catch(() => {});
    return json({ error: (e as Error).message, steps }, 500);
  }
});
