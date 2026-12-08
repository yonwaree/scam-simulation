-- =====================================================================
-- 01_seed_simulation.sql  (ฉบับปรับให้เข้ากับข้อมูลที่เพื่อน seed ไว้แล้ว)
-- ใช้ users และ scam_categories (id 1-10) ที่มีอยู่ ไม่เพิ่มผู้ใช้/หมวดใหม่
-- seed เฉพาะ: scam_scenarios, simulation_results, simulation_chat_logs, warning_articles
-- มี guard กันข้อมูลซ้ำ รันซ้ำได้
-- =====================================================================
SELECT setseed(0.42);

-- 1) scam_scenarios: 30 แถว (3 สถานการณ์ต่อหมวด, category_id 1-10)
INSERT INTO public.scam_scenarios (category_id, title, description, difficulty_level)
SELECT v.cid, v.title, v.descr, v.diff
FROM (VALUES
 (1,'ตำรวจแจ้งพัสดุผิดกฎหมาย','ผู้โทรอ้างเป็นตำรวจว่าพบพัสดุผิดกฎหมายในชื่อคุณ และให้โอนเงินตรวจสอบ','Medium'),
 (1,'อ้างเป็น DSI ให้โอนเงินตรวจสอบ','อ้างเป็นเจ้าหน้าที่ DSI ว่าคุณเกี่ยวข้องกับคดีฟอกเงิน ให้โอนเงินเข้าบัญชีกลาง','Hard'),
 (1,'อ้างศาลส่งหมายเรียกปลอม','ส่งหมายเรียกปลอมทางไลน์ ให้ติดต่อกลับและโอนเงินประกัน','Hard'),
 (2,'นายทหารต่างชาติขอยืมเงินกลับบ้าน','โปรไฟล์ทหารต่างประเทศขอยืมเงินค่าเดินทางและสัญญาว่าจะคืน','Medium'),
 (2,'แฟนออนไลน์ขอค่ารักษาพยาบาลด่วน','แฟนออนไลน์อ้างว่าป่วยหนักและขอเงินด่วน','Easy'),
 (2,'คู่เดตชวนลงทุนคริปโต','คนที่คุยด้วยหลายสัปดาห์ชวนลงทุนคริปโตผ่านแพลตฟอร์มที่เขาแนะนำ','Hard'),
 (3,'SMS ปลอมแจ้งยอดค้างชำระค่าไฟ','ข้อความแจ้งค่าไฟค้างชำระพร้อมลิงก์ชำระเงินปลอม','Easy'),
 (3,'อีเมลปลอมจากธนาคารขอยืนยันตัวตน','อีเมลที่ดูเหมือนธนาคารให้กรอกข้อมูลบัตรบนเว็บปลอม','Medium'),
 (3,'ลิงก์รับสิทธิ์เงินเยียวยา','ข้อความอ้างว่ามีสิทธิ์รับเงินเยียวยา ให้กดลิงก์ลงทะเบียน','Medium'),
 (4,'แอปรีโมตอ้างช่วยแก้ปัญหาบัญชี','ให้ติดตั้งแอปควบคุมเครื่องระยะไกลเพื่อแก้ปัญหาบัญชีธนาคาร','Hard'),
 (4,'แอปปลอมเป็นแอปหน่วยงานรัฐ','ให้ติดตั้งแอปปลอมที่ขอสิทธิ์เข้าถึงข้อความและแอปธนาคาร','Hard'),
 (4,'ขอให้แชร์หน้าจอระหว่างโอนเงิน','อ้างว่าช่วยตรวจสอบ แล้วขอให้แชร์หน้าจอขณะทำธุรกรรม','Medium'),
 (5,'สินค้าลดราคากว่า 70% ไม่ส่งของ','เพจขายสินค้าราคาถูกผิดปกติ รับโอนเงินแล้วบล็อกผู้ซื้อ','Easy'),
 (5,'ตั๋วคอนเสิร์ตปลอม','ขายบัตรคอนเสิร์ตที่ขายหมดแล้วในราคาสูง แต่เป็นบัตรปลอม','Medium'),
 (5,'สลิปโอนเงินปลอม','ผู้ซื้อส่งสลิปปลอมให้ร้านค้าแล้วขอรับของก่อน','Hard'),
 (6,'เพื่อนถูกแฮ็กไลน์ขอยืมเงินด่วน','บัญชีไลน์เพื่อนถูกแฮ็ก แล้วทักมาขอยืมเงินด่วน','Easy'),
 (6,'ญาติฝากโอนเงินค่ารักษา','คนอ้างเป็นญาติขอให้โอนเงินค่ารักษาเข้าบัญชีคนอื่น','Medium'),
 (6,'หัวหน้าสั่งโอนเงินด่วนผ่านแชท','บัญชีปลอมของหัวหน้าสั่งให้โอนเงินด่วนและห้ามบอกใคร','Medium'),
 (7,'กลุ่มไลน์ลงทุนหุ้นการันตีกำไร','ถูกดึงเข้ากลุ่มไลน์ที่โชว์กำไรหุ้น แล้วให้ลงทุนผ่านแอปที่ไม่รู้จัก','Medium'),
 (7,'แพลตฟอร์มคริปโตถอนเงินไม่ได้','ลงทุนแล้วเห็นกำไรสูง แต่ถอนไม่ได้และถูกเรียกค่าธรรมเนียม','Hard'),
 (7,'ชวนลงทุนทองคำปันผลรายวัน','ชวนลงทุนทองคำออนไลน์ อ้างว่าได้ปันผลทุกวัน','Medium'),
 (8,'แอปเงินกู้อนุมัติทันทีดอกเบี้ยต่ำ','โฆษณาแอปเงินกู้ดอกเบี้ยต่ำ แต่ซ่อนค่าธรรมเนียมสูง','Easy'),
 (8,'เรียกค่าธรรมเนียมล่วงหน้าก่อนอนุมัติ','อนุมัติวงเงินแล้ว แต่ให้โอนค่าธรรมเนียมก่อนรับเงิน','Medium'),
 (8,'แอปขอเข้าถึงรายชื่อแล้วข่มขู่ทวงหนี้','แอปขอสิทธิ์เข้าถึงรายชื่อ แล้วนำไปข่มขู่ทวงหนี้ญาติและเพื่อน','Hard'),
 (9,'SMS พัสดุตกค้างให้กรอกที่อยู่','ได้รับ SMS ให้กดลิงก์เพื่อยืนยันที่อยู่จัดส่งพัสดุ','Easy'),
 (9,'ขนส่งปลอมเก็บค่าตีกลับ','อ้างเป็นบริษัทขนส่งเรียกค่าธรรมเนียมตีกลับพัสดุ','Medium'),
 (9,'พัสดุผิดกฎหมายติดศุลกากร','อ้างว่าพัสดุของคุณถูกศุลกากรยึด ต้องจ่ายค่าปรับ','Medium'),
 (10,'งานพาร์ทไทม์กดไลก์รับค่าตอบแทน','ได้เงินเล็กน้อยช่วงแรก แล้วถูกให้โอนเงินเพื่อปลดล็อกงานถัดไป','Easy'),
 (10,'งานรีวิวสินค้าต้องวางเงินก่อน','ต้องสั่งซื้อสินค้าด้วยเงินตัวเองก่อนและจะได้คืนพร้อมค่าคอมมิชชั่น','Medium'),
 (10,'ภารกิจเติมเงินเพื่อปลดล็อกงาน','ภารกิจเติมเงินเพิ่มขึ้นเรื่อยๆ โดยอ้างว่าต้องทำให้ครบจึงจะถอนได้','Hard')
) AS v(cid, title, descr, diff)
JOIN public.scam_categories c ON c.id = v.cid
WHERE NOT EXISTS (SELECT 1 FROM public.scam_scenarios s WHERE s.title = v.title);

