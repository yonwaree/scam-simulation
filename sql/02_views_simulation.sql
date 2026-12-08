-- =====================================================================
-- 02_views_simulation.sql
-- 3 Views ของส่วน Simulation (AIE313 Mini Project)
-- รันหลัง 01_seed_simulation.sql
-- =====================================================================

-- ---------------------------------------------------------------------
-- View 1: สถิติการเล่นของผู้ใช้แต่ละคน
-- คำถามธุรกิจ: ผู้ใช้คนไหนเล่นบ่อยที่สุด คะแนนเฉลี่ยเท่าไร และมีกี่ครั้งที่อยู่ในความเสี่ยงสูง
-- เทคนิค: INNER JOIN, COUNT(*), COUNT(DISTINCT), AVG, MAX, MIN, GROUP BY
-- (ไม่ดึงอีเมล/เบอร์โทรเพื่อความเป็นส่วนตัว เพราะ Chat จะเรียกใช้ View นี้)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW public.v_user_simulation_stats AS
SELECT
  u.id                                   AS user_id,
  u.full_name,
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

-- ---------------------------------------------------------------------
-- View 2: ระดับความเสี่ยงแยกตามสถานการณ์
-- คำถามธุรกิจ: สถานการณ์ไหนทำให้ผู้ใช้หลงเชื่อ (High risk) มากที่สุด
-- เทคนิค: INNER JOIN 3 ตาราง, Aggregate + CASE WHEN (นับแยกสถานะในแถวเดียว), % ด้วย NULLIF
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW public.v_risk_level_by_scenario AS
SELECT
  s.id                AS scenario_id,
  s.title             AS scenario_title,
  c.name              AS category_name,
  s.difficulty_level,
  COUNT(r.id)         AS total_plays,
  SUM(CASE WHEN r.risk_level = 'Low'    THEN 1 ELSE 0 END) AS low_risk_count,
  SUM(CASE WHEN r.risk_level = 'Medium' THEN 1 ELSE 0 END) AS medium_risk_count,
  SUM(CASE WHEN r.risk_level = 'High'   THEN 1 ELSE 0 END) AS high_risk_count,
  ROUND(100.0 * SUM(CASE WHEN r.risk_level = 'High' THEN 1 ELSE 0 END)
        / NULLIF(COUNT(r.id), 0), 1)                       AS high_risk_pct,
  ROUND(AVG(r.score), 2)                                   AS avg_score
FROM public.scam_scenarios s
JOIN public.scam_categories   c ON c.id = s.category_id
JOIN public.simulation_results r ON r.scenario_id = s.id
GROUP BY s.id, s.title, c.name, s.difficulty_level;

-- ---------------------------------------------------------------------
-- View 3: สรุปตามหมวดกลโกงและระดับความยาก
-- คำถามธุรกิจ: ระดับความยากสอดคล้องกับคะแนนจริงหรือไม่ และคะแนนกระจายตัวมากแค่ไหน
-- เทคนิค: GROUP BY หลายคอลัมน์, HAVING, STDDEV, MIN/MAX
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW public.v_scenario_difficulty_summary AS
SELECT
  c.name                         AS category_name,
  s.difficulty_level,
  COUNT(DISTINCT s.id)           AS scenario_count,
  COUNT(r.id)                    AS total_plays,
  ROUND(AVG(r.score), 2)         AS avg_score,
  ROUND(STDDEV(r.score), 2)      AS stddev_score,
  MIN(r.score)                   AS min_score,
  MAX(r.score)                   AS max_score,
  ROUND(AVG(r.turns_taken), 2)   AS avg_turns
FROM public.scam_scenarios s
JOIN public.scam_categories    c ON c.id = s.category_id
JOIN public.simulation_results r ON r.scenario_id = s.id
GROUP BY c.name, s.difficulty_level
HAVING COUNT(r.id) > 0;

-- ---------------------------------------------------------------------
-- สิทธิ์การเข้าถึง: ห้าม anon เห็น, ให้เฉพาะผู้ที่ล็อกอินแล้ว
-- (ส่วน GRANT ให้ role chat_readonly ทำหลังสร้าง role นั้นแล้ว ดูหมายเหตุด้านล่าง)
-- ---------------------------------------------------------------------
REVOKE ALL ON public.v_user_simulation_stats        FROM anon;
REVOKE ALL ON public.v_risk_level_by_scenario       FROM anon;
REVOKE ALL ON public.v_scenario_difficulty_summary  FROM anon;

GRANT SELECT ON public.v_user_simulation_stats        TO authenticated;
GRANT SELECT ON public.v_risk_level_by_scenario       TO authenticated;
GRANT SELECT ON public.v_scenario_difficulty_summary  TO authenticated;

-- เมื่อสร้าง role chat_readonly (ตอนทำ Chat) ให้รัน:
-- GRANT SELECT ON public.v_user_simulation_stats,
--                 public.v_risk_level_by_scenario,
--                 public.v_scenario_difficulty_summary TO chat_readonly;

-- ---------------------------------------------------------------------
-- ทดสอบ View
-- ---------------------------------------------------------------------
SELECT * FROM public.v_user_simulation_stats       ORDER BY total_attempts DESC LIMIT 5;
SELECT * FROM public.v_risk_level_by_scenario      ORDER BY high_risk_pct DESC LIMIT 5;
SELECT * FROM public.v_scenario_difficulty_summary ORDER BY category_name, difficulty_level;
