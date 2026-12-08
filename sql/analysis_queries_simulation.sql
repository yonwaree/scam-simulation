-- =====================================================================
-- analysis_queries_simulation.sql
-- คำสั่ง SQL วิเคราะห์ข้อมูลส่วน Simulation (AIE313) รวม 9 คำสั่ง ครบ 4 กลุ่มตามโจทย์
-- แต่ละคำสั่งระบุ: คำถามทางธุรกิจ | เทคนิคที่ใช้ (ใช้ในรายงาน: คำถาม | SQL | ผลลัพธ์ | การแปลความหมาย)
-- =====================================================================

-- ###################### กลุ่ม 1: SELECT JOIN TABLES ######################

-- Q1 [INNER JOIN 4 ตาราง]
-- คำถาม: การเล่นล่าสุด 20 ครั้ง ใครเล่นสถานการณ์อะไร อยู่ในหมวดใด ได้คะแนนและระดับความเสี่ยงเท่าไร
SELECT r.id AS result_id, u.full_name, c.name AS category_name, s.title AS scenario_title,
       s.difficulty_level, r.score, r.risk_level, r.completed_at
FROM public.simulation_results r
INNER JOIN public.users          u ON u.id = r.user_id
INNER JOIN public.scam_scenarios s ON s.id = r.scenario_id
INNER JOIN public.scam_categories c ON c.id = s.category_id
ORDER BY r.completed_at DESC
LIMIT 20;

-- Q2 [INNER JOIN 3 ตาราง + กรองด้วยข้อความฟีดแบ็ก]
-- คำถาม: ในแต่ละหมวดกลโกง มีการตอบสนองที่เป็นอันตราย (ตกหลุมพราง) กี่ครั้ง
SELECT c.name AS category_name, COUNT(*) AS risky_responses
FROM public.simulation_chat_logs l
INNER JOIN public.simulation_results r ON r.id = l.result_id
INNER JOIN public.scam_scenarios     s ON s.id = r.scenario_id
INNER JOIN public.scam_categories    c ON c.id = s.category_id
WHERE l.ai_feedback LIKE 'อันตราย%'
GROUP BY c.name
ORDER BY risky_responses DESC;

-- ###################### กลุ่ม 2: AGGREGATE FUNCTIONS ######################

-- Q3 [COUNT(*), COUNT(DISTINCT), SUM, AVG, MIN, MAX ครบทุกฟังก์ชัน]
-- คำถาม: ภาพรวมการใช้งานระบบจำลองทั้งหมดเป็นอย่างไร
SELECT COUNT(*)                     AS total_plays,
       COUNT(DISTINCT user_id)      AS active_users,
       COUNT(DISTINCT scenario_id)  AS scenarios_played,
       SUM(turns_taken)             AS total_turns,
       ROUND(AVG(score), 2)         AS avg_score,
       MIN(score)                   AS min_score,
       MAX(score)                   AS max_score
FROM public.simulation_results;

-- Q4 [Aggregate + JOIN + CASE WHEN: นับระดับความเสี่ยงแยกในแถวเดียว]
-- คำถาม: แต่ละหมวดกลโกงมีสัดส่วนผู้เล่นระดับความเสี่ยง Low/Medium/High เท่าไร
SELECT c.name AS category_name,
       COUNT(*) AS total_plays,
       ROUND(AVG(r.score), 2) AS avg_score,
       SUM(CASE WHEN r.risk_level = 'Low'    THEN 1 ELSE 0 END) AS low_risk,
       SUM(CASE WHEN r.risk_level = 'Medium' THEN 1 ELSE 0 END) AS medium_risk,
       SUM(CASE WHEN r.risk_level = 'High'   THEN 1 ELSE 0 END) AS high_risk
FROM public.simulation_results r
JOIN public.scam_scenarios  s ON s.id = r.scenario_id
JOIN public.scam_categories c ON c.id = s.category_id
GROUP BY c.name
ORDER BY avg_score ASC;

