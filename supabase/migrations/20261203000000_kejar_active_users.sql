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
