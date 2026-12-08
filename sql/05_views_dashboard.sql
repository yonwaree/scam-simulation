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
