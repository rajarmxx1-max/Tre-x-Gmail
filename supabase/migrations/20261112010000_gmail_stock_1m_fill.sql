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
