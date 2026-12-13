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
