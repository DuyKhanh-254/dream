-- ============================================================
-- U-Capsule — Supabase schema setup
-- Chạy TOÀN BỘ file này 1 lần trong Supabase Dashboard
-- > SQL Editor > New query > dán vào > Run
-- ============================================================

-- 1) BẢNG DỮ LIỆU ------------------------------------------------

create table if not exists public.memory_capsules (
  id                uuid primary key default gen_random_uuid(),
  tracking_code     text not null,
  plan              text not null,
  price_vnd         integer not null default 0,
  sender_name       text not null,
  sender_email      text not null,
  sender_phone      text,
  is_self_recipient boolean not null default true,
  recipient_name    text,
  recipient_email   text,
  recipient_phone   text,
  physical_delivery boolean not null default false,
  delivery_address  text,
  unlock_date       date not null,
  message           text,
  voice_path        text,
  media_path        text,
  payment_method    text,
  payment_status    text not null default 'awaiting_transfer', -- free | awaiting_transfer | paid
  category          text,
  theme             text,
  effect            text,
  greeting          text,
  qr_card           boolean not null default false,
  layout            text default 'cute',
  stickers          text[],
  card_bg           text,
  lock_question     text,
  answer_hash       text,
  share_token       text unique,
  fails             integer not null default 0,
  created_at        timestamptz not null default now()
);

create table if not exists public.feedback (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  email       text not null,
  rating      integer not null check (rating between 1 and 5),
  message     text not null,
  milestone   text,
  is_public   boolean not null default false,
  created_at  timestamptz not null default now()
);

create table if not exists public.admin_users (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

-- 2) HÀM KIỂM TRA / CẤP QUYỀN ADMIN ------------------------------

create or replace function public.is_admin()
returns boolean
language sql
security definer
set search_path = public
as $$
  select exists (select 1 from public.admin_users where user_id = auth.uid());
$$;

create or replace function public.claim_first_admin()
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    return false;
  end if;
  if exists (select 1 from public.admin_users) then
    return false; -- đã có admin, không cho claim thêm
  end if;
  insert into public.admin_users (user_id) values (auth.uid());
  return true;
end;
$$;

-- 3) MỞ HỘP KÝ ỨC (public, không cần đăng nhập) ------------------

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

create or replace function public.open_letter(p_token text, p_answer_hash text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.memory_capsules;
begin
  select * into r from public.memory_capsules where share_token = p_token;

  if r is null then
    return jsonb_build_object('status', 'not_found');
  end if;

  if r.payment_status = 'awaiting_transfer' then
    return jsonb_build_object('status', 'unpaid');
  end if;

  if r.unlock_date > current_date then
    if r.lock_question is not null and p_answer_hash is not null then
      if r.answer_hash = p_answer_hash then
        -- trả lời đúng câu hỏi mở sớm
      else
        update public.memory_capsules set fails = fails + 1 where id = r.id;
        return jsonb_build_object('status', 'wrong');
      end if;
    else
      return jsonb_build_object('status', 'wait');
    end if;
  end if;

  return jsonb_build_object(
    'status', 'open',
    'letter', jsonb_build_object(
      'sender_name', r.sender_name,
      'recipient_name', coalesce(r.recipient_name, r.sender_name),
      'unlock_date', r.unlock_date,
      'message', r.message,
      'voice_path', r.voice_path,
      'media_path', r.media_path,
      'category', r.category,
      'theme', r.theme,
      'greeting', r.greeting,
      'qr_card', r.qr_card
    )
  );
end;
$$;

-- 4) BẬT ROW LEVEL SECURITY --------------------------------------

alter table public.memory_capsules enable row level security;
alter table public.feedback enable row level security;
alter table public.admin_users enable row level security;

-- memory_capsules: ai cũng được TẠO đơn (form trên trang chủ),
-- nhưng chỉ ADMIN mới được XEM / SỬA trực tiếp qua bảng.
-- (Người nhận thư mở thư qua hàm peek_letter/open_letter ở trên,
--  không cần SELECT trực tiếp vào bảng.)
drop policy if exists "capsules_insert_public" on public.memory_capsules;
create policy "capsules_insert_public" on public.memory_capsules
  for insert to anon, authenticated
  with check (true);

drop policy if exists "capsules_select_admin" on public.memory_capsules;
create policy "capsules_select_admin" on public.memory_capsules
  for select to authenticated
  using (public.is_admin());

drop policy if exists "capsules_update_admin" on public.memory_capsules;
create policy "capsules_update_admin" on public.memory_capsules
  for update to authenticated
  using (public.is_admin());

-- feedback: ai cũng được GỬI; ai cũng được XEM feedback đã công khai;
-- chỉ ADMIN mới xem được toàn bộ (gồm chưa công khai) và sửa trạng thái hiển thị.
drop policy if exists "feedback_insert_public" on public.feedback;
create policy "feedback_insert_public" on public.feedback
  for insert to anon, authenticated
  with check (true);

drop policy if exists "feedback_select_public" on public.feedback;
create policy "feedback_select_public" on public.feedback
  for select to anon, authenticated
  using (is_public = true or public.is_admin());

drop policy if exists "feedback_update_admin" on public.feedback;
create policy "feedback_update_admin" on public.feedback
  for update to authenticated
  using (public.is_admin());

-- admin_users: không cho ai đọc/sửa trực tiếp (chỉ qua các hàm security definer ở trên)
drop policy if exists "admin_users_none" on public.admin_users;
create policy "admin_users_none" on public.admin_users
  for all to authenticated, anon
  using (false);

-- 5) STORAGE: chạy sau khi đã tạo 2 bucket trong Dashboard ------
-- Storage > New bucket > "capsule-media" (KHÔNG tick Public)
-- Storage > New bucket > "letter-media"  (CÓ tick Public)
-- Rồi chạy tiếp phần dưới đây:

drop policy if exists "capsule_media_insert_public" on storage.objects;
create policy "capsule_media_insert_public" on storage.objects
  for insert to anon, authenticated
  with check (bucket_id = 'capsule-media');

drop policy if exists "capsule_media_select_admin" on storage.objects;
create policy "capsule_media_select_admin" on storage.objects
  for select to authenticated
  using (bucket_id = 'capsule-media' and public.is_admin());

drop policy if exists "letter_media_insert_public" on storage.objects;
create policy "letter_media_insert_public" on storage.objects
  for insert to anon, authenticated
  with check (bucket_id = 'letter-media');

drop policy if exists "letter_media_select_public" on storage.objects;
create policy "letter_media_select_public" on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'letter-media');

-- ============================================================
-- XONG. Tiếp theo: lấy Project URL + anon public key ở
-- Settings > API, điền vào UCAPSULE_CONFIG trong ucapsule-v2.html
-- rồi mở /admin, bấm "Đăng ký" tạo tài khoản, sau đó bấm
-- "Thiết lập làm quản trị viên" (chỉ hiện với người đầu tiên).
-- ============================================================
