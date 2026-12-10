-- ============================================================
-- U-Capsule — SỬA LỖI: không tạo được hộp ký ức / không gửi được cảm nhận
-- Nguyên nhân: chính sách RLS cho phép khách (anon) được TẠO (insert) dữ
-- liệu đang bị thiếu/mất trên 2 bảng memory_capsules và feedback — nên
-- form trên trang chủ bị Supabase từ chối âm thầm (lỗi 42501).
-- Chạy TOÀN BỘ file này 1 lần trong Supabase Dashboard > SQL Editor
-- ============================================================

drop policy if exists "capsules_insert_public" on public.memory_capsules;
create policy "capsules_insert_public" on public.memory_capsules
  for insert to anon, authenticated
  with check (true);

drop policy if exists "feedback_insert_public" on public.feedback;
create policy "feedback_insert_public" on public.feedback
  for insert to anon, authenticated
  with check (true);