-- 2) simulation_results: 150 แถว ผู้เล่นคือ users ที่ role = 'user'
--    score ~ ระฆังคว่ำ (เฉลี่ย ~58) | risk: >=70 Low, 40-69 Medium, <40 High
INSERT INTO public.simulation_results
  (user_id, scenario_id, score, risk_level, turns_taken, duration_seconds,
   overall_summary, caution_advice, completed_at)
SELECT t.user_id, t.scenario_id, t.score,
  CASE WHEN t.score >= 70 THEN 'Low' WHEN t.score >= 40 THEN 'Medium' ELSE 'High' END,
  t.turns, t.dur,
  CASE WHEN t.score >= 70 THEN 'ผู้ใช้รู้เท่าทันกลโกง ปฏิเสธและตรวจสอบข้อมูลก่อนตัดสินใจ'
       WHEN t.score >= 40 THEN 'ผู้ใช้เริ่มสงสัยแต่ยังตอบสนองตามมิจฉาชีพในบางขั้นตอน'
       ELSE 'ผู้ใช้หลงเชื่อและทำตามคำสั่งของมิจฉาชีพหลายขั้นตอน' END,
  CASE WHEN t.score >= 70 THEN 'รักษาพฤติกรรมเดิม และแบ่งปันวิธีสังเกตให้คนรอบข้าง'
       WHEN t.score >= 40 THEN 'ตรวจสอบกับหน่วยงานโดยตรงทุกครั้ง ก่อนให้ข้อมูลหรือโอนเงิน'
       ELSE 'ห้ามโอนเงินหรือให้ OTP ตามคำขอของผู้ไม่รู้จัก และโทรสอบถามช่องทางทางการทันที' END,
  t.completed_at
