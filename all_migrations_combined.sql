-- ============================================================================
-- TRE-X GMAIL - SCHEMA (39 MIGRATIONS, urut dari awal sampai akhir)
-- ============================================================================
-- Dihasilkan dari supabase/migrations/*.sql. Jalankan utuh di Supabase SQL Editor.
-- ============================================================================

-- ============================================================================
-- Migration: 20261105000000_tre_x_gmail_init.sql
-- ============================================================================

-- =============================================================================
--  Tre-x Gmail — Skema database Supabase (database bersih, tanpa data lama)
-- =============================================================================
--  Cara pakai:
--    Dashboard Supabase > SQL Editor > New query > tempel seluruh file ini > Run.
--    (atau: supabase db push, bila memakai Supabase CLI)
--  File ini aman dijalankan ulang (idempotent) selama tidak ada perubahan skema manual.
--
--  Ringkasan:
--    profiles           akun anggota (saldo, blokir, foto)
--    admins             manajemen admin (Super Admin Utama + admin)
--    app_settings       pengaturan global (satu baris, jsonb)
--    storage_passwords  kata sandi / label room storan khusus
--    submissions        storan akun Gmail / Captcha
--    withdrawals        penarikan saldo (+ aturan 1 penarikan aktif)
--    reports            laporan & balasan admin
--    referrals / referral_payouts
--    balance_ledger     log transaksi saldo (baru)
--    admin_activity     riwayat perubahan admin
--    rate_sync_logs     log sinkron harga
--
--  Keamanan: semua tabel memakai Row Level Security. Klien (anon key) hanya boleh
--  MEMBACA data miliknya; semua penulisan lewat fungsi RPC (security definer) yang
--  memeriksa hak akses, sehingga saldo/role tidak bisa dimanipulasi dari browser.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 0. Super Admin Utama (WAJIB)
-- -----------------------------------------------------------------------------
create or replace function public.primary_super_admin_uid()
returns uuid language sql immutable
as $$ select 'ffd547e1-a1a2-4e66-a895-2a27ddbcdae6'::uuid $$;

create or replace function public.primary_super_admin_email()
returns text language sql immutable
as $$ select 'presetraja1@gmail.com'::text $$;

-- -----------------------------------------------------------------------------
-- 1. Fungsi utilitas murni
-- -----------------------------------------------------------------------------
create or replace function public.normalize_gmail(p_email text)
returns text language plpgsql immutable
as $$
declare
  l text := lower(btrim(coalesce(p_email, '')));
  at_idx int;
  loc text;
  dom text;
begin
  if position('@' in l) = 0 then return l; end if;
  at_idx := length(l) - position('@' in reverse(l)) + 1;
  loc := left(l, at_idx - 1);
  dom := substr(l, at_idx);
  if dom in ('@gmail.com', '@googlemail.com') then
    loc := replace(split_part(loc, '+', 1), '.', '');
  end if;
  return loc || dom;
end $$;

create or replace function public.make_username(p_raw text, p_email text)
returns text language plpgsql immutable
as $$
declare n text;
begin
  n := left(btrim(regexp_replace(lower(coalesce(p_raw, '')), '[^a-z0-9_]+', '_', 'g'), '_'), 24);
  if length(n) < 3 then
    n := left(btrim(regexp_replace(lower(split_part(coalesce(p_email, ''), '@', 1)), '[^a-z0-9_]+', '_', 'g'), '_'), 24);
  end if;
  while length(n) < 3 loop n := n || '0'; end loop;
  return n;
end $$;

-- -----------------------------------------------------------------------------
-- 2. Tabel
-- -----------------------------------------------------------------------------
create table if not exists public.profiles (
  id             uuid primary key references auth.users(id) on delete cascade,
  email          text not null,
  username       text not null default '',
  dana           text not null default '',
  balance        bigint not null default 0 check (balance >= 0),
  blocked        boolean not null default false,
  rejected_count integer not null default 0,
  photo          text not null default '',
  admin_notes    text not null default '',
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
create unique index if not exists profiles_email_key on public.profiles (lower(email));
create index if not exists profiles_username_idx on public.profiles (lower(username));

create table if not exists public.admins (
  uid        uuid primary key,                       -- = auth.users.id (tanpa FK agar bisa di-seed lebih dulu)
  email      text,
  role       text not null default 'admin' check (role in ('super_admin', 'admin')),
  is_active  boolean not null default true,
  added_by   uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.app_settings (
  id         text primary key default 'global' check (id = 'global'),
  data       jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  updated_by uuid
);

create table if not exists public.storage_passwords (
  label      text primary key check (label ~ '^[a-z0-9_-]{3,32}$'),
  is_open    boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.submissions (
  id              text primary key,
  user_id         uuid references public.profiles(id) on delete set null,
  user_email      text not null,
  username        text not null default '',
  email           text not null,
  type            text not null check (type in ('gmail', 'captcha')),
  password_used   text not null default '',
  price           integer not null default 0 check (price >= 0),
  status          text not null default 'pending'
                  check (status in ('pending','tersedia','belum_distor','di_cek','diterima','selesai','ditolak')),
  reason          text,
  date_label      text not null default '',
  ts              bigint not null,                    -- waktu setor (ms epoch), dipakai UI sebagai `timestamp`
  approved_amount integer,
  processed_at    timestamptz,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create index if not exists submissions_user_ts_idx   on public.submissions (user_id, ts desc);
create index if not exists submissions_status_ts_idx on public.submissions (status, ts desc);
create index if not exists submissions_type_status_idx on public.submissions (type, status);
create index if not exists submissions_norm_all_idx  on public.submissions (public.normalize_gmail(email));
create index if not exists submissions_norm_user_idx on public.submissions (user_id, public.normalize_gmail(email));
create index if not exists submissions_user_email_idx on public.submissions (user_email);

create table if not exists public.withdrawals (
  id           text primary key,
  user_id      uuid references public.profiles(id) on delete set null,
  user_email   text not null,
  username     text not null default '',
  destination  text not null check (char_length(destination) between 4 and 100),
  method       text not null default 'DANA',
  account_name text not null default '',            -- nama pemilik rekening (wajib untuk bank)
  amount       bigint not null check (amount >= 1000),
  status       text not null default 'Diproses Admin' check (status in ('Diproses Admin', 'Berhasil Cair', 'Ditolak')),
  date_label   text not null default '',
  ts           bigint not null,
  processed_at timestamptz,
  created_at   timestamptz not null default now()
);
-- Metode penarikan: e-wallet (DANA, OVO, GoPay, ShopeePay) dan bank (SeaBank, Mandiri, BRI, BCA).
-- Dibuat lewat ALTER agar tabel yang sudah ada ikut diperbarui saat migrasi dijalankan ulang.
alter table public.withdrawals add column if not exists account_name text not null default '';
alter table public.withdrawals drop constraint if exists withdrawals_method_check;
alter table public.withdrawals add constraint withdrawals_method_check
  check (method in ('DANA', 'OVO', 'GoPay', 'ShopeePay', 'SeaBank', 'Mandiri', 'BRI', 'BCA'));
create index if not exists withdrawals_user_ts_idx   on public.withdrawals (user_id, ts desc);
create index if not exists withdrawals_status_ts_idx on public.withdrawals (status, ts desc);
-- Satu user hanya boleh punya satu penarikan yang sedang diproses.
create unique index if not exists withdrawals_one_open_per_user
  on public.withdrawals (user_id) where status = 'Diproses Admin';

create table if not exists public.reports (
  id            text primary key,
  user_id       uuid references public.profiles(id) on delete set null,
  user_email    text not null,
  username      text not null default '',
  subject       text not null check (char_length(subject) between 1 and 160),
  message       text not null check (char_length(message) between 1 and 10000),
  date_label    text not null default '',
  ts            bigint not null,
  admin_reply   text,
  replied_at    timestamptz,
  replied_date  text,
  status        text not null default 'baru',
  created_at    timestamptz not null default now()
);
create index if not exists reports_user_ts_idx   on public.reports (user_id, ts desc);
create index if not exists reports_status_ts_idx on public.reports (status, ts desc);

create table if not exists public.referrals (
  referred_email    text primary key,
  referred_username text not null default '',
  referrer_username text not null,
  referrer_email    text,
  valid             boolean not null default false,
  valid_at          timestamptz,
  created_at        timestamptz not null default now()
);
create index if not exists referrals_referrer_email_idx on public.referrals (referrer_email);
create index if not exists referrals_referrer_username_idx on public.referrals (lower(referrer_username));

create table if not exists public.referral_payouts (
  owner_email       text primary key,
  referrer_username text not null default '',
  paid_batches      integer not null default 0,
  total_paid        bigint not null default 0,
  updated_at        timestamptz not null default now()
);

create table if not exists public.balance_ledger (
  id            bigint generated always as identity primary key,
  user_id       uuid references public.profiles(id) on delete set null,
  user_email    text not null,
  kind          text not null check (kind in ('submission_accept', 'withdrawal', 'referral_bonus', 'adjustment')),
  amount        bigint not null,                      -- positif = saldo bertambah, negatif = berkurang
  balance_after bigint not null,
  ref_id        text,
  note          text not null default '',
  created_at    timestamptz not null default now()
);
create index if not exists balance_ledger_user_idx on public.balance_ledger (user_id, created_at desc);

create table if not exists public.admin_activity (
  id          bigint generated always as identity primary key,
  type        text not null check (char_length(type) <= 40),
  detail      text not null default '' check (char_length(detail) <= 300),
  actor_uid   uuid,
  actor_email text not null default '',
  created_at  timestamptz not null default now()
);
create index if not exists admin_activity_type_idx on public.admin_activity (type, created_at desc);
create index if not exists admin_activity_created_idx on public.admin_activity (created_at desc);

create table if not exists public.rate_sync_logs (
  id                   bigint generated always as identity primary key,
  type                 text not null,
  old_price            integer not null,
  new_price            integer not null,
  affected_submissions integer not null default 0,
  admin_uid            uuid,
  admin_email          text not null default '',
  created_at           timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- 3. Helper hak akses
-- -----------------------------------------------------------------------------
create or replace function public.is_super_admin()
returns boolean language sql stable security definer set search_path = public
as $$
  select auth.uid() is not null and (
    auth.uid() = public.primary_super_admin_uid()
    or exists (select 1 from public.admins a where a.uid = auth.uid() and a.role = 'super_admin' and a.is_active)
  );
$$;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public
as $$
  select auth.uid() is not null and (
    auth.uid() = public.primary_super_admin_uid()
    or exists (select 1 from public.admins a where a.uid = auth.uid() and a.is_active)
  );
$$;

create or replace function public.require_admin()
returns void language plpgsql stable security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Akses ditolak: hanya admin yang boleh melakukan ini.' using errcode = '42501';
  end if;
end $$;

create or replace function public.require_super_admin()
returns void language plpgsql stable security definer set search_path = public
as $$
begin
  if not public.is_super_admin() then
    raise exception 'Akses ditolak: hanya Super Admin yang boleh melakukan ini.' using errcode = '42501';
  end if;
end $$;

-- Pembaca pengaturan (nilai 0 / kosong / non-angka => pakai default, sama seperti `Number(x) || default` di UI)
create or replace function public.setting_num(p_key text, p_default numeric)
returns numeric language sql stable security definer set search_path = public
as $$
  select coalesce(
    (select nullif(case when (data ->> p_key) ~ '^-?[0-9]+(\.[0-9]+)?$' then (data ->> p_key)::numeric end, 0)
       from public.app_settings where id = 'global'),
    p_default);
$$;

-- Total Gmail terkumpul (semua setoran Good & Captcha yang tidak ditolak), dihitung di server
-- agar semua user melihat angka global walau RLS hanya memperlihatkan setoran miliknya.
create or replace function public.gmail_total()
returns integer language sql stable security definer set search_path = public
as $$
  select count(*)::integer from public.submissions where status <> 'ditolak';
$$;

-- true bila target pengumpulan Gmail (settings.gmailTarget > 0) sudah tercapai.
create or replace function public.gmail_target_reached()
returns boolean language sql stable security definer set search_path = public
as $$
  select public.setting_num('gmailTarget', 0) > 0
     and public.gmail_total() >= public.setting_num('gmailTarget', 0);
$$;

-- true kecuali nilainya eksplisit false (sama seperti `settings.x !== false` di UI)
create or replace function public.setting_not_false(p_key text)
returns boolean language sql stable security definer set search_path = public
as $$
  select coalesce((select (data -> p_key) is distinct from 'false'::jsonb from public.app_settings where id = 'global'), true);
$$;

-- -----------------------------------------------------------------------------
-- 4. Trigger
-- -----------------------------------------------------------------------------
-- 4a. Profil otomatis untuk setiap akun Supabase Auth baru
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  insert into public.profiles (id, email, username, dana)
  values (
    new.id,
    coalesce(lower(new.email), new.id::text),
    public.make_username(
      coalesce(new.raw_user_meta_data ->> 'username', new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name'),
      new.email),
    left(coalesce(new.raw_user_meta_data ->> 'dana', ''), 100))
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- 4b. Super Admin Utama tidak boleh dicabut / dinonaktifkan / diturunkan
create or replace function public.protect_primary_super_admin()
returns trigger language plpgsql
as $$
begin
  if tg_op = 'DELETE' then
    if old.uid = public.primary_super_admin_uid() then
      raise exception 'Super Admin Utama tidak dapat dihapus.';
    end if;
    return old;
  end if;
  if old.uid = public.primary_super_admin_uid() and (new.role <> 'super_admin' or not new.is_active or new.uid <> old.uid) then
    raise exception 'Super Admin Utama tidak dapat dinonaktifkan atau diturunkan.';
  end if;
  return new;
end $$;

drop trigger if exists protect_primary_super_admin_trg on public.admins;
create trigger protect_primary_super_admin_trg
  before update or delete on public.admins
  for each row execute function public.protect_primary_super_admin();

-- -----------------------------------------------------------------------------
-- 5. Row Level Security (baca saja; tulis lewat RPC)
-- -----------------------------------------------------------------------------
alter table public.profiles          enable row level security;
alter table public.admins            enable row level security;
alter table public.app_settings      enable row level security;
alter table public.storage_passwords enable row level security;
alter table public.submissions       enable row level security;
alter table public.withdrawals       enable row level security;
alter table public.reports           enable row level security;
alter table public.referrals         enable row level security;
alter table public.referral_payouts  enable row level security;
alter table public.balance_ledger    enable row level security;
alter table public.admin_activity    enable row level security;
alter table public.rate_sync_logs    enable row level security;

drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select public.is_admin()));

drop policy if exists admins_select on public.admins;
create policy admins_select on public.admins for select to authenticated
  using (uid = (select auth.uid()) or (select public.is_admin()));

drop policy if exists app_settings_select on public.app_settings;
create policy app_settings_select on public.app_settings for select to authenticated using (true);

drop policy if exists storage_passwords_select on public.storage_passwords;
create policy storage_passwords_select on public.storage_passwords for select to authenticated using (true);

drop policy if exists submissions_select on public.submissions;
create policy submissions_select on public.submissions for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));

drop policy if exists withdrawals_select on public.withdrawals;
create policy withdrawals_select on public.withdrawals for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));

drop policy if exists reports_select on public.reports;
create policy reports_select on public.reports for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));

drop policy if exists referrals_select on public.referrals;
create policy referrals_select on public.referrals for select to authenticated
  using (
    (select public.is_admin())
    or referred_email = lower(coalesce((select auth.jwt() ->> 'email'), ''))
    or referrer_email = lower(coalesce((select auth.jwt() ->> 'email'), '')));

drop policy if exists referral_payouts_select on public.referral_payouts;
create policy referral_payouts_select on public.referral_payouts for select to authenticated
  using ((select public.is_admin()) or owner_email = lower(coalesce((select auth.jwt() ->> 'email'), '')));

drop policy if exists balance_ledger_select on public.balance_ledger;
create policy balance_ledger_select on public.balance_ledger for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));

drop policy if exists admin_activity_select on public.admin_activity;
create policy admin_activity_select on public.admin_activity for select to authenticated
  using ((select public.is_admin()));

drop policy if exists rate_sync_logs_select on public.rate_sync_logs;
create policy rate_sync_logs_select on public.rate_sync_logs for select to authenticated
  using ((select public.is_admin()));

-- Hak tabel: anon tidak punya akses apa pun; authenticated hanya SELECT (dibatasi RLS).
revoke all on all tables in schema public from anon, authenticated;
grant select on
  public.profiles, public.admins, public.app_settings, public.storage_passwords,
  public.submissions, public.withdrawals, public.reports, public.referrals,
  public.referral_payouts, public.balance_ledger, public.admin_activity, public.rate_sync_logs
  to authenticated;

-- -----------------------------------------------------------------------------
-- 6. RPC — akun & profil
-- -----------------------------------------------------------------------------
-- Membuat profil bila belum ada (mis. akun dibuat sebelum skema ini dipasang).
create or replace function public.ensure_my_profile(p_username text default null, p_dana text default '')
returns public.profiles language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_email text := lower(coalesce(auth.jwt() ->> 'email', ''));
  v_row public.profiles;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_row from public.profiles where id = v_uid;
  if not found then
    insert into public.profiles (id, email, username, dana)
    values (v_uid, coalesce(nullif(v_email, ''), v_uid::text), public.make_username(p_username, v_email), left(coalesce(p_dana, ''), 100))
    on conflict (id) do nothing;
    select * into v_row from public.profiles where id = v_uid;
  end if;
  return v_row;
end $$;

create or replace function public.set_my_photo(p_photo text)
returns void language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if p_photo is null or not (p_photo = '' or (char_length(p_photo) <= 200000 and p_photo like 'data:image/jpeg;base64,%')) then
    raise exception 'Format foto tidak valid (wajib JPEG, maksimal 200 KB).';
  end if;
  update public.profiles set photo = p_photo, updated_at = now() where id = auth.uid();
end $$;

create or replace function public.admin_update_user(p_email text, p_blocked boolean, p_notes text default '')
returns void language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  update public.profiles
     set blocked = p_blocked, admin_notes = left(coalesce(p_notes, ''), 500), updated_at = now()
   where lower(email) = lower(p_email);
  if not found then raise exception 'Pengguna tidak ditemukan.'; end if;
end $$;

-- Menghapus akun (profil + akun login). Riwayat setoran/penarikan tetap tersimpan (user_id menjadi null).
create or replace function public.admin_delete_user(p_email text)
returns void language plpgsql security definer set search_path = public
as $$
declare v_id uuid;
begin
  perform public.require_admin();
  select id into v_id from public.profiles where lower(email) = lower(p_email);
  if v_id is null then raise exception 'Pengguna tidak ditemukan.'; end if;
  if v_id = auth.uid() then raise exception 'Tidak dapat menghapus akun sendiri.'; end if;
  if v_id = public.primary_super_admin_uid() then raise exception 'Super Admin Utama tidak dapat dihapus.'; end if;
  if exists (select 1 from public.admins where uid = v_id and role = 'super_admin') and not public.is_super_admin() then
    raise exception 'Hanya Super Admin yang dapat menghapus Super Admin.';
  end if;
  delete from auth.users where id = v_id;     -- cascade ke public.profiles
  delete from public.profiles where id = v_id; -- jaga-jaga bila FK cascade tidak berlaku
end $$;

-- -----------------------------------------------------------------------------
-- 7. RPC — manajemen admin (hanya Super Admin)
-- -----------------------------------------------------------------------------
create or replace function public.admin_add(p_uid uuid, p_email text default null)
returns void language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_super_admin();
  if p_uid is null then raise exception 'UID tidak boleh kosong.'; end if;
  if exists (select 1 from public.admins where uid = p_uid) then
    raise exception 'UID sudah terdaftar sebagai Admin.';
  end if;
  insert into public.admins (uid, email, role, is_active, added_by)
  values (p_uid, coalesce(lower(p_email), (select lower(email) from public.profiles where id = p_uid)), 'admin', true, auth.uid());
end $$;

create or replace function public.admin_set_active(p_uid uuid, p_active boolean)
returns void language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_super_admin();
  if p_uid = public.primary_super_admin_uid() then raise exception 'Super Admin Utama tidak dapat dinonaktifkan.'; end if;
  update public.admins set is_active = p_active, updated_at = now() where uid = p_uid and role = 'admin';
  if not found then raise exception 'Admin tidak ditemukan.'; end if;
end $$;

create or replace function public.admin_remove(p_uids uuid[])
returns integer language plpgsql security definer set search_path = public
as $$
declare n integer;
begin
  perform public.require_super_admin();
  if public.primary_super_admin_uid() = any (p_uids) then raise exception 'Super Admin Utama tidak dapat dihapus.'; end if;
  delete from public.admins where uid = any (p_uids) and role = 'admin';
  get diagnostics n = row_count;
  return n;
end $$;

-- -----------------------------------------------------------------------------
-- 8. RPC — pengaturan, room (kata sandi storan), riwayat admin
-- -----------------------------------------------------------------------------
create or replace function public.save_settings(p_patch jsonb)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_patch jsonb := coalesce(p_patch, '{}'::jsonb) - 'passwords';
  k text;
  v_out jsonb;
begin
  perform public.require_admin();
  if jsonb_typeof(v_patch) <> 'object' then raise exception 'Format pengaturan tidak valid.'; end if;
  foreach k in array array['gmailPrice', 'captchaPrice'] loop
    if v_patch ? k and (jsonb_typeof(v_patch -> k) <> 'number' or (v_patch ->> k)::numeric < 0 or (v_patch ->> k)::numeric > 100000) then
      raise exception 'Nilai % harus berupa angka 0 - 100000.', k;
    end if;
  end loop;
  foreach k in array array['roomGmailOpen', 'roomCaptchaOpen', 'withdrawOpen', 'communityOpen'] loop
    if v_patch ? k and jsonb_typeof(v_patch -> k) <> 'boolean' then
      raise exception 'Nilai % harus true/false.', k;
    end if;
  end loop;
  insert into public.app_settings (id, data, updated_by) values ('global', v_patch, auth.uid())
  on conflict (id) do update
    set data = public.app_settings.data || excluded.data, updated_at = now(), updated_by = auth.uid()
  returning data into v_out;
  return v_out;
end $$;

-- Mengganti seluruh daftar label room: {"label": true|false, ...}
create or replace function public.save_storage_passwords(p_labels jsonb)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  k text;
  v jsonb;
  v_out jsonb;
begin
  perform public.require_admin();
  if p_labels is null or jsonb_typeof(p_labels) <> 'object' then raise exception 'Format label room tidak valid.'; end if;
  for k, v in select * from jsonb_each(p_labels) loop
    if k !~ '^[a-z0-9_-]{3,32}$' then raise exception 'Label room "%" harus 3-32 karakter (a-z, 0-9, _ atau -).', k; end if;
  end loop;
  delete from public.storage_passwords where not (p_labels ? label);
  insert into public.storage_passwords (label, is_open)
  select key, coalesce((value)::text = 'true', false) from jsonb_each(p_labels)
  on conflict (label) do update set is_open = excluded.is_open, updated_at = now();
  select coalesce(jsonb_object_agg(label, is_open), '{}'::jsonb) into v_out from public.storage_passwords;
  return v_out;
end $$;

create or replace function public.log_admin_activity(p_type text, p_detail text default '')
returns void language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  insert into public.admin_activity (type, detail, actor_uid, actor_email)
  values (left(coalesce(p_type, ''), 40), left(coalesce(p_detail, ''), 300), auth.uid(), lower(coalesce(auth.jwt() ->> 'email', '')));
end $$;

-- -----------------------------------------------------------------------------
-- 9. RPC — storan (submissions)
-- -----------------------------------------------------------------------------
-- Member mengirim daftar email. Validasi, deteksi duplikat, dan harga dihitung DI SERVER.
-- p_offset: indeks awal bila daftar besar dikirim bertahap (menjaga urutan timestamp).
create or replace function public.submit_emails(
  p_type text, p_password text, p_emails text[],
  p_date_label text default '', p_offset integer default 0)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_admin boolean := public.is_admin();
  v_price integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_total integer := coalesce(array_length(p_emails, 1), 0);
  v_ok integer := 0;
  v_rej integer := 0;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked and not v_admin then raise exception 'Akun Anda diblokir!'; end if;
  if p_type is null or p_type not in ('gmail', 'captcha') then raise exception 'Jenis setoran tidak valid.'; end if;
  if v_total > 5000 then raise exception 'Maksimal 5000 email per permintaan.'; end if;
  if not public.setting_not_false('communityOpen') then raise exception 'Komunitas sedang ditutup oleh admin.'; end if;
  if not public.setting_not_false(case when p_type = 'gmail' then 'roomGmailOpen' else 'roomCaptchaOpen' end) then
    raise exception 'Room % sedang ditutup oleh admin.', case when p_type = 'gmail' then 'Good' else 'Captcha' end;
  end if;
  if public.gmail_target_reached() then
    raise exception 'Target pengumpulan Gmail telah tercapai. Setoran Good & Captcha ditutup otomatis.';
  end if;
  if not exists (select 1 from public.storage_passwords where label = p_password and is_open) then
    raise exception 'Label room tidak aktif atau sedang ditutup oleh admin.';
  end if;
  v_price := case when p_type = 'gmail' then public.setting_num('gmailPrice', 1500) else public.setting_num('captchaPrice', 1000) end;

  with raw as (
    select ord::integer as ord, lower(btrim(e)) as em
      from unnest(p_emails) with ordinality as t(e, ord)
     where btrim(e) <> ''
  ), c1 as (
    select ord, em,
           public.normalize_gmail(em) as norm,
           (em ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$') as valid,
           substring(em from '(@[^@]*)$') as dom,
           substring(em from '^(.*)@[^@]*$') as loc
      from raw
  ), c2 as (
    select ord, em, norm,
           case
             when not valid then 'skip'
             when dom in ('@comcast.net', '@yahoo.com', '@aol.com', '@att.net') then 'blocked'
             when dom in ('@gmail.com', '@googlemail.com') and position('.' in loc) > 0 then 'dot'
             when dom in ('@gmail.com', '@googlemail.com') and position('+' in loc) > 0 then 'plus'
             else 'clean'
           end as cls
      from c1
  ), c3 as (
    select *,
           row_number() over (partition by (cls = 'clean'), em   order by ord) as rn_exact,
           row_number() over (partition by (cls = 'clean'), norm order by ord) as rn_norm
      from c2
  ), d as (
    select ord, em,
           case
             when cls = 'skip'    then 'skip'
             when cls = 'blocked' then 'rej:Domain email tidak diizinkan (comcast.net, yahoo.com, aol.com, att.net)'
             when cls = 'dot'     then 'rej:Format dot-trick pada Gmail tidak diizinkan'
             when cls = 'plus'    then 'rej:Format plus-alias pada Gmail tidak diizinkan'
             when rn_exact > 1    then 'rej:Duplikat: email sama muncul lebih dari sekali di batch ini'
             when rn_norm > 1     then 'rej:Duplikat: email ekuivalen (dot/plus-alias) sudah ada di batch ini'
             when exists (select 1 from public.submissions s
                           where public.normalize_gmail(s.email) = c3.norm
                             and (v_admin or s.user_id = v_uid))
                                  then 'rej:Duplikat: email sudah pernah disetor sebelumnya'
             else 'ok'
           end as verdict
      from c3
  ), ins as (
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts)
    select p_type || '_' || v_now || '_' || substr(md5(gen_random_uuid()::text), 1, 7) || '_' || (p_offset + ord - 1),
           v_uid, v_prof.email, v_prof.username, em, p_type, p_password,
           case when verdict = 'ok' then v_price else 0 end,
           case when verdict = 'ok' then 'pending' else 'ditolak' end,
           case when verdict = 'ok' then null else substr(verdict, 5) end,
           left(coalesce(p_date_label, ''), 60),
           v_now + p_offset + ord - 1
      from d
     where verdict <> 'skip'
    returning status
  )
  select count(*) filter (where status = 'pending'), count(*) filter (where status = 'ditolak')
    into v_ok, v_rej from ins;

  return jsonb_build_object('total', v_total, 'success', v_ok, 'disable', v_rej, 'unregistered', v_total - v_ok - v_rej);
end $$;

-- ACC (terima) massal: ubah status + tambah saldo + catat ledger, atomik per pemanggilan.
create or replace function public.acc_submissions(p_ids text[])
returns jsonb language plpgsql security definer set search_path = public
as $$
declare v_done integer := 0; v_req integer := coalesce(array_length(p_ids, 1), 0);
begin
  perform public.require_admin();
  with upd as (
    update public.submissions s
       set status = 'diterima', approved_amount = s.price, processed_at = now(), updated_at = now()
     where s.id = any (p_ids)
       and s.status not in ('diterima', 'selesai')
       and exists (select 1 from public.profiles p where p.id = s.user_id)
    returning s.user_id, s.price
  ), agg as (
    select user_id, sum(price)::bigint as amt, count(*) as cnt from upd group by user_id
  ), bal as (
    update public.profiles p
       set balance = p.balance + a.amt, updated_at = now()
      from agg a
     where p.id = a.user_id
    returning p.id, p.email, p.balance, a.amt, a.cnt
  ), led as (
    insert into public.balance_ledger (user_id, user_email, kind, amount, balance_after, note)
    select id, email, 'submission_accept', amt, balance, 'ACC ' || cnt || ' setoran' from bal
    returning 1
  )
  select coalesce(sum(cnt), 0)::integer into v_done from agg;
  return jsonb_build_object('completed', v_done, 'failed', greatest(v_req - v_done, 0));
end $$;

create or replace function public.reject_submissions(p_ids text[], p_reason text default 'Ditolak admin')
returns jsonb language plpgsql security definer set search_path = public
as $$
declare v_done integer := 0; v_req integer := coalesce(array_length(p_ids, 1), 0);
begin
  perform public.require_admin();
  with upd as (
    update public.submissions s
       set status = 'ditolak', reason = left(coalesce(nullif(btrim(p_reason), ''), 'Ditolak admin'), 500),
           processed_at = now(), updated_at = now()
     where s.id = any (p_ids) and s.status <> 'ditolak'
    returning s.user_id
  ), agg as (
    select user_id, count(*) as cnt from upd where user_id is not null group by user_id
  ), cntr as (
    update public.profiles p
       set rejected_count = p.rejected_count + a.cnt,
           blocked = p.blocked or (p.rejected_count + a.cnt) >= 10,
           updated_at = now()
      from agg a
     where p.id = a.user_id
       and not exists (select 1 from public.admins ad where ad.uid = p.id and ad.is_active)
       and p.id <> public.primary_super_admin_uid()
    returning 1
  )
  select (select count(*) from upd)::integer into v_done;
  return jsonb_build_object('completed', v_done, 'failed', greatest(v_req - v_done, 0));
end $$;

-- Ubah status massal TANPA menyentuh saldo (pending / di_cek / selesai ...). 'diterima' wajib lewat acc_submissions.
create or replace function public.set_submissions_status(p_ids text[], p_status text)
returns integer language plpgsql security definer set search_path = public
as $$
declare n integer;
begin
  perform public.require_admin();
  if p_status not in ('pending', 'tersedia', 'belum_distor', 'di_cek', 'selesai') then
    raise exception 'Status "%" tidak dapat diatur langsung. Gunakan ACC atau Tolak.', p_status;
  end if;
  update public.submissions set status = p_status, updated_at = now() where id = any (p_ids);
  get diagnostics n = row_count;
  return n;
end $$;

create or replace function public.delete_submissions(p_ids text[])
returns integer language plpgsql security definer set search_path = public
as $$
declare n integer;
begin
  perform public.require_admin();
  delete from public.submissions where id = any (p_ids);
  get diagnostics n = row_count;
  return n;
end $$;

create or replace function public.change_submission_type(p_id text)
returns void language plpgsql security definer set search_path = public
as $$
declare v_type text;
begin
  perform public.require_admin();
  select case when type = 'gmail' then 'captcha' else 'gmail' end into v_type from public.submissions where id = p_id;
  if v_type is null then raise exception 'Setoran tidak ditemukan.'; end if;
  update public.submissions
     set type = v_type,
         price = case when v_type = 'gmail' then public.setting_num('gmailPrice', 1500) else public.setting_num('captchaPrice', 1000) end,
         updated_at = now()
   where id = p_id;
end $$;

-- Sinkron harga baru ke setoran yang masih aktif (pending / tersedia / belum_distor / di_cek).
create or replace function public.sync_submission_prices(p_type text, p_old integer, p_new integer)
returns integer language plpgsql security definer set search_path = public
as $$
declare n integer;
begin
  perform public.require_admin();
  if p_type not in ('gmail', 'captcha') or p_new is null or p_new < 0 then raise exception 'Parameter harga tidak valid.'; end if;
  update public.submissions
     set price = p_new, updated_at = now()
   where type = p_type and status in ('pending', 'tersedia', 'belum_distor', 'di_cek') and price <> p_new;
  get diagnostics n = row_count;
  insert into public.rate_sync_logs (type, old_price, new_price, affected_submissions, admin_uid, admin_email)
  values (p_type, coalesce(p_old, 0), p_new, n, auth.uid(), lower(coalesce(auth.jwt() ->> 'email', '')));
  return n;
end $$;

-- -----------------------------------------------------------------------------
-- 10. RPC — penarikan saldo
-- -----------------------------------------------------------------------------
drop function if exists public.request_withdrawal(text, text, bigint, text);
create or replace function public.request_withdrawal(
  p_method text, p_destination text, p_amount bigint, p_date_label text default '', p_account_name text default '')
returns text language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_id text := 'wd_' || (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_bank boolean := p_method in ('SeaBank', 'Mandiri', 'BRI', 'BCA');
  v_dest text := regexp_replace(coalesce(p_destination, ''), '[\s-]', '', 'g');
  v_name text := regexp_replace(btrim(coalesce(p_account_name, '')), '\s+', ' ', 'g');
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid for update;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if not public.setting_not_false('withdrawOpen') then raise exception 'Penarikan sedang ditutup oleh admin.'; end if;
  if p_method is null or p_method not in ('DANA', 'OVO', 'GoPay', 'ShopeePay', 'SeaBank', 'Mandiri', 'BRI', 'BCA') then
    raise exception 'Metode penarikan tidak valid.';
  end if;
  if v_dest !~ '^[0-9]+$' or char_length(v_dest) < (case when v_bank then 8 else 10 end)
     or char_length(v_dest) > (case when v_bank then 16 else 15 end) then
    raise exception '%', case when v_bank then 'Nomor rekening harus 8-16 digit angka.' else 'Nomor e-wallet harus 10-15 digit angka.' end;
  end if;
  if v_bank and char_length(v_name) not between 3 and 60 then raise exception 'Nama pemilik rekening wajib diisi (3-60 karakter).'; end if;
  if p_amount is null or p_amount < 1000 then raise exception 'Minimal penarikan Rp1.000!'; end if;
  if p_amount > v_prof.balance then raise exception 'Saldo tidak mencukupi!'; end if;
  begin
    insert into public.withdrawals (id, user_id, user_email, username, destination, method, account_name, amount, status, date_label, ts)
    values (v_id, v_uid, v_prof.email, v_prof.username, v_dest, p_method, case when v_bank then v_name else '' end, p_amount, 'Diproses Admin', left(coalesce(p_date_label, ''), 60), v_now);
  exception when unique_violation then
    raise exception 'Penarikan ditolak: masih ada penarikan yang sedang diproses.';
  end;
  return v_id;
end $$;

create or replace function public.approve_withdrawal(p_id text)
returns void language plpgsql security definer set search_path = public
as $$
declare
  v_wd public.withdrawals;
  v_prof public.profiles;
begin
  perform public.require_admin();
  select * into v_wd from public.withdrawals where id = p_id for update;
  if not found or v_wd.status <> 'Diproses Admin' then raise exception 'Penarikan tidak valid.'; end if;
  select * into v_prof from public.profiles where id = v_wd.user_id for update;
  if not found then raise exception 'User tidak ditemukan.'; end if;
  if v_prof.balance < v_wd.amount then raise exception 'Saldo pengguna tidak mencukupi.'; end if;
  update public.profiles set balance = balance - v_wd.amount, updated_at = now() where id = v_prof.id;
  insert into public.balance_ledger (user_id, user_email, kind, amount, balance_after, ref_id, note)
  values (v_prof.id, v_prof.email, 'withdrawal', -v_wd.amount, v_prof.balance - v_wd.amount, v_wd.id, 'Penarikan ' || v_wd.method);
  update public.withdrawals set status = 'Berhasil Cair', processed_at = now() where id = v_wd.id;
end $$;

create or replace function public.reject_withdrawal(p_id text)
returns void language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  update public.withdrawals set status = 'Ditolak', processed_at = now() where id = p_id and status = 'Diproses Admin';
  if not found then raise exception 'Penarikan tidak valid.'; end if;
end $$;

-- -----------------------------------------------------------------------------
-- 11. RPC — laporan
-- -----------------------------------------------------------------------------
create or replace function public.submit_report(p_subject text, p_message text, p_date_label text default '')
returns text language plpgsql security definer set search_path = public
as $$
declare
  v_prof public.profiles;
  v_ms bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_id text := 'rep_' || (extract(epoch from clock_timestamp()) * 1000)::bigint || '_' || substr(md5(gen_random_uuid()::text), 1, 5);
begin
  if auth.uid() is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = auth.uid();
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  insert into public.reports (id, user_id, user_email, username, subject, message, date_label, ts)
  values (v_id, v_prof.id, v_prof.email, v_prof.username, left(btrim(p_subject), 160), left(btrim(p_message), 10000), left(coalesce(p_date_label, ''), 60), v_ms);
  return v_id;
end $$;

create or replace function public.reply_report(p_id text, p_text text, p_date_label text default '')
returns void language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  if btrim(coalesce(p_text, '')) = '' then raise exception 'Isi balasan tidak boleh kosong.'; end if;
  update public.reports
     set admin_reply = left(btrim(p_text), 2000), replied_at = now(), replied_date = left(coalesce(p_date_label, ''), 60), status = 'dibalas'
   where id = p_id;
  if not found then raise exception 'Laporan tidak ditemukan.'; end if;
end $$;

-- -----------------------------------------------------------------------------
-- 12. RPC — referral & leaderboard
-- -----------------------------------------------------------------------------
-- Dicatat hanya untuk akun baru (<= 24 jam) yang belum punya referral.
create or replace function public.record_referral(p_ref text)
returns boolean language plpgsql security definer set search_path = public
as $$
declare
  v_prof public.profiles;
  v_ref text := lower(btrim(coalesce(p_ref, '')));
begin
  if auth.uid() is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if char_length(v_ref) not between 3 and 24 then return false; end if;
  select * into v_prof from public.profiles where id = auth.uid();
  if not found or lower(v_prof.username) = v_ref then return false; end if;
  if v_prof.created_at < now() - interval '24 hours' then return false; end if;
  if not exists (select 1 from public.profiles where lower(username) = v_ref) then return false; end if;
  insert into public.referrals (referred_email, referred_username, referrer_username, referrer_email)
  values (v_prof.email, v_prof.username, v_ref,
          (select lower(p.email) from public.profiles p
            where lower(p.username) = v_ref
              and (select count(*) from public.profiles p2 where lower(p2.username) = v_ref) = 1))
  on conflict (referred_email) do nothing;
  return found;
end $$;

-- Admin: tandai referral valid bila teman sudah punya setoran diterima >= batas minimal, & isi referrer_email.
create or replace function public.sync_referral_validity()
returns integer language plpgsql security definer set search_path = public
as $$
declare
  v_min integer := greatest(1, public.setting_num('referralMinAccepted', 1)::integer);
  n1 integer; n2 integer;
begin
  perform public.require_admin();
  update public.referrals r
     set valid = true, valid_at = now()
   where not r.valid
     and (select count(*) from public.submissions s
           where s.user_email = r.referred_email and s.status in ('diterima', 'selesai')) >= v_min;
  get diagnostics n1 = row_count;
  update public.referrals r
     set referrer_email = lower(p.email)
    from public.profiles p
   where r.referrer_email is null
     and lower(p.username) = lower(r.referrer_username)
     and (select count(*) from public.profiles p2 where lower(p2.username) = lower(r.referrer_username)) = 1;
  get diagnostics n2 = row_count;
  return n1 + n2;
end $$;

create or replace function public.pay_referral_bonus(p_email text)
returns bigint language plpgsql security definer set search_path = public
as $$
declare
  v_prof public.profiles;
  v_target integer := greatest(1, public.setting_num('referralTarget', 5)::integer);
  v_bonus bigint := public.setting_num('referralBonus', 15000)::bigint;
  v_valid integer;
  v_paid integer := 0;
  v_batches integer;
  v_total bigint;
begin
  perform public.require_admin();
  select * into v_prof from public.profiles where lower(email) = lower(p_email) for update;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  select count(*) into v_valid from public.referrals where lower(referrer_username) = lower(v_prof.username) and valid;
  select coalesce(paid_batches, 0) into v_paid from public.referral_payouts where owner_email = lower(v_prof.email) for update;
  v_paid := coalesce(v_paid, 0);
  v_batches := floor(v_valid::numeric / v_target)::integer - v_paid;
  if v_batches <= 0 then raise exception 'Belum ada bonus referral yang bisa dibayar.'; end if;
  v_total := v_batches * v_bonus;
  update public.profiles set balance = balance + v_total, updated_at = now() where id = v_prof.id;
  insert into public.referral_payouts (owner_email, referrer_username, paid_batches, total_paid)
  values (lower(v_prof.email), v_prof.username, v_paid + v_batches, v_total)
  on conflict (owner_email) do update
    set paid_batches = excluded.paid_batches,
        total_paid = public.referral_payouts.total_paid + v_total,
        referrer_username = excluded.referrer_username,
        updated_at = now();
  insert into public.balance_ledger (user_id, user_email, kind, amount, balance_after, note)
  values (v_prof.id, v_prof.email, 'referral_bonus', v_total, v_prof.balance + v_total, v_batches || ' paket bonus referral');
  return v_total;
end $$;

-- Peringkat setoran diterima (dihitung langsung dari data setoran).
create or replace function public.get_leaderboard(p_limit integer default 100)
returns table (user_id uuid, username text, photo text, total_accepted integer)
language sql stable security definer set search_path = public
as $$
  select p.id, p.username, p.photo, count(*)::integer as total_accepted
    from public.submissions s
    join public.profiles p on p.id = s.user_id
   where s.status in ('diterima', 'selesai')
   group by p.id, p.username, p.photo
   order by total_accepted desc, p.username
   limit greatest(1, least(coalesce(p_limit, 100), 5000));
$$;

-- -----------------------------------------------------------------------------
-- 13. Hak eksekusi fungsi
-- -----------------------------------------------------------------------------
revoke execute on all functions in schema public from public, anon;
grant  execute on all functions in schema public to authenticated;

-- -----------------------------------------------------------------------------
-- 14. Realtime
-- -----------------------------------------------------------------------------
do $$
declare t text;
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach t in array array['profiles', 'admins', 'app_settings', 'storage_passwords', 'submissions',
                             'withdrawals', 'reports', 'referrals', 'referral_payouts'] loop
      if not exists (select 1 from pg_publication_tables
                      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
        execute format('alter publication supabase_realtime add table public.%I', t);
      end if;
    end loop;
  end if;
end $$;

-- -----------------------------------------------------------------------------
-- 15. Data awal (konfigurasi saja — bukan data lama)
-- -----------------------------------------------------------------------------
-- Super Admin Utama: UID ffd547e1-a1a2-4e66-a895-2a27ddbcdae6 / presetraja1@gmail.com
insert into public.admins (uid, email, role, is_active)
values (public.primary_super_admin_uid(), public.primary_super_admin_email(), 'super_admin', true)
on conflict (uid) do update set role = 'super_admin', is_active = true, email = excluded.email;

insert into public.app_settings (id, data) values ('global', jsonb_build_object(
  'webName', 'Tre-x Gmail',
  'gmailPrice', 1500, 'captchaPrice', 1000,
  'roomGmailOpen', true, 'roomCaptchaOpen', true, 'withdrawOpen', true,
  'communityOpen', true, 'communityClosedReason', '',
  'submissionOpenAt', '', 'submissionCloseAt', '', 'submissionScheduleEnabled', false,
  'leaderboardLimit', 10,
  'announcementEnabled', true, 'announcementText', '', 'announcementUpdatedAt', 0,
  'accuracyBadgeEnabled', true, 'accuracyGreenMin', 100, 'accuracyOrangeMin', 69,
  'supportLabel', 'Bantuan',
  'supportUrl', '', 'communityUrl', '', 'infoUrl', '',
  'waChannelUrl', 'https://whatsapp.com/channel/0029Vb9FCdO6LwHe4Qwyf90a',
  'gmailTarget', 0,
  'referralBonus', 15000, 'referralTarget', 15, 'referralMinAccepted', 1))
on conflict (id) do nothing;

-- Hapus nomor CS WhatsApp admin dari pengaturan (hanya saluran yang dipertahankan). Aman diulang.
update public.app_settings set data = data - 'whatsappCsUrl' where id = 'global';

-- Label room (kata sandi storan) bawaan aplikasi; ubah/hapus dari menu Admin.
insert into public.storage_passwords (label, is_open) values ('sgsg1122', true), ('prabujaya', true)
on conflict (label) do nothing;

-- Profil untuk akun Supabase Auth yang SUDAH ada sebelum skema ini dipasang (mis. akun Super Admin).
insert into public.profiles (id, email, username, dana)
select u.id, coalesce(lower(u.email), u.id::text),
       public.make_username(coalesce(u.raw_user_meta_data ->> 'username', u.raw_user_meta_data ->> 'full_name', u.raw_user_meta_data ->> 'name'), u.email),
       left(coalesce(u.raw_user_meta_data ->> 'dana', ''), 100)
  from auth.users u
 where not exists (select 1 from public.profiles p where p.id = u.id)
on conflict do nothing;

-- -----------------------------------------------------------------------------
-- 16. Pengerasan RLS (akses langsung dari curl / Python / console browser)
-- -----------------------------------------------------------------------------
-- a) RLS juga berlaku untuk pemilik tabel; tanpa sesi login, tidak ada baris yang bisa dibaca.
do $$
declare t text;
begin
  foreach t in array array['profiles','admins','app_settings','storage_passwords','submissions','withdrawals',
                           'reports','referrals','referral_payouts','balance_ledger','admin_activity','rate_sync_logs'] loop
    execute format('alter table public.%I force row level security', t);
    -- b) kebijakan RESTRICTIVE: peran anon (kunci publik tanpa login) selalu ditolak, apa pun kebijakan lain.
    execute format('drop policy if exists deny_anon on public.%I', t);
    execute format('create policy deny_anon on public.%I as restrictive for all to anon using (false) with check (false)', t);
    -- c) tidak ada penulisan langsung dari klien: INSERT/UPDATE/DELETE hanya lewat fungsi RPC.
    execute format('drop policy if exists deny_client_write on public.%I', t);
    execute format('create policy deny_client_write on public.%I as restrictive for insert to authenticated with check (false)', t);
    execute format('revoke all on public.%I from anon', t);
    execute format('revoke insert, update, delete, truncate, references, trigger on public.%I from authenticated', t);
  end loop;
end $$;

-- d) Fungsi RPC tidak bisa dipanggil tanpa login.
revoke execute on all functions in schema public from public, anon;
grant  execute on all functions in schema public to authenticated;

-- ============================================================================
-- Migration: 20261111000000_live_reset_welcome_wa.sql
-- ============================================================================

-- =============================================================================
-- Migrasi 20261111: reset progres Gmail (real-time), default teks welcome,
-- dan URL saluran WhatsApp baru.
--
-- Aman dijalankan ulang (idempotent). Tidak menghapus satu pun setoran.
-- Reset bekerja dengan menyimpan waktu reset (settings.gmailResetAt, ms epoch);
-- hitungan target hanya memakai setoran dengan ts >= waktu reset.
-- =============================================================================

-- 1. Hitungan Gmail: hanya setoran sesudah waktu reset yang dihitung.
create or replace function public.gmail_total()
returns integer language sql stable security definer set search_path = public
as $$
  select count(*)::integer
  from public.submissions s
  where s.status <> 'ditolak'
    and s.ts >= coalesce(
      (select nullif(
                case when (a.data ->> 'gmailResetAt') ~ '^[0-9]+$'
                     then (a.data ->> 'gmailResetAt')::bigint
                end, 0)
         from public.app_settings a
        where a.id = 'global'),
      0);
$$;

-- 2. Reset progres Gmail (khusus admin). Dipanggil dari dashboard admin.
create or replace function public.reset_gmail_counter()
returns bigint language plpgsql security definer set search_path = public
as $$
declare
  v_now bigint := floor(extract(epoch from clock_timestamp()) * 1000)::bigint;
begin
  perform public.require_admin();
  insert into public.app_settings (id, data, updated_by)
  values ('global', jsonb_build_object('gmailResetAt', v_now), auth.uid())
  on conflict (id) do update
    set data = public.app_settings.data || excluded.data,
        updated_at = now(),
        updated_by = auth.uid();
  perform public.log_admin_activity('reset_gmail', 'Reset progres Gmail');
  return v_now;
end $$;

revoke execute on function public.reset_gmail_counter() from public, anon;
grant  execute on function public.reset_gmail_counter() to authenticated;

-- 3. Default teks welcome. Nilai yang sudah diatur admin tidak ditimpa
--    (defaults || data: sisi kanan menang).
insert into public.app_settings (id, data)
values ('global', '{}'::jsonb)
on conflict (id) do nothing;

update public.app_settings
set data = jsonb_build_object(
      'welcomeEnabled',  true,
      'welcomeEyebrow',  'Selamat Datang',
      'welcomeTitle',    'Hai, {name}!',
      'welcomeBody',     'Terima kasih sudah bergabung di {web}. Setoran kamu akan diproses oleh admin. Pantau statusnya di menu Riwayat.',
      'welcomeCta',      'Mulai sekarang',
      'gmailResetAt',    0
    ) || data
where id = 'global';

-- 4. URL saluran WhatsApp resmi yang baru.
update public.app_settings
set data = jsonb_set(
      data,
      '{waChannelUrl}',
      to_jsonb('https://whatsapp.com/channel/0029VbE1FDwBVJl4NlEtCp1L'::text),
      true)
where id = 'global';

-- Verifikasi manual setelah dijalankan:
--   select data ->> 'waChannelUrl' from public.app_settings where id = 'global';
--   select public.gmail_total();

-- ============================================================================
-- Migration: 20261112000000_gmail_stock_notif_tutorial.sql
-- ============================================================================

-- Idempotent migration: gmail name stock, member notifications.
-- Run the ENTIRE file in one go (Supabase SQL Editor: paste all, then Run).
-- Do not run partial functions; that causes "unterminated dollar-quoted string".

-- 1) Tables
create table if not exists public.gmail_name_stock (
  id bigserial primary key,
  local_part text not null unique check (local_part ~ '^[a-z0-9]{6,30}$'),
  status text not null default 'available' check (status in ('available', 'taken', 'retired')),
  taken_by uuid null references auth.users(id) on delete set null,
  taken_at timestamptz null,
  created_at timestamptz not null default now()
);

create index if not exists gmail_name_stock_status_idx on public.gmail_name_stock (status);
create index if not exists gmail_name_stock_taken_by_idx on public.gmail_name_stock (taken_by);

alter table public.gmail_name_stock enable row level security;
revoke all on table public.gmail_name_stock from anon, authenticated;

create table if not exists public.member_notifications (
  id bigserial primary key,
  title text not null check (char_length(title) between 1 and 120),
  body text not null check (char_length(body) between 1 and 1000),
  created_by uuid null references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

alter table public.member_notifications enable row level security;
revoke all on table public.member_notifications from anon, authenticated;

create table if not exists public.member_notification_reads (
  notification_id bigint not null references public.member_notifications(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  read_at timestamptz not null default now(),
  primary key (notification_id, user_id)
);

alter table public.member_notification_reads enable row level security;
revoke all on table public.member_notification_reads from anon, authenticated;

-- 2) Helper: active admin?
create or replace function public.cg_is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $cg$
  select exists (
    select 1 from public.admins a
    where a.uid = auth.uid() and coalesce(a.is_active, true) = true
  )
  or auth.uid() = public.primary_super_admin_uid();
$cg$;

revoke all on function public.cg_is_admin() from public;
grant execute on function public.cg_is_admin() to authenticated;

-- 3) Stock stats (admin)
create or replace function public.cg_gmail_stock_stats()
returns jsonb
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_available int;
  v_taken int;
  v_total int;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;
  select
    count(*) filter (where status = 'available'),
    count(*) filter (where status = 'taken'),
    count(*)
  into v_available, v_taken, v_total
  from public.gmail_name_stock;
  return jsonb_build_object(
    'available', coalesce(v_available, 0),
    'taken', coalesce(v_taken, 0),
    'total', coalesce(v_total, 0),
    'capacity', 100000
  );
end;
$cg$;

revoke all on function public.cg_gmail_stock_stats() from public;
grant execute on function public.cg_gmail_stock_stats() to authenticated;

-- 4) Member claims N names (max 100)
create or replace function public.cg_claim_gmail_names(p_qty int)
returns text[]
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_qty int;
  v_ids bigint[];
  v_names text[];
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;

  v_qty := greatest(1, least(coalesce(p_qty, 1), 100));

  select array_agg(id) into v_ids
  from (
    select id
    from public.gmail_name_stock
    where status = 'available'
    order by id
    limit v_qty
    for update skip locked
  ) s;

  if v_ids is null or array_length(v_ids, 1) is null then
    return array[]::text[];
  end if;

  update public.gmail_name_stock
  set status = 'taken',
      taken_by = auth.uid(),
      taken_at = now()
  where id = any (v_ids);

  select array_agg(local_part || '@gmail.com') into v_names
  from public.gmail_name_stock
  where id = any (v_ids);

  return coalesce(v_names, array[]::text[]);
end;
$cg$;

revoke all on function public.cg_claim_gmail_names(int) from public;
grant execute on function public.cg_claim_gmail_names(int) to authenticated;

-- 5) Admin seed local-parts (duplicates skipped)
create or replace function public.cg_admin_seed_gmail_names(p_locals text[])
returns jsonb
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_inserted int := 0;
  v_skipped int := 0;
  v_local text;
  v_clean text;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;

  if p_locals is null then
    return jsonb_build_object('inserted', 0, 'skipped', 0);
  end if;

  foreach v_local in array p_locals loop
    v_clean := lower(regexp_replace(coalesce(v_local, ''), '[^a-z0-9]', '', 'g'));
    if char_length(v_clean) < 6 or char_length(v_clean) > 30 then
      v_skipped := v_skipped + 1;
      continue;
    end if;
    begin
      insert into public.gmail_name_stock (local_part, status)
      values (v_clean, 'available');
      v_inserted := v_inserted + 1;
    exception
      when unique_violation then
        v_skipped := v_skipped + 1;
    end;
  end loop;

  return jsonb_build_object('inserted', v_inserted, 'skipped', v_skipped);
end;
$cg$;

revoke all on function public.cg_admin_seed_gmail_names(text[]) from public;
grant execute on function public.cg_admin_seed_gmail_names(text[]) to authenticated;

-- 6) Admin recall available names only
create or replace function public.cg_admin_recall_available_names(p_limit int default 1000)
returns int
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_n int;
  v_lim int;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;

  v_lim := greatest(1, least(coalesce(p_limit, 1000), 10000));

  with del as (
    delete from public.gmail_name_stock
    where id in (
      select id
      from public.gmail_name_stock
      where status = 'available'
      order by id desc
      limit v_lim
    )
    returning 1
  )
  select count(*) into v_n from del;

  return coalesce(v_n, 0);
end;
$cg$;

revoke all on function public.cg_admin_recall_available_names(int) from public;
grant execute on function public.cg_admin_recall_available_names(int) to authenticated;

-- 7) Admin broadcast notification
create or replace function public.cg_admin_send_notification(p_title text, p_body text)
returns bigint
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_id bigint;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;

  insert into public.member_notifications (title, body, created_by)
  values (trim(p_title), trim(p_body), auth.uid())
  returning id into v_id;

  return v_id;
end;
$cg$;

revoke all on function public.cg_admin_send_notification(text, text) from public;
grant execute on function public.cg_admin_send_notification(text, text) to authenticated;

-- 8) Member list notifications
create or replace function public.cg_my_notifications(p_limit int default 20)
returns setof public.member_notifications
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_lim int;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;

  v_lim := greatest(1, least(coalesce(p_limit, 20), 50));

  return query
    select n.*
    from public.member_notifications n
    order by n.created_at desc
    limit v_lim;
end;
$cg$;

revoke all on function public.cg_my_notifications(int) from public;
grant execute on function public.cg_my_notifications(int) to authenticated;

-- Verification (run after success, while logged in as admin via SQL role that maps to your user, or via RPC from app):
-- select public.cg_gmail_stock_stats();
-- select public.cg_admin_seed_gmail_names(array['bimapratama01','rakasaputra02']);
-- select public.cg_gmail_stock_stats();

-- ============================================================================
-- Migration: 20261112010000_gmail_stock_1m_fill.sql
-- ============================================================================

-- Fill Gmail name stock up to 1_000_000 unique local-parts.
-- Idempotent. Run entire file once in SQL Editor.

create or replace function public.cg_gmail_stock_stats()
returns jsonb
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_available int;
  v_taken int;
  v_total int;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;
  select
    count(*) filter (where status = 'available'),
    count(*) filter (where status = 'taken'),
    count(*)
  into v_available, v_taken, v_total
  from public.gmail_name_stock;
  return jsonb_build_object(
    'available', coalesce(v_available, 0),
    'taken', coalesce(v_taken, 0),
    'total', coalesce(v_total, 0),
    'capacity', 1000000
  );
end;
$cg$;

-- Generate and insert up to p_batch new available names (max 20000 per call).
-- Uses first+last+3digit pattern for ~1.2M theoretical space.
create or replace function public.cg_admin_fill_gmail_stock(p_batch int default 5000)
returns jsonb
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_batch int;
  v_target_cap int := 1000000;
  v_total int;
  v_inserted int := 0;
  v_attempts int := 0;
  v_max_attempts int;
  v_first text[] := array[
    'bima','raka','dimas','yoga','fajar','nanda','reza','agus','bayu','dian',
    'eka','fitri','gita','hadi','indra','joko','kartika','lina','mira','nuri',
    'okta','putri','qori','rani','sari','tika','utama','vina','wulan','yuni',
    'zaki','andi','citra','dewi','erni','farah','gilang','hana','irma','jaya',
    'kevin','luthfi','mario','nova','oscar','putra','raffa','sinta','tio','ulfa',
    'vicky','wahyu','xena','yusuf','zahra','arif','bella','cahya','dodi','elisa'
  ];
  v_last text[] := array[
    'pratama','saputra','wijaya','nugroha','santoso','maulana','ramadhan','kurniawan',
    'syahputra','hidayat','firmansyah','gunawan','setiawan','hermawan','wibowo','rahman',
    'aditya','purnama','lestari','angkasa','budiman','cahaya','darma','elang','gemilang',
    'harapan','istiqomah','jatmiko','kusuma','mahardika','nugraha','pangestu','rahayu',
    'suryani','utama','wardana','yatna','zulkarnaen','ambarita','basuki','cahyadi','darmawan'
  ];
  v_a text;
  v_b text;
  v_n text;
  v_local text;
  v_fi int;
  v_li int;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;

  v_batch := greatest(1, least(coalesce(p_batch, 5000), 20000));

  select count(*) into v_total from public.gmail_name_stock;
  if v_total >= v_target_cap then
    return jsonb_build_object(
      'inserted', 0,
      'total', v_total,
      'capacity', v_target_cap,
      'done', true
    );
  end if;

  if v_total + v_batch > v_target_cap then
    v_batch := v_target_cap - v_total;
  end if;

  v_max_attempts := v_batch * 40;

  while v_inserted < v_batch and v_attempts < v_max_attempts loop
    v_attempts := v_attempts + 1;
    v_fi := 1 + floor(random() * array_length(v_first, 1))::int;
    v_li := 1 + floor(random() * array_length(v_last, 1))::int;
    v_a := v_first[v_fi];
    v_b := v_last[v_li];
    v_n := lpad((floor(random() * 1000))::int::text, 3, '0');
    v_local := lower(regexp_replace(v_a || v_b || v_n, '[^a-z0-9]', '', 'g'));
    if char_length(v_local) < 6 then
      v_local := v_local || 'mail' || v_n;
    end if;
    if char_length(v_local) > 30 then
      v_local := left(v_local, 30);
    end if;

    begin
      insert into public.gmail_name_stock (local_part, status)
      values (v_local, 'available');
      v_inserted := v_inserted + 1;
    exception
      when unique_violation then
        null;
    end;
  end loop;

  select count(*) into v_total from public.gmail_name_stock;

  return jsonb_build_object(
    'inserted', v_inserted,
    'attempts', v_attempts,
    'total', v_total,
    'capacity', v_target_cap,
    'done', v_total >= v_target_cap
  );
end;
$cg$;

revoke all on function public.cg_admin_fill_gmail_stock(int) from public;
grant execute on function public.cg_admin_fill_gmail_stock(int) to authenticated;

-- ============================================================================
-- Migration: 20261113000000_security_hardening.sql
-- ============================================================================

-- Security hardening: force RLS on new tables, deny anon, revoke public execute.
-- Idempotent. Run manually in SQL Editor.

-- Force RLS + deny anon on stock / notification tables
do $cg$
declare t text;
begin
  foreach t in array array[
    'gmail_name_stock',
    'member_notifications',
    'member_notification_reads'
  ] loop
    if to_regclass('public.' || t) is not null then
      execute format('alter table public.%I enable row level security', t);
      execute format('alter table public.%I force row level security', t);
      execute format('drop policy if exists deny_anon on public.%I', t);
      execute format(
        'create policy deny_anon on public.%I as restrictive for all to anon using (false) with check (false)',
        t
      );
      execute format('drop policy if exists deny_client_write on public.%I', t);
      execute format(
        'create policy deny_client_write on public.%I as restrictive for insert to authenticated with check (false)',
        t
      );
      execute format('revoke all on table public.%I from anon, authenticated, public', t);
    end if;
  end loop;
end;
$cg$;

-- No direct SELECT policies on stock/notifications for clients.
-- Access only via security definer RPCs that check auth.uid() / cg_is_admin().

-- Revoke function execute from anon/public; keep authenticated only
revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;

-- Explicit revoke on new RPCs if present
do $cg$
begin
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_gmail_stock_stats') then
    revoke all on function public.cg_gmail_stock_stats() from public, anon;
    grant execute on function public.cg_gmail_stock_stats() to authenticated;
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_claim_gmail_names') then
    revoke all on function public.cg_claim_gmail_names(int) from public, anon;
    grant execute on function public.cg_claim_gmail_names(int) to authenticated;
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_admin_fill_gmail_stock') then
    revoke all on function public.cg_admin_fill_gmail_stock(int) from public, anon;
    grant execute on function public.cg_admin_fill_gmail_stock(int) to authenticated;
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_admin_seed_gmail_names') then
    revoke all on function public.cg_admin_seed_gmail_names(text[]) from public, anon;
    grant execute on function public.cg_admin_seed_gmail_names(text[]) to authenticated;
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_admin_recall_available_names') then
    revoke all on function public.cg_admin_recall_available_names(int) from public, anon;
    grant execute on function public.cg_admin_recall_available_names(int) to authenticated;
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_admin_send_notification') then
    revoke all on function public.cg_admin_send_notification(text, text) from public, anon;
    grant execute on function public.cg_admin_send_notification(text, text) to authenticated;
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_my_notifications') then
    revoke all on function public.cg_my_notifications(int) from public, anon;
    grant execute on function public.cg_my_notifications(int) to authenticated;
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname = 'cg_is_admin') then
    revoke all on function public.cg_is_admin() from public, anon;
    grant execute on function public.cg_is_admin() to authenticated;
  end if;
end;
$cg$;

-- Verification (expect empty / false for anon paths; run from SQL as needed):
-- select has_table_privilege('anon', 'public.profiles', 'select');  -- should be false
-- select has_function_privilege('anon', 'public.reply_report(text,text,text)', 'execute'); -- false

-- ============================================================================
-- Migration: 20261114000000_final_auth_guard.sql
-- ============================================================================

-- Final auth guard (idempotent). Pastikan anon/publishable key tidak bisa baca/tulis data.
-- Jalankan manual di SQL Editor Supabase.

-- 1) Default setting room Generate bila belum ada
update public.app_settings
   set data = coalesce(data, '{}'::jsonb) || jsonb_build_object('roomGenerateOpen', true)
 where id = 'global'
   and not (coalesce(data, '{}'::jsonb) ? 'roomGenerateOpen');

update public.app_settings
   set data = coalesce(data, '{}'::jsonb) || jsonb_build_object('generatePrice', coalesce((data->>'gmailPrice')::int, 1500))
 where id = 'global'
   and not (coalesce(data, '{}'::jsonb) ? 'generatePrice');

-- 2) Force RLS + deny anon + no client insert on semua tabel publik relevan
do $cg$
declare t text;
begin
  foreach t in array array[
    'profiles','admins','app_settings','storage_passwords','submissions','withdrawals',
    'reports','referrals','referral_payouts','balance_ledger','admin_activity','rate_sync_logs',
    'gmail_name_stock','member_notifications','member_notification_reads'
  ] loop
    if to_regclass('public.' || t) is not null then
      execute format('alter table public.%I enable row level security', t);
      execute format('alter table public.%I force row level security', t);
      execute format('revoke all on table public.%I from anon, public', t);
      execute format('drop policy if exists deny_anon on public.%I', t);
      execute format(
        'create policy deny_anon on public.%I as restrictive for all to anon using (false) with check (false)',
        t
      );
    end if;
  end loop;
end;
$cg$;

-- 3) Fungsi: anon/public tidak boleh execute; authenticated saja
revoke execute on all functions in schema public from public, anon;
grant execute on all functions in schema public to authenticated;

-- 4) Verifikasi cepat (opsional, di SQL sebagai role yang sesuai):
-- select has_table_privilege('anon', 'public.profiles', 'select'); -- false
-- select has_function_privilege('anon', 'public.save_settings(jsonb)', 'execute'); -- false

-- ============================================================================
-- Migration: 20261114010000_submission_return_status.sql
-- ============================================================================

-- Status kategori Return + alasan opsional saat set status massal.
-- Idempotent. Jalankan manual di SQL Editor.

-- 0) Buang overload lama (2 argumen) bila ada, dari init.
drop function if exists public.set_submissions_status(text[], text);

-- 1) Perluas check status submissions
do $cg$
declare cname text;
begin
  select con.conname into cname
  from pg_constraint con
  join pg_class rel on rel.oid = con.conrelid
  join pg_namespace nsp on nsp.oid = rel.relnamespace
  where nsp.nspname = 'public' and rel.relname = 'submissions'
    and con.contype = 'c' and pg_get_constraintdef(con.oid) ilike '%status%';
  if cname is not null then
    execute format('alter table public.submissions drop constraint %I', cname);
  end if;
  alter table public.submissions
    add constraint submissions_status_check
    check (status in ('pending','tersedia','belum_distor','di_cek','diterima','selesai','ditolak','return'));
end;
$cg$;

-- 2) set_submissions_status mendukung return + alasan
create or replace function public.set_submissions_status(
  p_ids text[],
  p_status text,
  p_reason text default null
)
returns integer
language plpgsql
security definer
set search_path = public
as $cg$
declare n integer;
begin
  perform public.require_admin();
  if p_status not in ('pending', 'tersedia', 'belum_distor', 'di_cek', 'selesai', 'return') then
    raise exception 'Status "%" tidak dapat diatur langsung. Gunakan ACC atau Tolak.', p_status;
  end if;
  update public.submissions s
     set status = p_status,
         reason = case
           when p_status = 'return' then left(coalesce(nullif(btrim(p_reason), ''), 'Return admin'), 500)
           when p_status in ('pending', 'di_cek', 'selesai', 'tersedia', 'belum_distor') then null
           else s.reason
         end,
         updated_at = now()
   where s.id = any (p_ids);
  get diagnostics n = row_count;
  return n;
end;
$cg$;

revoke all on function public.set_submissions_status(text[], text, text) from public, anon;
grant execute on function public.set_submissions_status(text[], text, text) to authenticated;

-- Overload 2 argumen dihapus: dengan p_reason default null, pemanggilan 2 argumen sudah
-- ditangani satu fungsi saja (menghindari error "function ... is not unique").

-- ============================================================================
-- Migration: 20261115000000_generate_room_open_check.sql
-- ============================================================================

-- Perbaikan RPC terkait Room Generate (idempotent).
-- Jalankan manual di Supabase SQL Editor.
--
-- Masalah yang diperbaiki:
-- 1) submit_emails hanya cek roomGmailOpen → setor Generate gagal saat Good ditutup.
-- 2) Harga selalu gmailPrice → Generate tidak memakai generatePrice.
-- 3) save_settings tidak memvalidasi generatePrice / roomGenerateOpen.
-- 4) Bentuk return harus { total, success, disable, unregistered } (bukan ok/rejected).
--
-- Aturan room + harga (berdasarkan passwordRooms di app_settings):
--   passwordRooms[label] = 'generate' → roomGenerateOpen + generatePrice
--   passwordRooms[label] = 'captcha'  → roomCaptchaOpen + captchaPrice
--   default / 'gmail'                  → roomGmailOpen + gmailPrice

-- ---------------------------------------------------------------------------
-- 1) save_settings: validasi generatePrice + roomGenerateOpen
-- ---------------------------------------------------------------------------
create or replace function public.save_settings(p_patch jsonb)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_patch jsonb := coalesce(p_patch, '{}'::jsonb) - 'passwords';
  k text;
  v_out jsonb;
begin
  perform public.require_admin();
  if jsonb_typeof(v_patch) <> 'object' then raise exception 'Format pengaturan tidak valid.'; end if;

  foreach k in array array['gmailPrice', 'captchaPrice', 'generatePrice'] loop
    if v_patch ? k and (jsonb_typeof(v_patch -> k) <> 'number'
        or (v_patch ->> k)::numeric < 0
        or (v_patch ->> k)::numeric > 100000) then
      raise exception 'Nilai % harus berupa angka 0 - 100000.', k;
    end if;
  end loop;

  foreach k in array array['roomGmailOpen', 'roomCaptchaOpen', 'roomGenerateOpen', 'withdrawOpen', 'communityOpen'] loop
    if v_patch ? k and jsonb_typeof(v_patch -> k) <> 'boolean' then
      raise exception 'Nilai % harus true/false.', k;
    end if;
  end loop;

  insert into public.app_settings (id, data, updated_by) values ('global', v_patch, auth.uid())
  on conflict (id) do update
    set data = public.app_settings.data || excluded.data,
        updated_at = now(),
        updated_by = auth.uid()
  returning data into v_out;
  return v_out;
end $$;

revoke all on function public.save_settings(jsonb) from public, anon;
grant execute on function public.save_settings(jsonb) to authenticated;

-- ---------------------------------------------------------------------------
-- 2) submit_emails: room Generate + harga generatePrice + return shape asli
-- ---------------------------------------------------------------------------
create or replace function public.submit_emails(
  p_type text, p_password text, p_emails text[],
  p_date_label text default '', p_offset integer default 0)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_admin boolean := public.is_admin();
  v_price integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_total integer := coalesce(array_length(p_emails, 1), 0);
  v_ok integer := 0;
  v_rej integer := 0;
  v_room_key text;
  v_settings jsonb;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked and not v_admin then raise exception 'Akun Anda diblokir!'; end if;
  if p_type is null or p_type not in ('gmail', 'captcha') then raise exception 'Jenis setoran tidak valid.'; end if;
  if v_total > 5000 then raise exception 'Maksimal 5000 email per permintaan.'; end if;
  if not public.setting_not_false('communityOpen') then raise exception 'Komunitas sedang ditutup oleh admin.'; end if;

  select coalesce(data, '{}'::jsonb) into v_settings from public.app_settings where id = 'global';
  v_settings := coalesce(v_settings, '{}'::jsonb);

  -- passwordRooms boleh multi-room: 'gmail,captcha' atau 'generate'.
  v_room_key := nullif(btrim(coalesce(v_settings #>> array['passwordRooms', p_password], '')), '');
  if v_room_key is null then
    v_room_key := case when p_type = 'captcha' then 'captcha' else 'gmail' end;
  end if;

  -- Tentukan jalur efektif berdasarkan p_type + assignment label.
  if p_type = 'captcha' then
    if not public.setting_not_false('roomCaptchaOpen') then
      raise exception 'Room Captcha sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('captchaPrice', 1000);
  elsif position('generate' in v_room_key) > 0 and p_type = 'gmail' then
    if not public.setting_not_false('roomGenerateOpen') then
      raise exception 'Room Generate sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('generatePrice', public.setting_num('gmailPrice', 1500));
  elsif position('gmail' in v_room_key) > 0 or v_room_key in ('gmail', 'generate', 'captcha') then
    -- label multi-room atau single: untuk p_type gmail
    if position('generate' in v_room_key) > 0 and position('gmail' in v_room_key) = 0 then
      if not public.setting_not_false('roomGenerateOpen') then
        raise exception 'Room Generate sedang ditutup oleh admin.';
      end if;
      v_price := public.setting_num('generatePrice', public.setting_num('gmailPrice', 1500));
    else
      if not (
        public.setting_not_false('roomGmailOpen')
        or (position('generate' in v_room_key) > 0 and public.setting_not_false('roomGenerateOpen'))
      ) then
        raise exception 'Room Good/Generate sedang ditutup oleh admin.';
      end if;
      if position('generate' in v_room_key) > 0 and not public.setting_not_false('roomGmailOpen') then
        v_price := public.setting_num('generatePrice', public.setting_num('gmailPrice', 1500));
      else
        v_price := public.setting_num('gmailPrice', 1500);
      end if;
    end if;
  else
    if not public.setting_not_false('roomGmailOpen') then
      raise exception 'Room Good sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('gmailPrice', 1500);
  end if;

  if public.gmail_target_reached() then
    raise exception 'Target pengumpulan Gmail telah tercapai. Setoran ditutup otomatis.';
  end if;
  if not exists (select 1 from public.storage_passwords where label = p_password and is_open) then
    raise exception 'Label room tidak aktif atau sedang ditutup oleh admin.';
  end if;

  with raw as (
    select ord::integer as ord, lower(btrim(e)) as em
      from unnest(p_emails) with ordinality as t(e, ord)
     where btrim(e) <> ''
  ), c1 as (
    select ord, em,
           public.normalize_gmail(em) as norm,
           (em ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$') as valid,
           substring(em from '(@[^@]*)$') as dom,
           substring(em from '^(.*)@[^@]*$') as loc
      from raw
  ), c2 as (
    select ord, em, norm,
           case
             when not valid then 'skip'
             when dom in ('@comcast.net', '@yahoo.com', '@aol.com', '@att.net') then 'blocked'
             when dom in ('@gmail.com', '@googlemail.com') and position('.' in loc) > 0 then 'dot'
             when dom in ('@gmail.com', '@googlemail.com') and position('+' in loc) > 0 then 'plus'
             else 'clean'
           end as cls
      from c1
  ), c3 as (
    select *,
           row_number() over (partition by (cls = 'clean'), em   order by ord) as rn_exact,
           row_number() over (partition by (cls = 'clean'), norm order by ord) as rn_norm
      from c2
  ), d as (
    select ord, em,
           case
             when cls = 'skip'    then 'skip'
             when cls = 'blocked' then 'rej:Domain email tidak diizinkan (comcast.net, yahoo.com, aol.com, att.net)'
             when cls = 'dot'     then 'rej:Format dot-trick pada Gmail tidak diizinkan'
             when cls = 'plus'    then 'rej:Format plus-alias pada Gmail tidak diizinkan'
             when rn_exact > 1    then 'rej:Duplikat: email sama muncul lebih dari sekali di batch ini'
             when rn_norm > 1     then 'rej:Duplikat: email ekuivalen (dot/plus-alias) sudah ada di batch ini'
             when exists (select 1 from public.submissions s
                           where public.normalize_gmail(s.email) = c3.norm
                             and (v_admin or s.user_id = v_uid))
                                  then 'rej:Duplikat: email sudah pernah disetor sebelumnya'
             else 'ok'
           end as verdict
      from c3
  ), ins as (
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts)
    select p_type || '_' || v_now || '_' || substr(md5(gen_random_uuid()::text), 1, 7) || '_' || (p_offset + ord - 1),
           v_uid, v_prof.email, v_prof.username, em, p_type, p_password,
           case when verdict = 'ok' then v_price else 0 end,
           case when verdict = 'ok' then 'pending' else 'ditolak' end,
           case when verdict = 'ok' then null else substr(verdict, 5) end,
           left(coalesce(p_date_label, ''), 60),
           v_now + p_offset + ord - 1
      from d
     where verdict <> 'skip'
    returning status
  )
  select count(*) filter (where status = 'pending'), count(*) filter (where status = 'ditolak')
    into v_ok, v_rej from ins;

  return jsonb_build_object(
    'total', v_total,
    'success', v_ok,
    'disable', v_rej,
    'unregistered', greatest(v_total - v_ok - v_rej, 0)
  );
end $$;

revoke all on function public.submit_emails(text, text, text[], text, integer) from public, anon;
grant execute on function public.submit_emails(text, text, text[], text, integer) to authenticated;

-- Pastikan flag default ada (no-op jika sudah ada).
update public.app_settings
   set data = coalesce(data, '{}'::jsonb) || jsonb_build_object('roomGenerateOpen', true)
 where id = 'global'
   and not (coalesce(data, '{}'::jsonb) ? 'roomGenerateOpen');

update public.app_settings
   set data = coalesce(data, '{}'::jsonb) || jsonb_build_object(
     'generatePrice', coalesce((data->>'gmailPrice')::int, 1500)
   )
 where id = 'global'
   and not (coalesce(data, '{}'::jsonb) ? 'generatePrice');

-- ============================================================================
-- Migration: 20261116000000_admin_balance_notif_ai.sql
-- ============================================================================

-- Admin adjust balance, notification read helpers, optional AI error log table.
-- Idempotent.

-- 1) Admin adjust member balance (manual top-up / deduction)
create or replace function public.cg_admin_adjust_balance(
  p_user_id uuid,
  p_amount bigint,
  p_note text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_prof public.profiles%rowtype;
  v_note text;
  v_new bigint;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;
  if p_user_id is null then
    raise exception 'user_id wajib';
  end if;
  if p_amount is null or p_amount = 0 then
    raise exception 'nominal tidak boleh 0';
  end if;
  if abs(p_amount) > 50000000 then
    raise exception 'nominal terlalu besar (maks Rp50.000.000 per aksi)';
  end if;

  select * into v_prof from public.profiles where id = p_user_id for update;
  if not found then
    raise exception 'profil tidak ditemukan';
  end if;

  v_new := coalesce(v_prof.balance, 0) + p_amount;
  if v_new < 0 then
    raise exception 'saldo tidak cukup untuk dipotong (saldo saat ini %)', v_prof.balance;
  end if;

  v_note := left(trim(coalesce(p_note, '')), 200);
  if v_note = '' then
    v_note := case when p_amount > 0 then 'Top-up manual admin' else 'Potongan manual admin' end;
  end if;

  update public.profiles
  set balance = v_new, updated_at = now()
  where id = p_user_id;

  insert into public.balance_ledger (user_id, user_email, kind, amount, balance_after, note)
  values (p_user_id, coalesce(v_prof.email, ''), 'adjustment', p_amount, v_new, v_note);

  insert into public.admin_activity (type, detail, actor_uid, actor_email)
  values (
    'saldo_manual',
    left(coalesce(v_prof.email, p_user_id::text) || ' ' || p_amount::text || ' · ' || v_note, 300),
    auth.uid(),
    lower(coalesce((select auth.jwt() ->> 'email'), ''))
  );

  return jsonb_build_object(
    'ok', true,
    'user_id', p_user_id,
    'email', v_prof.email,
    'amount', p_amount,
    'balance', v_new,
    'note', v_note
  );
end;
$cg$;

revoke all on function public.cg_admin_adjust_balance(uuid, bigint, text) from public, anon;
grant execute on function public.cg_admin_adjust_balance(uuid, bigint, text) to authenticated;

-- 2) Mark notification as read
create or replace function public.cg_mark_notification_read(p_id bigint)
returns boolean
language plpgsql
security definer
set search_path = public
as $cg$
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if p_id is null then
    return false;
  end if;
  insert into public.member_notification_reads (notification_id, user_id)
  values (p_id, auth.uid())
  on conflict do nothing;
  return true;
end;
$cg$;

revoke all on function public.cg_mark_notification_read(bigint) from public, anon;
grant execute on function public.cg_mark_notification_read(bigint) to authenticated;

-- 3) List notifications with read flag
create or replace function public.cg_my_notifications_v2(p_limit int default 30)
returns table (
  id bigint,
  title text,
  body text,
  created_at timestamptz,
  is_read boolean
)
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_lim int;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  v_lim := greatest(1, least(coalesce(p_limit, 30), 50));
  return query
    select
      n.id,
      n.title,
      n.body,
      n.created_at,
      exists (
        select 1 from public.member_notification_reads r
        where r.notification_id = n.id and r.user_id = auth.uid()
      ) as is_read
    from public.member_notifications n
    order by n.created_at desc
    limit v_lim;
end;
$cg$;

revoke all on function public.cg_my_notifications_v2(int) from public, anon;
grant execute on function public.cg_my_notifications_v2(int) to authenticated;

-- 4) Lightweight error log for AI auto-fix (admin only read)
create table if not exists public.app_error_logs (
  id bigserial primary key,
  user_id uuid null references auth.users(id) on delete set null,
  source text not null default 'client',
  message text not null,
  stack text null,
  context jsonb null,
  ai_suggestion text null,
  fixed boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists app_error_logs_created_idx on public.app_error_logs (created_at desc);
alter table public.app_error_logs enable row level security;
revoke all on table public.app_error_logs from anon, authenticated;

create or replace function public.cg_log_client_error(
  p_message text,
  p_stack text default null,
  p_context jsonb default null
)
returns bigint
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_id bigint;
begin
  insert into public.app_error_logs (user_id, source, message, stack, context)
  values (
    auth.uid(),
    'client',
    left(coalesce(p_message, 'unknown'), 500),
    left(coalesce(p_stack, ''), 4000),
    p_context
  )
  returning id into v_id;
  return v_id;
end;
$cg$;

revoke all on function public.cg_log_client_error(text, text, jsonb) from public, anon;
grant execute on function public.cg_log_client_error(text, text, jsonb) to authenticated;

create or replace function public.cg_admin_list_errors(p_limit int default 30)
returns setof public.app_error_logs
language plpgsql
security definer
set search_path = public
as $cg$
begin
  if auth.uid() is null or not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;
  return query
    select * from public.app_error_logs
    order by created_at desc
    limit greatest(1, least(coalesce(p_limit, 30), 100));
end;
$cg$;

revoke all on function public.cg_admin_list_errors(int) from public, anon;
grant execute on function public.cg_admin_list_errors(int) to authenticated;

create or replace function public.cg_admin_save_error_suggestion(p_id bigint, p_suggestion text)
returns boolean
language plpgsql
security definer
set search_path = public
as $cg$
begin
  if auth.uid() is null or not public.cg_is_admin() then
    raise exception 'forbidden';
  end if;
  update public.app_error_logs
  set ai_suggestion = left(coalesce(p_suggestion, ''), 4000)
  where id = p_id;
  return found;
end;
$cg$;

revoke all on function public.cg_admin_save_error_suggestion(bigint, text) from public, anon;
grant execute on function public.cg_admin_save_error_suggestion(bigint, text) to authenticated;

-- ============================================================================
-- Migration: 20261117030000_registered_gmail_stock.sql
-- ============================================================================

-- Modul "Stok Gmail Terdaftar (Generate)" — ditambahkan dari proyek lain.
-- Tabel & fungsi baru saja (nama cg_stock_* / gmail_stock). Tidak mengubah objek database yang sudah ada.
-- =============================================================================
-- Generate Gmail = STOK GMAIL YANG SUDAH TERDAFTAR (logika proyek lain):
--  * Admin mengisi stok berisi email yang sudah dibuat/terdaftar.
--  * Member menekan Generate -> mengambil (claim) N email dari stok (acak, tidak pernah dibagi dua kali).
--  * Email yang tidak terdeteksi Live setelah `stockReturnMinutes` menit otomatis kembali ke stok.
--  * Setelah disetor (pending) status stok menjadi 'submitted'.
-- Semua akses lewat RPC; tabel tertutup untuk anon/authenticated.
-- =============================================================================
create table if not exists public.gmail_stock (
  email        text primary key,
  status       text not null default 'available' check (status in ('available', 'claimed', 'submitted')),
  claimed_by   uuid,
  claimed_at   timestamptz,
  check_status text,
  checked_at   timestamptz,
  created_at   timestamptz not null default now()
);
create index if not exists gmail_stock_status_idx on public.gmail_stock (status);
create index if not exists gmail_stock_claimed_by_idx on public.gmail_stock (claimed_by) where claimed_by is not null;
alter table public.gmail_stock enable row level security;      -- tanpa policy = tertutup
revoke all on public.gmail_stock from public, anon, authenticated;

-- Pengaturan generator (dari app_settings.data)
create or replace function public.cg_stock_cfg(p_key text, p_default text)
returns text language sql stable security definer set search_path = public
as $$ select coalesce((select data ->> p_key from public.app_settings where id = 'global'), p_default) $$;
revoke all on function public.cg_stock_cfg(text, text) from public, anon, authenticated;

-- Kembalikan stok milik sendiri yang kadaluarsa (belum Live setelah N menit).
create or replace function public.cg_stock_release_own()
returns integer language plpgsql security definer set search_path = public
as $$
declare
  v_min integer := greatest(1, coalesce(nullif(public.cg_stock_cfg('stockReturnMinutes', '150'), '')::integer, 150));
  v_n integer;
begin
  if auth.uid() is null then return 0; end if;
  update public.gmail_stock
     set status = 'available', claimed_by = null, claimed_at = null, check_status = null, checked_at = null
   where claimed_by = auth.uid() and status = 'claimed'
     and check_status is distinct from 'live'
     and claimed_at <= now() - make_interval(mins => v_min);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Ambil stok (Generate)
create or replace function public.cg_stock_claim(p_qty integer)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_qty integer := greatest(1, least(coalesce(p_qty, 10), 100));
  v_emails text[];
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if exists (select 1 from public.profiles where id = v_uid and blocked) then raise exception 'Akun Anda diblokir!'; end if;
  if public.cg_stock_cfg('generatorEnabled', 'true') = 'false' then
    raise exception 'Fitur Generate Gmail sedang dinonaktifkan sementara oleh Admin.';
  end if;
  perform public.cg_stock_release_own();

  with picked as (
    select email from public.gmail_stock
     where status = 'available'
       and not exists (select 1 from public.submissions s where public.normalize_gmail(s.email) = public.normalize_gmail(gmail_stock.email))
     order by random()
     limit v_qty
       for update skip locked
  ), upd as (
    update public.gmail_stock g
       set status = 'claimed', claimed_by = v_uid, claimed_at = now(), check_status = null, checked_at = null
      from picked p where g.email = p.email
    returning g.email
  )
  select coalesce(array_agg(email), array[]::text[]) into v_emails from upd;

  if coalesce(array_length(v_emails, 1), 0) = 0 then
    raise exception 'Stok Gmail sedang habis. Coba lagi nanti.';
  end if;
  return to_jsonb(v_emails);
end $$;

-- Daftar stok milik saya
create or replace function public.cg_my_stock()
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then return '[]'::jsonb; end if;
  perform public.cg_stock_release_own();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'email', email, 'status', status,
             'claimedAt', (extract(epoch from claimed_at) * 1000)::bigint,
             'checkStatus', check_status) order by claimed_at desc nulls last)
      from (select * from public.gmail_stock
             where claimed_by = auth.uid() and status in ('claimed', 'submitted')
             order by claimed_at desc nulls last limit 500) t
  ), '[]'::jsonb);
end $$;

-- Simpan hasil cek live: [{email, status}]
create or replace function public.cg_stock_set_check(p_items jsonb)
returns integer language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  if auth.uid() is null then return 0; end if;
  with i as (
    select lower(btrim(x ->> 'email')) as email, lower(btrim(x ->> 'status')) as st
      from jsonb_array_elements(case when jsonb_typeof(p_items) = 'array' then p_items else '[]'::jsonb end) x
  )
  update public.gmail_stock g
     set check_status = i.st, checked_at = now()
    from i
   where g.email = i.email and g.claimed_by = auth.uid() and g.status = 'claimed'
     and i.st in ('live', 'verify', 'disabled', 'unregistered', 'bad');
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Kembalikan satu ke stok
create or replace function public.cg_stock_release(p_email text)
returns boolean language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  if auth.uid() is null then return false; end if;
  update public.gmail_stock
     set status = 'available', claimed_by = null, claimed_at = null, check_status = null, checked_at = null
   where email = lower(btrim(coalesce(p_email, ''))) and claimed_by = auth.uid() and status = 'claimed';
  get diagnostics v_n = row_count;
  return v_n > 0;
end $$;

-- Tandai sudah disetor
create or replace function public.cg_stock_mark_submitted(p_emails text[])
returns integer language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  if auth.uid() is null then return 0; end if;
  update public.gmail_stock
     set status = 'submitted'
   where claimed_by = auth.uid() and status = 'claimed'
     and email = any (select lower(btrim(e)) from unnest(coalesce(p_emails, array[]::text[])) e);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- ------------------------------- ADMIN ---------------------------------------
create or replace function public.cg_admin_stock_stats()
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  return (select jsonb_build_object(
    'available', count(*) filter (where status = 'available'),
    'claimed',   count(*) filter (where status = 'claimed'),
    'submitted', count(*) filter (where status = 'submitted'),
    'total',     count(*)) from public.gmail_stock);
end $$;

create or replace function public.cg_admin_stock_add(p_emails text[])
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_in integer := coalesce(array_length(p_emails, 1), 0);
  v_added integer := 0;
  v_valid integer := 0;
begin
  perform public.require_admin();
  if v_in > 20000 then raise exception 'Maksimal 20.000 email per permintaan.'; end if;
  with c as (
    select distinct lower(btrim(e)) as email
      from unnest(coalesce(p_emails, array[]::text[])) e
     where lower(btrim(e)) ~ '^[a-z0-9]{6,30}@gmail\.com$'
  ), ins as (
    insert into public.gmail_stock (email)
    select c.email from c
     where not exists (select 1 from public.submissions s where public.normalize_gmail(s.email) = public.normalize_gmail(c.email))
    on conflict (email) do nothing
    returning 1
  )
  select (select count(*) from c), (select count(*) from ins) into v_valid, v_added;
  return jsonb_build_object('input', v_in, 'valid', v_valid, 'added', v_added,
                            'invalid', v_in - v_valid, 'skipped', v_valid - v_added);
end $$;

create or replace function public.cg_admin_stock_remove(p_emails text[])
returns integer language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  perform public.require_admin();
  delete from public.gmail_stock
   where email = any (select lower(btrim(e)) from unnest(coalesce(p_emails, array[]::text[])) e);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

create or replace function public.cg_admin_stock_release_expired()
returns integer language plpgsql security definer set search_path = public
as $$
declare
  v_min integer := greatest(1, coalesce(nullif(public.cg_stock_cfg('stockReturnMinutes', '150'), '')::integer, 150));
  v_n integer;
begin
  perform public.require_admin();
  update public.gmail_stock
     set status = 'available', claimed_by = null, claimed_at = null, check_status = null, checked_at = null
   where status = 'claimed' and check_status is distinct from 'live'
     and claimed_at <= now() - make_interval(mins => v_min);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

create or replace function public.cg_admin_stock_claimed()
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'email', g.email, 'username', coalesce(p.username, ''),
             'claimedAt', (extract(epoch from g.claimed_at) * 1000)::bigint,
             'checkStatus', g.check_status) order by g.claimed_at desc nulls last)
      from (select * from public.gmail_stock where status = 'claimed' order by claimed_at desc nulls last limit 300) g
      left join public.profiles p on p.id = g.claimed_by
  ), '[]'::jsonb);
end $$;

revoke all on function public.cg_stock_release_own(), public.cg_stock_claim(integer), public.cg_my_stock(),
  public.cg_stock_set_check(jsonb), public.cg_stock_release(text), public.cg_stock_mark_submitted(text[]),
  public.cg_admin_stock_stats(), public.cg_admin_stock_add(text[]), public.cg_admin_stock_remove(text[]),
  public.cg_admin_stock_release_expired(), public.cg_admin_stock_claimed() from public, anon;
grant execute on function public.cg_stock_release_own(), public.cg_stock_claim(integer), public.cg_my_stock(),
  public.cg_stock_set_check(jsonb), public.cg_stock_release(text), public.cg_stock_mark_submitted(text[]),
  public.cg_admin_stock_stats(), public.cg_admin_stock_add(text[]), public.cg_admin_stock_remove(text[]),
  public.cg_admin_stock_release_expired(), public.cg_admin_stock_claimed() to authenticated;


-- =============================================================================
-- Generate Gmail: aturan lanjutan
--  1) GATE: member tidak bisa Generate lagi selama masih ada Gmail hasil generate
--     yang belum LIVE (belum dibuat / disable / captcha) dan belum disetor.
--     Member harus menyelesaikan dulu (Live atau sudah distor) atau menunggu
--     auto-return ke stok setelah stockReturnMinutes.
--  2) was_live: menandai apakah akun pernah terdeteksi Live. Status "disabled"
--     dari checker untuk akun yang belum pernah Live ditampilkan "Belum dibuat",
--     bukan "Disable" (tidak langsung dianggap disable).
--  3) AUTO-SUBMITTED: setiap setoran gmail berstatus pending otomatis menandai
--     stok milik pengirim menjadi 'submitted' (Belum Distor -> Distor), apa pun
--     room yang dipakai saat menyetor.
-- Idempotent. Jalankan manual di SQL Editor.
-- =============================================================================

-- 1) Kolom penanda pernah Live
alter table public.gmail_stock add column if not exists was_live boolean not null default false;

-- 2) Cek live: simpan status + tandai was_live bila Live
create or replace function public.cg_stock_set_check(p_items jsonb)
returns integer language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  if auth.uid() is null then return 0; end if;
  with i as (
    select lower(btrim(x ->> 'email')) as email, lower(btrim(x ->> 'status')) as st
      from jsonb_array_elements(case when jsonb_typeof(p_items) = 'array' then p_items else '[]'::jsonb end) x
  )
  update public.gmail_stock g
     set check_status = i.st,
         checked_at   = now(),
         was_live     = g.was_live or (i.st = 'live')
    from i
   where g.email = i.email and g.claimed_by = auth.uid() and g.status = 'claimed'
     and i.st in ('live', 'verify', 'disabled', 'unregistered', 'bad');
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- 3) Daftar stok saya: ikutkan wasLive
create or replace function public.cg_my_stock()
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then return '[]'::jsonb; end if;
  perform public.cg_stock_release_own();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'email', email, 'status', status,
             'claimedAt', (extract(epoch from claimed_at) * 1000)::bigint,
             'checkStatus', check_status,
             'wasLive', was_live) order by claimed_at desc nulls last)
      from (select * from public.gmail_stock
             where claimed_by = auth.uid() and status in ('claimed', 'submitted')
             order by claimed_at desc nulls last limit 500) t
  ), '[]'::jsonb);
end $$;

-- 4) Generate dengan GATE: tolak bila masih ada stok belum selesai milik sendiri
create or replace function public.cg_stock_claim(p_qty integer)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_qty integer := greatest(1, least(coalesce(p_qty, 10), 100));
  v_emails text[];
  v_pending integer;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if exists (select 1 from public.profiles where id = v_uid and blocked) then raise exception 'Akun Anda diblokir!'; end if;
  if public.cg_stock_cfg('generatorEnabled', 'true') = 'false' then
    raise exception 'Fitur Generate Gmail sedang dinonaktifkan sementara oleh Admin.';
  end if;

  -- Bersihkan yang sudah kadaluarsa dulu, supaya tidak ikut terhitung sebagai "belum selesai".
  perform public.cg_stock_release_own();

  select count(*) into v_pending
    from public.gmail_stock
   where claimed_by = v_uid and status = 'claimed'
     and check_status is distinct from 'live';
  if v_pending > 0 then
    raise exception 'Selesaikan dulu % Gmail yang sudah di-generate (harus Live atau sudah distor) sebelum Generate lagi. Gmail yang tidak selesai akan otomatis kembali ke stok setelah waktu habis.', v_pending
      using errcode = 'P0001';
  end if;

  with picked as (
    select email from public.gmail_stock
     where status = 'available'
       and not exists (select 1 from public.submissions s where public.normalize_gmail(s.email) = public.normalize_gmail(gmail_stock.email))
     order by random()
     limit v_qty
       for update skip locked
  ), upd as (
    update public.gmail_stock g
       set status = 'claimed', claimed_by = v_uid, claimed_at = now(), check_status = null, checked_at = null
      from picked p where g.email = p.email
    returning g.email
  )
  select coalesce(array_agg(email), array[]::text[]) into v_emails from upd;

  if coalesce(array_length(v_emails, 1), 0) = 0 then
    raise exception 'Stok Gmail sedang habis. Coba lagi nanti.';
  end if;
  return to_jsonb(v_emails);
end $$;

-- 5) AUTO-SUBMITTED: setoran pending (room mana pun) menandai stok milik pengirim sebagai disetor
create or replace function public.cg_on_submission_pending()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  if new.type = 'gmail' and new.status = 'pending' and new.user_id is not null then
    update public.gmail_stock g
       set status = 'submitted'
     where g.claimed_by = new.user_id
       and g.status = 'claimed'
       and public.normalize_gmail(g.email) = public.normalize_gmail(new.email);
  end if;
  return null;
end $$;

revoke all on function public.cg_on_submission_pending() from public, anon, authenticated;

drop trigger if exists cg_submission_pending_mark on public.submissions;
create trigger cg_submission_pending_mark
  after insert on public.submissions
  for each row execute function public.cg_on_submission_pending();

revoke all on function public.cg_stock_set_check(jsonb), public.cg_my_stock(), public.cg_stock_claim(integer) from public, anon;
grant execute on function public.cg_stock_set_check(jsonb), public.cg_my_stock(), public.cg_stock_claim(integer) to authenticated;

-- ============================================================================
-- Migration: 20261117040000_admin_manual_name_stock.sql
-- ============================================================================

-- Tambah stok nama Generate secara manual dari dashboard admin.
-- Menerima "nama" atau "nama@gmail.com" (dipisah spasi, koma, titik koma, atau baris baru).
-- Hanya huruf a-z dan angka, 6–30 karakter. Duplikat dan nama yang sudah ada dilewati.
-- Idempotent.

create or replace function public.cg_admin_add_name_stock(p_names text[])
returns jsonb
language plpgsql
security definer
set search_path = public
as $cg$
declare
  v_in    int := coalesce(array_length(p_names, 1), 0);
  v_valid int;
  v_uniq  int;
  v_added int;
begin
  perform public.require_admin();
  if v_in > 20000 then raise exception 'Maksimal 20.000 nama per permintaan.'; end if;

  with raw as (
    select lower(btrim(e)) as x
      from unnest(coalesce(p_names, array[]::text[])) e
     where btrim(e) <> ''
  ), ok as (
    select split_part(x, '@', 1) as lp
      from raw
     where x ~ '^[a-z0-9]{6,30}(@gmail\.com)?$'
  ), uniq as (
    select distinct lp from ok
  ), ins as (
    insert into public.gmail_name_stock (local_part, status)
    select lp, 'available' from uniq
    on conflict (local_part) do nothing
    returning 1
  )
  select (select count(*) from ok), (select count(*) from uniq), (select count(*) from ins)
    into v_valid, v_uniq, v_added;

  return jsonb_build_object(
    'input',      v_in,
    'valid',      v_valid,
    'added',      v_added,
    'duplicates', v_valid - v_uniq,
    'skipped',    v_uniq - v_added,
    'invalid',    v_in - v_valid
  );
end;
$cg$;

revoke all on function public.cg_admin_add_name_stock(text[]) from public, anon;
grant execute on function public.cg_admin_add_name_stock(text[]) to authenticated;

-- ============================================================================
-- Migration: 20261117050000_registered_reg_gmail_stock.sql
-- ============================================================================

-- Stok Gmail Terdaftar (Generate) — tabel diberi nama reg_gmail_stock agar tidak bentrok
-- dengan tabel lama bernama gmail_stock di database. Tidak menyentuh tabel lain.
-- Modul "Stok Gmail Terdaftar (Generate)" — ditambahkan dari proyek lain.
-- Tabel & fungsi baru saja (nama cg_stock_* / reg_gmail_stock). Tidak mengubah objek database yang sudah ada.
-- =============================================================================
-- Generate Gmail = STOK GMAIL YANG SUDAH TERDAFTAR (logika proyek lain):
--  * Admin mengisi stok berisi email yang sudah dibuat/terdaftar.
--  * Member menekan Generate -> mengambil (claim) N email dari stok (acak, tidak pernah dibagi dua kali).
--  * Email yang tidak terdeteksi Live setelah `stockReturnMinutes` menit otomatis kembali ke stok.
--  * Setelah disetor (pending) status stok menjadi 'submitted'.
-- Semua akses lewat RPC; tabel tertutup untuk anon/authenticated.
-- =============================================================================
create table if not exists public.reg_gmail_stock (
  email        text primary key,
  status       text not null default 'available' check (status in ('available', 'claimed', 'submitted')),
  claimed_by   uuid,
  claimed_at   timestamptz,
  check_status text,
  checked_at   timestamptz,
  created_at   timestamptz not null default now()
);
create index if not exists reg_gmail_stock_status_idx on public.reg_gmail_stock (status);
create index if not exists reg_gmail_stock_claimed_by_idx on public.reg_gmail_stock (claimed_by) where claimed_by is not null;
alter table public.reg_gmail_stock enable row level security;      -- tanpa policy = tertutup
revoke all on public.reg_gmail_stock from public, anon, authenticated;

-- Pengaturan generator (dari app_settings.data)
create or replace function public.cg_stock_cfg(p_key text, p_default text)
returns text language sql stable security definer set search_path = public
as $$ select coalesce((select data ->> p_key from public.app_settings where id = 'global'), p_default) $$;
revoke all on function public.cg_stock_cfg(text, text) from public, anon, authenticated;

-- Kembalikan stok milik sendiri yang kadaluarsa (belum Live setelah N menit).
create or replace function public.cg_stock_release_own()
returns integer language plpgsql security definer set search_path = public
as $$
declare
  v_min integer := greatest(1, coalesce(nullif(public.cg_stock_cfg('stockReturnMinutes', '150'), '')::integer, 150));
  v_n integer;
begin
  if auth.uid() is null then return 0; end if;
  update public.reg_gmail_stock
     set status = 'available', claimed_by = null, claimed_at = null, check_status = null, checked_at = null
   where claimed_by = auth.uid() and status = 'claimed'
     and check_status is distinct from 'live'
     and claimed_at <= now() - make_interval(mins => v_min);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Ambil stok (Generate)
create or replace function public.cg_stock_claim(p_qty integer)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_qty integer := greatest(1, least(coalesce(p_qty, 10), 100));
  v_emails text[];
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if exists (select 1 from public.profiles where id = v_uid and blocked) then raise exception 'Akun Anda diblokir!'; end if;
  if public.cg_stock_cfg('generatorEnabled', 'true') = 'false' then
    raise exception 'Fitur Generate Gmail sedang dinonaktifkan sementara oleh Admin.';
  end if;
  perform public.cg_stock_release_own();

  with picked as (
    select email from public.reg_gmail_stock
     where status = 'available'
       and not exists (select 1 from public.submissions s where public.normalize_gmail(s.email) = public.normalize_gmail(reg_gmail_stock.email))
     order by random()
     limit v_qty
       for update skip locked
  ), upd as (
    update public.reg_gmail_stock g
       set status = 'claimed', claimed_by = v_uid, claimed_at = now(), check_status = null, checked_at = null
      from picked p where g.email = p.email
    returning g.email
  )
  select coalesce(array_agg(email), array[]::text[]) into v_emails from upd;

  if coalesce(array_length(v_emails, 1), 0) = 0 then
    raise exception 'Stok Gmail sedang habis. Coba lagi nanti.';
  end if;
  return to_jsonb(v_emails);
end $$;

-- Daftar stok milik saya
create or replace function public.cg_my_stock()
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then return '[]'::jsonb; end if;
  perform public.cg_stock_release_own();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'email', email, 'status', status,
             'claimedAt', (extract(epoch from claimed_at) * 1000)::bigint,
             'checkStatus', check_status) order by claimed_at desc nulls last)
      from (select * from public.reg_gmail_stock
             where claimed_by = auth.uid() and status in ('claimed', 'submitted')
             order by claimed_at desc nulls last limit 500) t
  ), '[]'::jsonb);
end $$;

-- Simpan hasil cek live: [{email, status}]
create or replace function public.cg_stock_set_check(p_items jsonb)
returns integer language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  if auth.uid() is null then return 0; end if;
  with i as (
    select lower(btrim(x ->> 'email')) as email, lower(btrim(x ->> 'status')) as st
      from jsonb_array_elements(case when jsonb_typeof(p_items) = 'array' then p_items else '[]'::jsonb end) x
  )
  update public.reg_gmail_stock g
     set check_status = i.st, checked_at = now()
    from i
   where g.email = i.email and g.claimed_by = auth.uid() and g.status = 'claimed'
     and i.st in ('live', 'verify', 'disabled', 'unregistered', 'bad');
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Kembalikan satu ke stok
create or replace function public.cg_stock_release(p_email text)
returns boolean language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  if auth.uid() is null then return false; end if;
  update public.reg_gmail_stock
     set status = 'available', claimed_by = null, claimed_at = null, check_status = null, checked_at = null
   where email = lower(btrim(coalesce(p_email, ''))) and claimed_by = auth.uid() and status = 'claimed';
  get diagnostics v_n = row_count;
  return v_n > 0;
end $$;

-- Tandai sudah disetor
create or replace function public.cg_stock_mark_submitted(p_emails text[])
returns integer language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  if auth.uid() is null then return 0; end if;
  update public.reg_gmail_stock
     set status = 'submitted'
   where claimed_by = auth.uid() and status = 'claimed'
     and email = any (select lower(btrim(e)) from unnest(coalesce(p_emails, array[]::text[])) e);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- ------------------------------- ADMIN ---------------------------------------
create or replace function public.cg_admin_stock_stats()
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  return (select jsonb_build_object(
    'available', count(*) filter (where status = 'available'),
    'claimed',   count(*) filter (where status = 'claimed'),
    'submitted', count(*) filter (where status = 'submitted'),
    'total',     count(*)) from public.reg_gmail_stock);
end $$;

create or replace function public.cg_admin_stock_add(p_emails text[])
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_in integer := coalesce(array_length(p_emails, 1), 0);
  v_added integer := 0;
  v_valid integer := 0;
begin
  perform public.require_admin();
  if v_in > 20000 then raise exception 'Maksimal 20.000 email per permintaan.'; end if;
  with c as (
    select distinct lower(btrim(e)) as email
      from unnest(coalesce(p_emails, array[]::text[])) e
     where lower(btrim(e)) ~ '^[a-z0-9]{6,30}@gmail\.com$'
  ), ins as (
    insert into public.reg_gmail_stock (email)
    select c.email from c
     where not exists (select 1 from public.submissions s where public.normalize_gmail(s.email) = public.normalize_gmail(c.email))
    on conflict (email) do nothing
    returning 1
  )
  select (select count(*) from c), (select count(*) from ins) into v_valid, v_added;
  return jsonb_build_object('input', v_in, 'valid', v_valid, 'added', v_added,
                            'invalid', v_in - v_valid, 'skipped', v_valid - v_added);
end $$;

create or replace function public.cg_admin_stock_remove(p_emails text[])
returns integer language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  perform public.require_admin();
  delete from public.reg_gmail_stock
   where email = any (select lower(btrim(e)) from unnest(coalesce(p_emails, array[]::text[])) e);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

create or replace function public.cg_admin_stock_release_expired()
returns integer language plpgsql security definer set search_path = public
as $$
declare
  v_min integer := greatest(1, coalesce(nullif(public.cg_stock_cfg('stockReturnMinutes', '150'), '')::integer, 150));
  v_n integer;
begin
  perform public.require_admin();
  update public.reg_gmail_stock
     set status = 'available', claimed_by = null, claimed_at = null, check_status = null, checked_at = null
   where status = 'claimed' and check_status is distinct from 'live'
     and claimed_at <= now() - make_interval(mins => v_min);
  get diagnostics v_n = row_count;
  return v_n;
end $$;

create or replace function public.cg_admin_stock_claimed()
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'email', g.email, 'username', coalesce(p.username, ''),
             'claimedAt', (extract(epoch from g.claimed_at) * 1000)::bigint,
             'checkStatus', g.check_status) order by g.claimed_at desc nulls last)
      from (select * from public.reg_gmail_stock where status = 'claimed' order by claimed_at desc nulls last limit 300) g
      left join public.profiles p on p.id = g.claimed_by
  ), '[]'::jsonb);
end $$;

revoke all on function public.cg_stock_release_own(), public.cg_stock_claim(integer), public.cg_my_stock(),
  public.cg_stock_set_check(jsonb), public.cg_stock_release(text), public.cg_stock_mark_submitted(text[]),
  public.cg_admin_stock_stats(), public.cg_admin_stock_add(text[]), public.cg_admin_stock_remove(text[]),
  public.cg_admin_stock_release_expired(), public.cg_admin_stock_claimed() from public, anon;
grant execute on function public.cg_stock_release_own(), public.cg_stock_claim(integer), public.cg_my_stock(),
  public.cg_stock_set_check(jsonb), public.cg_stock_release(text), public.cg_stock_mark_submitted(text[]),
  public.cg_admin_stock_stats(), public.cg_admin_stock_add(text[]), public.cg_admin_stock_remove(text[]),
  public.cg_admin_stock_release_expired(), public.cg_admin_stock_claimed() to authenticated;


-- =============================================================================
-- Generate Gmail: aturan lanjutan
--  1) GATE: member tidak bisa Generate lagi selama masih ada Gmail hasil generate
--     yang belum LIVE (belum dibuat / disable / captcha) dan belum disetor.
--     Member harus menyelesaikan dulu (Live atau sudah distor) atau menunggu
--     auto-return ke stok setelah stockReturnMinutes.
--  2) was_live: menandai apakah akun pernah terdeteksi Live. Status "disabled"
--     dari checker untuk akun yang belum pernah Live ditampilkan "Belum dibuat",
--     bukan "Disable" (tidak langsung dianggap disable).
--  3) AUTO-SUBMITTED: setiap setoran gmail berstatus pending otomatis menandai
--     stok milik pengirim menjadi 'submitted' (Belum Distor -> Distor), apa pun
--     room yang dipakai saat menyetor.
-- Idempotent. Jalankan manual di SQL Editor.
-- =============================================================================

-- 1) Kolom penanda pernah Live
alter table public.reg_gmail_stock add column if not exists was_live boolean not null default false;

-- 2) Cek live: simpan status + tandai was_live bila Live
create or replace function public.cg_stock_set_check(p_items jsonb)
returns integer language plpgsql security definer set search_path = public
as $$
declare v_n integer;
begin
  if auth.uid() is null then return 0; end if;
  with i as (
    select lower(btrim(x ->> 'email')) as email, lower(btrim(x ->> 'status')) as st
      from jsonb_array_elements(case when jsonb_typeof(p_items) = 'array' then p_items else '[]'::jsonb end) x
  )
  update public.reg_gmail_stock g
     set check_status = i.st,
         checked_at   = now(),
         was_live     = g.was_live or (i.st = 'live')
    from i
   where g.email = i.email and g.claimed_by = auth.uid() and g.status = 'claimed'
     and i.st in ('live', 'verify', 'disabled', 'unregistered', 'bad');
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- 3) Daftar stok saya: ikutkan wasLive
create or replace function public.cg_my_stock()
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then return '[]'::jsonb; end if;
  perform public.cg_stock_release_own();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'email', email, 'status', status,
             'claimedAt', (extract(epoch from claimed_at) * 1000)::bigint,
             'checkStatus', check_status,
             'wasLive', was_live) order by claimed_at desc nulls last)
      from (select * from public.reg_gmail_stock
             where claimed_by = auth.uid() and status in ('claimed', 'submitted')
             order by claimed_at desc nulls last limit 500) t
  ), '[]'::jsonb);
end $$;

-- 4) Generate dengan GATE: tolak bila masih ada stok belum selesai milik sendiri
create or replace function public.cg_stock_claim(p_qty integer)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_qty integer := greatest(1, least(coalesce(p_qty, 10), 100));
  v_emails text[];
  v_pending integer;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if exists (select 1 from public.profiles where id = v_uid and blocked) then raise exception 'Akun Anda diblokir!'; end if;
  if public.cg_stock_cfg('generatorEnabled', 'true') = 'false' then
    raise exception 'Fitur Generate Gmail sedang dinonaktifkan sementara oleh Admin.';
  end if;

  -- Bersihkan yang sudah kadaluarsa dulu, supaya tidak ikut terhitung sebagai "belum selesai".
  perform public.cg_stock_release_own();

  select count(*) into v_pending
    from public.reg_gmail_stock
   where claimed_by = v_uid and status = 'claimed'
     and check_status is distinct from 'live';
  if v_pending > 0 then
    raise exception 'Selesaikan dulu % Gmail yang sudah di-generate (harus Live atau sudah distor) sebelum Generate lagi. Gmail yang tidak selesai akan otomatis kembali ke stok setelah waktu habis.', v_pending
      using errcode = 'P0001';
  end if;

  with picked as (
    select email from public.reg_gmail_stock
     where status = 'available'
       and not exists (select 1 from public.submissions s where public.normalize_gmail(s.email) = public.normalize_gmail(reg_gmail_stock.email))
     order by random()
     limit v_qty
       for update skip locked
  ), upd as (
    update public.reg_gmail_stock g
       set status = 'claimed', claimed_by = v_uid, claimed_at = now(), check_status = null, checked_at = null
      from picked p where g.email = p.email
    returning g.email
  )
  select coalesce(array_agg(email), array[]::text[]) into v_emails from upd;

  if coalesce(array_length(v_emails, 1), 0) = 0 then
    raise exception 'Stok Gmail sedang habis. Coba lagi nanti.';
  end if;
  return to_jsonb(v_emails);
end $$;

-- 5) AUTO-SUBMITTED: setoran pending (room mana pun) menandai stok milik pengirim sebagai disetor
create or replace function public.cg_on_submission_pending()
returns trigger language plpgsql security definer set search_path = public
as $$
begin
  if new.type = 'gmail' and new.status = 'pending' and new.user_id is not null then
    update public.reg_gmail_stock g
       set status = 'submitted'
     where g.claimed_by = new.user_id
       and g.status = 'claimed'
       and public.normalize_gmail(g.email) = public.normalize_gmail(new.email);
  end if;
  return null;
end $$;

revoke all on function public.cg_on_submission_pending() from public, anon, authenticated;

drop trigger if exists cg_submission_pending_mark on public.submissions;
create trigger cg_submission_pending_mark
  after insert on public.submissions
  for each row execute function public.cg_on_submission_pending();

revoke all on function public.cg_stock_set_check(jsonb), public.cg_my_stock(), public.cg_stock_claim(integer) from public, anon;
grant execute on function public.cg_stock_set_check(jsonb), public.cg_my_stock(), public.cg_stock_claim(integer) to authenticated;

-- ============================================================================
-- Migration: 20261118010000_email_check_cache.sql
-- ============================================================================

-- =============================================================================
-- Integrasi database hasil cek email (cache) + RPC lookup/upsert
-- Digunakan API /api/checker agar batch besar tidak selalu hit upstream.
-- =============================================================================

create table if not exists public.email_check_cache (
  email_norm   text primary key,                 -- local+domain ternormalisasi (dot/plus digabung utk gmail)
  email_raw    text not null,                    -- contoh email mentah terakhir
  status       text not null
               check (status in ('live','verify','unregistered','disabled','failed','unknown')),
  source       text not null default 'api',
  checked_at   timestamptz not null default now(),
  expires_at   timestamptz not null,
  hits         integer not null default 0,
  created_at   timestamptz not null default now()
);

create index if not exists email_check_cache_status_idx on public.email_check_cache (status);
create index if not exists email_check_cache_expires_idx on public.email_check_cache (expires_at);

alter table public.email_check_cache enable row level security;
alter table public.email_check_cache force row level security;

drop policy if exists deny_anon on public.email_check_cache;
create policy deny_anon on public.email_check_cache
  as restrictive for all to anon using (false) with check (false);

drop policy if exists email_check_cache_select on public.email_check_cache;
create policy email_check_cache_select on public.email_check_cache
  for select to authenticated using (true);

-- Tidak ada write langsung dari klien; hanya lewat RPC security definer.
revoke all on public.email_check_cache from anon;
revoke insert, update, delete, truncate, references, trigger on public.email_check_cache from authenticated;
grant select on public.email_check_cache to authenticated;

-- Normalisasi Gmail: hapus titik & plus di local part
create or replace function public.email_norm_key(p_email text)
returns text
language plpgsql
immutable
as $f$
declare
  e text := lower(trim(coalesce(p_email, '')));
  at int;
  local text;
  domain text;
begin
  at := position('@' in e);
  if at <= 1 then return e; end if;
  local := left(e, at - 1);
  domain := substr(e, at);
  if domain in ('@gmail.com', '@googlemail.com') then
    local := split_part(local, '+', 1);
    local := replace(local, '.', '');
    return local || '@gmail.com';
  end if;
  return e;
end;
$f$;

-- Lookup cache (hanya yang belum expired)
create or replace function public.lookup_email_check_cache(p_emails text[])
returns jsonb
language plpgsql
security definer
set search_path = public
as $f$
declare
  v_uid uuid := auth.uid();
  item text;
  keys text[] := array[]::text[];
  out jsonb := '[]'::jsonb;
begin
  if v_uid is null then
    raise exception 'Unauthorized';
  end if;
  if p_emails is null or coalesce(array_length(p_emails, 1), 0) = 0 then
    return out;
  end if;

  foreach item in array p_emails loop
    keys := array_append(keys, public.email_norm_key(item));
  end loop;

  select coalesce(jsonb_agg(jsonb_build_object(
           'email', c.email_raw,
           'email_norm', c.email_norm,
           'status', c.status,
           'checked_at', c.checked_at,
           'expires_at', c.expires_at,
           'source', c.source
         ) order by c.email_norm), '[]'::jsonb)
    into out
    from public.email_check_cache c
   where c.email_norm = any (keys)
     and c.expires_at > now()
     and c.status is distinct from 'failed';

  -- hit counter (best effort)
  update public.email_check_cache
     set hits = hits + 1
   where email_norm = any (keys)
     and expires_at > now();

  return coalesce(out, '[]'::jsonb);
end;
$f$;

revoke all on function public.lookup_email_check_cache(text[]) from public, anon;
grant execute on function public.lookup_email_check_cache(text[]) to authenticated;

-- Upsert hasil cek (TTL: live 7 hari, lain 24 jam, failed tidak disimpan)
create or replace function public.save_email_check_cache(p_items jsonb)
returns integer
language plpgsql
security definer
set search_path = public
as $f$
declare
  v_uid uuid := auth.uid();
  el jsonb;
  v_email text;
  v_status text;
  v_norm text;
  v_ttl interval;
  n integer := 0;
begin
  if v_uid is null then
    raise exception 'Unauthorized';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' then
    return 0;
  end if;

  for el in select * from jsonb_array_elements(p_items)
  loop
    v_email := lower(trim(coalesce(el ->> 'email', el ->> 'mail', '')));
    v_status := lower(trim(coalesce(el ->> 'status', '')));
    if v_email = '' or position('@' in v_email) = 0 then continue; end if;
    if v_status not in ('live', 'verify', 'unregistered', 'disabled') then continue; end if;

    v_norm := public.email_norm_key(v_email);
    v_ttl := case when v_status = 'live' then interval '7 days' else interval '24 hours' end;

    insert into public.email_check_cache as c (email_norm, email_raw, status, source, checked_at, expires_at, hits)
    values (v_norm, v_email, v_status, coalesce(el ->> 'source', 'api'), now(), now() + v_ttl, 0)
    on conflict (email_norm) do update
      set email_raw = excluded.email_raw,
          status = excluded.status,
          source = excluded.source,
          checked_at = now(),
          expires_at = now() + v_ttl
    where c.expires_at < now()
       or c.status is distinct from excluded.status
       or c.checked_at < now() - interval '1 hour';

    n := n + 1;
  end loop;

  return n;
end;
$f$;

revoke all on function public.save_email_check_cache(jsonb) from public, anon;
grant execute on function public.save_email_check_cache(jsonb) to authenticated;

-- Realtime opsional (tidak wajib)
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1 from pg_publication_tables
       where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'email_check_cache'
    ) then
      execute 'alter publication supabase_realtime add table public.email_check_cache';
    end if;
  end if;
end $$;

-- ============================================================================
-- Migration: 20261118020000_generated_gmail_cache.sql
-- ============================================================================

-- =============================================================================
-- generated_gmail_cache — LENGKAP (claim + submit validasi + backfill)
-- Kompatibel: reg_gmail_stock / gmail_stock (deteksi kolom email)
-- Aman diulang. Paste SEMUA file ini di Supabase SQL Editor → Run and enable RLS
-- =============================================================================

-- 1) Tabel cache
create table if not exists public.generated_gmail_cache (
  email_norm     text primary key,
  email_raw      text not null,
  first_at       timestamptz not null default now(),
  last_at        timestamptz not null default now(),
  source         text not null default 'claim'
                 check (source in ('claim', 'submit', 'backfill', 'admin')),
  claimed_by     uuid,
  submitted      boolean not null default false,
  submission_id  text
);

create index if not exists generated_gmail_cache_submitted_idx
  on public.generated_gmail_cache (submitted);
create index if not exists generated_gmail_cache_claimed_by_idx
  on public.generated_gmail_cache (claimed_by)
  where claimed_by is not null;

alter table public.generated_gmail_cache enable row level security;
alter table public.generated_gmail_cache force row level security;

drop policy if exists deny_anon on public.generated_gmail_cache;
create policy deny_anon on public.generated_gmail_cache
  as restrictive for all to anon using (false) with check (false);

drop policy if exists generated_gmail_cache_select_own on public.generated_gmail_cache;
create policy generated_gmail_cache_select_own on public.generated_gmail_cache
  for select to authenticated
  using (claimed_by = auth.uid() or public.is_admin());

revoke all on public.generated_gmail_cache from anon;
revoke insert, update, delete, truncate, references, trigger
  on public.generated_gmail_cache from authenticated;
grant select on public.generated_gmail_cache to authenticated;

-- 2) Nama tabel stok aktif
create or replace function public.cg_stock_table_name()
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if to_regclass('public.reg_gmail_stock') is not null
     and exists (
       select 1 from information_schema.columns
        where table_schema = 'public' and table_name = 'reg_gmail_stock' and column_name = 'email'
     ) then
    return 'reg_gmail_stock';
  end if;
  if to_regclass('public.gmail_stock') is not null
     and exists (
       select 1 from information_schema.columns
        where table_schema = 'public' and table_name = 'gmail_stock' and column_name = 'email'
     ) then
    return 'gmail_stock';
  end if;
  return null;
end;
$$;

revoke all on function public.cg_stock_table_name() from public, anon, authenticated;

-- 3) Password room generate?
create or replace function public.is_generate_room_password(p_password text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    position(
      'generate' in lower(coalesce(
        (select data #>> array['passwordRooms', p_password]
           from public.app_settings where id = 'global'),
        ''
      ))
    ) > 0,
    false
  );
$$;

revoke all on function public.is_generate_room_password(text) from public, anon;
grant execute on function public.is_generate_room_password(text) to authenticated;

-- 4) Upsert cache
create or replace function public.upsert_generated_gmail_cache(
  p_email text,
  p_source text default 'claim',
  p_claimed_by uuid default null,
  p_submitted boolean default false,
  p_submission_id text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_raw text := lower(btrim(coalesce(p_email, '')));
  v_norm text;
begin
  if v_raw = '' or position('@' in v_raw) = 0 then return; end if;
  v_norm := public.normalize_gmail(v_raw);
  insert into public.generated_gmail_cache as c
    (email_norm, email_raw, first_at, last_at, source, claimed_by, submitted, submission_id)
  values (
    v_norm, v_raw, now(), now(),
    coalesce(nullif(p_source, ''), 'claim'),
    p_claimed_by,
    coalesce(p_submitted, false),
    p_submission_id
  )
  on conflict (email_norm) do update set
    email_raw = excluded.email_raw,
    last_at = now(),
    claimed_by = coalesce(excluded.claimed_by, c.claimed_by),
    submitted = c.submitted or excluded.submitted,
    submission_id = coalesce(excluded.submission_id, c.submission_id),
    source = case
      when c.source = 'backfill' and excluded.source <> 'backfill' then excluded.source
      else c.source
    end;
end;
$$;

revoke all on function public.upsert_generated_gmail_cache(text, text, uuid, boolean, text)
  from public, anon, authenticated;

-- 5) Claim stok (skip yang sudah di cache)
create or replace function public.cg_stock_claim(p_qty integer)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_qty integer := greatest(1, least(coalesce(p_qty, 10), 100));
  v_emails text[];
  em text;
  v_tbl text := public.cg_stock_table_name();
  v_sql text;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if exists (select 1 from public.profiles where id = v_uid and blocked) then
    raise exception 'Akun Anda diblokir!';
  end if;
  if public.cg_stock_cfg('generatorEnabled', 'true') = 'false' then
    raise exception 'Fitur Generate Gmail sedang dinonaktifkan sementara oleh Admin.';
  end if;
  if v_tbl is null then
    raise exception 'Tabel stok Gmail belum tersedia. Hubungi admin.';
  end if;
  perform public.cg_stock_release_own();

  v_sql := format($q$
    with picked as (
      select g.email
        from public.%I g
       where g.status = 'available'
         and not exists (
               select 1 from public.generated_gmail_cache c
                where c.email_norm = public.normalize_gmail(g.email)
             )
         and not exists (
               select 1 from public.submissions s
                where public.normalize_gmail(s.email) = public.normalize_gmail(g.email)
             )
       order by random()
       limit %s
         for update of g skip locked
    ), upd as (
      update public.%I g
         set status = 'claimed', claimed_by = $1, claimed_at = now(),
             check_status = null, checked_at = null
        from picked p
       where g.email = p.email
      returning g.email
    )
    select coalesce(array_agg(email), array[]::text[]) from upd
  $q$, v_tbl, v_qty, v_tbl);

  execute v_sql into v_emails using v_uid;

  if coalesce(array_length(v_emails, 1), 0) = 0 then
    raise exception 'Stok Gmail sedang habis atau semua sisa stok sudah pernah di-generate. Coba lagi nanti / minta admin isi stok baru.';
  end if;

  foreach em in array v_emails loop
    perform public.upsert_generated_gmail_cache(em, 'claim', v_uid, false, null);
  end loop;

  return to_jsonb(v_emails);
end;
$$;

revoke all on function public.cg_stock_claim(integer) from public, anon;
grant execute on function public.cg_stock_claim(integer) to authenticated;

-- 6) Mark submitted
create or replace function public.cg_stock_mark_submitted(p_emails text[])
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_n integer := 0;
  em text;
  v_tbl text := public.cg_stock_table_name();
  v_sql text;
begin
  if auth.uid() is null then return 0; end if;
  if v_tbl is not null then
    v_sql := format($q$
      update public.%I
         set status = 'submitted'
       where claimed_by = $1 and status in ('claimed', 'submitted')
         and public.normalize_gmail(email) in (
               select public.normalize_gmail(lower(btrim(e)))
                 from unnest(coalesce($2, array[]::text[])) e
             )
    $q$, v_tbl);
    execute v_sql using auth.uid(), p_emails;
    get diagnostics v_n = row_count;
  end if;

  foreach em in array coalesce(p_emails, array[]::text[]) loop
    perform public.upsert_generated_gmail_cache(em, 'submit', auth.uid(), true, null);
  end loop;

  return v_n;
end;
$$;

revoke all on function public.cg_stock_mark_submitted(text[]) from public, anon;
grant execute on function public.cg_stock_mark_submitted(text[]) to authenticated;

-- 7) Release own (cache = tidak kembali available)
create or replace function public.cg_stock_release_own()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_min integer := greatest(1, coalesce(nullif(public.cg_stock_cfg('stockReturnMinutes', '150'), '')::integer, 150));
  v_n integer := 0;
  v_tbl text := public.cg_stock_table_name();
  v_sql text;
begin
  if auth.uid() is null then return 0; end if;
  if v_tbl is null then return 0; end if;

  v_sql := format($q$
    insert into public.generated_gmail_cache (email_norm, email_raw, source, claimed_by)
    select public.normalize_gmail(email), lower(email), 'claim', claimed_by
      from public.%I
     where claimed_by = $1 and status = 'claimed'
    on conflict (email_norm) do update set
      last_at = now(),
      claimed_by = coalesce(excluded.claimed_by, public.generated_gmail_cache.claimed_by)
  $q$, v_tbl);
  execute v_sql using auth.uid();

  v_sql := format($q$
    update public.%I g
       set status = case
             when exists (
               select 1 from public.generated_gmail_cache c
                where c.email_norm = public.normalize_gmail(g.email)
             ) then 'submitted'
             else 'available'
           end,
           claimed_by = case
             when exists (
               select 1 from public.generated_gmail_cache c
                where c.email_norm = public.normalize_gmail(g.email)
             ) then g.claimed_by
             else null
           end,
           claimed_at = case
             when exists (
               select 1 from public.generated_gmail_cache c
                where c.email_norm = public.normalize_gmail(g.email)
             ) then g.claimed_at
             else null
           end,
           check_status = case
             when exists (
               select 1 from public.generated_gmail_cache c
                where c.email_norm = public.normalize_gmail(g.email)
             ) then coalesce(g.check_status, 'burned')
             else null
           end,
           checked_at = case
             when exists (
               select 1 from public.generated_gmail_cache c
                where c.email_norm = public.normalize_gmail(g.email)
             ) then coalesce(g.checked_at, now())
             else null
           end
     where g.claimed_by = $1
       and g.status = 'claimed'
       and g.check_status is distinct from 'live'
       and g.claimed_at <= now() - make_interval(mins => $2)
  $q$, v_tbl);
  execute v_sql using auth.uid(), v_min;
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

revoke all on function public.cg_stock_release_own() from public, anon;
grant execute on function public.cg_stock_release_own() to authenticated;

-- 8) submit_emails + validasi generate ketat
create or replace function public.submit_emails(
  p_type text, p_password text, p_emails text[],
  p_date_label text default '', p_offset integer default 0)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_admin boolean := public.is_admin();
  v_price integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_total integer := coalesce(array_length(p_emails, 1), 0);
  v_ok integer := 0;
  v_rej integer := 0;
  v_room_key text;
  v_settings jsonb;
  v_is_generate boolean := false;
  v_tbl text := public.cg_stock_table_name();
  v_sql text;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked and not v_admin then raise exception 'Akun Anda diblokir!'; end if;
  if p_type is null or p_type not in ('gmail', 'captcha') then raise exception 'Jenis setoran tidak valid.'; end if;
  if v_total > 5000 then raise exception 'Maksimal 5000 email per permintaan.'; end if;
  if not public.setting_not_false('communityOpen') then raise exception 'Komunitas sedang ditutup oleh admin.'; end if;

  select coalesce(data, '{}'::jsonb) into v_settings from public.app_settings where id = 'global';
  v_settings := coalesce(v_settings, '{}'::jsonb);

  v_room_key := nullif(btrim(coalesce(v_settings #>> array['passwordRooms', p_password], '')), '');
  if v_room_key is null then
    v_room_key := case when p_type = 'captcha' then 'captcha' else 'gmail' end;
  end if;

  v_is_generate := (p_type = 'gmail' and (
      lower(v_room_key) = 'generate'
      or (position('generate' in lower(v_room_key)) > 0 and position('gmail' in lower(v_room_key)) = 0)
      or (public.is_generate_room_password(p_password) and position('gmail' in lower(v_room_key)) = 0)
  ));

  if p_type = 'captcha' then
    if not public.setting_not_false('roomCaptchaOpen') then
      raise exception 'Room Captcha sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('captchaPrice', 1000);
  elsif v_is_generate then
    if not public.setting_not_false('roomGenerateOpen') then
      raise exception 'Room Generate sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('generatePrice', public.setting_num('gmailPrice', 1500));
  else
    if not public.setting_not_false('roomGmailOpen') then
      raise exception 'Room Good sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('gmailPrice', 1500);
  end if;

  if public.gmail_target_reached() then
    raise exception 'Target pengumpulan Gmail telah tercapai. Setoran ditutup otomatis.';
  end if;
  if not exists (select 1 from public.storage_passwords where label = p_password and is_open) then
    raise exception 'Label room tidak aktif atau sedang ditutup oleh admin.';
  end if;

  with raw as (
    select ord::integer as ord, lower(btrim(e)) as em
      from unnest(p_emails) with ordinality as t(e, ord)
     where btrim(e) <> ''
  ), c1 as (
    select ord, em,
           public.normalize_gmail(em) as norm,
           (em ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$') as valid,
           substring(em from '(@[^@]*)$') as dom,
           substring(em from '^(.*)@[^@]*$') as loc
      from raw
  ), c2 as (
    select ord, em, norm,
           case
             when not valid then 'skip'
             when dom in ('@comcast.net', '@yahoo.com', '@aol.com', '@att.net') then 'blocked'
             when dom in ('@gmail.com', '@googlemail.com') and position('.' in loc) > 0 then 'dot'
             when dom in ('@gmail.com', '@googlemail.com') and position('+' in loc) > 0 then 'plus'
             else 'clean'
           end as cls
      from c1
  ), c3 as (
    select *,
           row_number() over (partition by (cls = 'clean'), em   order by ord) as rn_exact,
           row_number() over (partition by (cls = 'clean'), norm order by ord) as rn_norm
      from c2
  ), d as (
    select ord, em, norm,
           case
             when cls = 'skip'    then 'skip'
             when cls = 'blocked' then 'rej:Domain email tidak diizinkan'
             when cls = 'dot'     then 'rej:Format dot-trick pada Gmail tidak diizinkan'
             when cls = 'plus'    then 'rej:Format plus-alias pada Gmail tidak diizinkan'
             when rn_exact > 1    then 'rej:Duplikat: email sama muncul lebih dari sekali di batch ini'
             when rn_norm > 1     then 'rej:Duplikat: email ekuivalen sudah ada di batch ini'
             when exists (select 1 from public.submissions s
                           where public.normalize_gmail(s.email) = c3.norm
                             and (v_admin or s.user_id = v_uid))
                                  then 'rej:Duplikat: email sudah pernah disetor sebelumnya'
             when v_is_generate and not exists (
                    select 1 from public.generated_gmail_cache c where c.email_norm = c3.norm
                  )
                                  then 'rej:Bukan hasil Generate: email ini belum pernah di-generate di website'
             when v_is_generate and exists (
                    select 1 from public.generated_gmail_cache c
                     where c.email_norm = c3.norm and c.submitted = true
                  )
                                  then 'rej:Email hasil Generate ini sudah pernah disetor'
             else 'ok'
           end as verdict
      from c3
  ), ins as (
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts)
    select p_type || '_' || v_now || '_' || substr(md5(gen_random_uuid()::text), 1, 7) || '_' || (p_offset + ord - 1),
           v_uid, v_prof.email, v_prof.username, em, p_type, p_password,
           case when verdict = 'ok' then v_price else 0 end,
           case when verdict = 'ok' then 'pending' else 'ditolak' end,
           case when verdict = 'ok' then null else substr(verdict, 5) end,
           left(coalesce(p_date_label, ''), 60),
           v_now + p_offset + ord - 1
      from d
     where verdict <> 'skip'
    returning id, email, status
  )
  select count(*) filter (where status = 'pending'), count(*) filter (where status = 'ditolak')
    into v_ok, v_rej from ins;

  if v_is_generate then
    if v_tbl is not null then
      v_sql := format($q$
        update public.%I g
           set status = 'submitted'
          from (select lower(btrim(e)) as em from unnest($2::text[]) e) x
         where public.normalize_gmail(g.email) = public.normalize_gmail(x.em)
           and g.claimed_by = $1
      $q$, v_tbl);
      execute v_sql using v_uid, p_emails;
    end if;

    insert into public.generated_gmail_cache as c
      (email_norm, email_raw, source, claimed_by, submitted, submission_id, first_at, last_at)
    select distinct on (public.normalize_gmail(s.email))
           public.normalize_gmail(s.email), lower(s.email), 'submit', v_uid, true, s.id, now(), now()
      from public.submissions s
     where s.user_id = v_uid
       and s.ts >= v_now
       and s.status = 'pending'
       and public.normalize_gmail(s.email) in (
             select public.normalize_gmail(lower(btrim(e))) from unnest(p_emails) e
           )
     order by public.normalize_gmail(s.email), s.ts desc nulls last
    on conflict (email_norm) do update set
      submitted = true,
      claimed_by = coalesce(c.claimed_by, excluded.claimed_by),
      submission_id = coalesce(excluded.submission_id, c.submission_id),
      last_at = now(),
      source = 'submit';
  end if;

  return jsonb_build_object(
    'total', v_total,
    'success', v_ok,
    'disable', v_rej,
    'unregistered', greatest(v_total - v_ok - v_rej, 0)
  );
end;
$$;

revoke all on function public.submit_emails(text, text, text[], text, integer) from public, anon;
grant execute on function public.submit_emails(text, text, text[], text, integer) to authenticated;

-- 9) Backfill (dedupe)
do $$
declare
  n1 integer := 0;
  n2 integer := 0;
  v_stock text;
  v_sql text;
begin
  v_stock := public.cg_stock_table_name();
  raise notice 'Using stock table: %', coalesce(v_stock, '(none)');

  if v_stock is not null then
    v_sql := format($q$
      insert into public.generated_gmail_cache (email_norm, email_raw, source, claimed_by, submitted)
      select distinct on (public.normalize_gmail(email))
             public.normalize_gmail(email),
             lower(email),
             'backfill',
             claimed_by,
             (status = 'submitted')
        from public.%I
       where status in ('claimed', 'submitted')
       order by public.normalize_gmail(email),
                case when status = 'submitted' then 0 else 1 end,
                claimed_by nulls last
      on conflict (email_norm) do update set
        submitted = public.generated_gmail_cache.submitted or excluded.submitted,
        claimed_by = coalesce(public.generated_gmail_cache.claimed_by, excluded.claimed_by),
        last_at = now()
    $q$, v_stock);
    execute v_sql;
    get diagnostics n1 = row_count;
  end if;

  insert into public.generated_gmail_cache (
    email_norm, email_raw, source, claimed_by, submitted, submission_id
  )
  select distinct on (public.normalize_gmail(s.email))
         public.normalize_gmail(s.email),
         lower(s.email),
         'backfill',
         s.user_id,
         true,
         s.id
    from public.submissions s
   where public.is_generate_room_password(coalesce(s.password_used, ''))
     and coalesce(s.email, '') <> ''
   order by public.normalize_gmail(s.email), s.ts desc nulls last
  on conflict (email_norm) do update set
    submitted = true,
    claimed_by = coalesce(public.generated_gmail_cache.claimed_by, excluded.claimed_by),
    submission_id = coalesce(excluded.submission_id, public.generated_gmail_cache.submission_id),
    last_at = now();
  get diagnostics n2 = row_count;

  raise notice 'backfill done: stock_rows=% submission_rows=% total_cache=%',
    n1, n2, (select count(*) from public.generated_gmail_cache);
end;
$$;

-- 10) Stats admin
create or replace function public.cg_generated_cache_stats()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.require_admin();
  return jsonb_build_object(
    'total', (select count(*) from public.generated_gmail_cache),
    'submitted', (select count(*) from public.generated_gmail_cache where submitted),
    'claimed_only', (select count(*) from public.generated_gmail_cache where not submitted),
    'stock_table', public.cg_stock_table_name()
  );
end;
$$;

revoke all on function public.cg_generated_cache_stats() from public, anon;
grant execute on function public.cg_generated_cache_stats() to authenticated;

-- ============================================================================
-- Migration: 20261120000000_admin_stock_reset.sql
-- ============================================================================

-- Reset seluruh stok Gmail terdaftar (Generate) ke 0.
-- Admin only. Wajib mengirim p_confirm = 'RESET' sebagai pengaman.
--
-- Yang dilakukan:
--  1) Hapus semua baris di reg_gmail_stock (tersedia, diambil user, sudah disetor).
--  2) Hapus entri generated_gmail_cache yang BELUM pernah disetor dan berasal dari stok,
--     supaya Gmail yang sama bisa ditambahkan dan diambil lagi nanti.
--     Entri yang sudah disetor (submitted = true) TETAP disimpan agar Gmail itu
--     tidak bisa disetor dua kali.
-- Data setoran member (tabel submissions) TIDAK ikut terhapus.

create or replace function public.cg_admin_stock_reset(p_confirm text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_deleted integer := 0;
  v_cache integer := 0;
begin
  perform public.require_admin();
  if coalesce(p_confirm, '') <> 'RESET' then
    raise exception 'Konfirmasi tidak valid. Ketik RESET untuk melanjutkan.';
  end if;

  delete from public.generated_gmail_cache c
   where c.submitted = false
     and c.email_norm in (select public.normalize_gmail(g.email) from public.reg_gmail_stock g);
  get diagnostics v_cache = row_count;

  delete from public.reg_gmail_stock where true; -- WHERE wajib: pengaman Supabase menolak DELETE tanpa WHERE
  get diagnostics v_deleted = row_count;

  return jsonb_build_object('deleted', v_deleted, 'cache_cleared', v_cache);
end $$;

revoke all on function public.cg_admin_stock_reset(text) from public, anon;
grant execute on function public.cg_admin_stock_reset(text) to authenticated;

-- ============================================================================
-- Migration: 20261125000000_withdrawal_methods_dana_gopay_seabank.sql
-- ============================================================================

-- Metode penarikan dibatasi menjadi: DANA, GoPay, SeaBank.
-- Metode lain (OVO, ShopeePay, Mandiri, BRI, BCA) dihapus dari validasi.
-- Idempotent. Jalankan manual di SQL Editor.
--
-- Catatan: constraint withdrawals_method_check TIDAK diubah, agar penarikan lama
-- yang sudah berstatus OVO/ShopeePay/Mandiri/BRI/BCA tetap bisa diproses admin
-- (approve/reject) tanpa error. Validasi untuk penarikan BARU dilakukan di
-- request_withdrawal di bawah.

create or replace function public.request_withdrawal(
  p_method text, p_destination text, p_amount bigint, p_date_label text default '', p_account_name text default '')
returns text language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_id text := 'wd_' || (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_bank boolean := p_method in ('SeaBank');
  v_dest text := regexp_replace(coalesce(p_destination, ''), '[\s-]', '', 'g');
  v_name text := regexp_replace(btrim(coalesce(p_account_name, '')), '\s+', ' ', 'g');
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid for update;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if not public.setting_not_false('withdrawOpen') then raise exception 'Penarikan sedang ditutup oleh admin.'; end if;
  if p_method is null or p_method not in ('DANA', 'GoPay', 'SeaBank') then
    raise exception 'Metode penarikan tidak valid. Pilih DANA, GoPay, atau SeaBank.';
  end if;
  -- E-wallet (DANA, GoPay): hanya angka, wajib diawali 08, 10-13 digit.
  -- SeaBank: hanya angka, 8-16 digit (rentang belum diverifikasi resmi).
  if v_dest !~ '^[0-9]+$' then raise exception 'Nomor hanya boleh angka.'; end if;
  if not v_bank and left(v_dest, 2) <> '08' then
    raise exception 'Nomor e-wallet wajib diawali 08.';
  end if;
  if char_length(v_dest) < (case when v_bank then 8 else 10 end)
     or char_length(v_dest) > (case when v_bank then 16 else 13 end) then
    raise exception '%', case when v_bank then 'Nomor rekening SeaBank harus 8-16 digit.' else 'Nomor e-wallet harus 10-13 digit, diawali 08.' end;
  end if;
  if v_bank and char_length(v_name) not between 3 and 60 then raise exception 'Nama pemilik rekening wajib diisi (3-60 karakter).'; end if;
  if p_amount is null or p_amount < 1000 then raise exception 'Minimal penarikan Rp1.000!'; end if;
  if p_amount > v_prof.balance then raise exception 'Saldo tidak mencukupi!'; end if;
  begin
    insert into public.withdrawals (id, user_id, user_email, username, destination, method, account_name, amount, status, date_label, ts)
    values (v_id, v_uid, v_prof.email, v_prof.username, v_dest, p_method, case when v_bank then v_name else '' end, p_amount, 'Diproses Admin', left(coalesce(p_date_label, ''), 60), v_now);
  exception when unique_violation then
    raise exception 'Penarikan ditolak: masih ada penarikan yang sedang diproses.';
  end;
  return v_id;
end $$;

revoke all on function public.request_withdrawal(text, text, bigint, text, text) from public, anon;
grant execute on function public.request_withdrawal(text, text, bigint, text, text) to authenticated;

-- ============================================================================
-- Migration: 20261125000001_submit_emails_room_intent.sql
-- ============================================================================

-- Setoran Generate salah dikenali sebagai room Good saat password-nya terpetakan ke Good
-- (pesan "Room Good sedang ditutup" dan validasi Generate terlewati).
-- Fix: klien mengirim p_room = 'generate'; fungsi memakai niat itu untuk validasi Generate.
-- Idempotent. Jalankan manual di SQL Editor. Badan fungsi identik dengan
-- 20261118020000_generated_gmail_cache.sql kecuali tiga perubahan di atas.

drop function if exists public.submit_emails(text, text, text[], text, integer);

create or replace function public.submit_emails(
  p_type text, p_password text, p_emails text[],
  p_date_label text default '', p_offset integer default 0, p_room text default '')
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_admin boolean := public.is_admin();
  v_price integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_total integer := coalesce(array_length(p_emails, 1), 0);
  v_ok integer := 0;
  v_rej integer := 0;
  v_room_key text;
  v_settings jsonb;
  v_is_generate boolean := false;
  v_tbl text := public.cg_stock_table_name();
  v_sql text;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked and not v_admin then raise exception 'Akun Anda diblokir!'; end if;
  if p_type is null or p_type not in ('gmail', 'captcha') then raise exception 'Jenis setoran tidak valid.'; end if;
  if v_total > 5000 then raise exception 'Maksimal 5000 email per permintaan.'; end if;
  if not public.setting_not_false('communityOpen') then raise exception 'Komunitas sedang ditutup oleh admin.'; end if;

  select coalesce(data, '{}'::jsonb) into v_settings from public.app_settings where id = 'global';
  v_settings := coalesce(v_settings, '{}'::jsonb);

  v_room_key := nullif(btrim(coalesce(v_settings #>> array['passwordRooms', p_password], '')), '');
  if v_room_key is null then
    v_room_key := case when p_type = 'captcha' then 'captcha' else 'gmail' end;
  end if;

  -- Niat room dari klien (p_room='generate') dipakai juga, sehingga setoran Generate
  -- selalu divalidasi sebagai Generate meskipun password-nya terpetakan ke room Good.
  v_is_generate := (p_type = 'gmail' and (
      lower(btrim(coalesce(p_room, ''))) = 'generate'
      or lower(v_room_key) = 'generate'
      or (position('generate' in lower(v_room_key)) > 0 and position('gmail' in lower(v_room_key)) = 0)
      or (public.is_generate_room_password(p_password) and position('gmail' in lower(v_room_key)) = 0)
  ));

  if p_type = 'captcha' then
    if not public.setting_not_false('roomCaptchaOpen') then
      raise exception 'Room Captcha sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('captchaPrice', 1000);
  elsif v_is_generate then
    if not public.setting_not_false('roomGenerateOpen') then
      raise exception 'Room Generate sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('generatePrice', public.setting_num('gmailPrice', 1500));
  else
    if not public.setting_not_false('roomGmailOpen') then
      raise exception 'Room Good sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('gmailPrice', 1500);
  end if;

  if public.gmail_target_reached() then
    raise exception 'Target pengumpulan Gmail telah tercapai. Setoran ditutup otomatis.';
  end if;
  if not exists (select 1 from public.storage_passwords where label = p_password and is_open) then
    raise exception 'Label room tidak aktif atau sedang ditutup oleh admin.';
  end if;

  with raw as (
    select ord::integer as ord, lower(btrim(e)) as em
      from unnest(p_emails) with ordinality as t(e, ord)
     where btrim(e) <> ''
  ), c1 as (
    select ord, em,
           public.normalize_gmail(em) as norm,
           (em ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$') as valid,
           substring(em from '(@[^@]*)$') as dom,
           substring(em from '^(.*)@[^@]*$') as loc
      from raw
  ), c2 as (
    select ord, em, norm,
           case
             when not valid then 'skip'
             when dom in ('@comcast.net', '@yahoo.com', '@aol.com', '@att.net') then 'blocked'
             when dom in ('@gmail.com', '@googlemail.com') and position('.' in loc) > 0 then 'dot'
             when dom in ('@gmail.com', '@googlemail.com') and position('+' in loc) > 0 then 'plus'
             else 'clean'
           end as cls
      from c1
  ), c3 as (
    select *,
           row_number() over (partition by (cls = 'clean'), em   order by ord) as rn_exact,
           row_number() over (partition by (cls = 'clean'), norm order by ord) as rn_norm
      from c2
  ), d as (
    select ord, em, norm,
           case
             when cls = 'skip'    then 'skip'
             when cls = 'blocked' then 'rej:Domain email tidak diizinkan'
             when cls = 'dot'     then 'rej:Format dot-trick pada Gmail tidak diizinkan'
             when cls = 'plus'    then 'rej:Format plus-alias pada Gmail tidak diizinkan'
             when rn_exact > 1    then 'rej:Duplikat: email sama muncul lebih dari sekali di batch ini'
             when rn_norm > 1     then 'rej:Duplikat: email ekuivalen sudah ada di batch ini'
             when exists (select 1 from public.submissions s
                           where public.normalize_gmail(s.email) = c3.norm
                             and (v_admin or s.user_id = v_uid))
                                  then 'rej:Duplikat: email sudah pernah disetor sebelumnya'
             when v_is_generate and not exists (
                    select 1 from public.generated_gmail_cache c where c.email_norm = c3.norm
                  )
                                  then 'rej:Bukan hasil Generate: email ini belum pernah di-generate di website'
             when v_is_generate and exists (
                    select 1 from public.generated_gmail_cache c
                     where c.email_norm = c3.norm and c.submitted = true
                  )
                                  then 'rej:Email hasil Generate ini sudah pernah disetor'
             else 'ok'
           end as verdict
      from c3
  ), ins as (
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts)
    select p_type || '_' || v_now || '_' || substr(md5(gen_random_uuid()::text), 1, 7) || '_' || (p_offset + ord - 1),
           v_uid, v_prof.email, v_prof.username, em, p_type, p_password,
           case when verdict = 'ok' then v_price else 0 end,
           case when verdict = 'ok' then 'pending' else 'ditolak' end,
           case when verdict = 'ok' then null else substr(verdict, 5) end,
           left(coalesce(p_date_label, ''), 60),
           v_now + p_offset + ord - 1
      from d
     where verdict <> 'skip'
    returning id, email, status
  )
  select count(*) filter (where status = 'pending'), count(*) filter (where status = 'ditolak')
    into v_ok, v_rej from ins;

  if v_is_generate then
    if v_tbl is not null then
      v_sql := format($q$
        update public.%I g
           set status = 'submitted'
          from (select lower(btrim(e)) as em from unnest($2::text[]) e) x
         where public.normalize_gmail(g.email) = public.normalize_gmail(x.em)
           and g.claimed_by = $1
      $q$, v_tbl);
      execute v_sql using v_uid, p_emails;
    end if;

    insert into public.generated_gmail_cache as c
      (email_norm, email_raw, source, claimed_by, submitted, submission_id, first_at, last_at)
    select distinct on (public.normalize_gmail(s.email))
           public.normalize_gmail(s.email), lower(s.email), 'submit', v_uid, true, s.id, now(), now()
      from public.submissions s
     where s.user_id = v_uid
       and s.ts >= v_now
       and s.status = 'pending'
       and public.normalize_gmail(s.email) in (
             select public.normalize_gmail(lower(btrim(e))) from unnest(p_emails) e
           )
     order by public.normalize_gmail(s.email), s.ts desc nulls last
    on conflict (email_norm) do update set
      submitted = true,
      claimed_by = coalesce(c.claimed_by, excluded.claimed_by),
      submission_id = coalesce(excluded.submission_id, c.submission_id),
      last_at = now(),
      source = 'submit';
  end if;

  return jsonb_build_object(
    'total', v_total,
    'success', v_ok,
    'disable', v_rej,
    'unregistered', greatest(v_total - v_ok - v_rej, 0)
  );
end;
$$;

revoke all on function public.submit_emails(text, text, text[], text, integer, text) from public, anon;
grant execute on function public.submit_emails(text, text, text[], text, integer, text) to authenticated;

-- ============================================================================
-- Migration: 20261127000000_kejar_bonus_room.sql
-- ============================================================================

-- Catatan repo: literal format Gmail memakai "trex" (nama tetap produk); database production tidak diubah oleh file ini.
-- Room Kejar Bonus (tambahan, tidak mengubah tabel/fungsi lama). Idempotent.
-- Jalankan manual di SQL Editor Supabase SETELAH migrasi 20261125000001 dan 20261125000000.
--
-- Aturan:
--  * Setiap member punya target setoran diterima (default otomatis dari pengaturan admin).
--    Target bersifat per-member: progres hanya dihitung dari setoran kejar milik member itu.
--  * Setoran kejar wajib format <8 huruf><4 huruf><4 huruf>trex<4 angka>@gmail.com (24 karakter sebelum @).
--  * Bonus = persen (default 10%) dari total nilai setoran kejar yang berstatus diterima/selesai,
--    dan hanya bisa diklaim sekali oleh member yang sudah mencapai target.

alter table public.submissions add column if not exists kejar boolean not null default false;
create index if not exists submissions_kejar_user_idx on public.submissions (user_id) where kejar;

create table if not exists public.kejar_targets (
  user_id    uuid primary key references public.profiles(id) on delete cascade,
  target     integer not null check (target > 0),
  updated_at timestamptz not null default now()
);

create table if not exists public.kejar_bonus_claims (
  user_id     uuid primary key references public.profiles(id) on delete cascade,
  base_amount bigint not null,
  bonus_pct   integer not null,
  amount      bigint not null,
  claimed_at  timestamptz not null default now()
);

-- Akses hanya lewat fungsi security definer di bawah.
alter table public.kejar_targets enable row level security;
alter table public.kejar_bonus_claims enable row level security;
revoke all on public.kejar_targets from anon, authenticated;
revoke all on public.kejar_bonus_claims from anon, authenticated;

-- Baca satu nilai integer dari app_settings('global'); fallback jika kosong / bukan angka.
create or replace function public.kejar_setting_int(p_key text, p_default integer)
returns integer language sql stable security definer set search_path = public
as $$
  select coalesce(
    (select case when (data ->> p_key) ~ '^[0-9]{1,9}$' then (data ->> p_key)::integer end
       from public.app_settings where id = 'global'),
    p_default);
$$;

create or replace function public.kejar_config()
returns jsonb language sql stable security definer set search_path = public
as $$
  select jsonb_build_object(
    'target',   greatest(1, public.kejar_setting_int('kejarTarget', 100)),
    'price',    greatest(0, public.kejar_setting_int('kejarPrice', public.kejar_setting_int('gmailPrice', 1500))),
    'bonusPct', least(100, greatest(0, public.kejar_setting_int('kejarBonusPct', 10))),
    'open',     coalesce((select case when (data ->> 'kejarOpen') in ('true','false') then (data ->> 'kejarOpen')::boolean end
                            from public.app_settings where id = 'global'), true));
$$;

-- Status kejar milik user yang sedang login.
create or replace function public.kejar_my_status()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_cfg jsonb := public.kejar_config();
  v_custom integer;
  v_target integer;
  v_acc integer;
  v_base bigint;
  v_claimed boolean;
  v_claim_amt bigint;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select t.target into v_custom from public.kejar_targets t where t.user_id = v_uid;
  v_target := coalesce(v_custom, (v_cfg ->> 'target')::integer);
  select count(*), coalesce(sum(s.price), 0) into v_acc, v_base
    from public.submissions s
   where s.user_id = v_uid and s.kejar and s.status in ('diterima', 'selesai');
  select true, c.amount into v_claimed, v_claim_amt from public.kejar_bonus_claims c where c.user_id = v_uid;
  return jsonb_build_object(
    'target', v_target,
    'accepted', v_acc,
    'baseAmount', v_base,
    'bonusPct', (v_cfg ->> 'bonusPct')::integer,
    'bonusEstimate', floor(v_base * (v_cfg ->> 'bonusPct')::integer / 100.0)::bigint,
    'reached', v_acc >= v_target,
    'claimed', coalesce(v_claimed, false),
    'claimedAmount', coalesce(v_claim_amt, 0),
    'open', (v_cfg ->> 'open')::boolean,
    'price', (v_cfg ->> 'price')::integer);
end $$;

-- Setor Gmail kejar (hanya yang sudah lolos cek live di klien; server tetap memvalidasi format & duplikat).
create or replace function public.submit_kejar_emails(p_emails text[], p_date_label text default '')
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_cfg jsonb := public.kejar_config();
  v_price integer := (v_cfg ->> 'price')::integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_ins integer := 0;
  v_skip text[] := '{}';
  v_em text;
  v_ord integer := 0;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if not (v_cfg ->> 'open')::boolean then raise exception 'Room Kejar Bonus sedang ditutup oleh admin.'; end if;
  if p_emails is null or cardinality(p_emails) = 0 then raise exception 'Tidak ada Gmail untuk disetor.'; end if;
  if cardinality(p_emails) > 200 then raise exception 'Maksimal 200 Gmail per setoran.'; end if;

  foreach v_em in array p_emails loop
    v_ord := v_ord + 1;
    v_em := lower(btrim(coalesce(v_em, '')));
    if v_em !~ '^[a-z]{16}trex[0-9]{4}@gmail\.com$' then
      v_skip := array_append(v_skip, v_em || ' (format tidak valid)');
      continue;
    end if;
    if exists (select 1 from public.submissions s where lower(s.email) = v_em) then
      v_skip := array_append(v_skip, v_em || ' (sudah pernah disetor)');
      continue;
    end if;
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts, kejar)
    values
      ('kejar_' || v_now || '_' || v_ord || '_' || substr(md5(gen_random_uuid()::text), 1, 7),
       v_uid, v_prof.email, v_prof.username, v_em, 'gmail', '', v_price, 'pending', null,
       left(coalesce(p_date_label, ''), 60), v_now + v_ord, true);
    v_ins := v_ins + 1;
  end loop;
  return jsonb_build_object('inserted', v_ins, 'skipped', to_jsonb(v_skip));
end $$;

-- Klaim bonus: sekali per member, hanya jika target tercapai.
create or replace function public.kejar_claim_bonus()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_cfg jsonb := public.kejar_config();
  v_custom integer;
  v_target integer;
  v_acc integer;
  v_base bigint;
  v_pct integer := (v_cfg ->> 'bonusPct')::integer;
  v_amt bigint;
  v_bal bigint;
  v_email text;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if exists (select 1 from public.kejar_bonus_claims c where c.user_id = v_uid) then
    raise exception 'Bonus Kejar Bonus sudah pernah diklaim.';
  end if;
  select t.target into v_custom from public.kejar_targets t where t.user_id = v_uid;
  v_target := coalesce(v_custom, (v_cfg ->> 'target')::integer);
  select count(*), coalesce(sum(s.price), 0) into v_acc, v_base
    from public.submissions s
   where s.user_id = v_uid and s.kejar and s.status in ('diterima', 'selesai');
  if v_acc < v_target then
    raise exception 'Target belum tercapai (% dari %).', v_acc, v_target;
  end if;
  v_amt := floor(v_base * v_pct / 100.0)::bigint;
  if v_amt <= 0 then raise exception 'Bonus nol: belum ada nilai setoran Kejar yang diterima.'; end if;
  update public.profiles set balance = balance + v_amt, updated_at = now()
   where id = v_uid
  returning balance, email into v_bal, v_email;
  insert into public.balance_ledger (user_id, user_email, kind, amount, balance_after, note)
  values (v_uid, v_email, 'adjustment', v_amt, v_bal, 'Bonus Kejar Bonus ' || v_pct || '%');
  insert into public.kejar_bonus_claims (user_id, base_amount, bonus_pct, amount)
  values (v_uid, v_base, v_pct, v_amt);
  return jsonb_build_object('amount', v_amt, 'balance', v_bal);
end $$;

-- ADMIN: ringkasan konfigurasi + daftar member yang punya setoran/target/klaim kejar.
create or replace function public.admin_kejar_overview()
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  return jsonb_build_object(
    'config', public.kejar_config(),
    'users', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.accepted desc, x.email)
        from (
          select p.id as user_id, p.email, p.username,
                 coalesce(t.target, (public.kejar_config() ->> 'target')::integer) as target,
                 (t.user_id is not null) as custom_target,
                 coalesce(a.cnt, 0) as accepted,
                 coalesce(a.base, 0) as base,
                 (c.user_id is not null) as claimed
            from public.profiles p
            left join public.kejar_targets t on t.user_id = p.id
            left join (
              select s.user_id, count(*) as cnt, sum(s.price) as base
                from public.submissions s
               where s.kejar and s.status in ('diterima', 'selesai')
               group by s.user_id
            ) a on a.user_id = p.id
            left join public.kejar_bonus_claims c on c.user_id = p.id
           where t.user_id is not null
              or a.user_id is not null
              or exists (select 1 from public.submissions s2 where s2.user_id = p.id and s2.kejar)
        ) x
    ), '[]'::jsonb));
end $$;

-- ADMIN: simpan pengaturan room kejar (target default, harga, persen bonus, buka/tutup).
create or replace function public.admin_set_kejar_config(p_target integer, p_price integer, p_bonus_pct integer, p_open boolean)
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  if p_target is null or p_target < 1 then raise exception 'Target default harus lebih dari 0.'; end if;
  if p_price is null or p_price < 0 then raise exception 'Harga tidak boleh negatif.'; end if;
  if p_bonus_pct is null or p_bonus_pct < 0 or p_bonus_pct > 100 then raise exception 'Persen bonus harus 0–100.'; end if;
  update public.app_settings
     set data = data || jsonb_build_object(
           'kejarTarget', p_target,
           'kejarPrice', p_price,
           'kejarBonusPct', p_bonus_pct,
           'kejarOpen', coalesce(p_open, true)),
         updated_at = now()
   where id = 'global';
  return public.kejar_config();
end $$;

-- ADMIN: target khusus untuk satu member (hanya berlaku untuk member itu).
create or replace function public.admin_set_kejar_target(p_user uuid, p_target integer)
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  if p_target is null or p_target < 1 then raise exception 'Target harus lebih dari 0.'; end if;
  insert into public.kejar_targets (user_id, target) values (p_user, p_target)
  on conflict (user_id) do update set target = excluded.target, updated_at = now();
  return jsonb_build_object('user_id', p_user, 'target', p_target);
end $$;

revoke all on function public.kejar_setting_int(text, integer) from public, anon, authenticated;
revoke all on function public.kejar_config() from public, anon, authenticated;
revoke all on function public.kejar_my_status() from public, anon;
revoke all on function public.submit_kejar_emails(text[], text) from public, anon;
revoke all on function public.kejar_claim_bonus() from public, anon;
revoke all on function public.admin_kejar_overview() from public, anon;
revoke all on function public.admin_set_kejar_config(integer, integer, integer, boolean) from public, anon;
revoke all on function public.admin_set_kejar_target(uuid, integer) from public, anon;
grant execute on function public.kejar_my_status() to authenticated;
grant execute on function public.submit_kejar_emails(text[], text) to authenticated;
grant execute on function public.kejar_claim_bonus() to authenticated;
grant execute on function public.admin_kejar_overview() to authenticated;
grant execute on function public.admin_set_kejar_config(integer, integer, integer, boolean) to authenticated;
grant execute on function public.admin_set_kejar_target(uuid, integer) to authenticated;

-- ============================================================================
-- Migration: 20261128000000_kejar_password_window.sql
-- ============================================================================

-- Room Kejar Bonus: password room & masa berlaku (maks 2 hari) bisa diatur admin; target khusus per email.
-- Idempotent. Jalankan manual di SQL Editor Supabase SETELAH 20261127000000_kejar_bonus_room.sql.
--
-- Tidak mengubah tabel, RLS, atau fungsi setoran selain kejar_config & kejar_my_status
-- (submit_kejar_emails memakai kejar_config, jadi masa berlaku ikut berlaku di sana).

-- Konfigurasi publik room kejar: + password, + batas waktu (endsAt).
-- 'open' = dibuka admin DAN belum melewati masa berlaku.
create or replace function public.kejar_config()
returns jsonb language sql stable security definer set search_path = public
as $$
  select jsonb_build_object(
    'target',   greatest(1, public.kejar_setting_int('kejarTarget', 100)),
    'price',    greatest(0, public.kejar_setting_int('kejarPrice', public.kejar_setting_int('gmailPrice', 1500))),
    'bonusPct', least(100, greatest(0, public.kejar_setting_int('kejarBonusPct', 10))),
    'password', coalesce((select data ->> 'kejarPassword' from public.app_settings where id = 'global'), ''),
    'endsAt',   (select data ->> 'kejarEndsAt' from public.app_settings where id = 'global'),
    'open',     coalesce((select case when (data ->> 'kejarOpen') in ('true','false') then (data ->> 'kejarOpen')::boolean end
                            from public.app_settings where id = 'global'), true)
                and coalesce((select case when nullif(data ->> 'kejarEndsAt', '') is not null
                                          then (data ->> 'kejarEndsAt')::timestamptz > now() end
                            from public.app_settings where id = 'global'), true));
$$;

-- Status member: sekarang juga membawa password dan endsAt untuk ditampilkan di room.
create or replace function public.kejar_my_status()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_cfg jsonb := public.kejar_config();
  v_custom integer;
  v_target integer;
  v_acc integer;
  v_base bigint;
  v_claimed boolean;
  v_claim_amt bigint;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select t.target into v_custom from public.kejar_targets t where t.user_id = v_uid;
  v_target := coalesce(v_custom, (v_cfg ->> 'target')::integer);
  select count(*), coalesce(sum(s.price), 0) into v_acc, v_base
    from public.submissions s
   where s.user_id = v_uid and s.kejar and s.status in ('diterima', 'selesai');
  select true, c.amount into v_claimed, v_claim_amt from public.kejar_bonus_claims c where c.user_id = v_uid;
  return jsonb_build_object(
    'target', v_target,
    'accepted', v_acc,
    'baseAmount', v_base,
    'bonusPct', (v_cfg ->> 'bonusPct')::integer,
    'bonusEstimate', floor(v_base * (v_cfg ->> 'bonusPct')::integer / 100.0)::bigint,
    'reached', v_acc >= v_target,
    'claimed', coalesce(v_claimed, false),
    'claimedAmount', coalesce(v_claim_amt, 0),
    'open', (v_cfg ->> 'open')::boolean,
    'price', (v_cfg ->> 'price')::integer,
    'password', coalesce(v_cfg ->> 'password', ''),
    'endsAt', v_cfg ->> 'endsAt');
end $$;

-- ADMIN: atur password room Kejar Bonus (kosongkan untuk menghapus).
create or replace function public.admin_set_kejar_password(p_password text)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_pw text := btrim(coalesce(p_password, ''));
begin
  perform public.require_admin();
  if length(v_pw) > 64 then raise exception 'Password maksimal 64 karakter.'; end if;
  update public.app_settings
     set data = data || jsonb_build_object('kejarPassword', v_pw),
         updated_at = now()
   where id = 'global';
  return public.kejar_config();
end $$;

-- ADMIN: buka room kejar untuk 1–2 hari dari sekarang. Setelah itu room otomatis tutup.
create or replace function public.admin_set_kejar_window(p_days integer)
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  if p_days is null or p_days < 1 or p_days > 2 then
    raise exception 'Masa berlaku room Kejar Bonus hanya 1 sampai 2 hari.';
  end if;
  update public.app_settings
     set data = data || jsonb_build_object(
           'kejarEndsAt', to_char((now() + make_interval(days => p_days)) at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
           'kejarOpen', true),
         updated_at = now()
   where id = 'global';
  return public.kejar_config();
end $$;

-- ADMIN: target khusus untuk satu member berdasarkan email (member boleh belum punya setoran kejar).
create or replace function public.admin_set_kejar_target_by_email(p_email text, p_target integer)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid;
begin
  perform public.require_admin();
  select p.id into v_uid from public.profiles p
   where lower(p.email) = lower(btrim(coalesce(p_email, '')))
   limit 1;
  if v_uid is null then raise exception 'Member dengan email tersebut tidak ditemukan.'; end if;
  return public.admin_set_kejar_target(v_uid, p_target);
end $$;

revoke all on function public.kejar_config() from public, anon, authenticated;
revoke all on function public.kejar_my_status() from public, anon;
revoke all on function public.admin_set_kejar_password(text) from public, anon;
revoke all on function public.admin_set_kejar_window(integer) from public, anon;
revoke all on function public.admin_set_kejar_target_by_email(text, integer) from public, anon;
grant execute on function public.kejar_my_status() to authenticated;
grant execute on function public.admin_set_kejar_password(text) to authenticated;
grant execute on function public.admin_set_kejar_window(integer) to authenticated;
grant execute on function public.admin_set_kejar_target_by_email(text, integer) to authenticated;

-- ============================================================================
-- Migration: 20261129000000_kejar_claim_deadline.sql
-- ============================================================================

-- Batas target Kejar Bonus 2 hari: bonus tidak bisa diklaim setelah masa berlaku (endsAt) habis.
-- Idempotent. Jalankan manual di SQL Editor SETELAH 20261128000000_kejar_password_window.sql.
-- Hanya mengubah kejar_claim_bonus; tabel, RLS, dan fungsi lain tidak berubah.

create or replace function public.kejar_claim_bonus()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_cfg jsonb := public.kejar_config();
  v_custom integer;
  v_target integer;
  v_acc integer;
  v_base bigint;
  v_pct integer := (v_cfg ->> 'bonusPct')::integer;
  v_amt bigint;
  v_bal bigint;
  v_email text;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if exists (select 1 from public.kejar_bonus_claims c where c.user_id = v_uid) then
    raise exception 'Bonus Kejar Bonus sudah pernah diklaim.';
  end if;
  if nullif(v_cfg ->> 'endsAt', '') is not null and now() > (v_cfg ->> 'endsAt')::timestamptz then
    raise exception 'Batas target 2 hari sudah habis. Bonus tidak bisa diklaim lagi.';
  end if;
  select t.target into v_custom from public.kejar_targets t where t.user_id = v_uid;
  v_target := coalesce(v_custom, (v_cfg ->> 'target')::integer);
  select count(*), coalesce(sum(s.price), 0) into v_acc, v_base
    from public.submissions s
   where s.user_id = v_uid and s.kejar and s.status in ('diterima', 'selesai');
  if v_acc < v_target then
    raise exception 'Target belum tercapai (% dari %).', v_acc, v_target;
  end if;
  v_amt := floor(v_base * v_pct / 100.0)::bigint;
  if v_amt <= 0 then raise exception 'Bonus nol: belum ada nilai setoran Kejar yang diterima.'; end if;
  update public.profiles set balance = balance + v_amt, updated_at = now()
   where id = v_uid
  returning balance, email into v_bal, v_email;
  insert into public.balance_ledger (user_id, user_email, kind, amount, balance_after, note)
  values (v_uid, v_email, 'adjustment', v_amt, v_bal, 'Bonus Kejar Bonus ' || v_pct || '%');
  insert into public.kejar_bonus_claims (user_id, base_amount, bonus_pct, amount)
  values (v_uid, v_base, v_pct, v_amt);
  return jsonb_build_object('amount', v_amt, 'balance', v_bal);
end $$;

revoke all on function public.kejar_claim_bonus() from public, anon;
grant execute on function public.kejar_claim_bonus() to authenticated;

-- ============================================================================
-- Migration: 20261130000000_kejar_cycle_reset.sql
-- ============================================================================

-- Room Kejar Bonus selalu aktif. Target (default 100 Gmail) punya siklus 2 hari:
-- setelah 2 hari, progres dan klaim bonus di-reset otomatis ke 0 untuk siklus baru.
-- Idempotent. Jalankan manual di SQL Editor SETELAH 20261129000000_kejar_claim_deadline.sql.
--
-- Mengubah: kejar_cycle (baru), kejar_config, kejar_my_status, kejar_claim_bonus,
-- admin_kejar_overview, admin_set_kejar_window, dan kunci kejar_bonus_claims (user_id + cycle_key).
-- RLS dan tabel lain tidak berubah.

-- 1) Klaim bonus sekarang dihitung per siklus. Klaim lama dianggap siklus 0.
alter table public.kejar_bonus_claims add column if not exists cycle_key bigint not null default 0;
alter table public.kejar_bonus_claims drop constraint if exists kejar_bonus_claims_pkey;
alter table public.kejar_bonus_claims add constraint kejar_bonus_claims_pkey primary key (user_id, cycle_key);

-- 2) Siklus aktif: mulai dari kejarCycleStartAt, berulang setiap 2 hari. Tanpa anchor = tanpa reset.
create or replace function public.kejar_cycle()
returns jsonb language plpgsql stable security definer set search_path = public
as $$
declare
  v_anchor timestamptz;
  v_start timestamptz;
begin
  select nullif(data ->> 'kejarCycleStartAt', '')::timestamptz into v_anchor
    from public.app_settings where id = 'global';
  if v_anchor is null then
    return jsonb_build_object('start', null, 'end', null, 'key', 0);
  end if;
  v_start := v_anchor + (greatest(0, floor(extract(epoch from (now() - v_anchor)) / 172800))::int) * interval '2 days';
  return jsonb_build_object(
    'start', v_start,
    'end', v_start + interval '2 days',
    'key', floor(extract(epoch from v_start))::bigint);
end $$;

-- 3) Konfigurasi publik. 'open' hanya mengikuti saklar admin (room selalu aktif).
-- 'endsAt' = akhir siklus berjalan (batas target).
create or replace function public.kejar_config()
returns jsonb language plpgsql stable security definer set search_path = public
as $$
declare
  v_cyc jsonb := public.kejar_cycle();
begin
  return jsonb_build_object(
    'target',     greatest(1, public.kejar_setting_int('kejarTarget', 100)),
    'price',      greatest(0, public.kejar_setting_int('kejarPrice', public.kejar_setting_int('gmailPrice', 1500))),
    'bonusPct',   least(100, greatest(0, public.kejar_setting_int('kejarBonusPct', 10))),
    'password',   coalesce((select data ->> 'kejarPassword' from public.app_settings where id = 'global'), ''),
    'cycleStart', v_cyc ->> 'start',
    'endsAt',     v_cyc ->> 'end',
    'cycleKey',   (v_cyc ->> 'key')::bigint,
    'open',       coalesce((select case when (data ->> 'kejarOpen') in ('true','false') then (data ->> 'kejarOpen')::boolean end
                            from public.app_settings where id = 'global'), true));
end $$;

-- 4) Status member: progres & klaim dihitung di siklus berjalan.
create or replace function public.kejar_my_status()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_cfg jsonb := public.kejar_config();
  v_start_ms bigint := case when v_cfg ->> 'cycleStart' is null then 0
                            else (extract(epoch from (v_cfg ->> 'cycleStart')::timestamptz) * 1000)::bigint end;
  v_custom integer;
  v_target integer;
  v_acc integer;
  v_base bigint;
  v_claimed boolean;
  v_claim_amt bigint;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select t.target into v_custom from public.kejar_targets t where t.user_id = v_uid;
  v_target := coalesce(v_custom, (v_cfg ->> 'target')::integer);
  select count(*), coalesce(sum(s.price), 0) into v_acc, v_base
    from public.submissions s
   where s.user_id = v_uid and s.kejar and s.status in ('diterima', 'selesai') and s.ts >= v_start_ms;
  select true, c.amount into v_claimed, v_claim_amt from public.kejar_bonus_claims c
   where c.user_id = v_uid and c.cycle_key = (v_cfg ->> 'cycleKey')::bigint;
  return jsonb_build_object(
    'target', v_target,
    'accepted', v_acc,
    'baseAmount', v_base,
    'bonusPct', (v_cfg ->> 'bonusPct')::integer,
    'bonusEstimate', floor(v_base * (v_cfg ->> 'bonusPct')::integer / 100.0)::bigint,
    'reached', v_acc >= v_target,
    'claimed', coalesce(v_claimed, false),
    'claimedAmount', coalesce(v_claim_amt, 0),
    'open', (v_cfg ->> 'open')::boolean,
    'price', (v_cfg ->> 'price')::integer,
    'password', coalesce(v_cfg ->> 'password', ''),
    'cycleStart', v_cfg ->> 'cycleStart',
    'endsAt', v_cfg ->> 'endsAt');
end $$;

-- 5) Klaim bonus: dihitung di siklus berjalan, satu kali per siklus.
create or replace function public.kejar_claim_bonus()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_cfg jsonb := public.kejar_config();
  v_start_ms bigint := case when v_cfg ->> 'cycleStart' is null then 0
                            else (extract(epoch from (v_cfg ->> 'cycleStart')::timestamptz) * 1000)::bigint end;
  v_key bigint := (v_cfg ->> 'cycleKey')::bigint;
  v_custom integer;
  v_target integer;
  v_acc integer;
  v_base bigint;
  v_pct integer := (v_cfg ->> 'bonusPct')::integer;
  v_amt bigint;
  v_bal bigint;
  v_email text;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if exists (select 1 from public.kejar_bonus_claims c where c.user_id = v_uid and c.cycle_key = v_key) then
    raise exception 'Bonus siklus ini sudah pernah diklaim.';
  end if;
  select t.target into v_custom from public.kejar_targets t where t.user_id = v_uid;
  v_target := coalesce(v_custom, (v_cfg ->> 'target')::integer);
  select count(*), coalesce(sum(s.price), 0) into v_acc, v_base
    from public.submissions s
   where s.user_id = v_uid and s.kejar and s.status in ('diterima', 'selesai') and s.ts >= v_start_ms;
  if v_acc < v_target then
    raise exception 'Target belum tercapai (% dari %).', v_acc, v_target;
  end if;
  v_amt := floor(v_base * v_pct / 100.0)::bigint;
  if v_amt <= 0 then raise exception 'Bonus nol: belum ada nilai setoran Kejar yang diterima.'; end if;
  update public.profiles set balance = balance + v_amt, updated_at = now()
   where id = v_uid
  returning balance, email into v_bal, v_email;
  insert into public.balance_ledger (user_id, user_email, kind, amount, balance_after, note)
  values (v_uid, v_email, 'adjustment', v_amt, v_bal, 'Bonus Kejar Bonus ' || v_pct || '%');
  insert into public.kejar_bonus_claims (user_id, base_amount, bonus_pct, amount, cycle_key)
  values (v_uid, v_base, v_pct, v_amt, v_key);
  return jsonb_build_object('amount', v_amt, 'balance', v_bal);
end $$;

-- 6) Ringkasan admin: progres & klaim per siklus berjalan.
create or replace function public.admin_kejar_overview()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_cfg jsonb := public.kejar_config();
  v_start_ms bigint := case when v_cfg ->> 'cycleStart' is null then 0
                            else (extract(epoch from (v_cfg ->> 'cycleStart')::timestamptz) * 1000)::bigint end;
  v_key bigint := (v_cfg ->> 'cycleKey')::bigint;
begin
  perform public.require_admin();
  return jsonb_build_object(
    'config', v_cfg,
    'users', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.accepted desc, x.email)
        from (
          select p.id as user_id, p.email, p.username,
                 coalesce(t.target, (v_cfg ->> 'target')::integer) as target,
                 (t.user_id is not null) as custom_target,
                 coalesce(a.cnt, 0) as accepted,
                 coalesce(a.base, 0) as base,
                 (c.user_id is not null) as claimed
            from public.profiles p
            left join public.kejar_targets t on t.user_id = p.id
            left join (
              select s.user_id, count(*) as cnt, sum(s.price) as base
                from public.submissions s
               where s.kejar and s.status in ('diterima', 'selesai') and s.ts >= v_start_ms
               group by s.user_id
            ) a on a.user_id = p.id
            left join public.kejar_bonus_claims c on c.user_id = p.id and c.cycle_key = v_key
           where t.user_id is not null
              or a.user_id is not null
              or exists (select 1 from public.submissions s2 where s2.user_id = p.id and s2.kejar)
        ) x
    ), '[]'::jsonb));
end $$;

-- 7) Admin: mulai siklus 2 hari dari sekarang. Room tetap aktif; siklus berikutnya berulang otomatis.
create or replace function public.admin_set_kejar_window(p_days integer)
returns jsonb language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  if p_days is distinct from 2 then
    raise exception 'Siklus target Kejar Bonus harus 2 hari.';
  end if;
  update public.app_settings
     set data = data || jsonb_build_object(
           'kejarCycleStartAt', to_char(now() at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
           'kejarOpen', true),
         updated_at = now()
   where id = 'global';
  return public.kejar_config();
end $$;

revoke all on function public.kejar_cycle() from public, anon, authenticated;
revoke all on function public.kejar_config() from public, anon, authenticated;
revoke all on function public.kejar_my_status() from public, anon;
revoke all on function public.kejar_claim_bonus() from public, anon;
revoke all on function public.admin_kejar_overview() from public, anon;
revoke all on function public.admin_set_kejar_window(integer) from public, anon;
grant execute on function public.kejar_my_status() to authenticated;
grant execute on function public.kejar_claim_bonus() to authenticated;
grant execute on function public.admin_kejar_overview() to authenticated;
grant execute on function public.admin_set_kejar_window(integer) to authenticated;

-- ============================================================================
-- Migration: 20261201000000_kejar_generated_ownership.sql
-- ============================================================================

-- Catatan repo: literal format Gmail memakai "trex" (nama tetap produk); database production tidak diubah oleh file ini.
-- Room Kejar Bonus: Gmail hasil generate disimpan di server dan dimiliki satu user.
-- Jalankan manual di SQL Editor Supabase (setelah 20261127000000 dan 20261128000000). Idempotent.
--
-- Aturan:
--  * Gmail hasil generate tersimpan permanen (tidak hilang saat logout / refresh).
--  * Satu Gmail hanya milik satu user (email = primary key). Yang sudah dipakai user lain ditolak.
--  * Setoran kejar hanya diterima jika Gmail ada di daftar hasil generate milik user itu.
--    Gmail lain ditolak (tidak masuk submissions).

create table if not exists public.kejar_generated (
  email         text primary key,
  user_id       uuid not null references public.profiles(id) on delete cascade,
  check_status  text not null default 'belum dicek'
                check (check_status in ('belum dicek', 'cek', 'live', 'tidak live', 'belum pasti')),
  created_at    timestamptz not null default now(),
  submitted_at  timestamptz
);
create index if not exists kejar_generated_user_open_idx on public.kejar_generated (user_id) where submitted_at is null;

alter table public.kejar_generated enable row level security;
revoke all on public.kejar_generated from anon, authenticated;

-- Simpan kandidat hasil generate milik user yang sedang login.
create or replace function public.kejar_generated_save(p_emails text[])
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_em text;
  v_row integer;
  v_saved text[] := '{}';
  v_taken text[] := '{}';
  v_bad text[] := '{}';
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if p_emails is null or cardinality(p_emails) = 0 then raise exception 'Tidak ada Gmail untuk disimpan.'; end if;
  if cardinality(p_emails) > 50 then raise exception 'Maksimal 50 Gmail per generate.'; end if;

  foreach v_em in array p_emails loop
    v_em := lower(btrim(coalesce(v_em, '')));
    if v_em !~ '^[a-z]{16}trex[0-9]{4}@gmail\.com$' then
      v_bad := array_append(v_bad, v_em);
      continue;
    end if;
    if exists (select 1 from public.submissions s where lower(s.email) = v_em) then
      v_taken := array_append(v_taken, v_em);
      continue;
    end if;
    insert into public.kejar_generated (email, user_id)
    values (v_em, v_uid)
    on conflict (email) do nothing;
    get diagnostics v_row = row_count;
    if v_row = 1 then
      v_saved := array_append(v_saved, v_em);
    else
      v_taken := array_append(v_taken, v_em);
    end if;
  end loop;

  return jsonb_build_object('saved', to_jsonb(v_saved), 'taken', to_jsonb(v_taken), 'invalid', to_jsonb(v_bad));
end $$;

-- Daftar hasil generate milik user yang belum disetor (urut dari yang terbaru dibuat).
create or replace function public.kejar_my_generated()
returns jsonb language sql stable security definer set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object('email', g.email, 'status', g.check_status) order by g.created_at), '[]'::jsonb)
    from public.kejar_generated g
   where g.user_id = auth.uid() and g.submitted_at is null;
$$;

-- Simpan hasil cek live untuk Gmail milik user sendiri. p_results = [{email, status}]
create or replace function public.kejar_set_check_status(p_results jsonb)
returns integer language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_n integer := 0;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if p_results is null or jsonb_typeof(p_results) <> 'array' then return 0; end if;
  update public.kejar_generated g
     set check_status = r.st
    from (
      select lower(btrim(x ->> 'email')) as email, x ->> 'status' as st
        from jsonb_array_elements(p_results) x
    ) r
   where g.email = r.email
     and g.user_id = v_uid
     and g.submitted_at is null
     and r.st in ('belum dicek', 'live', 'tidak live', 'belum pasti');
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- Setoran kejar: hanya Gmail hasil generate milik user sendiri yang diterima.
create or replace function public.submit_kejar_emails(p_emails text[], p_date_label text default '')
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_cfg jsonb := public.kejar_config();
  v_price integer := (v_cfg ->> 'price')::integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_ins integer := 0;
  v_skip text[] := '{}';
  v_em text;
  v_ord integer := 0;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if not (v_cfg ->> 'open')::boolean then raise exception 'Room Kejar Bonus sedang ditutup oleh admin.'; end if;
  if p_emails is null or cardinality(p_emails) = 0 then raise exception 'Tidak ada Gmail untuk disetor.'; end if;
  if cardinality(p_emails) > 200 then raise exception 'Maksimal 200 Gmail per setoran.'; end if;

  foreach v_em in array p_emails loop
    v_ord := v_ord + 1;
    v_em := lower(btrim(coalesce(v_em, '')));
    if v_em !~ '^[a-z]{16}trex[0-9]{4}@gmail\.com$' then
      v_skip := array_append(v_skip, v_em || ' (format tidak valid)');
      continue;
    end if;
    if not exists (
      select 1 from public.kejar_generated g
       where g.email = v_em and g.user_id = v_uid and g.submitted_at is null
    ) then
      v_skip := array_append(v_skip, v_em || ' (bukan Gmail hasil generate Kejar Bonus, ditolak)');
      continue;
    end if;
    if exists (select 1 from public.submissions s where lower(s.email) = v_em) then
      v_skip := array_append(v_skip, v_em || ' (sudah pernah disetor)');
      continue;
    end if;
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts, kejar)
    values
      ('kejar_' || v_now || '_' || v_ord || '_' || substr(md5(gen_random_uuid()::text), 1, 7),
       v_uid, v_prof.email, v_prof.username, v_em, 'gmail', '', v_price, 'pending', null,
       left(coalesce(p_date_label, ''), 60), v_now + v_ord, true);
    update public.kejar_generated set submitted_at = now() where email = v_em;
    v_ins := v_ins + 1;
  end loop;
  return jsonb_build_object('inserted', v_ins, 'skipped', to_jsonb(v_skip));
end $$;

-- ============================================================================
-- Migration: 20261202000000_kejar_room_label.sql
-- ============================================================================

-- Label password dengan room "kejar" (dari menu Password per Room) dipakai sebagai password Room Kejar Bonus.
-- Jika tidak ada label kejar yang aktif, dipakai password Kejar Bonus biasa (kejarPassword). Idempotent.
-- Jalankan manual di SQL Editor Supabase setelah 20261130000000.

create or replace function public.kejar_config()
returns jsonb language plpgsql stable security definer set search_path = public
as $$
declare
  v_cyc jsonb := public.kejar_cycle();
  v_pw text;
begin
  -- Label aktif (passwords[label] = true) yang room-nya memuat 'kejar'.
  select r.key into v_pw
    from public.app_settings a,
         jsonb_each_text(coalesce(a.data -> 'passwordRooms', '{}'::jsonb)) r
   where a.id = 'global'
     and position('kejar' in lower(r.value)) > 0
     and (a.data -> 'passwords' ->> r.key) = 'true'
   order by r.key
   limit 1;

  return jsonb_build_object(
    'target',     greatest(1, public.kejar_setting_int('kejarTarget', 100)),
    'price',      greatest(0, public.kejar_setting_int('kejarPrice', public.kejar_setting_int('gmailPrice', 1500))),
    'bonusPct',   least(100, greatest(0, public.kejar_setting_int('kejarBonusPct', 10))),
    'password',   coalesce(v_pw,
                    (select data ->> 'kejarPassword' from public.app_settings where id = 'global'), ''),
    'cycleStart', v_cyc ->> 'start',
    'endsAt',     v_cyc ->> 'end',
    'cycleKey',   (v_cyc ->> 'key')::bigint,
    'open',       coalesce((select case when (data ->> 'kejarOpen') in ('true','false') then (data ->> 'kejarOpen')::boolean end
                            from public.app_settings where id = 'global'), true));
end $$;

-- ============================================================================
-- Migration: 20261203000000_kejar_active_users.sql
-- ============================================================================

-- Admin: daftar member yang sedang mengerjakan target Room Kejar Bonus pada siklus berjalan
-- (ada aktivitas kejar di siklus ini, atau Gmail hasil generate yang belum disetor, dan belum mencapai target).
-- Jalankan manual di SQL Editor Supabase setelah 20261202000000. Idempotent.

create or replace function public.admin_kejar_active_users()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_cfg jsonb := public.kejar_config();
  v_start_ms bigint := case when v_cfg ->> 'cycleStart' is null then 0
                            else (extract(epoch from (v_cfg ->> 'cycleStart')::timestamptz) * 1000)::bigint end;
  v_default integer := (v_cfg ->> 'target')::integer;
begin
  perform public.require_admin();
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.accepted desc, x.last_ts desc)
      from (
        select p.id as user_id, p.email, p.username,
               coalesce(t.target, v_default) as target,
               coalesce(a.acc, 0) as accepted,
               coalesce(a.base, 0) as base,
               coalesce(a.pend, 0) as pending,
               coalesce(g.cnt, 0) as generated_open,
               coalesce(a.last_ts, 0) as last_ts
          from public.profiles p
          left join public.kejar_targets t on t.user_id = p.id
          left join (
            select s.user_id,
                   count(*) filter (where s.status in ('diterima', 'selesai')) as acc,
                   coalesce(sum(s.price) filter (where s.status in ('diterima', 'selesai')), 0) as base,
                   count(*) filter (where s.status = 'pending') as pend,
                   max(s.ts) as last_ts
              from public.submissions s
             where s.kejar and s.ts >= v_start_ms
             group by s.user_id
          ) a on a.user_id = p.id
          left join (
            select k.user_id, count(*) as cnt
              from public.kejar_generated k
             where k.submitted_at is null
             group by k.user_id
          ) g on g.user_id = p.id
      ) x
     where x.accepted < x.target
       and (x.accepted > 0 or x.pending > 0 or x.generated_open > 0)
  ), '[]'::jsonb);
end $$;

revoke all on function public.admin_kejar_active_users() from public, anon;

-- ============================================================================
-- Migration: 20261204000000_kejar_format_8_10_5.sql
-- ============================================================================

-- Catatan repo: literal format Gmail memakai "trex" (nama tetap produk); database production tidak diubah oleh file ini.
-- Room Kejar Bonus: format Gmail diubah menjadi <8 huruf><10 huruf><5 huruf>trex<4 angka>@gmail.com
-- Jalankan manual di SQL Editor Supabase (setelah 20261201000000). Idempotent.
-- Gmail lama (5+5+5) yang sudah tersimpan tidak dihapus, tetapi tidak bisa disetor lagi ke Kejar Bonus.

-- Simpan kandidat hasil generate milik user yang sedang login.
create or replace function public.kejar_generated_save(p_emails text[])
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_em text;
  v_row integer;
  v_saved text[] := '{}';
  v_taken text[] := '{}';
  v_bad text[] := '{}';
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if p_emails is null or cardinality(p_emails) = 0 then raise exception 'Tidak ada Gmail untuk disimpan.'; end if;
  if cardinality(p_emails) > 50 then raise exception 'Maksimal 50 Gmail per generate.'; end if;

  foreach v_em in array p_emails loop
    v_em := lower(btrim(coalesce(v_em, '')));
    if v_em !~ '^[a-z]{8}[a-z]{10}[a-z]{5}trex[0-9]{4}@gmail\.com$' then
      v_bad := array_append(v_bad, v_em);
      continue;
    end if;
    if exists (select 1 from public.submissions s where lower(s.email) = v_em) then
      v_taken := array_append(v_taken, v_em);
      continue;
    end if;
    insert into public.kejar_generated (email, user_id)
    values (v_em, v_uid)
    on conflict (email) do nothing;
    get diagnostics v_row = row_count;
    if v_row = 1 then
      v_saved := array_append(v_saved, v_em);
    else
      v_taken := array_append(v_taken, v_em);
    end if;
  end loop;

  return jsonb_build_object('saved', to_jsonb(v_saved), 'taken', to_jsonb(v_taken), 'invalid', to_jsonb(v_bad));
end $$;

-- Setoran kejar: hanya Gmail hasil generate milik user sendiri yang diterima.
create or replace function public.submit_kejar_emails(p_emails text[], p_date_label text default '')
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_cfg jsonb := public.kejar_config();
  v_price integer := (v_cfg ->> 'price')::integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_ins integer := 0;
  v_skip text[] := '{}';
  v_em text;
  v_ord integer := 0;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if not (v_cfg ->> 'open')::boolean then raise exception 'Room Kejar Bonus sedang ditutup oleh admin.'; end if;
  if p_emails is null or cardinality(p_emails) = 0 then raise exception 'Tidak ada Gmail untuk disetor.'; end if;
  if cardinality(p_emails) > 200 then raise exception 'Maksimal 200 Gmail per setoran.'; end if;

  foreach v_em in array p_emails loop
    v_ord := v_ord + 1;
    v_em := lower(btrim(coalesce(v_em, '')));
    if v_em !~ '^[a-z]{8}[a-z]{10}[a-z]{5}trex[0-9]{4}@gmail\.com$' then
      v_skip := array_append(v_skip, v_em || ' (format tidak valid)');
      continue;
    end if;
    if not exists (
      select 1 from public.kejar_generated g
       where g.email = v_em and g.user_id = v_uid and g.submitted_at is null
    ) then
      v_skip := array_append(v_skip, v_em || ' (bukan Gmail hasil generate Kejar Bonus, ditolak)');
      continue;
    end if;
    if exists (select 1 from public.submissions s where lower(s.email) = v_em) then
      v_skip := array_append(v_skip, v_em || ' (sudah pernah disetor)');
      continue;
    end if;
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts, kejar)
    values
      ('kejar_' || v_now || '_' || v_ord || '_' || substr(md5(gen_random_uuid()::text), 1, 7),
       v_uid, v_prof.email, v_prof.username, v_em, 'gmail', '', v_price, 'pending', null,
       left(coalesce(p_date_label, ''), 60), v_now + v_ord, true);
    update public.kejar_generated set submitted_at = now() where email = v_em;
    v_ins := v_ins + 1;
  end loop;
  return jsonb_build_object('inserted', v_ins, 'skipped', to_jsonb(v_skip));
end $$;

-- ============================================================================
-- Migration: 20261205000000_kejar_format_24_reset.sql
-- ============================================================================

-- Catatan repo: literal format Gmail memakai "trex" (nama tetap produk); database production tidak diubah oleh file ini.
-- Room Kejar Bonus: format final <8 huruf><4 huruf><4 huruf>trex<4 angka>@gmail.com
-- = 16 huruf + trex + 4 angka = 24 karakter sebelum @ (batas username Gmail 30).
-- + tombol admin: reset hasil generate per member.
-- Jalankan manual di SQL Editor Supabase (setelah 20261204000000). Idempotent.

-- 1) Bersihkan hasil generate yang belum disetor tetapi tidak sesuai format baru (mis. 31 karakter, tidak mungkin didaftarkan).
--    Gmail yang sudah disetor (submitted_at terisi) tidak disentuh.
delete from public.kejar_generated
 where submitted_at is null
   and email !~ '^[a-z]{16}trex[0-9]{4}@gmail\.com$';

-- 2) Simpan hasil generate & setoran dengan regex baru.
-- Simpan kandidat hasil generate milik user yang sedang login.
create or replace function public.kejar_generated_save(p_emails text[])
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_em text;
  v_row integer;
  v_saved text[] := '{}';
  v_taken text[] := '{}';
  v_bad text[] := '{}';
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if p_emails is null or cardinality(p_emails) = 0 then raise exception 'Tidak ada Gmail untuk disimpan.'; end if;
  if cardinality(p_emails) > 50 then raise exception 'Maksimal 50 Gmail per generate.'; end if;

  foreach v_em in array p_emails loop
    v_em := lower(btrim(coalesce(v_em, '')));
    if v_em !~ '^[a-z]{16}trex[0-9]{4}@gmail\.com$' then
      v_bad := array_append(v_bad, v_em);
      continue;
    end if;
    if exists (select 1 from public.submissions s where lower(s.email) = v_em) then
      v_taken := array_append(v_taken, v_em);
      continue;
    end if;
    insert into public.kejar_generated (email, user_id)
    values (v_em, v_uid)
    on conflict (email) do nothing;
    get diagnostics v_row = row_count;
    if v_row = 1 then
      v_saved := array_append(v_saved, v_em);
    else
      v_taken := array_append(v_taken, v_em);
    end if;
  end loop;

  return jsonb_build_object('saved', to_jsonb(v_saved), 'taken', to_jsonb(v_taken), 'invalid', to_jsonb(v_bad));
end $$;

-- Setoran kejar: hanya Gmail hasil generate milik user sendiri yang diterima.
create or replace function public.submit_kejar_emails(p_emails text[], p_date_label text default '')
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_cfg jsonb := public.kejar_config();
  v_price integer := (v_cfg ->> 'price')::integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_ins integer := 0;
  v_skip text[] := '{}';
  v_em text;
  v_ord integer := 0;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if not (v_cfg ->> 'open')::boolean then raise exception 'Room Kejar Bonus sedang ditutup oleh admin.'; end if;
  if p_emails is null or cardinality(p_emails) = 0 then raise exception 'Tidak ada Gmail untuk disetor.'; end if;
  if cardinality(p_emails) > 200 then raise exception 'Maksimal 200 Gmail per setoran.'; end if;

  foreach v_em in array p_emails loop
    v_ord := v_ord + 1;
    v_em := lower(btrim(coalesce(v_em, '')));
    if v_em !~ '^[a-z]{16}trex[0-9]{4}@gmail\.com$' then
      v_skip := array_append(v_skip, v_em || ' (format tidak valid)');
      continue;
    end if;
    if not exists (
      select 1 from public.kejar_generated g
       where g.email = v_em and g.user_id = v_uid and g.submitted_at is null
    ) then
      v_skip := array_append(v_skip, v_em || ' (bukan Gmail hasil generate Kejar Bonus, ditolak)');
      continue;
    end if;
    if exists (select 1 from public.submissions s where lower(s.email) = v_em) then
      v_skip := array_append(v_skip, v_em || ' (sudah pernah disetor)');
      continue;
    end if;
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts, kejar)
    values
      ('kejar_' || v_now || '_' || v_ord || '_' || substr(md5(gen_random_uuid()::text), 1, 7),
       v_uid, v_prof.email, v_prof.username, v_em, 'gmail', '', v_price, 'pending', null,
       left(coalesce(p_date_label, ''), 60), v_now + v_ord, true);
    update public.kejar_generated set submitted_at = now() where email = v_em;
    v_ins := v_ins + 1;
  end loop;
  return jsonb_build_object('inserted', v_ins, 'skipped', to_jsonb(v_skip));
end $$;

-- 3) ADMIN: reset hasil generate (yang belum disetor) milik satu member, atau semua member bila p_user null.
--    Hanya baris submitted_at is null yang dihapus: Gmail yang sudah disetor tetap tercatat milik pemiliknya.
create or replace function public.admin_kejar_reset_generated(p_user uuid default null)
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_n integer := 0;
begin
  perform public.require_admin();
  delete from public.kejar_generated
   where submitted_at is null
     and (p_user is null or user_id = p_user);
  get diagnostics v_n = row_count;
  return jsonb_build_object('deleted', v_n, 'user_id', p_user);
end $$;

revoke all on function public.admin_kejar_reset_generated(uuid) from public, anon;
grant execute on function public.admin_kejar_reset_generated(uuid) to authenticated;

-- ============================================================================
-- Migration: 20261206000000_kejar_no_deadline.sql
-- ============================================================================

-- Room Kejar Bonus: TANPA batas waktu. Progres tiap member dipertahankan sampai ia mengklaim bonus.
-- Saat klaim (target tercapai), tepat sebanyak 'target' setoran diterima TERTUA milik member itu "dipakai"
-- (kejar_claimed = true) sehingga progres kembali ke 0 (sisa lebih dari target ikut terbawa ke putaran berikutnya).
-- Member yang sudah menyetor dan belum klaim TIDAK direset. Member bisa klaim berkali-kali (satu klaim per putaran target).
-- Idempotent. Jalankan manual di SQL Editor Supabase SETELAH 20261205000000.
--
-- Mengubah: kolom submissions.kejar_claimed (baru), kejar_config, kejar_my_status, kejar_claim_bonus,
-- admin_kejar_overview, admin_kejar_active_users. Fungsi/tabel lain tidak berubah.

alter table public.submissions add column if not exists kejar_claimed boolean not null default false;
create index if not exists submissions_kejar_open_idx on public.submissions (user_id, ts) where kejar and not kejar_claimed;

-- Klaim lama (sistem siklus 2 hari, cycle_key = detik epoch) sudah dibayar: tandai setoran sampai waktu klaim itu sebagai terpakai.
update public.submissions s
   set kejar_claimed = true
  from public.kejar_bonus_claims c
 where c.cycle_key < 100000000000
   and s.user_id = c.user_id
   and s.kejar
   and not s.kejar_claimed
   and s.status in ('diterima', 'selesai')
   and s.ts <= (extract(epoch from c.claimed_at) * 1000)::bigint;

-- Konfigurasi publik: tidak ada siklus / batas waktu lagi. Password room tetap seperti migrasi 20261202.
create or replace function public.kejar_config()
returns jsonb language plpgsql stable security definer set search_path = public
as $$
declare
  v_pw text;
begin
  select r.key into v_pw
    from public.app_settings a,
         jsonb_each_text(coalesce(a.data -> 'passwordRooms', '{}'::jsonb)) r
   where a.id = 'global'
     and position('kejar' in lower(r.value)) > 0
     and (a.data -> 'passwords' ->> r.key) = 'true'
   order by r.key
   limit 1;

  return jsonb_build_object(
    'target',     greatest(1, public.kejar_setting_int('kejarTarget', 100)),
    'price',      greatest(0, public.kejar_setting_int('kejarPrice', public.kejar_setting_int('gmailPrice', 1500))),
    'bonusPct',   least(100, greatest(0, public.kejar_setting_int('kejarBonusPct', 10))),
    'password',   coalesce(v_pw,
                    (select data ->> 'kejarPassword' from public.app_settings where id = 'global'), ''),
    'cycleStart', null,
    'endsAt',     null,
    'cycleKey',   0,
    'open',       coalesce((select case when (data ->> 'kejarOpen') in ('true','false') then (data ->> 'kejarOpen')::boolean end
                            from public.app_settings where id = 'global'), true));
end $$;

-- Status member: progres = setoran diterima yang belum dipakai klaim.
create or replace function public.kejar_my_status()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_cfg jsonb := public.kejar_config();
  v_custom integer;
  v_target integer;
  v_acc integer;
  v_base bigint;
  v_claims integer;
  v_claim_amt bigint;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select t.target into v_custom from public.kejar_targets t where t.user_id = v_uid;
  v_target := coalesce(v_custom, (v_cfg ->> 'target')::integer);
  select count(*), coalesce(sum(s.price), 0) into v_acc, v_base
    from public.submissions s
   where s.user_id = v_uid and s.kejar and not s.kejar_claimed and s.status in ('diterima', 'selesai');
  select count(*), coalesce(sum(c.amount), 0) into v_claims, v_claim_amt
    from public.kejar_bonus_claims c where c.user_id = v_uid;
  return jsonb_build_object(
    'target', v_target,
    'accepted', v_acc,
    'baseAmount', v_base,
    'bonusPct', (v_cfg ->> 'bonusPct')::integer,
    'bonusEstimate', floor(v_base * (v_cfg ->> 'bonusPct')::integer / 100.0)::bigint,
    'reached', v_acc >= v_target,
    'claimed', false,
    'claimedAmount', v_claim_amt,
    'claimCount', v_claims,
    'open', (v_cfg ->> 'open')::boolean,
    'price', (v_cfg ->> 'price')::integer,
    'password', coalesce(v_cfg ->> 'password', ''),
    'cycleStart', null,
    'endsAt', null);
end $$;

-- Klaim: dasar bonus = tepat 'target' setoran diterima tertua yang belum dipakai; baris itu lalu ditandai terpakai (progres -> 0).
create or replace function public.kejar_claim_bonus()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_cfg jsonb := public.kejar_config();
  v_custom integer;
  v_target integer;
  v_acc integer;
  v_ids text[];
  v_base bigint;
  v_pct integer := (v_cfg ->> 'bonusPct')::integer;
  v_amt bigint;
  v_bal bigint;
  v_email text;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  -- Kunci baris profil agar dua klaim bersamaan tidak membayar dua kali.
  perform 1 from public.profiles where id = v_uid for update;
  select t.target into v_custom from public.kejar_targets t where t.user_id = v_uid;
  v_target := coalesce(v_custom, (v_cfg ->> 'target')::integer);
  select count(*) into v_acc
    from public.submissions s
   where s.user_id = v_uid and s.kejar and not s.kejar_claimed and s.status in ('diterima', 'selesai');
  if v_acc < v_target then
    raise exception 'Target belum tercapai (% dari %).', v_acc, v_target;
  end if;
  select array_agg(x.id), coalesce(sum(x.price), 0) into v_ids, v_base
    from (
      select s.id, s.price
        from public.submissions s
       where s.user_id = v_uid and s.kejar and not s.kejar_claimed and s.status in ('diterima', 'selesai')
       order by s.ts, s.id
       limit v_target
    ) x;
  v_amt := floor(v_base * v_pct / 100.0)::bigint;
  if v_amt <= 0 then raise exception 'Bonus nol: belum ada nilai setoran Kejar yang diterima.'; end if;
  update public.submissions set kejar_claimed = true where id = any(v_ids);
  update public.profiles set balance = balance + v_amt, updated_at = now()
   where id = v_uid
  returning balance, email into v_bal, v_email;
  insert into public.balance_ledger (user_id, user_email, kind, amount, balance_after, note)
  values (v_uid, v_email, 'adjustment', v_amt, v_bal, 'Bonus Kejar Bonus ' || v_pct || '%');
  insert into public.kejar_bonus_claims (user_id, base_amount, bonus_pct, amount, cycle_key)
  values (v_uid, v_base, v_pct, v_amt, floor(extract(epoch from clock_timestamp()) * 1000)::bigint);
  return jsonb_build_object('amount', v_amt, 'balance', v_bal, 'remaining', v_acc - v_target);
end $$;

-- Ringkasan admin: progres belum dipakai klaim, tanpa batas waktu.
create or replace function public.admin_kejar_overview()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_cfg jsonb := public.kejar_config();
begin
  perform public.require_admin();
  return jsonb_build_object(
    'config', v_cfg,
    'users', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.accepted desc, x.email)
        from (
          select p.id as user_id, p.email, p.username,
                 coalesce(t.target, (v_cfg ->> 'target')::integer) as target,
                 (t.user_id is not null) as custom_target,
                 coalesce(a.cnt, 0) as accepted,
                 coalesce(a.base, 0) as base,
                 exists (select 1 from public.kejar_bonus_claims c where c.user_id = p.id) as claimed
            from public.profiles p
            left join public.kejar_targets t on t.user_id = p.id
            left join (
              select s.user_id, count(*) as cnt, sum(s.price) as base
                from public.submissions s
               where s.kejar and not s.kejar_claimed and s.status in ('diterima', 'selesai')
               group by s.user_id
            ) a on a.user_id = p.id
           where t.user_id is not null
              or a.user_id is not null
              or exists (select 1 from public.submissions s2 where s2.user_id = p.id and s2.kejar)
        ) x
    ), '[]'::jsonb));
end $$;

-- Admin: member yang sedang mengerjakan target (ada progres/pending/Gmail generate belum disetor, dan belum mencapai target).
create or replace function public.admin_kejar_active_users()
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_cfg jsonb := public.kejar_config();
  v_default integer := (v_cfg ->> 'target')::integer;
begin
  perform public.require_admin();
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.accepted desc, x.last_ts desc)
      from (
        select p.id as user_id, p.email, p.username,
               coalesce(t.target, v_default) as target,
               coalesce(a.acc, 0) as accepted,
               coalesce(a.base, 0) as base,
               coalesce(a.pend, 0) as pending,
               coalesce(g.cnt, 0) as generated_open,
               coalesce(a.last_ts, 0) as last_ts
          from public.profiles p
          left join public.kejar_targets t on t.user_id = p.id
          left join (
            select s.user_id,
                   count(*) filter (where s.status in ('diterima', 'selesai') and not s.kejar_claimed) as acc,
                   coalesce(sum(s.price) filter (where s.status in ('diterima', 'selesai') and not s.kejar_claimed), 0) as base,
                   count(*) filter (where s.status = 'pending') as pend,
                   max(s.ts) as last_ts
              from public.submissions s
             where s.kejar
             group by s.user_id
          ) a on a.user_id = p.id
          left join (
            select k.user_id, count(*) as cnt
              from public.kejar_generated k
             where k.submitted_at is null
             group by k.user_id
          ) g on g.user_id = p.id
      ) x
     where x.accepted < x.target
       and (x.accepted > 0 or x.pending > 0 or x.generated_open > 0)
  ), '[]'::jsonb);
end $$;

revoke all on function public.kejar_config() from public, anon, authenticated;
revoke all on function public.kejar_my_status() from public, anon;
revoke all on function public.kejar_claim_bonus() from public, anon;
revoke all on function public.admin_kejar_overview() from public, anon;
revoke all on function public.admin_kejar_active_users() from public, anon;
grant execute on function public.kejar_my_status() to authenticated;
grant execute on function public.kejar_claim_bonus() to authenticated;
grant execute on function public.admin_kejar_overview() to authenticated;
grant execute on function public.admin_kejar_active_users() to authenticated;

-- ============================================================================
-- Migration: 20261207000000_kejar_label.sql
-- ============================================================================

-- Catatan repo: literal format Gmail memakai "trex" (nama tetap produk); database production tidak diubah oleh file ini.
-- Room Kejar Bonus: setoran Kejar sekarang punya LABEL (password_used) = password/label room Kejar Bonus.
-- Sebelumnya kosong sehingga label tampil "-" di riwayat member dan dashboard admin.
-- Setoran Kejar lama yang labelnya kosong ikut diisi. Lane/room tetap ditentukan oleh kolom kejar (tidak berubah).
-- Jalankan manual di SQL Editor Supabase setelah 20261206000000. Idempotent.

update public.submissions
   set password_used = coalesce(nullif(btrim(coalesce(public.kejar_config() ->> 'password', '')), ''), 'kejar')
 where kejar and coalesce(btrim(password_used), '') = '';

create or replace function public.submit_kejar_emails(p_emails text[], p_date_label text default '')
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_cfg jsonb := public.kejar_config();
  v_price integer := (v_cfg ->> 'price')::integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_ins integer := 0;
  v_skip text[] := '{}';
  v_em text;
  v_ord integer := 0;
  -- Label setoran = password/label room Kejar Bonus (kosong -> 'kejar'), supaya tampil di riwayat & admin.
  v_label text := coalesce(nullif(btrim(coalesce(v_cfg ->> 'password', '')), ''), 'kejar');
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if not (v_cfg ->> 'open')::boolean then raise exception 'Room Kejar Bonus sedang ditutup oleh admin.'; end if;
  if p_emails is null or cardinality(p_emails) = 0 then raise exception 'Tidak ada Gmail untuk disetor.'; end if;
  if cardinality(p_emails) > 200 then raise exception 'Maksimal 200 Gmail per setoran.'; end if;

  foreach v_em in array p_emails loop
    v_ord := v_ord + 1;
    v_em := lower(btrim(coalesce(v_em, '')));
    if v_em !~ '^[a-z]{16}trex[0-9]{4}@gmail\.com$' then
      v_skip := array_append(v_skip, v_em || ' (format tidak valid)');
      continue;
    end if;
    if not exists (
      select 1 from public.kejar_generated g
       where g.email = v_em and g.user_id = v_uid and g.submitted_at is null
    ) then
      v_skip := array_append(v_skip, v_em || ' (bukan Gmail hasil generate Kejar Bonus, ditolak)');
      continue;
    end if;
    if exists (select 1 from public.submissions s where lower(s.email) = v_em) then
      v_skip := array_append(v_skip, v_em || ' (sudah pernah disetor)');
      continue;
    end if;
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts, kejar)
    values
      ('kejar_' || v_now || '_' || v_ord || '_' || substr(md5(gen_random_uuid()::text), 1, 7),
       v_uid, v_prof.email, v_prof.username, v_em, 'gmail', v_label, v_price, 'pending', null,
       left(coalesce(p_date_label, ''), 60), v_now + v_ord, true);
    update public.kejar_generated set submitted_at = now() where email = v_em;
    v_ins := v_ins + 1;
  end loop;
  return jsonb_build_object('inserted', v_ins, 'skipped', to_jsonb(v_skip));
end $$;

revoke all on function public.submit_kejar_emails(text[], text) from public, anon;
grant execute on function public.submit_kejar_emails(text[], text) to authenticated;

-- ============================================================================
-- Migration: 20261208000000_banned_device_reject1000_maintenance.sql
-- ============================================================================

-- =============================================================================
-- Banned Device (User-Agent fingerprint) + Reject limit 1000 + Maintenance mode
-- =============================================================================

-- 1) Tabel perangkat yang dibanned
create table if not exists public.banned_devices (
  fp            text primary key,
  ua            text not null default '',
  label         text not null default '',
  reason        text not null default '',
  related_email text,
  banned_at     timestamptz not null default now(),
  banned_by     uuid
);

create index if not exists banned_devices_banned_at_idx on public.banned_devices (banned_at desc);

alter table public.banned_devices enable row level security;

drop policy if exists banned_devices_select on public.banned_devices;
create policy banned_devices_select on public.banned_devices
  for select to authenticated
  using (
    exists (select 1 from public.admins a where a.uid = auth.uid() and a.is_active)
    or true  -- member juga boleh cek status perangkat sendiri lewat RPC
  );

-- Realtime (opsional, agar admin lihat update)
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and tablename = 'banned_devices'
  ) then
    alter publication supabase_realtime add table public.banned_devices;
  end if;
exception when others then null;
end $$;

-- 2) Naikkan limit penolakan otomatis dari 10 → 1000
create or replace function public.reject_submissions(p_ids text[], p_reason text default 'Ditolak admin')
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_done integer := 0;
  v_req  integer := coalesce(array_length(p_ids, 1), 0);
  v_limit integer := 1000;
begin
  perform public.require_admin();
  with upd as (
    update public.submissions s
       set status = 'ditolak',
           reason = left(coalesce(nullif(btrim(p_reason), ''), 'Ditolak admin'), 500),
           processed_at = now(),
           updated_at = now()
     where s.id = any (p_ids) and s.status <> 'ditolak'
    returning s.user_id
  ), agg as (
    select user_id, count(*) as cnt from upd where user_id is not null group by user_id
  ), cntr as (
    update public.profiles p
       set rejected_count = p.rejected_count + a.cnt,
           blocked = p.blocked or (p.rejected_count + a.cnt) >= v_limit,
           updated_at = now()
      from agg a
     where p.id = a.user_id
       and not exists (select 1 from public.admins ad where ad.uid = p.id and ad.is_active)
       and p.id <> public.primary_super_admin_uid()
    returning 1
  )
  select (select count(*) from upd)::integer into v_done;
  return jsonb_build_object('completed', v_done, 'failed', greatest(v_req - v_done, 0));
end $$;

-- 3) RPC: cek apakah device dibanned
create or replace function public.is_device_banned(p_fp text)
returns boolean language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.banned_devices where fp = left(coalesce(p_fp, ''), 128)
  );
$$;

-- 4) RPC: ban device (admin atau auto dari sistem)
create or replace function public.ban_device(
  p_fp text,
  p_ua text default '',
  p_label text default '',
  p_reason text default 'Banned device',
  p_email text default null
)
returns boolean language plpgsql security definer set search_path = public
as $$
declare
  v_fp text := left(coalesce(nullif(btrim(p_fp), ''), ''), 128);
begin
  if v_fp = '' then
    return false;
  end if;
  insert into public.banned_devices (fp, ua, label, reason, related_email, banned_by)
  values (
    v_fp,
    left(coalesce(p_ua, ''), 400),
    left(coalesce(p_label, ''), 80),
    left(coalesce(p_reason, 'Banned device'), 300),
    lower(nullif(btrim(p_email), '')),
    auth.uid()
  )
  on conflict (fp) do update
    set ua = excluded.ua,
        label = excluded.label,
        reason = excluded.reason,
        related_email = coalesce(excluded.related_email, banned_devices.related_email),
        banned_at = now(),
        banned_by = coalesce(auth.uid(), banned_devices.banned_by);
  return true;
end $$;

-- 5) RPC: unban device (admin only)
create or replace function public.unban_device(p_fp text)
returns boolean language plpgsql security definer set search_path = public
as $$
begin
  perform public.require_admin();
  delete from public.banned_devices where fp = left(coalesce(p_fp, ''), 128);
  return true;
end $$;

-- 6) Saat member mencapai limit penolakan, auto-ban device juga
--    (dipanggil dari frontend setelah reject, atau dari trigger ringan)
drop function if exists public.auto_ban_device_on_reject_limit(uuid, text, text, text);
create or replace function public.auto_ban_device_on_reject_limit(
  p_user_id uuid,
  p_fp text,
  p_ua text default '',
  p_label text default ''
)
returns boolean language plpgsql security definer set search_path = public
as $$
declare
  v_prof public.profiles;
  v_limit integer := 1000;
begin
  select * into v_prof from public.profiles where id = p_user_id;
  if not found then return false; end if;
  if v_prof.rejected_count < v_limit and not v_prof.blocked then
    return false;
  end if;
  -- Jangan ban admin
  if exists (select 1 from public.admins a where a.uid = p_user_id and a.is_active) then
    return false;
  end if;
  perform public.ban_device(
    p_fp,
    p_ua,
    p_label,
    'Auto-ban: mencapai ' || v_limit || ' penolakan Gmail',
    v_prof.email
  );
  -- Pastikan profil juga diblokir
  update public.profiles
     set blocked = true,
         admin_notes = left(coalesce(admin_notes, '') || ' | Auto-ban device + akun (limit penolakan ' || v_limit || ')', 500),
         updated_at = now()
   where id = p_user_id;
  return true;
end $$;

-- 7) Cek device saat auth (login/register) — callable oleh anon & authenticated
create or replace function public.check_device_access(p_fp text)
returns jsonb language plpgsql stable security definer set search_path = public
as $$
declare
  v_fp text := left(coalesce(nullif(btrim(p_fp), ''), ''), 128);
  v_row public.banned_devices;
begin
  if v_fp = '' then
    return jsonb_build_object('banned', false);
  end if;
  select * into v_row from public.banned_devices where fp = v_fp;
  if found then
    return jsonb_build_object(
      'banned', true,
      'reason', v_row.reason,
      'label', v_row.label,
      'banned_at', v_row.banned_at
    );
  end if;
  return jsonb_build_object('banned', false);
end $$;

grant execute on function public.is_device_banned(text) to anon, authenticated;
grant execute on function public.check_device_access(text) to anon, authenticated;
grant execute on function public.ban_device(text, text, text, text, text) to authenticated;
grant execute on function public.unban_device(text) to authenticated;
grant execute on function public.auto_ban_device_on_reject_limit(uuid, text, text, text) to authenticated;

-- 8) Maintenance mode disimpan di app_settings.data->>'maintenanceMode'
--    (tidak perlu kolom baru; frontend membaca settings.maintenanceMode)

-- ============================================================================
-- Migration: 20261209000000_device_ban_accuracy.sql
-- ============================================================================

-- =============================================================================
-- Perbaiki akurasi banned device (kurangi false positive)
-- =============================================================================
-- Masalah sebelumnya:
-- 1. Fingerprint hanya dari User-Agent → banyak orang share FP yang sama
-- 2. Auto-ban multi-akun dari client mem-ban FP global (korban orang lain)
-- 3. Saat admin tolak setoran, FP admin ikut ter-ban
-- 4. ban_device bisa dipanggil sembarang authenticated user
--
-- Perbaikan:
-- - Simpan device member di profiles (last_device_*)
-- - Auto-ban HANYA memakai FP yang tersimpan di profil member
-- - ban_device hanya admin (kecuali internal auto-ban via security definer)
-- - Multi-akun client TIDAK lagi menulis ke banned_devices global
-- =============================================================================

-- 1) Kolom device di profiles
alter table public.profiles
  add column if not exists last_device_fp    text,
  add column if not exists last_device_ua    text,
  add column if not exists last_device_label text,
  add column if not exists last_device_at    timestamptz;

create index if not exists profiles_last_device_fp_idx
  on public.profiles (last_device_fp)
  where last_device_fp is not null;

-- 2) Member menyimpan device sendiri (hanya miliknya)
create or replace function public.report_my_device(
  p_fp text,
  p_ua text default '',
  p_label text default ''
)
returns boolean language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_fp  text := left(coalesce(nullif(btrim(p_fp), ''), ''), 128);
begin
  if v_uid is null or v_fp = '' then
    return false;
  end if;
  -- Jangan update device admin (supaya tidak tercampur)
  if exists (select 1 from public.admins a where a.uid = v_uid and a.is_active) then
    return false;
  end if;
  update public.profiles
     set last_device_fp    = v_fp,
         last_device_ua    = left(coalesce(p_ua, ''), 400),
         last_device_label = left(coalesce(p_label, ''), 80),
         last_device_at    = now(),
         updated_at        = now()
   where id = v_uid;
  return found;
end $$;

grant execute on function public.report_my_device(text, text, text) to authenticated;

-- 3) ban_device: HANYA admin (hapus celah member bisa ban device orang lain)
create or replace function public.ban_device(
  p_fp text,
  p_ua text default '',
  p_label text default '',
  p_reason text default 'Banned device',
  p_email text default null
)
returns boolean language plpgsql security definer set search_path = public
as $$
declare
  v_fp text := left(coalesce(nullif(btrim(p_fp), ''), ''), 128);
begin
  perform public.require_admin();
  if v_fp = '' then
    return false;
  end if;
  -- Tolak fingerprint generik yang terlalu umum
  if v_fp in ('fallback', 'unknown', '') then
    return false;
  end if;
  insert into public.banned_devices (fp, ua, label, reason, related_email, banned_by)
  values (
    v_fp,
    left(coalesce(p_ua, ''), 400),
    left(coalesce(p_label, ''), 80),
    left(coalesce(p_reason, 'Banned device'), 300),
    lower(nullif(btrim(p_email), '')),
    auth.uid()
  )
  on conflict (fp) do update
    set ua = excluded.ua,
        label = excluded.label,
        reason = excluded.reason,
        related_email = coalesce(excluded.related_email, banned_devices.related_email),
        banned_at = now(),
        banned_by = coalesce(auth.uid(), banned_devices.banned_by);
  return true;
end $$;

-- 4) Auto-ban saat limit penolakan: PAKAI FP YANG TERSIMPAN DI PROFIL MEMBER
--    (bukan FP yang dikirim client/admin)
drop function if exists public.auto_ban_device_on_reject_limit(uuid, text, text, text);
create or replace function public.auto_ban_device_on_reject_limit(
  p_user_id uuid,
  p_fp text default null,
  p_ua text default null,
  p_label text default null
)
returns boolean language plpgsql security definer set search_path = public
as $$
declare
  v_prof  public.profiles;
  v_limit integer := 1000;
  v_fp    text;
  v_ua    text;
  v_label text;
begin
  -- Hanya admin atau sistem (security definer) — tetap require admin jika dipanggil dari client
  perform public.require_admin();

  select * into v_prof from public.profiles where id = p_user_id;
  if not found then
    return false;
  end if;

  -- Hanya jika benar-benar mentok limit ATAU sudah diblokir karena reject
  if coalesce(v_prof.rejected_count, 0) < v_limit and not coalesce(v_prof.blocked, false) then
    return false;
  end if;

  -- Jangan ban admin
  if exists (select 1 from public.admins a where a.uid = p_user_id and a.is_active) then
    return false;
  end if;
  if p_user_id = public.primary_super_admin_uid() then
    return false;
  end if;

  -- PRIORITAS: fingerprint yang tersimpan di profil member
  v_fp    := nullif(btrim(coalesce(v_prof.last_device_fp, '')), '');
  v_ua    := coalesce(v_prof.last_device_ua, '');
  v_label := coalesce(v_prof.last_device_label, '');

  -- Fallback ke argumen HANYA jika profil belum punya device tersimpan
  if v_fp is null then
    v_fp := nullif(btrim(coalesce(p_fp, '')), '');
    v_ua := coalesce(p_ua, '');
    v_label := coalesce(p_label, '');
  end if;

  if v_fp is null or v_fp in ('fallback', 'unknown', '') then
    -- Tidak ada FP akurat → cukup blokir akun, JANGAN ban device generik
    update public.profiles
       set blocked = true,
           admin_notes = left(coalesce(admin_notes, '') || ' | Auto-blokir akun (limit penolakan ' || v_limit || ', device tidak diketahui)', 500),
           updated_at = now()
     where id = p_user_id;
    return false;
  end if;

  -- Insert langsung (melewati require_admin di ban_device yang sudah kita panggil di atas)
  insert into public.banned_devices (fp, ua, label, reason, related_email, banned_by)
  values (
    left(v_fp, 128),
    left(v_ua, 400),
    left(v_label, 80),
    'Auto-ban: mencapai ' || v_limit || ' penolakan Gmail',
    lower(v_prof.email),
    auth.uid()
  )
  on conflict (fp) do update
    set reason = excluded.reason,
        related_email = coalesce(excluded.related_email, banned_devices.related_email),
        banned_at = now(),
        banned_by = coalesce(auth.uid(), banned_devices.banned_by);

  update public.profiles
     set blocked = true,
         admin_notes = left(coalesce(admin_notes, '') || ' | Auto-ban device + akun (limit penolakan ' || v_limit || ')', 500),
         updated_at = now()
   where id = p_user_id;

  return true;
end $$;

-- 5) check_device_access: tetap, tapi tolak FP kosong/generik
create or replace function public.check_device_access(p_fp text)
returns jsonb language plpgsql stable security definer set search_path = public
as $$
declare
  v_fp text := left(coalesce(nullif(btrim(p_fp), ''), ''), 128);
  v_row public.banned_devices;
begin
  if v_fp = '' or v_fp in ('fallback', 'unknown') then
    return jsonb_build_object('banned', false);
  end if;
  select * into v_row from public.banned_devices where fp = v_fp;
  if found then
    return jsonb_build_object(
      'banned', true,
      'reason', v_row.reason,
      'label', v_row.label,
      'banned_at', v_row.banned_at
    );
  end if;
  return jsonb_build_object('banned', false);
end $$;

-- 6) Bersihkan ban yang kemungkinan false positive (FP generik)
delete from public.banned_devices
 where fp in ('fallback', 'unknown', '')
    or length(coalesce(fp, '')) < 8;

grant execute on function public.auto_ban_device_on_reject_limit(uuid, text, text, text) to authenticated;
grant execute on function public.ban_device(text, text, text, text, text) to authenticated;
grant execute on function public.check_device_access(text) to anon, authenticated;
grant execute on function public.is_device_banned(text) to anon, authenticated;

-- ============================================================================
-- Migration: 20261210000000_public_site_status.sql
-- ============================================================================

-- =============================================================================
-- Status publik (maintenance) untuk pengunjung yang belum login.
-- app_settings hanya bisa dibaca role authenticated (RLS), sehingga layar login
-- tidak tahu website sedang maintenance. Fungsi ini hanya membuka 3 field
-- non-sensitif dan tidak membuka tabel apa pun.
-- =============================================================================
create or replace function public.public_site_status()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'maintenanceMode',    coalesce((select (data ->> 'maintenanceMode') = 'true' from public.app_settings where id = 'global'), false),
    'maintenanceMessage', coalesce((select data ->> 'maintenanceMessage' from public.app_settings where id = 'global'), ''),
    'webName',            coalesce((select nullif(data ->> 'webName', '') from public.app_settings where id = 'global'), 'Tre-x Gmail')
  );
$$;

revoke all on function public.public_site_status() from public;
grant execute on function public.public_site_status() to anon, authenticated;

-- ============================================================================
-- Migration: 20261211000000_perf_indexes.sql
-- ============================================================================

-- =============================================================================
-- Optimasi query untuk banyak pengunjung.
-- Aman dijalankan ulang (if not exists). Tidak mengubah data atau skema lain.
-- =============================================================================

-- Daftar notifikasi member: cg_my_notifications_v2 mengurutkan created_at desc lalu limit 30.
create index if not exists member_notifications_created_idx
  on public.member_notifications (created_at desc);

-- Pengecekan "sudah dibaca" per user: EXISTS (notification_id, user_id).
create index if not exists member_notification_reads_user_idx
  on public.member_notification_reads (user_id, notification_id);

analyze public.member_notifications;
analyze public.member_notification_reads;

-- ============================================================================
-- Migration: 20261212000000_feature_maintenance.sql
-- ============================================================================

-- Per-feature maintenance (message + optional end time).
-- Idempotent. Does not edit older migrations.
-- Keys live inside app_settings.data (jsonb), same as maintenanceMode / withdrawOpen.

-- Helper: read a boolean feature-maint flag (true = under maintenance).
create or replace function public.feature_maint_on(p_key text)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v jsonb;
  v_on boolean;
  v_end text;
  v_end_ts timestamptz;
begin
  select coalesce(data, '{}'::jsonb) into v from public.app_settings where id = 'global';
  v := coalesce(v, '{}'::jsonb);
  -- Prefer nested object: featureMaint.<key>.on
  v_on := coalesce((v #>> array['featureMaint', p_key, 'on']) = 'true', false);
  if not v_on then
    -- Flat fallback: fm_<key>_on
    v_on := coalesce((v ->> ('fm_' || p_key || '_on')) = 'true', false);
  end if;
  if not v_on then
    return false;
  end if;
  -- Optional end time: if past, treat as off
  v_end := coalesce(v #>> array['featureMaint', p_key, 'endAt'], v ->> ('fm_' || p_key || '_endAt'), '');
  if v_end is not null and length(btrim(v_end)) > 0 then
    begin
      v_end_ts := v_end::timestamptz;
      if v_end_ts is not null and clock_timestamp() >= v_end_ts then
        return false;
      end if;
    exception when others then
      null;
    end;
  end if;
  return true;
end;
$$;

revoke all on function public.feature_maint_on(text) from public, anon;
grant execute on function public.feature_maint_on(text) to authenticated, anon;

-- Message helper for client / raise exception text
create or replace function public.feature_maint_message(p_key text)
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v jsonb;
  msg text;
  v_end text;
begin
  select coalesce(data, '{}'::jsonb) into v from public.app_settings where id = 'global';
  v := coalesce(v, '{}'::jsonb);
  msg := coalesce(nullif(v #>> array['featureMaint', p_key, 'message'], ''), nullif(v ->> ('fm_' || p_key || '_message'), ''), '');
  v_end := coalesce(nullif(v #>> array['featureMaint', p_key, 'endAt'], ''), nullif(v ->> ('fm_' || p_key || '_endAt'), ''), '');
  if msg = '' then
    msg := 'Fitur sedang dalam perbaikan.';
  end if;
  if v_end <> '' then
    msg := msg || ' Estimasi selesai: ' || v_end;
  end if;
  return msg;
end;
$$;

revoke all on function public.feature_maint_message(text) from public, anon;
grant execute on function public.feature_maint_message(text) to authenticated, anon;

-- Enforce on request_withdrawal (penarikan)
create or replace function public.request_withdrawal(
  p_method text, p_destination text, p_amount bigint, p_date_label text default '', p_account_name text default '')
returns text language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_id text := 'wd_' || (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_bank boolean := p_method in ('SeaBank');
  v_dest text := regexp_replace(coalesce(p_destination, ''), '[\s-]', '', 'g');
  v_name text := regexp_replace(btrim(coalesce(p_account_name, '')), '\s+', ' ', 'g');
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid for update;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if not public.setting_not_false('withdrawOpen') then raise exception 'Penarikan sedang ditutup oleh admin.'; end if;
  if public.feature_maint_on('penarikan') and not public.is_admin() then
    raise exception '%', public.feature_maint_message('penarikan');
  end if;
  if p_method is null or p_method not in ('DANA', 'GoPay', 'SeaBank') then
    raise exception 'Metode penarikan tidak valid. Pilih DANA, GoPay, atau SeaBank.';
  end if;
  if v_dest !~ '^[0-9]+$' then raise exception 'Nomor hanya boleh angka.'; end if;
  if not v_bank and left(v_dest, 2) <> '08' then
    raise exception 'Nomor e-wallet wajib diawali 08.';
  end if;
  if char_length(v_dest) < (case when v_bank then 8 else 10 end)
     or char_length(v_dest) > (case when v_bank then 16 else 13 end) then
    raise exception '%', case when v_bank then 'Nomor rekening SeaBank harus 8-16 digit.' else 'Nomor e-wallet harus 10-13 digit, diawali 08.' end;
  end if;
  if v_bank and char_length(v_name) not between 3 and 60 then raise exception 'Nama pemilik rekening wajib diisi (3-60 karakter).'; end if;
  if p_amount is null or p_amount < 10000 then raise exception 'Minimal penarikan Rp10.000.'; end if;
  if p_amount > v_prof.balance then raise exception 'Saldo tidak mencukupi.'; end if;

  insert into public.withdrawals(id, user_id, method, destination, amount, status, created_at, date_label, account_name)
  values (v_id, v_uid, p_method, v_dest, p_amount, 'Diproses Admin', v_now, coalesce(p_date_label, ''), case when v_bank then v_name else null end);

  update public.profiles set balance = balance - p_amount where id = v_uid;

  insert into public.balance_logs(id, user_id, email, kind, amount, balance_after, ref_id, note, created_at)
  values (
    'bl_' || v_now || '_' || substr(md5(random()::text), 1, 6),
    v_uid, v_prof.email, 'withdrawal', -p_amount, v_prof.balance - p_amount, v_id,
    'Penarikan ' || p_method, v_now
  );

  return v_id;
end;
$$;

revoke all on function public.request_withdrawal(text, text, bigint, text, text) from public, anon;
grant execute on function public.request_withdrawal(text, text, bigint, text, text) to authenticated;

-- Note: submit_emails already checks roomGmailOpen / roomCaptchaOpen / roomGenerateOpen / communityOpen.
-- We add feature_maint_on checks via a small guard function callers can use; full submit_emails
-- body is large and versioned across migrations. Add a trigger-style guard using the latest pattern.

create or replace function public.assert_feature_open(p_key text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if public.is_admin() then return; end if;
  if public.feature_maint_on(p_key) then
    raise exception '%', public.feature_maint_message(p_key);
  end if;
end;
$$;

revoke all on function public.assert_feature_open(text) from public, anon;
grant execute on function public.assert_feature_open(text) to authenticated;

comment on function public.feature_maint_on(text) is 'True when feature key is under maintenance and endAt not passed.';
comment on function public.assert_feature_open(text) is 'Raises if feature is under maintenance (admins bypass).';

-- ============================================================================
-- Migration: 20261213000000_global_duplicate_gmail_guard.sql
-- ============================================================================

-- Catatan repo: literal format Gmail memakai "trex" (nama tetap produk); database production tidak diubah oleh file ini.
-- =============================================================================
-- Validasi duplikat Gmail GLOBAL pada setoran.
--
-- Sebelumnya submit_emails hanya menolak Gmail yang pernah disetor OLEH USER YANG SAMA
-- (s.user_id = v_uid). Gmail yang sudah pernah disetor member lain, atau sudah
-- berstatus di_cek / pending / diterima / ditolak, masih bisa disetor ulang.
--
-- Sekarang patokannya: Gmail (dinormalisasi: huruf kecil, titik & +alias dibuang untuk
-- gmail.com) yang sudah ada di tabel submissions dengan STATUS APA PUN dan milik SIAPA PUN
-- ditolak sebagai duplikat. Lapisan validasi:
--   1. Dalam satu batch: email persis sama & ekuivalen (sudah ada).
--   2. Terhadap seluruh riwayat setoran (baru: lintas user, semua status).
--   3. Generate: harus hasil generate & belum pernah disetor (sudah ada).
--   4. Kunci advisory per bucket -> dua setoran bersamaan tidak bisa sama-sama lolos.
--   5. Indeks unik parsial sebagai pengaman terakhir di level database.
--
-- Baris yang ditolak OTOMATIS karena format (dot-trick, plus-alias, domain terlarang,
-- duplikat, bukan hasil generate) tidak dihitung sebagai "pernah disetor", agar
-- bentuk bersih dari Gmail yang sama masih bisa disetor secara sah.
--
-- Idempotent. Jalankan manual di Supabase SQL Editor.
-- Berlaku untuk SEMUA room: Good, Generate, Captcha (submit_emails) dan Kejar Bonus (submit_kejar_emails).
-- Badan submit_emails identik dengan 20261125000001 kecuali: cek duplikat global,
-- kunci advisory, dan field 'duplicate' pada hasil.
-- =============================================================================

-- 1) Helper: apakah Gmail (sudah dinormalisasi) pernah disetor siapa pun, status apa pun?
create or replace function public.cg_gmail_submitted_before(p_norm text)
returns boolean
language sql
stable
set search_path = public
as $$
  select exists (
    select 1
      from public.submissions s
     where public.normalize_gmail(s.email) = p_norm
       and not (
             s.status = 'ditolak'
         and coalesce(s.reason, '') ~* '^(Format dot-trick|Format plus-alias|Domain email tidak diizinkan|Duplikat:|Bukan hasil Generate|Email hasil Generate)'
       )
  );
$$;
revoke all on function public.cg_gmail_submitted_before(text) from public, anon, authenticated;

-- 2) RPC pre-check untuk klien: daftar email (dari input) yang sudah pernah disetor.
--    Hanya mengembalikan email yang duplikat, tanpa pemilik / status (tidak membocorkan data user lain).
create or replace function public.check_gmail_duplicates(p_emails text[])
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  if coalesce(array_length(p_emails, 1), 0) > 5000 then
    raise exception 'Maksimal 5000 email per permintaan.';
  end if;
  return jsonb_build_object(
    'duplicates',
    coalesce((
      select jsonb_agg(distinct lower(btrim(e)))
        from unnest(p_emails) as e
       where btrim(e) <> ''
         and public.cg_gmail_submitted_before(public.normalize_gmail(e))
    ), '[]'::jsonb)
  );
end;
$$;
revoke all on function public.check_gmail_duplicates(text[]) from public, anon;
grant execute on function public.check_gmail_duplicates(text[]) to authenticated;

-- 3) submit_emails dengan cek duplikat global.
drop function if exists public.submit_emails(text, text, text[], text, integer);

create or replace function public.submit_emails(
  p_type text, p_password text, p_emails text[],
  p_date_label text default '', p_offset integer default 0, p_room text default '')
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_admin boolean := public.is_admin();
  v_price integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_total integer := coalesce(array_length(p_emails, 1), 0);
  v_ok integer := 0;
  v_rej integer := 0;
  v_dup integer := 0;
  v_room_key text;
  v_settings jsonb;
  v_is_generate boolean := false;
  v_tbl text := public.cg_stock_table_name();
  v_sql text;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked and not v_admin then raise exception 'Akun Anda diblokir!'; end if;
  if p_type is null or p_type not in ('gmail', 'captcha') then raise exception 'Jenis setoran tidak valid.'; end if;
  if v_total > 5000 then raise exception 'Maksimal 5000 email per permintaan.'; end if;
  if not public.setting_not_false('communityOpen') then raise exception 'Komunitas sedang ditutup oleh admin.'; end if;

  select coalesce(data, '{}'::jsonb) into v_settings from public.app_settings where id = 'global';
  v_settings := coalesce(v_settings, '{}'::jsonb);

  v_room_key := nullif(btrim(coalesce(v_settings #>> array['passwordRooms', p_password], '')), '');
  if v_room_key is null then
    v_room_key := case when p_type = 'captcha' then 'captcha' else 'gmail' end;
  end if;

  -- Niat room dari klien (p_room='generate') dipakai juga, sehingga setoran Generate
  -- selalu divalidasi sebagai Generate meskipun password-nya terpetakan ke room Good.
  v_is_generate := (p_type = 'gmail' and (
      lower(btrim(coalesce(p_room, ''))) = 'generate'
      or lower(v_room_key) = 'generate'
      or (position('generate' in lower(v_room_key)) > 0 and position('gmail' in lower(v_room_key)) = 0)
      or (public.is_generate_room_password(p_password) and position('gmail' in lower(v_room_key)) = 0)
  ));

  if p_type = 'captcha' then
    if not public.setting_not_false('roomCaptchaOpen') then
      raise exception 'Room Captcha sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('captchaPrice', 1000);
  elsif v_is_generate then
    if not public.setting_not_false('roomGenerateOpen') then
      raise exception 'Room Generate sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('generatePrice', public.setting_num('gmailPrice', 1500));
  else
    if not public.setting_not_false('roomGmailOpen') then
      raise exception 'Room Good sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('gmailPrice', 1500);
  end if;

  if public.gmail_target_reached() then
    raise exception 'Target pengumpulan Gmail telah tercapai. Setoran ditutup otomatis.';
  end if;
  if not exists (select 1 from public.storage_passwords where label = p_password and is_open) then
    raise exception 'Label room tidak aktif atau sedang ditutup oleh admin.';
  end if;

  -- Serialkan setoran yang menyentuh Gmail yang sama (bucket 0..63, terurut agar tidak deadlock).
  -- Tanpa ini, dua permintaan bersamaan bisa sama-sama lolos cek duplikat.
  perform pg_advisory_xact_lock(hashtextextended('cg_submit_gmail:' || bk::text, 0))
    from (select distinct (hashtextextended(public.normalize_gmail(lower(btrim(e))), 0) & 63) as bk
            from unnest(p_emails) as e
           where btrim(e) <> ''
           order by 1) q;

  with raw as (
    select ord::integer as ord, lower(btrim(e)) as em
      from unnest(p_emails) with ordinality as t(e, ord)
     where btrim(e) <> ''
  ), c1 as (
    select ord, em,
           public.normalize_gmail(em) as norm,
           (em ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$') as valid,
           substring(em from '(@[^@]*)$') as dom,
           substring(em from '^(.*)@[^@]*$') as loc
      from raw
  ), c2 as (
    select ord, em, norm,
           case
             when not valid then 'skip'
             when dom in ('@comcast.net', '@yahoo.com', '@aol.com', '@att.net') then 'blocked'
             when dom in ('@gmail.com', '@googlemail.com') and position('.' in loc) > 0 then 'dot'
             when dom in ('@gmail.com', '@googlemail.com') and position('+' in loc) > 0 then 'plus'
             else 'clean'
           end as cls
      from c1
  ), c3 as (
    select *,
           row_number() over (partition by (cls = 'clean'), em   order by ord) as rn_exact,
           row_number() over (partition by (cls = 'clean'), norm order by ord) as rn_norm
      from c2
  ), d as (
    select ord, em, norm,
           case
             when cls = 'skip'    then 'skip'
             when cls = 'blocked' then 'rej:Domain email tidak diizinkan'
             when cls = 'dot'     then 'rej:Format dot-trick pada Gmail tidak diizinkan'
             when cls = 'plus'    then 'rej:Format plus-alias pada Gmail tidak diizinkan'
             when rn_exact > 1    then 'rej:Duplikat: email sama muncul lebih dari sekali di batch ini'
             when rn_norm > 1     then 'rej:Duplikat: email ekuivalen sudah ada di batch ini'
             when public.cg_gmail_submitted_before(c3.norm)
                                  then 'rej:Duplikat: email sudah pernah disetor (status apa pun, oleh siapa pun)'
             when v_is_generate and not exists (
                    select 1 from public.generated_gmail_cache c where c.email_norm = c3.norm
                  )
                                  then 'rej:Bukan hasil Generate: email ini belum pernah di-generate di website'
             when v_is_generate and exists (
                    select 1 from public.generated_gmail_cache c
                     where c.email_norm = c3.norm and c.submitted = true
                  )
                                  then 'rej:Email hasil Generate ini sudah pernah disetor'
             else 'ok'
           end as verdict
      from c3
  ), ins as (
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts)
    select p_type || '_' || v_now || '_' || substr(md5(gen_random_uuid()::text), 1, 7) || '_' || (p_offset + ord - 1),
           v_uid, v_prof.email, v_prof.username, em, p_type, p_password,
           case when verdict = 'ok' then v_price else 0 end,
           case when verdict = 'ok' then 'pending' else 'ditolak' end,
           case when verdict = 'ok' then null else substr(verdict, 5) end,
           left(coalesce(p_date_label, ''), 60),
           v_now + p_offset + ord - 1
      from d
     where verdict <> 'skip'
    returning id, email, status
  )
  select count(*) filter (where status = 'pending'),
         count(*) filter (where status = 'ditolak'),
         count(*) filter (where status = 'ditolak' and coalesce(reason, '') like 'Duplikat:%')
    into v_ok, v_rej, v_dup from ins;

  if v_is_generate then
    if v_tbl is not null then
      v_sql := format($q$
        update public.%I g
           set status = 'submitted'
          from (select lower(btrim(e)) as em from unnest($2::text[]) e) x
         where public.normalize_gmail(g.email) = public.normalize_gmail(x.em)
           and g.claimed_by = $1
      $q$, v_tbl);
      execute v_sql using v_uid, p_emails;
    end if;

    insert into public.generated_gmail_cache as c
      (email_norm, email_raw, source, claimed_by, submitted, submission_id, first_at, last_at)
    select distinct on (public.normalize_gmail(s.email))
           public.normalize_gmail(s.email), lower(s.email), 'submit', v_uid, true, s.id, now(), now()
      from public.submissions s
     where s.user_id = v_uid
       and s.ts >= v_now
       and s.status = 'pending'
       and public.normalize_gmail(s.email) in (
             select public.normalize_gmail(lower(btrim(e))) from unnest(p_emails) e
           )
     order by public.normalize_gmail(s.email), s.ts desc nulls last
    on conflict (email_norm) do update set
      submitted = true,
      claimed_by = coalesce(c.claimed_by, excluded.claimed_by),
      submission_id = coalesce(excluded.submission_id, c.submission_id),
      last_at = now(),
      source = 'submit';
  end if;

  return jsonb_build_object(
    'total', v_total,
    'success', v_ok,
    'disable', v_rej,
    'duplicate', v_dup,
    'unregistered', greatest(v_total - v_ok - v_rej, 0)
  );
end;
$$;

revoke all on function public.submit_emails(text, text, text[], text, integer, text) from public, anon;
grant execute on function public.submit_emails(text, text, text[], text, integer, text) to authenticated;


-- 3b) Room Kejar Bonus memakai validasi duplikat global yang sama (ternormalisasi, semua user,
--     semua status) + kunci advisory bucket yang sama. Badan lain identik dengan 20261207000000.
create or replace function public.submit_kejar_emails(p_emails text[], p_date_label text default '')
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_cfg jsonb := public.kejar_config();
  v_price integer := (v_cfg ->> 'price')::integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_ins integer := 0;
  v_skip text[] := '{}';
  v_em text;
  v_ord integer := 0;
  -- Label setoran = password/label room Kejar Bonus (kosong -> 'kejar'), supaya tampil di riwayat & admin.
  v_label text := coalesce(nullif(btrim(coalesce(v_cfg ->> 'password', '')), ''), 'kejar');
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if not (v_cfg ->> 'open')::boolean then raise exception 'Room Kejar Bonus sedang ditutup oleh admin.'; end if;
  if p_emails is null or cardinality(p_emails) = 0 then raise exception 'Tidak ada Gmail untuk disetor.'; end if;
  if cardinality(p_emails) > 200 then raise exception 'Maksimal 200 Gmail per setoran.'; end if;

  -- Kunci advisory bucket yang SAMA dengan submit_emails: setoran Kejar & setoran room lain
  -- untuk Gmail yang sama tidak bisa lolos bersamaan.
  perform pg_advisory_xact_lock(hashtextextended('cg_submit_gmail:' || bk::text, 0))
    from (select distinct (hashtextextended(public.normalize_gmail(lower(btrim(e))), 0) & 63) as bk
            from unnest(p_emails) as e
           where btrim(coalesce(e, '')) <> ''
           order by 1) q;

  foreach v_em in array p_emails loop
    v_ord := v_ord + 1;
    v_em := lower(btrim(coalesce(v_em, '')));
    if v_em !~ '^[a-z]{16}trex[0-9]{4}@gmail\.com$' then
      v_skip := array_append(v_skip, v_em || ' (format tidak valid)');
      continue;
    end if;
    if not exists (
      select 1 from public.kejar_generated g
       where g.email = v_em and g.user_id = v_uid and g.submitted_at is null
    ) then
      v_skip := array_append(v_skip, v_em || ' (bukan Gmail hasil generate Kejar Bonus, ditolak)');
      continue;
    end if;
    if public.cg_gmail_submitted_before(public.normalize_gmail(v_em)) then
      v_skip := array_append(v_skip, v_em || ' (sudah pernah disetor)');
      continue;
    end if;
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts, kejar)
    values
      ('kejar_' || v_now || '_' || v_ord || '_' || substr(md5(gen_random_uuid()::text), 1, 7),
       v_uid, v_prof.email, v_prof.username, v_em, 'gmail', v_label, v_price, 'pending', null,
       left(coalesce(p_date_label, ''), 60), v_now + v_ord, true);
    update public.kejar_generated set submitted_at = now() where email = v_em;
    v_ins := v_ins + 1;
  end loop;
  return jsonb_build_object('inserted', v_ins, 'skipped', to_jsonb(v_skip));
end $$;

revoke all on function public.submit_kejar_emails(text[], text) from public, anon;
grant execute on function public.submit_kejar_emails(text[], text) to authenticated;

-- 4) Pengaman terakhir: tidak boleh ada dua setoran AKTIF (bukan ditolak) untuk Gmail ekuivalen.
--    Dibuat hanya jika data lama bersih. Jika ada duplikat lama, indeks dilewati dengan NOTICE;
--    bersihkan dulu dengan query yang tertera lalu jalankan ulang file ini.
do $$
begin
  if exists (
    select 1 from public.submissions
     where status <> 'ditolak'
     group by public.normalize_gmail(email)
    having count(*) > 1
  ) then
    raise notice 'Indeks unik submissions_active_norm_uidx DILEWATI: masih ada duplikat aktif. Cek dengan: select public.normalize_gmail(email) as norm, count(*), array_agg(id) from public.submissions where status <> ''ditolak'' group by 1 having count(*) > 1;';
  else
    create unique index if not exists submissions_active_norm_uidx
      on public.submissions (public.normalize_gmail(email))
      where status <> 'ditolak';
  end if;
end $$;

-- ============================================================================
-- Migration: 20261214000000_strict_room_validation.sql
-- ============================================================================

-- =============================================================================
-- Perketat validasi setoran di SEMUA room (Good, Generate, Captcha).
-- Butuh: 20261212 (assert_feature_open) dan 20261213 (cek duplikat global).
--
-- Celah yang ditutup di server (sebelumnya hanya dijaga tampilan/klien, sehingga bisa
-- dilewati dengan memanggil RPC submit_emails langsung):
--   1. Format & domain: hanya @gmail.com / @googlemail.com, bagian lokal [a-z0-9]{6,30}
--      (tadinya domain apa pun selain 4 domain terlarang diterima).
--   2. Kepemilikan Generate: Gmail harus di-generate/diklaim OLEH AKUN PENYETOR
--      (tadinya cukup ada di cache, sehingga hasil generate milik orang lain bisa dicuri).
--   3. Maintenance fitur (setoran_gmail / setoran_captcha / generate) kini ditegakkan di server.
--   4. Label room vs jenis setoran: label Captcha tidak bisa dipakai setoran Gmail dan sebaliknya.
--   5. p_offset (dipakai untuk id & timestamp) dibatasi 0..1.000.000; p_room dan label divalidasi;
--      array kosong ditolak.
-- Baris yang ditolak otomatis (prefix alasan di bawah) tidak dihitung "pernah disetor".
-- Idempotent. Jalankan manual di Supabase SQL Editor.
-- =============================================================================

create or replace function public.cg_gmail_submitted_before(p_norm text)
returns boolean
language sql
stable
set search_path = public
as $$
  select exists (
    select 1
      from public.submissions s
     where public.normalize_gmail(s.email) = p_norm
       and not (
             s.status = 'ditolak'
         and coalesce(s.reason, '') ~* '^(Format |Domain email tidak diizinkan|Duplikat:|Bukan hasil Generate|Bukan milik|Email hasil Generate)'
       )
  );
$$;
revoke all on function public.cg_gmail_submitted_before(text) from public, anon, authenticated;

create or replace function public.submit_emails(
  p_type text, p_password text, p_emails text[],
  p_date_label text default '', p_offset integer default 0, p_room text default '')
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_admin boolean := public.is_admin();
  v_price integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_total integer := coalesce(array_length(p_emails, 1), 0);
  v_ok integer := 0;
  v_rej integer := 0;
  v_dup integer := 0;
  v_label_room text := '';
  v_room_key text;
  v_settings jsonb;
  v_is_generate boolean := false;
  v_tbl text := public.cg_stock_table_name();
  v_sql text;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked and not v_admin then raise exception 'Akun Anda diblokir!'; end if;
  if p_type is null or p_type not in ('gmail', 'captcha') then raise exception 'Jenis setoran tidak valid.'; end if;
  if v_total > 5000 then raise exception 'Maksimal 5000 email per permintaan.'; end if;
  if v_total = 0 then raise exception 'Tidak ada email untuk disetor.'; end if;
  -- Offset dipakai untuk id & timestamp baris: jangan biarkan klien memalsukannya.
  if p_offset is null or p_offset < 0 or p_offset > 1000000 then raise exception 'Offset setoran tidak valid.'; end if;
  if lower(btrim(coalesce(p_room, ''))) not in ('', 'generate', 'gmail', 'captcha') then
    raise exception 'Room tidak valid.';
  end if;
  if btrim(coalesce(p_password, '')) = '' or char_length(p_password) > 100 then
    raise exception 'Label room tidak valid.';
  end if;
  if not public.setting_not_false('communityOpen') then raise exception 'Komunitas sedang ditutup oleh admin.'; end if;

  select coalesce(data, '{}'::jsonb) into v_settings from public.app_settings where id = 'global';
  v_settings := coalesce(v_settings, '{}'::jsonb);

  v_room_key := nullif(btrim(coalesce(v_settings #>> array['passwordRooms', p_password], '')), '');
  v_label_room := lower(coalesce(v_room_key, ''));
  if v_room_key is null then
    v_room_key := case when p_type = 'captcha' then 'captcha' else 'gmail' end;
  end if;

  -- Niat room dari klien (p_room='generate') dipakai juga, sehingga setoran Generate
  -- selalu divalidasi sebagai Generate meskipun password-nya terpetakan ke room Good.
  v_is_generate := (p_type = 'gmail' and (
      lower(btrim(coalesce(p_room, ''))) = 'generate'
      or lower(v_room_key) = 'generate'
      or (position('generate' in lower(v_room_key)) > 0 and position('gmail' in lower(v_room_key)) = 0)
      or (public.is_generate_room_password(p_password) and position('gmail' in lower(v_room_key)) = 0)
  ));

  if p_type = 'captcha' then
    if not public.setting_not_false('roomCaptchaOpen') then
      raise exception 'Room Captcha sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('captchaPrice', 1000);
  elsif v_is_generate then
    if not public.setting_not_false('roomGenerateOpen') then
      raise exception 'Room Generate sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('generatePrice', public.setting_num('gmailPrice', 1500));
  else
    if not public.setting_not_false('roomGmailOpen') then
      raise exception 'Room Good sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('gmailPrice', 1500);
  end if;

  -- Label room Captcha hanya untuk setoran Captcha, dan sebaliknya.
  if p_type = 'captcha' and v_label_room not in ('', 'captcha') then
    raise exception 'Label room ini bukan untuk room Captcha.';
  end if;
  if p_type = 'gmail' and v_label_room = 'captcha' then
    raise exception 'Label room ini khusus room Captcha.';
  end if;

  -- Maintenance per fitur ikut ditegakkan di server (admin dikecualikan oleh assert_feature_open).
  if p_type = 'captcha' then
    perform public.assert_feature_open('setoran_captcha');
  elsif v_is_generate then
    perform public.assert_feature_open('generate');
  else
    perform public.assert_feature_open('setoran_gmail');
  end if;

  if public.gmail_target_reached() then
    raise exception 'Target pengumpulan Gmail telah tercapai. Setoran ditutup otomatis.';
  end if;
  if not exists (select 1 from public.storage_passwords where label = p_password and is_open) then
    raise exception 'Label room tidak aktif atau sedang ditutup oleh admin.';
  end if;

  -- Serialkan setoran yang menyentuh Gmail yang sama (bucket 0..63, terurut agar tidak deadlock).
  -- Tanpa ini, dua permintaan bersamaan bisa sama-sama lolos cek duplikat.
  perform pg_advisory_xact_lock(hashtextextended('cg_submit_gmail:' || bk::text, 0))
    from (select distinct (hashtextextended(public.normalize_gmail(lower(btrim(e))), 0) & 63) as bk
            from unnest(p_emails) as e
           where btrim(e) <> ''
           order by 1) q;

  with raw as (
    select ord::integer as ord, lower(btrim(e)) as em
      from unnest(p_emails) with ordinality as t(e, ord)
     where btrim(e) <> ''
  ), c1 as (
    select ord, em,
           public.normalize_gmail(em) as norm,
           (em ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$') as valid,
           substring(em from '(@[^@]*)$') as dom,
           substring(em from '^(.*)@[^@]*$') as loc
      from raw
  ), c2 as (
    select ord, em, norm,
           case
             when not valid then 'skip'
             when length(em) > 254 then 'badfmt'
             when dom not in ('@gmail.com', '@googlemail.com') then 'blocked'
             when position('.' in loc) > 0 then 'dot'
             when position('+' in loc) > 0 then 'plus'
             when loc !~ '^[a-z0-9]{6,30}$' then 'badfmt'
             else 'clean'
           end as cls
      from c1
  ), c3 as (
    select *,
           row_number() over (partition by (cls = 'clean'), em   order by ord) as rn_exact,
           row_number() over (partition by (cls = 'clean'), norm order by ord) as rn_norm
      from c2
  ), d as (
    select ord, em, norm,
           case
             when cls = 'skip'    then 'skip'
             when cls = 'blocked' then 'rej:Domain email tidak diizinkan'
             when cls = 'dot'     then 'rej:Format dot-trick pada Gmail tidak diizinkan'
             when cls = 'plus'    then 'rej:Format plus-alias pada Gmail tidak diizinkan'
             when cls = 'badfmt'  then 'rej:Format Gmail tidak valid: hanya huruf kecil/angka, 6-30 karakter'
             when rn_exact > 1    then 'rej:Duplikat: email sama muncul lebih dari sekali di batch ini'
             when rn_norm > 1     then 'rej:Duplikat: email ekuivalen sudah ada di batch ini'
             when public.cg_gmail_submitted_before(c3.norm)
                                  then 'rej:Duplikat: email sudah pernah disetor (status apa pun, oleh siapa pun)'
             when v_is_generate and not exists (
                    select 1 from public.generated_gmail_cache c where c.email_norm = c3.norm
                  )
                                  then 'rej:Bukan hasil Generate: email ini belum pernah di-generate di website'
             when v_is_generate and not v_admin and not exists (
                    select 1 from public.generated_gmail_cache c
                     where c.email_norm = c3.norm and c.claimed_by = v_uid
                  )
                                  then 'rej:Bukan milik Anda: Gmail ini di-generate akun lain atau belum Anda klaim'
             when v_is_generate and exists (
                    select 1 from public.generated_gmail_cache c
                     where c.email_norm = c3.norm and c.submitted = true
                  )
                                  then 'rej:Email hasil Generate ini sudah pernah disetor'
             else 'ok'
           end as verdict
      from c3
  ), ins as (
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts)
    select p_type || '_' || v_now || '_' || substr(md5(gen_random_uuid()::text), 1, 7) || '_' || (p_offset + ord - 1),
           v_uid, v_prof.email, v_prof.username, em, p_type, p_password,
           case when verdict = 'ok' then v_price else 0 end,
           case when verdict = 'ok' then 'pending' else 'ditolak' end,
           case when verdict = 'ok' then null else substr(verdict, 5) end,
           left(coalesce(p_date_label, ''), 60),
           v_now + p_offset + ord - 1
      from d
     where verdict <> 'skip'
    returning id, email, status
  )
  select count(*) filter (where status = 'pending'),
         count(*) filter (where status = 'ditolak'),
         count(*) filter (where status = 'ditolak' and coalesce(reason, '') like 'Duplikat:%')
    into v_ok, v_rej, v_dup from ins;

  if v_is_generate then
    if v_tbl is not null then
      v_sql := format($q$
        update public.%I g
           set status = 'submitted'
          from (select lower(btrim(e)) as em from unnest($2::text[]) e) x
         where public.normalize_gmail(g.email) = public.normalize_gmail(x.em)
           and g.claimed_by = $1
      $q$, v_tbl);
      execute v_sql using v_uid, p_emails;
    end if;

    insert into public.generated_gmail_cache as c
      (email_norm, email_raw, source, claimed_by, submitted, submission_id, first_at, last_at)
    select distinct on (public.normalize_gmail(s.email))
           public.normalize_gmail(s.email), lower(s.email), 'submit', v_uid, true, s.id, now(), now()
      from public.submissions s
     where s.user_id = v_uid
       and s.ts >= v_now
       and s.status = 'pending'
       and public.normalize_gmail(s.email) in (
             select public.normalize_gmail(lower(btrim(e))) from unnest(p_emails) e
           )
     order by public.normalize_gmail(s.email), s.ts desc nulls last
    on conflict (email_norm) do update set
      submitted = true,
      claimed_by = coalesce(c.claimed_by, excluded.claimed_by),
      submission_id = coalesce(excluded.submission_id, c.submission_id),
      last_at = now(),
      source = 'submit';
  end if;

  return jsonb_build_object(
    'total', v_total,
    'success', v_ok,
    'disable', v_rej,
    'duplicate', v_dup,
    'unregistered', greatest(v_total - v_ok - v_rej, 0)
  );
end;
$$;

revoke all on function public.submit_emails(text, text, text[], text, integer, text) from public, anon;
grant execute on function public.submit_emails(text, text, text[], text, integer, text) to authenticated;

-- ============================================================================
-- Migration: 20261215000000_unique_gmail_storage.sql
-- ============================================================================

-- Catatan repo: literal format Gmail memakai "trex" (nama tetap produk); database production tidak diubah oleh file ini.
-- =============================================================================
-- Satu Gmail = satu baris. Validasi duplikat WAJIB dibaca dari database.
-- Butuh: 20261212, 20261213, 20261214 sudah dijalankan.
--
-- Perubahan:
--   1. submit_emails & submit_kejar_emails hanya MENYIMPAN Gmail yang lolos semua validasi.
--      Penolakan otomatis (duplikat, format, bukan milik, bukan hasil Generate) tidak lagi
--      disimpan sebagai baris 'ditolak' -> Gmail yang sama tidak bisa menumpuk berulang kali.
--      Hasil penolakan tetap dikembalikan sebagai hitungan (success / disable / duplicate).
--   2. Indeks unik di database (pengaman terakhir, berlaku untuk semua jalur & klien mana pun):
--        - submissions: satu baris per Gmail ternormalisasi, status APA PUN (kecuali baris
--          penolakan-otomatis lama yang tersisa dari versi sebelumnya).
--        - tabel stok (gmail_stock / reg_gmail_stock): satu baris per Gmail ternormalisasi.
--      Insert yang berbalapan ditangani ON CONFLICT DO NOTHING (dihitung duplikat).
--   3. Server hanya menerima @gmail.com (googlemail.com ditolak; klien memang
--      mengonversinya ke gmail.com), sehingga satu mailbox tidak punya dua kunci berbeda.
--
-- Indeks dibuat HANYA jika data lama bersih. Jika ada duplikat lama, indeks dilewati dengan
-- NOTICE berisi query pencarian. Bersihkan dengan supabase/maintenance/cleanup_duplicate_gmail_rows.sql
-- (manual, tidak otomatis), lalu jalankan ulang file ini.
-- Idempotent. Jalankan manual di Supabase SQL Editor.
-- =============================================================================

-- 1) submit_emails (semua room Good / Generate / Captcha)
create or replace function public.submit_emails(
  p_type text, p_password text, p_emails text[],
  p_date_label text default '', p_offset integer default 0, p_room text default '')
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_admin boolean := public.is_admin();
  v_price integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_total integer := coalesce(array_length(p_emails, 1), 0);
  v_ok integer := 0;
  v_rej integer := 0;
  v_dup integer := 0;
  v_label_room text := '';
  v_ins integer := 0;
  v_okc integer := 0;
  v_rej0 integer := 0;
  v_dup0 integer := 0;
  v_race integer := 0;
  v_room_key text;
  v_settings jsonb;
  v_is_generate boolean := false;
  v_tbl text := public.cg_stock_table_name();
  v_sql text;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked and not v_admin then raise exception 'Akun Anda diblokir!'; end if;
  if p_type is null or p_type not in ('gmail', 'captcha') then raise exception 'Jenis setoran tidak valid.'; end if;
  if v_total > 5000 then raise exception 'Maksimal 5000 email per permintaan.'; end if;
  if v_total = 0 then raise exception 'Tidak ada email untuk disetor.'; end if;
  -- Offset dipakai untuk id & timestamp baris: jangan biarkan klien memalsukannya.
  if p_offset is null or p_offset < 0 or p_offset > 1000000 then raise exception 'Offset setoran tidak valid.'; end if;
  if lower(btrim(coalesce(p_room, ''))) not in ('', 'generate', 'gmail', 'captcha') then
    raise exception 'Room tidak valid.';
  end if;
  if btrim(coalesce(p_password, '')) = '' or char_length(p_password) > 100 then
    raise exception 'Label room tidak valid.';
  end if;
  if not public.setting_not_false('communityOpen') then raise exception 'Komunitas sedang ditutup oleh admin.'; end if;

  select coalesce(data, '{}'::jsonb) into v_settings from public.app_settings where id = 'global';
  v_settings := coalesce(v_settings, '{}'::jsonb);

  v_room_key := nullif(btrim(coalesce(v_settings #>> array['passwordRooms', p_password], '')), '');
  v_label_room := lower(coalesce(v_room_key, ''));
  if v_room_key is null then
    v_room_key := case when p_type = 'captcha' then 'captcha' else 'gmail' end;
  end if;

  -- Niat room dari klien (p_room='generate') dipakai juga, sehingga setoran Generate
  -- selalu divalidasi sebagai Generate meskipun password-nya terpetakan ke room Good.
  v_is_generate := (p_type = 'gmail' and (
      lower(btrim(coalesce(p_room, ''))) = 'generate'
      or lower(v_room_key) = 'generate'
      or (position('generate' in lower(v_room_key)) > 0 and position('gmail' in lower(v_room_key)) = 0)
      or (public.is_generate_room_password(p_password) and position('gmail' in lower(v_room_key)) = 0)
  ));

  if p_type = 'captcha' then
    if not public.setting_not_false('roomCaptchaOpen') then
      raise exception 'Room Captcha sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('captchaPrice', 1000);
  elsif v_is_generate then
    if not public.setting_not_false('roomGenerateOpen') then
      raise exception 'Room Generate sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('generatePrice', public.setting_num('gmailPrice', 1500));
  else
    if not public.setting_not_false('roomGmailOpen') then
      raise exception 'Room Good sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('gmailPrice', 1500);
  end if;

  -- Label room Captcha hanya untuk setoran Captcha, dan sebaliknya.
  if p_type = 'captcha' and v_label_room not in ('', 'captcha') then
    raise exception 'Label room ini bukan untuk room Captcha.';
  end if;
  if p_type = 'gmail' and v_label_room = 'captcha' then
    raise exception 'Label room ini khusus room Captcha.';
  end if;

  -- Maintenance per fitur ikut ditegakkan di server (admin dikecualikan oleh assert_feature_open).
  if p_type = 'captcha' then
    perform public.assert_feature_open('setoran_captcha');
  elsif v_is_generate then
    perform public.assert_feature_open('generate');
  else
    perform public.assert_feature_open('setoran_gmail');
  end if;

  if public.gmail_target_reached() then
    raise exception 'Target pengumpulan Gmail telah tercapai. Setoran ditutup otomatis.';
  end if;
  if not exists (select 1 from public.storage_passwords where label = p_password and is_open) then
    raise exception 'Label room tidak aktif atau sedang ditutup oleh admin.';
  end if;

  -- Serialkan setoran yang menyentuh Gmail yang sama (bucket 0..63, terurut agar tidak deadlock).
  -- Tanpa ini, dua permintaan bersamaan bisa sama-sama lolos cek duplikat.
  perform pg_advisory_xact_lock(hashtextextended('cg_submit_gmail:' || bk::text, 0))
    from (select distinct (hashtextextended(public.normalize_gmail(lower(btrim(e))), 0) & 63) as bk
            from unnest(p_emails) as e
           where btrim(e) <> ''
           order by 1) q;

  with raw as (
    select ord::integer as ord, lower(btrim(e)) as em
      from unnest(p_emails) with ordinality as t(e, ord)
     where btrim(e) <> ''
  ), c1 as (
    select ord, em,
           public.normalize_gmail(em) as norm,
           (em ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$') as valid,
           substring(em from '(@[^@]*)$') as dom,
           substring(em from '^(.*)@[^@]*$') as loc
      from raw
  ), c2 as (
    select ord, em, norm,
           case
             when not valid then 'skip'
             when length(em) > 254 then 'badfmt'
             when dom <> '@gmail.com' then 'blocked'
             when position('.' in loc) > 0 then 'dot'
             when position('+' in loc) > 0 then 'plus'
             when loc !~ '^[a-z0-9]{6,30}$' then 'badfmt'
             else 'clean'
           end as cls
      from c1
  ), c3 as (
    select *,
           row_number() over (partition by (cls = 'clean'), em   order by ord) as rn_exact,
           row_number() over (partition by (cls = 'clean'), norm order by ord) as rn_norm
      from c2
  ), d as (
    select ord, em, norm,
           case
             when cls = 'skip'    then 'skip'
             when cls = 'blocked' then 'rej:Domain email tidak diizinkan'
             when cls = 'dot'     then 'rej:Format dot-trick pada Gmail tidak diizinkan'
             when cls = 'plus'    then 'rej:Format plus-alias pada Gmail tidak diizinkan'
             when cls = 'badfmt'  then 'rej:Format Gmail tidak valid: hanya huruf kecil/angka, 6-30 karakter'
             when rn_exact > 1    then 'rej:Duplikat: email sama muncul lebih dari sekali di batch ini'
             when rn_norm > 1     then 'rej:Duplikat: email ekuivalen sudah ada di batch ini'
             when public.cg_gmail_submitted_before(c3.norm)
                                  then 'rej:Duplikat: email sudah pernah disetor (status apa pun, oleh siapa pun)'
             when v_is_generate and not exists (
                    select 1 from public.generated_gmail_cache c where c.email_norm = c3.norm
                  )
                                  then 'rej:Bukan hasil Generate: email ini belum pernah di-generate di website'
             when v_is_generate and not v_admin and not exists (
                    select 1 from public.generated_gmail_cache c
                     where c.email_norm = c3.norm and c.claimed_by = v_uid
                  )
                                  then 'rej:Bukan milik Anda: Gmail ini di-generate akun lain atau belum Anda klaim'
             when v_is_generate and exists (
                    select 1 from public.generated_gmail_cache c
                     where c.email_norm = c3.norm and c.submitted = true
                  )
                                  then 'rej:Email hasil Generate ini sudah pernah disetor'
             else 'ok'
           end as verdict
      from c3
  ), ins as (
    -- HANYA Gmail yang lolos semua validasi yang disimpan. Penolakan otomatis (duplikat, format,
    -- bukan milik, bukan hasil Generate) TIDAK disimpan: hasilnya dikembalikan sebagai hitungan,
    -- sehingga satu Gmail tidak pernah tersimpan berulang kali.
    -- ON CONFLICT DO NOTHING + indeks unik = pengaman terakhir jika dua setoran berbalapan.
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts)
    select p_type || '_' || v_now || '_' || substr(md5(gen_random_uuid()::text), 1, 7) || '_' || (p_offset + ord - 1),
           v_uid, v_prof.email, v_prof.username, em, p_type, p_password,
           v_price, 'pending', null,
           left(coalesce(p_date_label, ''), 60),
           v_now + p_offset + ord - 1
      from d
     where verdict = 'ok'
    on conflict do nothing
    returning id
  )
  select (select count(*) from ins),
         (select count(*) from d where verdict like 'rej:%'),
         (select count(*) from d where verdict like 'rej:Duplikat:%'),
         (select count(*) from d where verdict = 'ok')
    into v_ins, v_rej0, v_dup0, v_okc;

  -- Baris yang lolos validasi tetapi kalah balapan (ditolak indeks unik) dihitung duplikat.
  v_race := greatest(v_okc - v_ins, 0);
  v_ok  := v_ins;
  v_rej := v_rej0 + v_race;
  v_dup := v_dup0 + v_race;

  if v_is_generate then
    if v_tbl is not null then
      v_sql := format($q$
        update public.%I g
           set status = 'submitted'
          from (select lower(btrim(e)) as em from unnest($2::text[]) e) x
         where public.normalize_gmail(g.email) = public.normalize_gmail(x.em)
           and g.claimed_by = $1
      $q$, v_tbl);
      execute v_sql using v_uid, p_emails;
    end if;

    insert into public.generated_gmail_cache as c
      (email_norm, email_raw, source, claimed_by, submitted, submission_id, first_at, last_at)
    select distinct on (public.normalize_gmail(s.email))
           public.normalize_gmail(s.email), lower(s.email), 'submit', v_uid, true, s.id, now(), now()
      from public.submissions s
     where s.user_id = v_uid
       and s.ts >= v_now
       and s.status = 'pending'
       and public.normalize_gmail(s.email) in (
             select public.normalize_gmail(lower(btrim(e))) from unnest(p_emails) e
           )
     order by public.normalize_gmail(s.email), s.ts desc nulls last
    on conflict (email_norm) do update set
      submitted = true,
      claimed_by = coalesce(c.claimed_by, excluded.claimed_by),
      submission_id = coalesce(excluded.submission_id, c.submission_id),
      last_at = now(),
      source = 'submit';
  end if;

  return jsonb_build_object(
    'total', v_total,
    'success', v_ok,
    'disable', v_rej,
    'duplicate', v_dup,
    'unregistered', greatest(v_total - v_ok - v_rej, 0)
  );
end;
$$;

revoke all on function public.submit_emails(text, text, text[], text, integer, text) from public, anon;
grant execute on function public.submit_emails(text, text, text[], text, integer, text) to authenticated;

-- 2) submit_kejar_emails (Room Kejar Bonus): insert dijaga ON CONFLICT + indeks unik.
create or replace function public.submit_kejar_emails(p_emails text[], p_date_label text default '')
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_cfg jsonb := public.kejar_config();
  v_price integer := (v_cfg ->> 'price')::integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_ins integer := 0;
  v_skip text[] := '{}';
  v_em text;
  v_ord integer := 0;
  -- Label setoran = password/label room Kejar Bonus (kosong -> 'kejar'), supaya tampil di riwayat & admin.
  v_label text := coalesce(nullif(btrim(coalesce(v_cfg ->> 'password', '')), ''), 'kejar');
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if not (v_cfg ->> 'open')::boolean then raise exception 'Room Kejar Bonus sedang ditutup oleh admin.'; end if;
  if p_emails is null or cardinality(p_emails) = 0 then raise exception 'Tidak ada Gmail untuk disetor.'; end if;
  if cardinality(p_emails) > 200 then raise exception 'Maksimal 200 Gmail per setoran.'; end if;

  -- Kunci advisory bucket yang SAMA dengan submit_emails: setoran Kejar & setoran room lain
  -- untuk Gmail yang sama tidak bisa lolos bersamaan.
  perform pg_advisory_xact_lock(hashtextextended('cg_submit_gmail:' || bk::text, 0))
    from (select distinct (hashtextextended(public.normalize_gmail(lower(btrim(e))), 0) & 63) as bk
            from unnest(p_emails) as e
           where btrim(coalesce(e, '')) <> ''
           order by 1) q;

  foreach v_em in array p_emails loop
    v_ord := v_ord + 1;
    v_em := lower(btrim(coalesce(v_em, '')));
    if v_em !~ '^[a-z]{16}trex[0-9]{4}@gmail\.com$' then
      v_skip := array_append(v_skip, v_em || ' (format tidak valid)');
      continue;
    end if;
    if not exists (
      select 1 from public.kejar_generated g
       where g.email = v_em and g.user_id = v_uid and g.submitted_at is null
    ) then
      v_skip := array_append(v_skip, v_em || ' (bukan Gmail hasil generate Kejar Bonus, ditolak)');
      continue;
    end if;
    if public.cg_gmail_submitted_before(public.normalize_gmail(v_em)) then
      v_skip := array_append(v_skip, v_em || ' (sudah pernah disetor)');
      continue;
    end if;
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts, kejar)
    values
      ('kejar_' || v_now || '_' || v_ord || '_' || substr(md5(gen_random_uuid()::text), 1, 7),
       v_uid, v_prof.email, v_prof.username, v_em, 'gmail', v_label, v_price, 'pending', null,
       left(coalesce(p_date_label, ''), 60), v_now + v_ord, true)
    on conflict do nothing;
    if not found then
      v_skip := array_append(v_skip, v_em || ' (sudah pernah disetor)');
      continue;
    end if;
    update public.kejar_generated set submitted_at = now() where email = v_em;
    v_ins := v_ins + 1;
  end loop;
  return jsonb_build_object('inserted', v_ins, 'skipped', to_jsonb(v_skip));
end $$;

revoke all on function public.submit_kejar_emails(text[], text) from public, anon;
grant execute on function public.submit_kejar_emails(text[], text) to authenticated;

-- 3) Indeks unik submissions: satu baris per Gmail ternormalisasi (status apa pun),
--    tidak termasuk baris penolakan-otomatis lama (sisa versi sebelumnya).
do $$
begin
  if exists (
    select 1 from public.submissions
     where not (status = 'ditolak'
            and coalesce(reason, '') ~* '^(Format |Domain email tidak diizinkan|Duplikat:|Bukan hasil Generate|Bukan milik|Email hasil Generate)')
     group by public.normalize_gmail(email)
    having count(*) > 1
  ) then
    raise notice 'Indeks unik submissions_unique_norm_uidx DILEWATI: masih ada Gmail ganda di submissions. Lihat daftar: select public.normalize_gmail(email) as norm, count(*) as n, array_agg(id order by ts) as ids from public.submissions where not (status = ''ditolak'' and coalesce(reason, '''') ~* ''^(Format |Domain email tidak diizinkan|Duplikat:|Bukan hasil Generate|Bukan milik|Email hasil Generate)'') group by 1 having count(*) > 1;';
  else
    create unique index if not exists submissions_unique_norm_uidx
      on public.submissions (public.normalize_gmail(email))
      where not (status = 'ditolak'
             and coalesce(reason, '') ~* '^(Format |Domain email tidak diizinkan|Duplikat:|Bukan hasil Generate|Bukan milik|Email hasil Generate)');
    -- Indeks lama (status <> 'ditolak') sudah tercakup oleh indeks baru.
    drop index if exists public.submissions_active_norm_uidx;
  end if;
end $$;

-- 4) Indeks unik tabel stok Gmail: satu baris per Gmail ternormalisasi.
do $$
declare
  t text;
  v_dups boolean;
begin
  foreach t in array array['gmail_stock', 'reg_gmail_stock'] loop
    if to_regclass('public.' || t) is null then continue; end if;
    if not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = t and column_name = 'email') then
      continue;
    end if;
    execute format(
      'select exists (select 1 from public.%I group by public.normalize_gmail(email) having count(*) > 1)', t
    ) into v_dups;
    if coalesce(v_dups, false) then
      raise notice 'Indeks unik %_unique_norm_uidx DILEWATI: tabel % masih punya Gmail ganda (ternormalisasi).', t, t;
    else
      execute format('create unique index if not exists %I on public.%I (public.normalize_gmail(email))',
                     t || '_unique_norm_uidx', t);
    end if;
  end loop;
end $$;

-- ============================================================================
-- Migration: 20261216000000_auto_reject_duplicate_reason.sql
-- ============================================================================

-- Catatan repo: literal format Gmail memakai "trex" (nama tetap produk); database production tidak diubah oleh file ini.
-- =============================================================================
-- Satu Gmail = satu baris. Validasi duplikat WAJIB dibaca dari database.
-- Butuh: 20261212, 20261213, 20261214, 20261215 sudah dijalankan.
--
-- Perubahan 20261216 (menimpa fungsi dari 20261215):
--   A. Kolom submissions.reason (dan banned_devices.reason) dipastikan ada: memperbaiki
--      error "column reason does not exist" pada setoran Generate / Good / Kejar Bonus / Captcha.
--   B. Gmail yang sudah ada di database (duplikat) DITOLAK OTOMATIS dengan alasan
--      "Gmail sudah pernah disetorkan" dan dicatat sebagai baris 'ditolak' di riwayat member.
--      Penolakan format/domain/bukan milik tetap tidak disimpan (seperti 20261215).
--   C. Room Kejar Bonus memakai perlakuan yang sama.
--
-- Perubahan:
--   1. submit_emails & submit_kejar_emails hanya MENYIMPAN Gmail yang lolos semua validasi.
--      Penolakan otomatis (duplikat, format, bukan milik, bukan hasil Generate) tidak lagi
--      disimpan sebagai baris 'ditolak' -> Gmail yang sama tidak bisa menumpuk berulang kali.
--      Hasil penolakan tetap dikembalikan sebagai hitungan (success / disable / duplicate).
--   2. Indeks unik di database (pengaman terakhir, berlaku untuk semua jalur & klien mana pun):
--        - submissions: satu baris per Gmail ternormalisasi, status APA PUN (kecuali baris
--          penolakan-otomatis lama yang tersisa dari versi sebelumnya).
--        - tabel stok (gmail_stock / reg_gmail_stock): satu baris per Gmail ternormalisasi.
--      Insert yang berbalapan ditangani ON CONFLICT DO NOTHING (dihitung duplikat).
--   3. Server hanya menerima @gmail.com (googlemail.com ditolak; klien memang
--      mengonversinya ke gmail.com), sehingga satu mailbox tidak punya dua kunci berbeda.
--
-- Indeks dibuat HANYA jika data lama bersih. Jika ada duplikat lama, indeks dilewati dengan
-- NOTICE berisi query pencarian. Bersihkan dengan supabase/maintenance/cleanup_duplicate_gmail_rows.sql
-- (manual, tidak otomatis), lalu jalankan ulang file ini.
-- Idempotent. Jalankan manual di Supabase SQL Editor.
-- =============================================================================

-- 0) Perbaikan error "column reason does not exist" pada setoran Generate, Good, Kejar Bonus, Captcha.
--    Kolom dipastikan ada (idempotent). Jika sudah ada, tidak terjadi apa-apa.
alter table public.submissions add column if not exists reason text;
do $$
begin
  if to_regclass('public.banned_devices') is not null then
    alter table public.banned_devices add column if not exists reason text not null default '';
  end if;
end $$;

-- 1) submit_emails (semua room Good / Generate / Captcha)
create or replace function public.submit_emails(
  p_type text, p_password text, p_emails text[],
  p_date_label text default '', p_offset integer default 0, p_room text default '')
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_admin boolean := public.is_admin();
  v_price integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_total integer := coalesce(array_length(p_emails, 1), 0);
  v_ok integer := 0;
  v_rej integer := 0;
  v_dup integer := 0;
  v_label_room text := '';
  v_ins integer := 0;
  v_okc integer := 0;
  v_rej0 integer := 0;
  v_dup0 integer := 0;
  v_race integer := 0;
  v_room_key text;
  v_settings jsonb;
  v_is_generate boolean := false;
  v_tbl text := public.cg_stock_table_name();
  v_sql text;
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked and not v_admin then raise exception 'Akun Anda diblokir!'; end if;
  if p_type is null or p_type not in ('gmail', 'captcha') then raise exception 'Jenis setoran tidak valid.'; end if;
  if v_total > 5000 then raise exception 'Maksimal 5000 email per permintaan.'; end if;
  if v_total = 0 then raise exception 'Tidak ada email untuk disetor.'; end if;
  -- Offset dipakai untuk id & timestamp baris: jangan biarkan klien memalsukannya.
  if p_offset is null or p_offset < 0 or p_offset > 1000000 then raise exception 'Offset setoran tidak valid.'; end if;
  if lower(btrim(coalesce(p_room, ''))) not in ('', 'generate', 'gmail', 'captcha') then
    raise exception 'Room tidak valid.';
  end if;
  if btrim(coalesce(p_password, '')) = '' or char_length(p_password) > 100 then
    raise exception 'Label room tidak valid.';
  end if;
  if not public.setting_not_false('communityOpen') then raise exception 'Komunitas sedang ditutup oleh admin.'; end if;

  select coalesce(data, '{}'::jsonb) into v_settings from public.app_settings where id = 'global';
  v_settings := coalesce(v_settings, '{}'::jsonb);

  v_room_key := nullif(btrim(coalesce(v_settings #>> array['passwordRooms', p_password], '')), '');
  v_label_room := lower(coalesce(v_room_key, ''));
  if v_room_key is null then
    v_room_key := case when p_type = 'captcha' then 'captcha' else 'gmail' end;
  end if;

  -- Niat room dari klien (p_room='generate') dipakai juga, sehingga setoran Generate
  -- selalu divalidasi sebagai Generate meskipun password-nya terpetakan ke room Good.
  v_is_generate := (p_type = 'gmail' and (
      lower(btrim(coalesce(p_room, ''))) = 'generate'
      or lower(v_room_key) = 'generate'
      or (position('generate' in lower(v_room_key)) > 0 and position('gmail' in lower(v_room_key)) = 0)
      or (public.is_generate_room_password(p_password) and position('gmail' in lower(v_room_key)) = 0)
  ));

  if p_type = 'captcha' then
    if not public.setting_not_false('roomCaptchaOpen') then
      raise exception 'Room Captcha sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('captchaPrice', 1000);
  elsif v_is_generate then
    if not public.setting_not_false('roomGenerateOpen') then
      raise exception 'Room Generate sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('generatePrice', public.setting_num('gmailPrice', 1500));
  else
    if not public.setting_not_false('roomGmailOpen') then
      raise exception 'Room Good sedang ditutup oleh admin.';
    end if;
    v_price := public.setting_num('gmailPrice', 1500);
  end if;

  -- Label room Captcha hanya untuk setoran Captcha, dan sebaliknya.
  if p_type = 'captcha' and v_label_room not in ('', 'captcha') then
    raise exception 'Label room ini bukan untuk room Captcha.';
  end if;
  if p_type = 'gmail' and v_label_room = 'captcha' then
    raise exception 'Label room ini khusus room Captcha.';
  end if;

  -- Maintenance per fitur ikut ditegakkan di server (admin dikecualikan oleh assert_feature_open).
  if p_type = 'captcha' then
    perform public.assert_feature_open('setoran_captcha');
  elsif v_is_generate then
    perform public.assert_feature_open('generate');
  else
    perform public.assert_feature_open('setoran_gmail');
  end if;

  if public.gmail_target_reached() then
    raise exception 'Target pengumpulan Gmail telah tercapai. Setoran ditutup otomatis.';
  end if;
  if not exists (select 1 from public.storage_passwords where label = p_password and is_open) then
    raise exception 'Label room tidak aktif atau sedang ditutup oleh admin.';
  end if;

  -- Serialkan setoran yang menyentuh Gmail yang sama (bucket 0..63, terurut agar tidak deadlock).
  -- Tanpa ini, dua permintaan bersamaan bisa sama-sama lolos cek duplikat.
  perform pg_advisory_xact_lock(hashtextextended('cg_submit_gmail:' || bk::text, 0))
    from (select distinct (hashtextextended(public.normalize_gmail(lower(btrim(e))), 0) & 63) as bk
            from unnest(p_emails) as e
           where btrim(e) <> ''
           order by 1) q;

  with raw as (
    select ord::integer as ord, lower(btrim(e)) as em
      from unnest(p_emails) with ordinality as t(e, ord)
     where btrim(e) <> ''
  ), c1 as (
    select ord, em,
           public.normalize_gmail(em) as norm,
           (em ~ '^[^\s@]+@[^\s@]+\.[^\s@]+$') as valid,
           substring(em from '(@[^@]*)$') as dom,
           substring(em from '^(.*)@[^@]*$') as loc
      from raw
  ), c2 as (
    select ord, em, norm,
           case
             when not valid then 'skip'
             when length(em) > 254 then 'badfmt'
             when dom <> '@gmail.com' then 'blocked'
             when position('.' in loc) > 0 then 'dot'
             when position('+' in loc) > 0 then 'plus'
             when loc !~ '^[a-z0-9]{6,30}$' then 'badfmt'
             else 'clean'
           end as cls
      from c1
  ), c3 as (
    select *,
           row_number() over (partition by (cls = 'clean'), em   order by ord) as rn_exact,
           row_number() over (partition by (cls = 'clean'), norm order by ord) as rn_norm
      from c2
  ), d as (
    select ord, em, norm,
           case
             when cls = 'skip'    then 'skip'
             when cls = 'blocked' then 'rej:Domain email tidak diizinkan'
             when cls = 'dot'     then 'rej:Format dot-trick pada Gmail tidak diizinkan'
             when cls = 'plus'    then 'rej:Format plus-alias pada Gmail tidak diizinkan'
             when cls = 'badfmt'  then 'rej:Format Gmail tidak valid: hanya huruf kecil/angka, 6-30 karakter'
             when rn_exact > 1    then 'rej:Duplikat: email sama muncul lebih dari sekali di batch ini'
             when rn_norm > 1     then 'rej:Duplikat: email ekuivalen sudah ada di batch ini'
             when public.cg_gmail_submitted_before(c3.norm)
                                  then 'rej:Duplikat: Gmail sudah pernah disetorkan'
             when v_is_generate and not exists (
                    select 1 from public.generated_gmail_cache c where c.email_norm = c3.norm
                  )
                                  then 'rej:Bukan hasil Generate: email ini belum pernah di-generate di website'
             when v_is_generate and not v_admin and not exists (
                    select 1 from public.generated_gmail_cache c
                     where c.email_norm = c3.norm and c.claimed_by = v_uid
                  )
                                  then 'rej:Bukan milik Anda: Gmail ini di-generate akun lain atau belum Anda klaim'
             when v_is_generate and exists (
                    select 1 from public.generated_gmail_cache c
                     where c.email_norm = c3.norm and c.submitted = true
                  )
                                  then 'rej:Email hasil Generate ini sudah pernah disetor'
             else 'ok'
           end as verdict
      from c3
  ), ins as (
    -- HANYA Gmail yang lolos semua validasi yang disimpan. Penolakan otomatis (duplikat, format,
    -- bukan milik, bukan hasil Generate) TIDAK disimpan: hasilnya dikembalikan sebagai hitungan,
    -- sehingga satu Gmail tidak pernah tersimpan berulang kali.
    -- ON CONFLICT DO NOTHING + indeks unik = pengaman terakhir jika dua setoran berbalapan.
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts)
    select p_type || '_' || v_now || '_' || substr(md5(gen_random_uuid()::text), 1, 7) || '_' || (p_offset + ord - 1),
           v_uid, v_prof.email, v_prof.username, em, p_type, p_password,
           v_price, 'pending', null,
           left(coalesce(p_date_label, ''), 60),
           v_now + p_offset + ord - 1
      from d
     where verdict = 'ok'
    on conflict do nothing
    returning id
  ), ins_rej as (
    -- Gmail yang sudah ada di database (duplikat) DITOLAK OTOMATIS dan dicatat sebagai 'ditolak'
    -- dengan alasan "Gmail sudah pernah disetorkan". Baris ini dikecualikan dari indeks unik
    -- (prefix 'Duplikat:') dan dari pengecekan duplikat (cg_gmail_submitted_before).
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts)
    select p_type || '_rej_' || v_now || '_' || substr(md5(gen_random_uuid()::text), 1, 7) || '_' || (p_offset + ord - 1),
           v_uid, v_prof.email, v_prof.username, em, p_type, p_password,
           0, 'ditolak', left(substr(verdict, 5), 500),
           left(coalesce(p_date_label, ''), 60),
           v_now + p_offset + ord - 1
      from d
     where verdict like 'rej:Duplikat:%'
    returning id
  )
  select (select count(*) from ins),
         (select count(*) from d where verdict like 'rej:%'),
         (select count(*) from d where verdict like 'rej:Duplikat:%'),
         (select count(*) from d where verdict = 'ok')
    into v_ins, v_rej0, v_dup0, v_okc;

  -- Baris yang lolos validasi tetapi kalah balapan (ditolak indeks unik) dihitung duplikat.
  v_race := greatest(v_okc - v_ins, 0);
  v_ok  := v_ins;
  v_rej := v_rej0 + v_race;
  v_dup := v_dup0 + v_race;

  if v_is_generate then
    if v_tbl is not null then
      v_sql := format($q$
        update public.%I g
           set status = 'submitted'
          from (select lower(btrim(e)) as em from unnest($2::text[]) e) x
         where public.normalize_gmail(g.email) = public.normalize_gmail(x.em)
           and g.claimed_by = $1
      $q$, v_tbl);
      execute v_sql using v_uid, p_emails;
    end if;

    insert into public.generated_gmail_cache as c
      (email_norm, email_raw, source, claimed_by, submitted, submission_id, first_at, last_at)
    select distinct on (public.normalize_gmail(s.email))
           public.normalize_gmail(s.email), lower(s.email), 'submit', v_uid, true, s.id, now(), now()
      from public.submissions s
     where s.user_id = v_uid
       and s.ts >= v_now
       and s.status = 'pending'
       and public.normalize_gmail(s.email) in (
             select public.normalize_gmail(lower(btrim(e))) from unnest(p_emails) e
           )
     order by public.normalize_gmail(s.email), s.ts desc nulls last
    on conflict (email_norm) do update set
      submitted = true,
      claimed_by = coalesce(c.claimed_by, excluded.claimed_by),
      submission_id = coalesce(excluded.submission_id, c.submission_id),
      last_at = now(),
      source = 'submit';
  end if;

  return jsonb_build_object(
    'total', v_total,
    'success', v_ok,
    'disable', v_rej,
    'duplicate', v_dup,
    'unregistered', greatest(v_total - v_ok - v_rej, 0)
  );
end;
$$;

revoke all on function public.submit_emails(text, text, text[], text, integer, text) from public, anon;
grant execute on function public.submit_emails(text, text, text[], text, integer, text) to authenticated;

-- 2) submit_kejar_emails (Room Kejar Bonus): insert dijaga ON CONFLICT + indeks unik.
create or replace function public.submit_kejar_emails(p_emails text[], p_date_label text default '')
returns jsonb language plpgsql security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_cfg jsonb := public.kejar_config();
  v_price integer := (v_cfg ->> 'price')::integer;
  v_now bigint := (extract(epoch from clock_timestamp()) * 1000)::bigint;
  v_ins integer := 0;
  v_skip text[] := '{}';
  v_em text;
  v_ord integer := 0;
  -- Label setoran = password/label room Kejar Bonus (kosong -> 'kejar'), supaya tampil di riwayat & admin.
  v_label text := coalesce(nullif(btrim(coalesce(v_cfg ->> 'password', '')), ''), 'kejar');
begin
  if v_uid is null then raise exception 'Belum login.' using errcode = '28000'; end if;
  select * into v_prof from public.profiles where id = v_uid;
  if not found then raise exception 'Profil pengguna tidak ditemukan.'; end if;
  if v_prof.blocked then raise exception 'Akun Anda diblokir!'; end if;
  if not (v_cfg ->> 'open')::boolean then raise exception 'Room Kejar Bonus sedang ditutup oleh admin.'; end if;
  if p_emails is null or cardinality(p_emails) = 0 then raise exception 'Tidak ada Gmail untuk disetor.'; end if;
  if cardinality(p_emails) > 200 then raise exception 'Maksimal 200 Gmail per setoran.'; end if;

  -- Kunci advisory bucket yang SAMA dengan submit_emails: setoran Kejar & setoran room lain
  -- untuk Gmail yang sama tidak bisa lolos bersamaan.
  perform pg_advisory_xact_lock(hashtextextended('cg_submit_gmail:' || bk::text, 0))
    from (select distinct (hashtextextended(public.normalize_gmail(lower(btrim(e))), 0) & 63) as bk
            from unnest(p_emails) as e
           where btrim(coalesce(e, '')) <> ''
           order by 1) q;

  foreach v_em in array p_emails loop
    v_ord := v_ord + 1;
    v_em := lower(btrim(coalesce(v_em, '')));
    if v_em !~ '^[a-z]{16}trex[0-9]{4}@gmail\.com$' then
      v_skip := array_append(v_skip, v_em || ' (format tidak valid)');
      continue;
    end if;
    if not exists (
      select 1 from public.kejar_generated g
       where g.email = v_em and g.user_id = v_uid and g.submitted_at is null
    ) then
      v_skip := array_append(v_skip, v_em || ' (bukan Gmail hasil generate Kejar Bonus, ditolak)');
      continue;
    end if;
    if public.cg_gmail_submitted_before(public.normalize_gmail(v_em)) then
      -- Duplikat ditolak otomatis dengan alasan yang tampil di riwayat member.
      insert into public.submissions
        (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts, kejar)
      values
        ('kejar_rej_' || v_now || '_' || v_ord || '_' || substr(md5(gen_random_uuid()::text), 1, 7),
         v_uid, v_prof.email, v_prof.username, v_em, 'gmail', v_label, 0, 'ditolak',
         'Duplikat: Gmail sudah pernah disetorkan',
         left(coalesce(p_date_label, ''), 60), v_now + v_ord, true);
      v_skip := array_append(v_skip, v_em || ' (Gmail sudah pernah disetorkan, ditolak otomatis)');
      continue;
    end if;
    insert into public.submissions
      (id, user_id, user_email, username, email, type, password_used, price, status, reason, date_label, ts, kejar)
    values
      ('kejar_' || v_now || '_' || v_ord || '_' || substr(md5(gen_random_uuid()::text), 1, 7),
       v_uid, v_prof.email, v_prof.username, v_em, 'gmail', v_label, v_price, 'pending', null,
       left(coalesce(p_date_label, ''), 60), v_now + v_ord, true)
    on conflict do nothing;
    if not found then
      v_skip := array_append(v_skip, v_em || ' (sudah pernah disetor)');
      continue;
    end if;
    update public.kejar_generated set submitted_at = now() where email = v_em;
    v_ins := v_ins + 1;
  end loop;
  return jsonb_build_object('inserted', v_ins, 'skipped', to_jsonb(v_skip));
end $$;

revoke all on function public.submit_kejar_emails(text[], text) from public, anon;
grant execute on function public.submit_kejar_emails(text[], text) to authenticated;

-- 3) Indeks unik submissions: satu baris per Gmail ternormalisasi (status apa pun),
--    tidak termasuk baris penolakan-otomatis lama (sisa versi sebelumnya).
do $$
begin
  if exists (
    select 1 from public.submissions
     where not (status = 'ditolak'
            and coalesce(reason, '') ~* '^(Format |Domain email tidak diizinkan|Duplikat:|Bukan hasil Generate|Bukan milik|Email hasil Generate)')
     group by public.normalize_gmail(email)
    having count(*) > 1
  ) then
    raise notice 'Indeks unik submissions_unique_norm_uidx DILEWATI: masih ada Gmail ganda di submissions. Lihat daftar: select public.normalize_gmail(email) as norm, count(*) as n, array_agg(id order by ts) as ids from public.submissions where not (status = ''ditolak'' and coalesce(reason, '''') ~* ''^(Format |Domain email tidak diizinkan|Duplikat:|Bukan hasil Generate|Bukan milik|Email hasil Generate)'') group by 1 having count(*) > 1;';
  else
    create unique index if not exists submissions_unique_norm_uidx
      on public.submissions (public.normalize_gmail(email))
      where not (status = 'ditolak'
             and coalesce(reason, '') ~* '^(Format |Domain email tidak diizinkan|Duplikat:|Bukan hasil Generate|Bukan milik|Email hasil Generate)');
    -- Indeks lama (status <> 'ditolak') sudah tercakup oleh indeks baru.
    drop index if exists public.submissions_active_norm_uidx;
  end if;
end $$;

-- 4) Indeks unik tabel stok Gmail: satu baris per Gmail ternormalisasi.
do $$
declare
  t text;
  v_dups boolean;
begin
  foreach t in array array['gmail_stock', 'reg_gmail_stock'] loop
    if to_regclass('public.' || t) is null then continue; end if;
    if not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = t and column_name = 'email') then
      continue;
    end if;
    execute format(
      'select exists (select 1 from public.%I group by public.normalize_gmail(email) having count(*) > 1)', t
    ) into v_dups;
    if coalesce(v_dups, false) then
      raise notice 'Indeks unik %_unique_norm_uidx DILEWATI: tabel % masih punya Gmail ganda (ternormalisasi).', t, t;
    else
      execute format('create unique index if not exists %I on public.%I (public.normalize_gmail(email))',
                     t || '_unique_norm_uidx', t);
    end if;
  end loop;
end $$;

-- ============================================================================
-- Migration: 20261217000000_security_audit_hardening.sql
-- ============================================================================

-- =============================================================================
-- AUDIT KEAMANAN (kebocoran data member & admin) — pengerasan RLS & grant.
-- Butuh: 20261216 sudah dijalankan. Idempotent. Jalankan di Supabase SQL Editor.
--
-- Temuan yang diperbaiki (semua sudah dibuktikan dengan query sebagai role authenticated):
--  1. email_check_cache: policy `using (true)` membuat SEMUA member bisa membaca email
--     Gmail milik member lain beserta status cek-nya. Sekarang hanya admin.
--  2. banned_devices: policy SELECT memiliki `OR true` (selalu benar). Tabel tidak di-grant
--     ke authenticated saat ini, tetapi policy-nya salah; sekarang hanya admin.
--  3. profiles.admin_notes: catatan internal admin terbaca oleh pemilik profil (member).
--     Grant SELECT kolom dicabut untuk admin_notes; kolom lain tetap bisa dibaca seperti sebelumnya.
--     Catatan: admin_notes tidak ditampilkan di UI mana pun; hanya ditulis oleh auto-ban.
-- =============================================================================

-- 1) email_check_cache hanya untuk admin. Server (checker) memakai RPC security definer.
drop policy if exists email_check_cache_select on public.email_check_cache;
create policy email_check_cache_select on public.email_check_cache
  for select to authenticated
  using (public.is_admin());

-- 2) banned_devices: hapus `OR true`, hanya admin aktif.
drop policy if exists banned_devices_select on public.banned_devices;
create policy banned_devices_select on public.banned_devices
  for select to authenticated
  using (public.is_admin());

-- 3) profiles: cabut SELECT pada admin_notes; kolom lain dikembalikan.
revoke select on public.profiles from authenticated;
grant select (id, email, username, dana, balance, blocked, rejected_count, photo,
              created_at, updated_at, last_device_fp, last_device_ua, last_device_label, last_device_at)
  on public.profiles to authenticated;

-- ============================================================================
-- Migration: 20261218000000_primary_admin_by_email.sql
-- ============================================================================

-- =============================================================================
-- Perbaiki deteksi admin utama: UID dicari dari email di auth.users, bukan UID tetap.
-- Penyebab: UID tetap di migrasi awal tidak cocok dengan akun admin di project Supabase ini,
-- sehingga is_admin() selalu false. Fallback ke UID lama bila akunnya belum terdaftar.
-- Syarat: akun dengan email primary_super_admin_email() sudah terdaftar di Auth. Idempotent.
-- =============================================================================
create or replace function public.primary_super_admin_uid()
returns uuid language sql stable security definer set search_path = public, auth
as $$
  select coalesce(
    (select u.id from auth.users u where lower(u.email) = lower(public.primary_super_admin_email()) limit 1),
    'ffd547e1-a1a2-4e66-a895-2a27ddbcdae6'::uuid
  )
$$;

insert into public.admins (uid, email, role, is_active)
values (public.primary_super_admin_uid(), public.primary_super_admin_email(), 'super_admin', true)
on conflict (uid) do update set role = 'super_admin', is_active = true, email = excluded.email;
