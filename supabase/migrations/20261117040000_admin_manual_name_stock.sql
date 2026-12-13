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
