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
