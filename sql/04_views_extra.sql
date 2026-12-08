-- =====================================================================
-- 04_views_extra.sql   (ยังไม่ได้ทดสอบกับฐานข้อมูลจริง — รันแล้วทดสอบตามท้ายไฟล์)
-- 1) v_play_results : ข้อมูลระดับ "รายครั้งที่เล่น" ใช้หาค่าเฉลี่ยที่ถูกต้อง (AVG(score))
--    แทนการเอา avg_score ของ view สรุปมาเฉลี่ยซ้ำ (average of averages)
-- 2) ซ่อนชื่อผู้เล่นสำหรับผู้ที่ไม่ใช่ staff ใน v_user_simulation_stats และ v_play_results
--    staff/admin เห็นชื่อจริง คนอื่นเห็นเป็น "ผู้เล่น #<id>"
-- รันหลัง 02_views_simulation.sql แล้วรัน 03_chat_setup.sql ส่วน DO block (GRANT views) ซ้ำอีกครั้ง
-- =====================================================================

CREATE OR REPLACE VIEW public.v_play_results AS
SELECT
  r.id                         AS result_id,
  r.user_id,
  (CASE WHEN COALESCE(public.is_staff(), false) THEN u.full_name
        ELSE 'ผู้เล่น #' || u.id END)::character varying(255) AS player_name,
  s.id                         AS scenario_id,
  s.title                      AS scenario_title,
  c.name                       AS category_name,
  s.difficulty_level,
  r.score,
  r.risk_level,
  r.turns_taken,
  r.duration_seconds,
  r.completed_at
FROM public.simulation_results r
JOIN public.users          u ON u.id = r.user_id
JOIN public.scam_scenarios s ON s.id = r.scenario_id
JOIN public.scam_categories c ON c.id = s.category_id;

-- ปิดชื่อใน view สถิติผู้เล่น (คอลัมน์และชนิดข้อมูลเดิมทั้งหมด)
CREATE OR REPLACE VIEW public.v_user_simulation_stats AS
SELECT
  u.id                                   AS user_id,
  (CASE WHEN COALESCE(public.is_staff(), false) THEN u.full_name
        ELSE 'ผู้เล่น #' || u.id END)::character varying(255) AS full_name,
  COUNT(*)                               AS total_attempts,
  COUNT(DISTINCT r.scenario_id)          AS distinct_scenarios,
  ROUND(AVG(r.score), 2)                 AS avg_score,
  MAX(r.score)                           AS best_score,
  MIN(r.score)                           AS worst_score,
  ROUND(AVG(r.duration_seconds), 0)      AS avg_duration_seconds,
  SUM(CASE WHEN r.risk_level = 'High' THEN 1 ELSE 0 END) AS high_risk_count,
  MAX(r.completed_at)                    AS last_played_at
FROM public.users u
JOIN public.simulation_results r ON r.user_id = u.id
GROUP BY u.id, u.full_name;

REVOKE ALL ON public.v_play_results FROM anon;
GRANT SELECT ON public.v_play_results, public.v_user_simulation_stats TO authenticated;
GRANT SELECT ON public.v_play_results, public.v_user_simulation_stats TO chat_readonly;

-- ---------------------------------------------------------------------
-- วิธีทดสอบ
--  (ก) ค่าเฉลี่ยรวมที่ถูกต้อง (ควรตรงกับ AVG ของ simulation_results ตรง ๆ):
--      SELECT ROUND(AVG(score),2) FROM public.v_play_results;
--      SELECT ROUND(AVG(score),2) FROM public.simulation_results;
--  (ข) ถ้าจะใช้ view สรุป ต้องถ่วงน้ำหนัก:
--      SELECT ROUND(SUM(avg_score*total_plays)/SUM(total_plays),2) FROM public.v_risk_level_by_scenario;
--  (ค) ชื่อ: ใน SQL Editor คุณเป็น postgres/ไม่มี JWT จึงเห็นเป็น "ผู้เล่น #n" (ปกติ)
--      ส่วนในเว็บ ล็อกอินเป็น admin ต้องเห็นชื่อจริง ล็อกอินเป็น user ต้องเห็น "ผู้เล่น #n"
--      ถ้า admin ยังเห็นเป็น "ผู้เล่น #n" แจ้งผม เพราะต้องปรับวิธีเรียก is_staff()
-- ---------------------------------------------------------------------
