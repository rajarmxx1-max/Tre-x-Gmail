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
