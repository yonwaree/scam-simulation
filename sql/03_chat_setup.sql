-- =====================================================================
-- 03_chat_setup.sql  (เตรียมฐานข้อมูลสำหรับ Chat ถามข้อมูลด้วย LLM)
-- รันใน Supabase SQL Editor ครั้งเดียว (รันซ้ำได้) | ไม่แก้ตารางเดิม
-- =====================================================================

-- 1) ตารางบันทึกประวัติแชท (โบนัสของโจทย์)
CREATE TABLE IF NOT EXISTS public.chat_logs (
  id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id       bigint REFERENCES public.users(id),
  source_app    text NOT NULL DEFAULT 'simulation',
  question      text NOT NULL,
  generated_sql text,
  answer        text,
  row_count     integer,
  status        text NOT NULL DEFAULT 'success' CHECK (status IN ('success','error','rejected')),
  created_at    timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.chat_logs ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS chatlogs_own_select ON public.chat_logs;
CREATE POLICY chatlogs_own_select ON public.chat_logs
  FOR SELECT TO authenticated USING (user_id = app_user_id() OR is_staff());
-- การ insert ทำโดย Edge Function ผ่าน service role เท่านั้น (ไม่เปิดให้เบราว์เซอร์เขียนตรง)

-- 2) role แบบอ่านอย่างเดียว ใช้รัน SQL ที่ LLM สร้าง
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'chat_readonly') THEN
    CREATE ROLE chat_readonly NOLOGIN;
  END IF;
END $$;
GRANT chat_readonly TO postgres;
GRANT chat_readonly TO service_role;  -- ให้ Edge Function (service_role) สลับเป็น chat_readonly ได้
GRANT USAGE ON SCHEMA public TO chat_readonly;

-- ให้สิทธิ์ SELECT เฉพาะ View ที่ขึ้นต้นด้วย v_ (ทั้งของคุณและของเพื่อน) ไม่ให้เห็นตารางจริง
-- ถ้าเพื่อนสร้าง View เพิ่มทีหลัง ให้รัน DO block นี้ซ้ำ
DO $$
DECLARE r record;
BEGIN
  FOR r IN SELECT table_name FROM information_schema.views
           WHERE table_schema = 'public' AND table_name LIKE 'v\_%'
  LOOP
    EXECUTE format('GRANT SELECT ON public.%I TO chat_readonly', r.table_name);
  END LOOP;
END $$;

-- 3) ฟังก์ชันรัน SELECT แบบปลอดภัย (เรียกได้เฉพาะ service role จาก Edge Function)
CREATE OR REPLACE FUNCTION public.run_readonly_query(q text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER   -- ต้องเป็น INVOKER เพราะ Postgres ไม่อนุญาต SET ROLE ใน SECURITY DEFINER
SET search_path = public
AS $$
DECLARE result jsonb;
BEGIN
  IF q !~* '^\s*select\s'
     OR q ~ ';'
     OR q ~* '\m(insert|update|delete|drop|alter|truncate|grant|revoke|create|copy|call|do)\M' THEN
    RAISE EXCEPTION 'อนุญาตเฉพาะคำสั่ง SELECT เดียวเท่านั้น';
  END IF;
  SET LOCAL statement_timeout = '5s';
  SET LOCAL ROLE chat_readonly;
  EXECUTE format(
    'SELECT coalesce(jsonb_agg(t), ''[]''::jsonb) FROM (SELECT * FROM (%s) q LIMIT 200) t', q)
  INTO result;
  RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.run_readonly_query(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.run_readonly_query(text) TO service_role;

-- 4) ฟังก์ชันอ่านโครงสร้าง View ทั้งหมด (ส่งให้ LLM ใน System Prompt)
CREATE OR REPLACE FUNCTION public.get_chat_schema()
RETURNS text
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT string_agg(v, E'\n') FROM (
    SELECT table_name || '(' ||
           string_agg(column_name || ' ' || data_type, ', ' ORDER BY ordinal_position) || ')' AS v
    FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name LIKE 'v\_%'
    GROUP BY table_name
  ) s;
$$;
REVOKE ALL ON FUNCTION public.get_chat_schema() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_chat_schema() TO service_role;

-- ทดสอบ: ควรเห็นรายชื่อ View พร้อมคอลัมน์
SELECT public.get_chat_schema();