FROM (
  SELECT
    u.ids[1 + floor(random() * cardinality(u.ids))::int] AS user_id,
    s.ids[1 + floor(random() * cardinality(s.ids))::int] AS scenario_id,
    LEAST(100, GREATEST(5, round(58 + 40 * (random() + random() + random() - 1.5))::int)) AS score,
    3 + floor(random() * 6)::int AS turns,
    90 + floor(random() * 420)::int AS dur,
    now() - make_interval(days => floor(random() * 60)::int, mins => floor(random() * 1440)::int) AS completed_at
  FROM generate_series(1, 150) AS g,
       (SELECT array_agg(id ORDER BY id) AS ids FROM public.users WHERE role = 'user') u,
       (SELECT array_agg(id ORDER BY id) AS ids FROM public.scam_scenarios) s
  OFFSET 0
) t
WHERE (SELECT count(*) FROM public.simulation_results) < 30;

-- 3) simulation_chat_logs: จำนวนแถวต่อผลลัพธ์ = turns_taken
INSERT INTO public.simulation_chat_logs (result_id, turn_number, scam_message, user_choice, ai_feedback, created_at)
SELECT r.id, t.n,
  (ARRAY['สวัสดีครับ ผมโทรจากหน่วยงานราชการ ตรวจพบความผิดปกติในบัญชีของคุณ',
         'กรุณายืนยันตัวตนด้วยเลขบัตรประชาชนและรหัส OTP ทันที',
         'หากไม่ดำเนินการภายใน 30 นาที บัญชีจะถูกระงับถาวร',
         'กรุณาโอนเงินเข้าบัญชีปลอดภัยเพื่อตรวจสอบ เงินจะคืนให้ภายหลัง',
         'กดลิงก์นี้เพื่อติดตั้งแอปสำหรับยืนยันตัวตน',
         'อย่าบอกใครเรื่องนี้ เพราะเป็นคดีลับของทางราชการ'])[1 + ((t.n - 1) % 6)],
  (ARRAY['วางสายและโทรกลับเบอร์ทางการของหน่วยงาน',
         'ขอให้พิสูจน์ตัวตนและตรวจสอบกับหน่วยงานโดยตรง',
         'ทำตามที่แจ้งเพราะกลัวบัญชีถูกระงับ',
         'ส่งรหัส OTP ให้ตามที่ขอ'])[t.c],
  (ARRAY['ถูกต้อง การโทรกลับเบอร์ทางการเป็นวิธีตรวจสอบที่ปลอดภัยที่สุด',
         'ดีมาก การขอตรวจสอบตัวตนทำให้มิจฉาชีพเสียจังหวะ',
         'อันตราย มิจฉาชีพใช้ความกลัวและการเร่งรัดเพื่อให้คุณตัดสินใจโดยไม่คิด',
         'อันตรายมาก ห้ามบอก OTP กับใครเด็ดขาด แม้อ้างว่าเป็นเจ้าหน้าที่'])[t.c],
  r.completed_at - make_interval(secs => (r.turns_taken - t.n) * 30)
FROM public.simulation_results r,
     LATERAL (SELECT n, 1 + floor(random() * 4)::int AS c
              FROM generate_series(1, r.turns_taken) AS n OFFSET 0) t
WHERE NOT EXISTS (SELECT 1 FROM public.simulation_chat_logs);

-- 4) warning_articles: 30 บทความ (10 หมวด x 3 ตอน) เขียนโดย admin/analyst
INSERT INTO public.warning_articles (author_id, title, category, content, published_at)
SELECT a.ids[1 + ((c.id::int + n) % cardinality(a.ids))],
  format('วิธีสังเกตและป้องกัน: %s (ตอนที่ %s)', c.name, n),
  c.name,
  format('บทความเตือนภัยเรื่อง %s ตอนที่ %s: %s ข้อควรระวังคืออย่าโอนเงินหรือให้ข้อมูลส่วนตัวกับผู้ที่ติดต่อมาก่อน และตรวจสอบกับช่องทางทางการเสมอ', c.name, n, c.description),
  now() - make_interval(days => floor(random() * 90)::int)
FROM public.scam_categories c
CROSS JOIN generate_series(1, 3) AS n
CROSS JOIN (SELECT array_agg(id ORDER BY id) AS ids FROM public.users WHERE role IN ('admin','analyst')) a
WHERE c.id BETWEEN 1 AND 10
  AND (SELECT count(*) FROM public.warning_articles) < 30;

-- ตรวจจำนวนแถว (คาดหวัง: scenarios=30, results=150, chat_logs ~800, articles=30)
SELECT 'users' AS tbl, count(*) FROM public.users
UNION ALL SELECT 'scam_categories', count(*) FROM public.scam_categories
UNION ALL SELECT 'scam_scenarios', count(*) FROM public.scam_scenarios
UNION ALL SELECT 'simulation_results', count(*) FROM public.simulation_results
UNION ALL SELECT 'simulation_chat_logs', count(*) FROM public.simulation_chat_logs
UNION ALL SELECT 'warning_articles', count(*) FROM public.warning_articles;
