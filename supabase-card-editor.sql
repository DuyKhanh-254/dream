-- ============================================================
-- U-Capsule — Trình chỉnh thiệp (phong cách + hình dán)
-- Chạy TOÀN BỘ file này 1 lần trong Supabase Dashboard > SQL Editor
-- ============================================================

-- 1) Thêm cột lưu phong cách thiệp, hình dán và nền thiệp có khung đã chọn
alter table public.memory_capsules add column if not exists layout text default 'cute';
alter table public.memory_capsules add column if not exists stickers text[];
alter table public.memory_capsules add column if not exists card_bg text;

-- 2) Cập nhật peek_letter để trả về đủ thông tin trang trí thiệp
--    (bản cũ thiếu sender_name/recipient_name/effect nên trang chờ mở từng
--    hiện "Gửi undefined" / "Từ undefined" — sửa luôn trong lần cập nhật này)
create or replace function public.peek_letter(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  r record;
begin
  select tracking_code, unlock_date, lock_question, physical_delivery, category, theme,
         effect, layout, stickers, card_bg, sender_name, coalesce(recipient_name, sender_name) as recipient_name
    into r
    from public.memory_capsules
    where share_token = p_token;

  if r is null then
    return jsonb_build_object('status', 'not_found');
  end if;

  return jsonb_build_object(
    'status', 'ok',
    'unlock_date', r.unlock_date,
    'locked', r.lock_question is not null,
    'lock_question', r.lock_question,
    'category', r.category,
    'theme', r.theme,
    'effect', r.effect,
    'layout', r.layout,
    'stickers', r.stickers,
    'card_bg', r.card_bg,
    'sender_name', r.sender_name,
    'recipient_name', r.recipient_name
  );
end;
$$;

-- 3) open_letter không cần đổi field (layout/stickers đã lấy từ peek_letter ở trên),
--    giữ nguyên hàm hiện có.
