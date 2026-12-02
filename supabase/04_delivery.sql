-- ============================================================
-- GabinBite bagian 4: DELIVERY ROUTE (5 RPC)
-- Rumus identik DeliveryRouteController (web).
-- resolveGmaps TIDAK diport: di Flutter geocoding/link-gmaps jalan
-- langsung di client (tidak ada batasan CORS seperti browser).
-- ============================================================

-- Batches ringkas (identik API mobile batches: orderByDesc created_at)
create or replace function public.gb_delivery_batches()
returns json
language sql
stable
as $$
  select coalesce(json_agg(json_build_object(
    'id', po.id, 'kode', po.kode, 'keterangan', po.keterangan, 'status', po.status
  ) order by po.created_at desc), '[]'::json)
  from gabinbite.pre_orders po;
$$;

-- Stops belum_diberikan utk satu batch (identik batchStops)
create or replace function public.gb_delivery_stops(p_batch_id integer)
returns json
language sql
stable
as $$
  select coalesce(json_agg(json_build_object(
    'id', pj.id,
    'no_faktur', pj.no_faktur,
    'nama', coalesce(pj.nama_lengkap, 'Tanpa nama'),
    'alamat', pj.alamat,
    'no_telepon', pj.no_telepon,
    'latitude', pj.latitude,
    'longitude', pj.longitude,
    'punya_titik', pj.latitude is not null and pj.longitude is not null,
    'status_penyerahan', pj.status_penyerahan
  ) order by pj.id), '[]'::json)
  from gabinbite.penjualans pj
  where pj.pre_order_id = p_batch_id
    and pj.status_penyerahan = 'belum_diberikan';
$$;

-- Dapur dari settings (identik getDapur: decode json value)
create or replace function public.gb_delivery_dapur()
returns json
language sql
stable
as $$
  select case when s.value is null then null
    else json_build_object(
      'latitude', (s.value::json->>'latitude')::float8,
      'longitude', (s.value::json->>'longitude')::float8,
      'nama', coalesce(s.value::json->>'nama', 'Dapur Gabin')) end
  from (select value from gabinbite.settings where key = 'dapur' limit 1) s;
$$;

-- Simpan titik (hasil geocode / pin manual) - identik setStopPoint
create or replace function public.gb_delivery_set_point(
  p_id integer, p_latitude numeric, p_longitude numeric,
  p_alamat text default null
)
returns json
language sql
as $$
  update gabinbite.penjualans
  set latitude = p_latitude,
      longitude = p_longitude,
      alamat = coalesce(p_alamat, alamat),
      updated_at = now()
  where id = p_id
  returning json_build_object('ok', true);
$$;

-- Tandai stop sampai: idempotent + validasi stok + potong stok + selesai
-- (identik completeStop web)
create or replace function public.gb_delivery_complete(p_id integer)
returns json
language plpgsql
as $$
declare
  v_status varchar;
  v_penyerahan varchar;
  v_errors text := '';
  v_row record;
begin
  select status, status_penyerahan into v_status, v_penyerahan
  from gabinbite.penjualans where id = p_id;

  if not found then
    raise exception 'Penjualan tidak ditemukan.';
  end if;

  -- sudah diterima? no-op (identik web)
  if v_penyerahan = 'sudah_diberikan' then
    return json_build_object('ok', true, 'status_penyerahan', 'sudah_diberikan');
  end if;

  -- validasi stok seperti fulfill
  for v_row in
    select pr.nama_produk, dp.qty, pr.stok
    from gabinbite.detail_penjualans dp
    join gabinbite.produks pr on pr.id = dp.produk_id
    where dp.penjualan_id = p_id
  loop
    if v_row.qty > v_row.stok and v_status <> 'selesai' then
      v_errors := v_errors || format(
        'Stok "%s" belum cukup (butuh %s, ada %s). Produksi dulu.',
        v_row.nama_produk, v_row.qty, v_row.stok);
    end if;
  end loop;

  if v_errors <> '' then
    raise exception '%', trim(v_errors);
  end if;

  -- potong stok + selesai (transaksi implisit per-call)
  if v_status <> 'selesai' then
    update gabinbite.produks pr
    set stok = pr.stok - dp.qty
    from gabinbite.detail_penjualans dp
    where dp.produk_id = pr.id and dp.penjualan_id = p_id;
  end if;

  update gabinbite.penjualans
  set status = 'selesai',
      status_penyerahan = 'sudah_diberikan',
      tanggal_diberikan = now(),
      updated_at = now()
  where id = p_id;

  return json_build_object('ok', true, 'status_penyerahan', 'sudah_diberikan');
end;
$$;

-- Simpan lokasi dapur (identik setDapur: updateOrInsert settings)
create or replace function public.gb_delivery_set_dapur(
  p_latitude numeric, p_longitude numeric, p_nama text default null
)
returns json
language sql
as $$
  insert into gabinbite.settings (key, value, created_at, updated_at)
  values ('dapur', json_build_object(
      'latitude', p_latitude, 'longitude', p_longitude,
      'nama', coalesce(p_nama, 'Dapur Gabin'))::text,
    now(), now())
  on conflict (key) do update
    set value = excluded.value, updated_at = now()
  returning json_build_object('ok', true);
$$;