-- ###################### กลุ่ม 3: GROUPING FUNCTIONS ######################

-- Q5 [GROUP BY มากกว่า 1 คอลัมน์ + ROLLUP]
-- คำถาม: คะแนนเฉลี่ยแยกตามหมวดและระดับความยาก พร้อมยอดรวมย่อยและยอดรวมทั้งหมด
SELECT c.name AS category_name, s.difficulty_level,
       COUNT(*) AS plays, ROUND(AVG(r.score), 2) AS avg_score
FROM public.simulation_results r
JOIN public.scam_scenarios  s ON s.id = r.scenario_id
JOIN public.scam_categories c ON c.id = s.category_id
GROUP BY ROLLUP (c.name, s.difficulty_level)
ORDER BY c.name, s.difficulty_level;

-- Q6 [GROUP BY + HAVING]
-- คำถาม: ผู้ใช้คนไหนเล่นอย่างน้อย 5 ครั้ง แต่คะแนนเฉลี่ยต่ำกว่า 60 (กลุ่มที่ควรได้รับการอบรมเพิ่ม)
SELECT u.id AS user_id, u.full_name, COUNT(*) AS plays, ROUND(AVG(r.score), 2) AS avg_score
FROM public.simulation_results r
JOIN public.users u ON u.id = r.user_id
GROUP BY u.id, u.full_name
HAVING COUNT(*) >= 5 AND AVG(r.score) < 60
ORDER BY avg_score ASC;

-- Q7 [ฟังก์ชันหน้าต่าง SUM / MAX ... OVER (ORDER BY ...)]
-- คำถาม: จำนวนการเล่นสะสมรายวันเพิ่มขึ้นอย่างไร และคะแนนเฉลี่ยรายวันสูงสุดที่เคยทำได้ถึงเมื่อใด
SELECT day, plays, avg_score,
       SUM(plays)     OVER (ORDER BY day) AS cumulative_plays,
       MAX(avg_score) OVER (ORDER BY day) AS best_daily_avg_so_far
FROM (
  SELECT date_trunc('day', completed_at)::date AS day,
         COUNT(*) AS plays,
         ROUND(AVG(score), 2) AS avg_score
  FROM public.simulation_results
  GROUP BY 1
) d
ORDER BY day;

-- ###################### กลุ่ม 4: STATISTICAL & MATHEMATICAL ######################

-- Q8 [STDDEV, VARIANCE, CORR]
-- คำถาม: คะแนนในแต่ละระดับความยากกระจายตัวมากแค่ไหน และจำนวนรอบที่เล่นสัมพันธ์กับคะแนนหรือไม่
SELECT s.difficulty_level,
       COUNT(*)                                   AS plays,
       ROUND(AVG(r.score), 2)                     AS avg_score,
       ROUND(STDDEV(r.score), 2)                  AS stddev_score,
       ROUND(VARIANCE(r.score), 2)                AS variance_score,
       ROUND(CORR(r.turns_taken, r.score)::numeric, 3) AS corr_turns_score
FROM public.simulation_results r
JOIN public.scam_scenarios s ON s.id = r.scenario_id
GROUP BY s.difficulty_level
ORDER BY CASE s.difficulty_level WHEN 'Easy' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END;

-- Q9 [MODE() และ PERCENTILE_CONT (ordered-set aggregate)]
-- คำถาม: ในแต่ละหมวด ระดับความเสี่ยงที่พบบ่อยที่สุดคืออะไร และคะแนนมัธยฐานเท่าไร
SELECT c.name AS category_name,
       MODE() WITHIN GROUP (ORDER BY r.risk_level)                       AS most_common_risk,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY r.score))::numeric, 2) AS median_score
FROM public.simulation_results r
JOIN public.scam_scenarios  s ON s.id = r.scenario_id
JOIN public.scam_categories c ON c.id = s.category_id
GROUP BY c.name
ORDER BY median_score;
