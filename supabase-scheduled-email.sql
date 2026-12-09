-- ============================================================
-- U-Capsule — Tự động gửi email khi đến ngày mở hộp
-- Chạy SAU khi đã deploy Edge Function "send-due-letters"
-- (SQL Editor > New query > dán vào > Run)
-- ============================================================

-- 1) Cột đánh dấu đã gửi email, để không gửi lặp lại
alter table public.memory_capsules
  add column if not exists email_sent_at timestamptz;

-- 2) Bật 2 extension cần thiết để chạy lịch (cron) và gọi HTTP
create extension if not exists pg_cron with schema extensions;
create extension if not exists pg_net with schema extensions;

-- 3) Lên lịch chạy Edge Function mỗi ngày lúc 00:00 UTC (~ 7h sáng giờ VN)
-- THAY <PROJECT_REF> và <SERVICE_ROLE_KEY> bên dưới trước khi chạy:
--   <PROJECT_REF>        : đoạn "qcrzmaoxqzljefafelqc" trong supabaseUrl
--   <SERVICE_ROLE_KEY>   : Settings > API Keys > Secret keys (bấm New secret key nếu cần)
select cron.schedule(
  'uc-send-due-letters',
  '0 0 * * *',
  $$
  select net.http_post(
    url := 'https://<PROJECT_REF>.supabase.co/functions/v1/send-due-letters',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer <SERVICE_ROLE_KEY>'
    ),
    body := '{}'::jsonb
  );
  $$
);

-- Kiểm tra lịch đã tạo:
-- select * from cron.job;

-- Xoá lịch nếu cần sửa lại:
-- select cron.unschedule('uc-send-due-letters');
-- ============================================================
