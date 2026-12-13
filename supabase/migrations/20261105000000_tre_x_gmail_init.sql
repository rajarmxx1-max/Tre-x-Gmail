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
