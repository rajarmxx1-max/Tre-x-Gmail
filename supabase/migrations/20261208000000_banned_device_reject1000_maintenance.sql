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
