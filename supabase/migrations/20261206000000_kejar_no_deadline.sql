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
