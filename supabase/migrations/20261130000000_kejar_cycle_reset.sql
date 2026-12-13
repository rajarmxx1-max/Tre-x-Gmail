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
