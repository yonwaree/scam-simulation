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
