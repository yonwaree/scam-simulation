# Scam-Simulation

ระบบจำลองสถานการณ์มิจฉาชีพด้วย AI (AIE313 Database System Mini Project)

- เว็บ: https://scam-simulation.vercel.app
- Data Marketplace (ระบบของเพื่อน, ล็อกอินร่วมกัน): https://scamdatamarketplace.vercel.app

## โครงสร้าง
- `index.html`, `config.js` – หน้าเว็บ (Vercel static) ใช้ Supabase publishable key เท่านั้น
- `sql/` – สคริปต์ฐานข้อมูล (รันตามลำดับ 00 → 06, แล้ว game_scam*.sql)
- `edge-functions/` – `play.ts` (เกม 5 รอบ), `chat.ts` (แชท AI ถามข้อมูลด้วย SQL)
- Secrets (Gemini key) ตั้งใน Supabase Secrets ไม่อยู่ใน repo

## Tech
Supabase (Postgres, Auth, RLS, Edge Functions), Gemini, Vercel
