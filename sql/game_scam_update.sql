-- game_scam_update.sql : ส่วนเพิ่มเติมหลังรอบแรก (รวม 04-06 ตามลำดับ)

-- ===== 04_views_extra.sql =====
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

-- ===== 05_views_dashboard.sql =====
-- =====================================================================
-- 05_views_dashboard.sql   (ยังไม่ได้ทดสอบกับฐานข้อมูลจริง)
-- View สำหรับหน้า Dashboard: การ์ด KPI (1 แถว) และแนวโน้มการเล่นรายวัน
-- รันหลัง 04_views_extra.sql แล้วรัน DO block ใน 03_chat_setup.sql ซ้ำ (หรือใช้ GRANT ท้ายไฟล์นี้)
-- =====================================================================

-- คำถามธุรกิจ: ภาพรวมระบบตอนนี้เป็นอย่างไร (มีคนเล่นเท่าไร คะแนนเฉลี่ย และมีผู้หลงเชื่อกี่ %)
-- เทคนิค: Aggregate (COUNT, COUNT DISTINCT, AVG, SUM + CASE) ในแถวเดียว
CREATE OR REPLACE VIEW public.v_dashboard_kpi AS
SELECT
  COUNT(*)                                   AS total_plays,
  COUNT(DISTINCT r.user_id)                  AS total_players,
  COUNT(DISTINCT r.scenario_id)              AS scenarios_played,
  ROUND(AVG(r.score), 1)                     AS avg_score,
  ROUND(100.0 * SUM(CASE WHEN r.risk_level = 'High' THEN 1 ELSE 0 END)
        / NULLIF(COUNT(*), 0), 1)            AS high_risk_pct
FROM public.simulation_results r;

-- คำถามธุรกิจ: จำนวนการเล่นและคะแนนเฉลี่ยเปลี่ยนไปอย่างไรในแต่ละวัน (ผู้ใช้เก่งขึ้นหรือไม่)
-- เทคนิค: GROUP BY วันที่ (DATE), COUNT, AVG
CREATE OR REPLACE VIEW public.v_daily_plays AS
SELECT
  r.completed_at::date           AS play_date,
  COUNT(*)                       AS total_plays,
  ROUND(AVG(r.score), 1)         AS avg_score,
  SUM(CASE WHEN r.risk_level = 'High' THEN 1 ELSE 0 END) AS high_risk_count
FROM public.simulation_results r
GROUP BY r.completed_at::date;

REVOKE ALL ON public.v_dashboard_kpi, public.v_daily_plays FROM anon;
GRANT SELECT ON public.v_dashboard_kpi, public.v_daily_plays TO authenticated;
GRANT SELECT ON public.v_dashboard_kpi, public.v_daily_plays TO chat_readonly;

-- ทดสอบ: SELECT * FROM public.v_dashboard_kpi; SELECT * FROM public.v_daily_plays ORDER BY play_date DESC LIMIT 14;

-- ===== 06_seed_scenario_sources.sql =====
-- =====================================================================
-- 06_seed_scenario_sources.sql   (ยังไม่ได้ทดสอบกับฐานข้อมูลจริง)
-- เติมตาราง scenario_source_reports: เชื่อมสถานการณ์เกมกับรายงานจริงของฝั่ง marketplace
-- จับคู่ตามหมวดเดียวกัน (category_id) สถานการณ์ละไม่เกิน 2 รายงาน เลือกรายงานที่ verified ก่อน
-- ปลอดภัยที่จะรันซ้ำ (ON CONFLICT DO NOTHING) ไม่แก้/ไม่ลบข้อมูลเดิม
-- =====================================================================
INSERT INTO public.scenario_source_reports (scenario_id, report_id)
SELECT s.id, r.report_id
FROM public.scam_scenarios s
JOIN LATERAL (
  SELECT sr.report_id
  FROM public.scam_reports sr
  WHERE sr.category_id = s.category_id
  ORDER BY (sr.status = 'verified') DESC, sr.report_id
  LIMIT 2
) r ON true
ON CONFLICT DO NOTHING;

-- ตรวจผล:
-- SELECT COUNT(*) FROM public.scenario_source_reports;
-- SELECT s.title, COUNT(*) AS linked_reports FROM public.scenario_source_reports x
--   JOIN public.scam_scenarios s ON s.id = x.scenario_id GROUP BY s.title ORDER BY s.title;
