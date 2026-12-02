-- ============================================================
-- GabinBite: Fondasi mobile-first (Flutter x Supabase, tanpa Laravel)
-- Schema: semua rumus membaca data bisnis di schema `gabinbite`
-- (dipakai bersama web Laravel). TIDAK mengubah schema tersebut.
--
-- Jalankan di Supabase SQL Editor (atau psql) SEKALI.
-- ============================================================

-- 0. Ekstensi pgcrypto: utk digest() saat memverifikasi bcrypt
--    (gen_random_uuid sudah builtin di PG17).
create extension if not exists pgcrypto;

-- 1. helper: cari mitra id dari user yang login
--    (users tabel bisnis ada di gabinbite.users; auth.users terpisah).
create or replace function public.gb_current_mitra_id()
returns integer
language sql
stable
as $$
  select m.id
  from gabinbite.mitras m
  where m.user_id = (nullif(current_setting('request.jwt.claim.sub', true), ''))::int
  limit 1;
$$;

-- 2. helper: daftar batch ringkas (dipakai banyak modul)
create or replace function public.gb_batches()
returns table (
  id integer,
  kode varchar,
  keterangan varchar,
  tanggal_mulai date,
  tanggal_selesai date,
  status varchar,
  jumlah_pembelian bigint,
  jumlah_penjualan bigint,
  total_penjualan numeric,
  total_pembelian numeric
)
language sql
stable
as $$
  select
    po.id, po.kode, po.keterangan, po.tanggal_mulai, po.tanggal_selesai, po.status,
    count(distinct pb.id) filter (where pb.id is not null),
    count(distinct pj.id) filter (where pj.id is not null),
    coalesce(sum(distinct pj_total.total), 0),
    coalesce(sum(distinct pb_total.total), 0)
  from gabinbite.pre_orders po
  left join gabinbite.pembelians pb on pb.pre_order_id = po.id
  left join gabinbite.penjualans pj on pj.pre_order_id = po.id
  left join (
    select pre_order_id, sum(total) total from gabinbite.penjualans group by pre_order_id
  ) pj_total on pj_total.pre_order_id = po.id
  left join (
    select pre_order_id, sum(total) total from gabinbite.pembelians group by pre_order_id
  ) pb_total on pb_total.pre_order_id = po.id
  group by po.id, pj_total.total, pb_total.total
  order by po.id desc;
$$;

-- 3. helper: kode kas otomatis KAS-#### (meniru model Kas Laravel:
--    ambil angka dari kode terakhir, +1, pad 4 digit).
create or replace function public.gb_next_kas_kode()
returns varchar
language sql
volatile
as $$
  select 'KAS-' || lpad(
    coalesce(
      (select (regexp_match(kode, '-(\d+)$'))[1]::int + 1
       from gabinbite.kash
       where kode is not null
       order by id desc limit 1),
      (select coalesce(max(id), 0) + 1 from gabinbite.kash)
    )::text, 4, '0');
$$;

-- ============================================================
-- 4. DASHBOARD (basis serah terima, identik DashboardController)
-- ============================================================
create or replace function public.gb_dashboard()
returns json
language sql
stable
as $$
with batch_trend as (
  -- identik query kedua DashboardApiController: join per-baris detail
  -- (omzet/pj.total terhitung per baris detail utk yang delivered,
  --  sekali utk yang belum delivered; dp hanya join utk delivered)
  select po.id, po.kode, po.status,
    count(pj.id)::int as trx,
    coalesce(sum(pj.total), 0) as omzet,
    coalesce(sum(case when pj.tanggal_diberikan is not null
                   or pj.status_penyerahan = 'sudah_diberikan'
                 then pj.total else 0 end), 0) as pendapatan,
    coalesce(sum(dp.qty * pr.hpp), 0) as hpp
  from gabinbite.pre_orders po
  left join gabinbite.penjualans pj on pj.pre_order_id = po.id
  left join gabinbite.detail_penjualans dp
    on dp.penjualan_id = pj.id
   and (pj.tanggal_diberikan is not null or pj.status_penyerahan = 'sudah_diberikan')
  left join gabinbite.produks pr on pr.id = dp.produk_id
  group by po.id, po.kode, po.status
  order by po.id desc
  limit 6
),
summary as (
  -- identik web: pendapatan TANPA join, hpp dengan join detail
  select
    (select coalesce(sum(pj.total), 0) from gabinbite.penjualans pj
     where pj.tanggal_diberikan is not null
        or pj.status_penyerahan = 'sudah_diberikan') pendapatan,
    coalesce(sum(dp.qty * pr.hpp), 0) hpp
  from gabinbite.detail_penjualans dp
  join gabinbite.penjualans pj on pj.id = dp.penjualan_id
  join gabinbite.produks pr on pr.id = dp.produk_id
  where pj.tanggal_diberikan is not null
     or pj.status_penyerahan = 'sudah_diberikan'
),
top_produk as (
  select pr.nama_produk, sum(dp.qty)::int qty, sum(dp.subtotal) omzet
  from gabinbite.detail_penjualans dp
  join gabinbite.penjualans pj on pj.id = dp.penjualan_id
  join gabinbite.produks pr on pr.id = dp.produk_id
  where pj.tanggal_diberikan is not null
     or pj.status_penyerahan = 'sudah_diberikan'
  group by pr.id, pr.nama_produk
  order by sum(dp.qty) desc
  limit 5
)
select json_build_object(
  'batchTrend', (
    select json_agg(json_build_object(
      'id', b.id, 'kode', b.kode, 'status', b.status, 'trx', b.trx,
      'omzet', b.omzet, 'pendapatan', b.pendapatan, 'hpp', b.hpp,
      'laba', round(b.pendapatan - b.hpp, 2)))
    from batch_trend b
  ),
  'summary', (
    select json_build_object(
      'pendapatan', s.pendapatan, 'hpp', s.hpp,
      'laba', round(s.pendapatan - s.hpp, 2),
      'margin', case when s.pendapatan > 0
        then round((s.pendapatan - s.hpp) / s.pendapatan * 100, 1) else 0 end)
    from summary s
  ),
  'lowStockBahan', (
    select coalesce(json_agg(json_build_object(
      'id', x.id, 'kode', x.kode, 'nama', x.nama_bahan, 'stok', x.stok, 'satuan', x.satuan)), '[]'::json)
    from (select id, kode, nama_bahan, stok, satuan from gabinbite.bahan_bakus order by stok asc limit 5) x
  ),
  'lowStockProduk', (
    select coalesce(json_agg(json_build_object(
      'id', x.id, 'kode', x.kode, 'nama', x.nama_produk, 'stok', x.stok, 'satuan', x.satuan)), '[]'::json)
    from (select id, kode, nama_produk, stok, satuan from gabinbite.produks order by stok asc limit 5) x
  ),
  'topProduk', (
    select coalesce(json_agg(json_build_object('nama', t.nama_produk, 'qty', t.qty, 'omzet', t.omzet)), '[]'::json)
    from top_produk t
  )
);
$$;

-- ============================================================
-- 5. PENJUALAN (PO): list + create-data + store + fulfill + status + delete
--    Semua logika status/stok/kas dari PenjualanController diport utuh.
-- ============================================================

-- 5a. List penjualan (opsional filter batch)
create or replace function public.gb_sales_list(p_pre_order_id integer default null)
returns json
language sql
stable
as $$
select coalesce(json_agg(x.j), '[]'::json)
from (
  select json_build_object(
    'id', pj.id,
    'pelanggan_id', pj.pelanggan_id,
    'nama_lengkap', pj.nama_lengkap,
    'alamat', pj.alamat,
    'no_telepon', pj.no_telepon,
    'latitude', pj.latitude,
    'longitude', pj.longitude,
    'metode_pembayaran_id', pj.metode_pembayaran_id,
    'pre_order_id', pj.pre_order_id,
    'no_faktur', pj.no_faktur,
    'total', pj.total,
    'status', pj.status,
    'status_pembayaran', pj.status_pembayaran,
    'status_penyerahan', pj.status_penyerahan,
    'tanggal_bayar', pj.tanggal_bayar,
    'tanggal_diberikan', pj.tanggal_diberikan,
    'created_at', pj.created_at,
    'pelanggan', case when pl.id is null then null
      else json_build_object('id', pl.id, 'kode', pl.kode, 'nama_pelanggan', pl.nama_pelanggan) end,
    'pre_order', case when po.id is null then null
      else json_build_object('id', po.id, 'kode', po.kode, 'status', po.status) end,
    'detail_penjualans', (
      select coalesce(json_agg(json_build_object(
        'id', d.id, 'produk_id', d.produk_id, 'qty', d.qty,
        'harga_satuan', d.harga_satuan, 'subtotal', d.subtotal,
        'produk', case when pr.id is null then null
          else json_build_object('id', pr.id, 'kode', pr.kode, 'nama_produk', pr.nama_produk) end
      ) order by d.id), '[]'::json)
      from gabinbite.detail_penjualans d
      left join gabinbite.produks pr on pr.id = d.produk_id
      where d.penjualan_id = pj.id
    )
  ) j
  from gabinbite.penjualans pj
  left join gabinbite.pelanggans pl on pl.id = pj.pelanggan_id
  left join gabinbite.pre_orders po on po.id = pj.pre_order_id
  where p_pre_order_id is null or pj.pre_order_id = p_pre_order_id
  order by pj.created_at desc, pj.id desc
) x;
$$;

-- 5b. Data untuk form create (pelanggan, produk, metode bayar, batch buka)
create or replace function public.gb_sales_create_data()
returns json
language sql
stable
as $$
select json_build_object(
  'customers', (select coalesce(json_agg(json_build_object(
      'id', c.id, 'kode', c.kode, 'nama_pelanggan', c.nama_pelanggan)
    order by c.kode), '[]'::json)
  from gabinbite.pelanggans c),
  'products', (select coalesce(json_agg(json_build_object(
      'id', p.id, 'kode', p.kode, 'nama_produk', p.nama_produk, 'satuan', p.satuan,
      'stok', p.stok, 'hpp', p.hpp, 'harga_jual', p.harga_jual)
    order by p.kode), '[]'::json)
  from gabinbite.produks p),
  'payment_methods', (select coalesce(json_agg(json_build_object(
      'id', m.id, 'kode', m.kode, 'nama_metode', m.nama_metode)
    order by m.nama_metode), '[]'::json)
  from gabinbite.metode_pembayarans m),
  'batches', (select coalesce(json_agg(json_build_object(
      'id', b.id, 'kode', b.kode, 'keterangan', b.keterangan, 'status', b.status)
    order by b.tanggal_mulai desc), '[]'::json)
  from gabinbite.pre_orders b where b.status = 'buka')
);
$$;

-- 5c. Store penjualan baru.
--     Logika identik PenjualanController@store:
--     - guard batch harus buka
--     - no_faktur PO-##### (id berikutnya)
--     - kas masuk saat sudah_bayar (morph Penjualan)
--     - stok produk dipotong saat sudah_diberikan
--     returns json {ok, id, no_faktur} atau raises exception utk guard.
create or replace function public.gb_sales_store(
  p_pelanggan_id integer default null,
  p_nama_lengkap text default null,
  p_alamat text default null,
  p_no_telepon text default null,
  p_latitude numeric default null,
  p_longitude numeric default null,
  p_metode_pembayaran_id integer default null,
  p_pre_order_id integer default null,
  p_items jsonb default '[]'::jsonb,
  p_status_pembayaran text default 'belum_bayar',
  p_status_penyerahan text default 'belum_diberikan'
)
returns json
language plpgsql
as $$
declare
  v_total numeric(12,2) := 0;
  v_next_id integer;
  v_no_faktur varchar;
  v_id integer;
  v_item jsonb;
  v_batch_status varchar;
begin
  if p_metode_pembayaran_id is null then
    raise exception 'Metode pembayaran wajib dipilih.';
  end if;
  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception 'Items minimal satu produk.';
  end if;

  -- guard batch (identik web: transaksi hanya masuk batch buka)
  if p_pre_order_id is not null then
    select status into v_batch_status from gabinbite.pre_orders where id = p_pre_order_id;
    if v_batch_status is null or v_batch_status <> 'buka' then
      raise exception 'Batch pre-order sudah ditutup. Pilih batch yang masih aktif.';
    end if;
  end if;

  -- total + validasi produk ada
  for v_item in select * from jsonb_array_elements(p_items)
  loop
    if not exists (select 1 from gabinbite.produks where id = (v_item->>'produk_id')::int) then
      raise exception 'Produk % tidak ditemukan.', v_item->>'produk_id';
    end if;
    v_total := v_total + ((v_item->>'qty')::numeric * (v_item->>'harga_satuan')::numeric);
  end loop;

  -- no_faktur: PO-#####, pad 5 dari id berikutnya (identik web)
  select coalesce(max(id), 0) + 1 into v_next_id from gabinbite.penjualans;
  v_no_faktur := 'PO-' || lpad(v_next_id::text, 5, '0');

  insert into gabinbite.penjualans (
    pelanggan_id, nama_lengkap, alamat, no_telepon, latitude, longitude,
    metode_pembayaran_id, pre_order_id, no_faktur, total,
    status, status_pembayaran, status_penyerahan, tanggal_bayar, tanggal_diberikan,
    created_at, updated_at
  ) values (
    p_pelanggan_id, p_nama_lengkap, p_alamat, p_no_telepon, p_latitude, p_longitude,
    p_metode_pembayaran_id, p_pre_order_id, v_no_faktur, v_total,
    case when p_status_penyerahan = 'sudah_diberikan' then 'selesai' else 'pre_order' end,
    p_status_pembayaran, p_status_penyerahan,
    case when p_status_pembayaran = 'sudah_bayar' then now() else null end,
    case when p_status_penyerahan = 'sudah_diberikan' then now() else null end,
    now(), now()
  ) returning id into v_id;

  for v_item in select * from jsonb_array_elements(p_items)
  loop
    insert into gabinbite.detail_penjualans (
      penjualan_id, produk_id, qty, harga_satuan, subtotal, created_at, updated_at
    ) values (
      v_id,
      (v_item->>'produk_id')::int,
      (v_item->>'qty')::numeric,
      (v_item->>'harga_satuan')::numeric,
      (v_item->>'qty')::numeric * (v_item->>'harga_satuan')::numeric,
      now(), now()
    );
  end loop;

  -- kas morph: masuk saat sudah_bayar
  if p_status_pembayaran = 'sudah_bayar' then
    insert into gabinbite.kash (
      kode, tanggal, keterangan, masuk, keluar, sumber,
      kasable_type, kasable_id, created_at, updated_at
    ) values (
      public.gb_next_kas_kode(), current_date,
      'Pembayaran pre-order: ' || v_no_faktur,
      v_total, 0, 'penjualan',
      'App\\Models\\Penjualan', v_id, now(), now()
    );
  end if;

  -- stok: dipotong saat sudah_diberikan
  if p_status_penyerahan = 'sudah_diberikan' then
    for v_item in select * from jsonb_array_elements(p_items)
    loop
      update gabinbite.produks
      set stok = stok - (v_item->>'qty')::numeric
      where id = (v_item->>'produk_id')::int;
    end loop;
  end if;

  return json_build_object('ok', true, 'id', v_id, 'no_faktur', v_no_faktur);
end;
$$;

-- 5d. Fulfill: serahkan pesanan (stok dipotong, status selesai)
create or replace function public.gb_sales_fulfill(p_id integer)
returns json
language plpgsql
as $$
declare
  v_status varchar;
  v_penyerahan varchar;
  v_row record;
  v_errors text := '';
begin
  select status, status_penyerahan into v_status, v_penyerahan
  from gabinbite.penjualans where id = p_id;

  if not found then
    raise exception 'Penjualan tidak ditemukan.';
  end if;

  if v_status = 'selesai' and v_penyerahan = 'sudah_diberikan' then
    raise exception 'Pre-order ini sudah diselesaikan.';
  end if;

  -- cek stok cukup (identik web)
  for v_row in
    select pr.nama_produk, dp.qty, pr.stok
    from gabinbite.detail_penjualans dp
    join gabinbite.produks pr on pr.id = dp.produk_id
    where dp.penjualan_id = p_id
  loop
    if v_row.qty > v_row.stok and v_status <> 'selesai' then
      v_errors := v_errors || format(
        'Stok "%s" belum cukup. Dibutuhkan %s, stok jadi %s. Produksi dulu sesuai pesanan. ',
        v_row.nama_produk, v_row.qty, v_row.stok);
    end if;
  end loop;

  if v_errors <> '' then
    raise exception '%', trim(v_errors);
  end if;

  -- potong stok + update status (identik web)
  update gabinbite.produks pr
  set stok = pr.stok - dp.qty
  from gabinbite.detail_penjualans dp
  where dp.produk_id = pr.id and dp.penjualan_id = p_id and v_status <> 'selesai';

  update gabinbite.penjualans
  set status = 'selesai',
      status_penyerahan = 'sudah_diberikan',
      tanggal_diberikan = now(),
      updated_at = now()
  where id = p_id;

  return json_build_object('ok', true);
end;
$$;

-- 5e. Update status (bayar & serah) - revert stok dua arah + kas morph
--     sinkron status pembayaran. Identik PenjualanController@updateStatus.
create or replace function public.gb_sales_update_status(
  p_id integer,
  p_status_pembayaran text,
  p_status_penyerahan text
)
returns json
language plpgsql
as $$
declare
  v_old_bayar varchar;
  v_old_serah varchar;
  v_old_status varchar;
  v_tanggal_bayar timestamptz;
  v_tanggal_diberikan timestamptz;
  v_status varchar;
  v_total numeric;
  v_no_faktur varchar;
begin
  select status_pembayaran, status_penyerahan, status, tanggal_bayar, tanggal_diberikan, total, no_faktur
  into v_old_bayar, v_old_serah, v_old_status, v_tanggal_bayar, v_tanggal_diberikan, v_total, v_no_faktur
  from gabinbite.penjualans where id = p_id;

  if not found then
    raise exception 'Penjualan tidak ditemukan.';
  end if;

  -- tanggal bayar
  if p_status_pembayaran = 'sudah_bayar' and v_tanggal_bayar is null then
    v_tanggal_bayar := now();
  elsif p_status_pembayaran = 'belum_bayar' then
    v_tanggal_bayar := null;
  end if;

  -- tanggal serah + stok dua arah
  if p_status_penyerahan = 'sudah_diberikan' and v_tanggal_diberikan is null then
    v_tanggal_diberikan := now();
    if v_old_status <> 'selesai' then
      update gabinbite.produks pr
      set stok = pr.stok - dp.qty
      from gabinbite.detail_penjualans dp
      where dp.produk_id = pr.id and dp.penjualan_id = p_id;
      v_status := 'selesai';
    end if;
  elsif p_status_penyerahan = 'belum_diberikan' and v_tanggal_diberikan is not null then
    v_tanggal_diberikan := null;
    -- revert stok (dikembalikan)
    update gabinbite.produks pr
    set stok = pr.stok + dp.qty
    from gabinbite.detail_penjualans dp
    where dp.produk_id = pr.id and dp.penjualan_id = p_id;
    if v_old_status = 'selesai' then
      v_status := 'pre_order';
    end if;
  elsif p_status_penyerahan = 'belum_diberikan' then
    v_tanggal_diberikan := null;
    if v_old_status = 'selesai' then
      v_status := 'pre_order';
    end if;
  end if;

  update gabinbite.penjualans
  set status_pembayaran = p_status_pembayaran,
      status_penyerahan = p_status_penyerahan,
      tanggal_bayar = v_tanggal_bayar,
      tanggal_diberikan = v_tanggal_diberikan,
      status = coalesce(v_status, status),
      updated_at = now()
  where id = p_id;

  -- kas morph sinkron status pembayaran (updateOrCreate ala Laravel:
  -- jika ada baris morph penjualan ini -> update; kalau tidak -> insert)
  if p_status_pembayaran = 'sudah_bayar' then
    update gabinbite.kash
    set masuk = v_total, keluar = 0, tanggal = current_date,
        keterangan = 'Pembayaran pre-order: ' || v_no_faktur, updated_at = now()
    where kasable_type = 'App\\Models\\Penjualan' and kasable_id = p_id;

    if not found then
      insert into gabinbite.kash (
        kode, tanggal, keterangan, masuk, keluar, sumber,
        kasable_type, kasable_id, created_at, updated_at
      ) values (
        public.gb_next_kas_kode(), current_date,
        'Pembayaran pre-order: ' || v_no_faktur,
        v_total, 0, 'penjualan', 'App\\Models\\Penjualan', p_id, now(), now()
      );
    end if;
  else
    delete from gabinbite.kash
    where kasable_type = 'App\\Models\\Penjualan' and kasable_id = p_id;
  end if;

  return json_build_object('ok', true);
end;
$$;

-- 5f. Hapus penjualan: revert stok jika selesai + hapus kas morph.
create or replace function public.gb_sales_destroy(p_id integer)
returns json
language plpgsql
as $$
declare
  v_status varchar;
begin
  select status into v_status from gabinbite.penjualans where id = p_id;
  if not found then
    raise exception 'Penjualan tidak ditemukan.';
  end if;

  if v_status = 'selesai' then
    update gabinbite.produks pr
    set stok = pr.stok + dp.qty
    from gabinbite.detail_penjualans dp
    where dp.produk_id = pr.id and dp.penjualan_id = p_id;
  end if;

  delete from gabinbite.kash where kasable_type = 'App\\Models\\Penjualan' and kasable_id = p_id;
  delete from gabinbite.detail_penjualans where penjualan_id = p_id;
  delete from gabinbite.penjualans where id = p_id;

  return json_build_object('ok', true);
end;
$$;

-- ============================================================
-- 6. PEMBELIAN: list + create-data + store (split bill auto) + destroy
--    TANPA entri kas (identik web).
-- ============================================================

-- 6a. ensure_trio: pastikan 3 mitra ada (N, W, F) - meniru Mitra::ensureTrio
--     TANPA membuat user (mobile tdk butuh; mitra tidak login per-mitra).
create or replace function public.gb_ensure_trio()
returns void
language plpgsql
as $$
begin
  insert into gabinbite.mitras (kode, nama, created_at, updated_at)
  select 'N', 'Nalwa', now(), now()
  where not exists (select 1 from gabinbite.mitras where kode = 'N');
  insert into gabinbite.mitras (kode, nama, created_at, updated_at)
  select 'W', 'Widya', now(), now()
  where not exists (select 1 from gabinbite.mitras where kode = 'W');
  insert into gabinbite.mitras (kode, nama, created_at, updated_at)
  select 'F', 'Fahmi', now(), now()
  where not exists (select 1 from gabinbite.mitras where kode = 'F');
end;
$$;

-- 6b. create split bill utk pembelian dana pribadi.
--     Presisi sen: bagi rata di cent, sisa ke pembayar (index by kode asc).
create or replace function public.gb_split_create_for_pembelian(
  p_pembelian_id integer,
  p_payer_mitra_id integer,
  p_total numeric
)
returns void
language plpgsql
as $$
declare
  v_total_cents bigint := round(p_total * 100)::bigint;
  v_count integer;
  v_base bigint;
  v_remainder bigint;
  v_mitra record;
  v_idx integer := 0;
  v_payer_idx integer := 0;
begin
  perform public.gb_ensure_trio();

  -- hapus split lama utk pembelian ini (anti duplikat)
  delete from gabinbite.split_tagihans where pembelian_id = p_pembelian_id;

  select count(*) into v_count from gabinbite.mitras;
  if v_count = 0 then
    return;
  end if;

  v_base := v_total_cents / v_count;
  v_remainder := v_total_cents % v_count;

  -- index pembayar (urut kode, identik web orderBy kode)
  for v_mitra in select id from gabinbite.mitras order by kode
  loop
    if v_mitra.id = p_payer_mitra_id then
      v_payer_idx := v_idx;
    end if;
    v_idx := v_idx + 1;
  end loop;

  v_idx := 0;
  for v_mitra in select id from gabinbite.mitras order by kode
  loop
    insert into gabinbite.split_tagihans (
      pembelian_id, mitra_id, bagian, status, lunas_at, created_at, updated_at
    ) values (
      p_pembelian_id,
      v_mitra.id,
      (v_base + case when v_idx = v_payer_idx then v_remainder else 0 end)::numeric / 100,
      case when v_mitra.id = p_payer_mitra_id then 'lunas' else 'belum_lunas' end,
      case when v_mitra.id = p_payer_mitra_id then now() else null end,
      now(), now()
    );
    v_idx := v_idx + 1;
  end loop;
end;
$$;

-- 6c. List pembelian (dengan split + detail + hutang)
create or replace function public.gb_purchases_list(p_pre_order_id integer default null)
returns json
language sql
stable
as $$
select coalesce(json_agg(x.j), '[]'::json)
from (
  select json_build_object(
    'id', pb.id,
    'pemasok_id', pb.pemasok_id,
    'mitra_id', pb.mitra_id,
    'pre_order_id', pb.pre_order_id,
    'nama_pembelian', pb.nama_pembelian,
    'total', pb.total,
    'sumber_dana', pb.sumber_dana,
    'created_at', pb.created_at,
    'pemasok', case when ps.id is null then null
      else json_build_object('id', ps.id, 'kode', ps.kode, 'nama_pemasok', ps.nama_pemasok) end,
    'mitra', case when m.id is null then null
      else json_build_object('id', m.id, 'kode', m.kode, 'nama', m.nama) end,
    'pre_order', case when po.id is null then null
      else json_build_object('id', po.id, 'kode', po.kode, 'status', po.status) end,
    'detail_pembelians', (
      select coalesce(json_agg(json_build_object(
        'id', d.id, 'bahan_baku_id', d.bahan_baku_id, 'qty', d.qty, 'satuan', d.satuan,
        'harga_satuan', d.harga_satuan, 'subtotal', d.subtotal,
        'bahan_baku', case when bb.id is null then null
          else json_build_object('id', bb.id, 'kode', bb.kode, 'nama_bahan', bb.nama_bahan) end
      ) order by d.id), '[]'::json)
      from gabinbite.detail_pembelians d
      left join gabinbite.bahan_bakus bb on bb.id = d.bahan_baku_id
      where d.pembelian_id = pb.id
    ),
    'split_tagihans', (
      select coalesce(json_agg(json_build_object(
        'id', s.id, 'mitra_id', s.mitra_id, 'bagian', s.bagian, 'status', s.status,
        'mitra', json_build_object('id', sm.id, 'kode', sm.kode, 'nama', sm.nama)
      ) order by s.id), '[]'::json)
      from gabinbite.split_tagihans s
      join gabinbite.mitras sm on sm.id = s.mitra_id
      where s.pembelian_id = pb.id
    ),
    'hutang', (
      select json_build_object('id', h.id, 'nominal', h.nominal, 'status', h.status)
      from gabinbite.hutangs h where h.pembelian_id = pb.id limit 1
    )
  ) j
  from gabinbite.pembelians pb
  left join gabinbite.pemasoks ps on ps.id = pb.pemasok_id
  left join gabinbite.mitras m on m.id = pb.mitra_id
  left join gabinbite.pre_orders po on po.id = pb.pre_order_id
  where p_pre_order_id is null or pb.pre_order_id = p_pre_order_id
  order by pb.created_at desc, pb.id desc
) x;
$$;

-- 6d. create-data pembelian
create or replace function public.gb_purchases_create_data()
returns json
language sql
stable
as $$
select json_build_object(
  'suppliers', (select coalesce(json_agg(json_build_object(
      'id', s.id, 'kode', s.kode, 'nama_pemasok', s.nama_pemasok)
    order by s.kode), '[]'::json)
  from gabinbite.pemasoks s),
  'materials', (select coalesce(json_agg(json_build_object(
      'id', b.id, 'kode', b.kode, 'nama_bahan', b.nama_bahan, 'satuan', b.satuan,
      'stok', b.stok, 'harga_satuan', b.harga_satuan)
    order by b.kode), '[]'::json)
  from gabinbite.bahan_bakus b),
  'payment_methods', (select coalesce(json_agg(json_build_object(
      'id', m.id, 'kode', m.kode, 'nama_metode', m.nama_metode)
    order by m.nama_metode), '[]'::json)
  from gabinbite.metode_pembayarans m),
  'mitras', (select coalesce(json_agg(json_build_object(
      'id', m.id, 'kode', m.kode, 'nama', m.nama)
    order by m.kode), '[]'::json)
  from gabinbite.mitras m),
  'batches', (select coalesce(json_agg(json_build_object(
      'id', b.id, 'kode', b.kode, 'keterangan', b.keterangan, 'status', b.status)
    order by b.tanggal_mulai desc), '[]'::json)
  from gabinbite.pre_orders b where b.status = 'buka')
);
$$;

-- 6e. Store pembelian.
--     - guard batch buka
--     - tambah stok bahan per item
--     - sumber_dana pribadi -> auto split bill (presisi sen)
--     - TANPA entri kas (identik web)
create or replace function public.gb_purchases_store(
  p_pemasok_id integer,
  p_metode_pembayaran_id integer,
  p_sumber_dana text,
  p_mitra_id integer default null,
  p_nama_pembelian text default null,
  p_pre_order_id integer default null,
  p_items jsonb default '[]'::jsonb
)
returns json
language plpgsql
as $$
declare
  v_id integer;
  v_item jsonb;
  v_total numeric(12,2) := 0;
  v_batch_status varchar;
begin
  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception 'Items minimal satu bahan.';
  end if;
  if p_sumber_dana not in ('pribadi', 'simpanan_usaha') then
    raise exception 'Sumber dana harus pribadi atau simpanan_usaha.';
  end if;
  if p_sumber_dana = 'pribadi' and p_mitra_id is null then
    raise exception 'Mitra wajib dipilih untuk dana pribadi.';
  end if;

  if p_pre_order_id is not null then
    select status into v_batch_status from gabinbite.pre_orders where id = p_pre_order_id;
    if v_batch_status is null or v_batch_status <> 'buka' then
      raise exception 'Batch pre-order sudah ditutup. Pilih batch yang masih aktif.';
    end if;
  end if;

  -- validasi bahan + total
  for v_item in select * from jsonb_array_elements(p_items)
  loop
    if not exists (select 1 from gabinbite.bahan_bakus where id = (v_item->>'bahan_baku_id')::int) then
      raise exception 'Bahan baku % tidak ditemukan.', v_item->>'bahan_baku_id';
    end if;
    v_total := v_total + ((v_item->>'qty_masuk_stok')::numeric * (v_item->>'harga_satuan')::numeric);
  end loop;

  insert into gabinbite.pembelians (
    pemasok_id, metode_pembayaran_id, mitra_id, pre_order_id, nama_pembelian,
    total, sumber_dana, created_at, updated_at
  ) values (
    p_pemasok_id, p_metode_pembayaran_id,
    case when p_sumber_dana = 'pribadi' then p_mitra_id else null end,
    p_pre_order_id, p_nama_pembelian, v_total, p_sumber_dana, now(), now()
  ) returning id into v_id;

  for v_item in select * from jsonb_array_elements(p_items)
  loop
    insert into gabinbite.detail_pembelians (
      pembelian_id, bahan_baku_id, qty, satuan, harga_satuan, subtotal, created_at, updated_at
    ) select
      v_id,
      (v_item->>'bahan_baku_id')::int,
      (v_item->>'qty_masuk_stok')::numeric,
      bb.satuan,
      (v_item->>'harga_satuan')::numeric,
      (v_item->>'qty_masuk_stok')::numeric * (v_item->>'harga_satuan')::numeric,
      now(), now()
    from gabinbite.bahan_bakus bb where bb.id = (v_item->>'bahan_baku_id')::int;

    update gabinbite.bahan_bakus
    set stok = stok + (v_item->>'qty_masuk_stok')::numeric
    where id = (v_item->>'bahan_baku_id')::int;
  end loop;

  -- split bill hanya saat dana pribadi
  if p_sumber_dana = 'pribadi' then
    perform public.gb_split_create_for_pembelian(v_id, p_mitra_id, v_total);
  end if;

  return json_build_object('ok', true, 'id', v_id);
end;
$$;

-- 6f. Hapus pembelian: revert stok + hapus split bill (identik web).
create or replace function public.gb_purchases_destroy(p_id integer)
returns json
language plpgsql
as $$
begin
  if not exists (select 1 from gabinbite.pembelians where id = p_id) then
    raise exception 'Pembelian tidak ditemukan.';
  end if;

  -- revert stok bahan
  update gabinbite.bahan_bakus bb
  set stok = bb.stok - d.qty
  from gabinbite.detail_pembelians d
  where d.bahan_baku_id = bb.id and d.pembelian_id = p_id;

  delete from gabinbite.split_tagihans where pembelian_id = p_id;
  delete from gabinbite.detail_pembelians where pembelian_id = p_id;
  delete from gabinbite.pembelians where id = p_id;

  return json_build_object('ok', true);
end;
$$;

-- ============================================================
-- 7. SPLIT BILL: balances + obligations + settle + transfer + adjustment
--    Rumus identik SplitBillService (saldo sen presisi).
-- ============================================================

-- 7a. balances per mitra (identik SplitBillService::balances)
create or replace function public.gb_split_balances(p_pre_order_id integer default null)
returns json
language sql
stable
as $$
select coalesce(json_agg(json_build_object(
  'id', m.id, 'nama', m.nama, 'kode', m.kode,
  'user_id', m.user_id,
  'dibayar', coalesce(f.belanja, 0),
  'bagian', coalesce(f.bagian, 0),
  'dana_pribadi_masuk', coalesce(f.dp_masuk, 0),
  'dana_pribadi_keluar', coalesce(f.dp_keluar, 0),
  'penyesuaian', coalesce(f.penyesuaian, 0),
  'transfer_keluar', coalesce(tf.keluar, 0),
  'transfer_masuk', coalesce(tf.masuk, 0),
  'saldo', coalesce(f.belanja, 0) + coalesce(f.dp_masuk, 0) - coalesce(f.dp_keluar, 0)
    - coalesce(f.bagian, 0) + coalesce(f.penyesuaian, 0)
    + coalesce(tf.masuk, 0) - coalesce(tf.keluar, 0)
)), '[]'::json)
from gabinbite.mitras m
left join lateral (
  select
    (select sum(total) from gabinbite.pembelians pb
     where pb.mitra_id = m.id
       and (p_pre_order_id is null or pb.pre_order_id = p_pre_order_id)) belanja,
    (select sum(st.bagian) from gabinbite.split_tagihans st
     join gabinbite.pembelians pb on pb.id = st.pembelian_id
     where st.mitra_id = m.id
       and (p_pre_order_id is null or pb.pre_order_id = p_pre_order_id)) bagian,
    (select sum(case when k.masuk > 0 then k.masuk else 0 end)
     from gabinbite.kash k
     where k.sumber_dana = 'pribadi' and k.mitra_id = m.id
       and p_pre_order_id is null) dp_masuk,
    (select sum(case when k.keluar > 0 then k.keluar else 0 end)
     from gabinbite.kash k
     where k.sumber_dana = 'pribadi' and k.mitra_id = m.id
       and p_pre_order_id is null) dp_keluar,
    (select sum(mp.nominal) from gabinbite.mitra_penyesuaians mp
     where mp.mitra_id = m.id
       and (p_pre_order_id is null or mp.pre_order_id = p_pre_order_id)) penyesuaian
) f on true
left join lateral (
  select
    (select sum(nominal) from gabinbite.mitra_transfers t
     where t.dari_mitra_id = m.id
       and (p_pre_order_id is null or t.pre_order_id = p_pre_order_id)) keluar,
    (select sum(nominal) from gabinbite.mitra_transfers t
     where t.ke_mitra_id = m.id
       and (p_pre_order_id is null or t.pre_order_id = p_pre_order_id)) masuk
) tf on true;
$$;

-- 7b. obligations: matriks tunggakan antar mitra
--     (identik SplitBillService::memberObligations)
create or replace function public.gb_split_obligations(p_pre_order_id integer default null)
returns json
language plpgsql
stable
as $$
declare
  v_result json;
begin
  with pairs as (
    select st.mitra_id debtor, pb.mitra_id creditor, sum(st.bagian) total
    from gabinbite.split_tagihans st
    join gabinbite.pembelians pb on pb.id = st.pembelian_id
    where st.status = 'belum_lunas'
      and (p_pre_order_id is null or pb.pre_order_id = p_pre_order_id)
    group by st.mitra_id, pb.mitra_id
  ),
  clean as (
    select * from pairs where debtor <> creditor
  )
  select json_build_object(
    'mitras', (select coalesce(json_agg(json_build_object(
        'id', m.id, 'nama', m.nama, 'kode', m.kode) order by m.kode), '[]'::json)
      from gabinbite.mitras m),
    'matrix', (
      select coalesce(json_object_agg(debtor, json_build_object(creditor, total)), '{}'::json)
      from clean),
    'totalByDebtor', (
      select coalesce(json_object_agg(debtor, total), '{}'::json)
      from (select debtor, sum(total) total from clean group by debtor) x),
    'totalByCreditor', (
      select coalesce(json_object_agg(creditor, total), '{}'::json)
      from (select creditor, sum(total) total from clean group by creditor) y),
    'grandTotal', (select coalesce(sum(total), 0) from clean)
  ) into v_result;

  return v_result;
end;
$$;

-- 7c. settle split tagihan
create or replace function public.gb_split_settle(p_split_id integer)
returns json
language sql
as $$
update gabinbite.split_tagihans
set status = 'lunas', lunas_at = now(), updated_at = now()
where id = p_split_id
returning json_build_object('ok', true, 'id', id);
$$;

-- 7d. transfer CRUD
create or replace function public.gb_transfer_store(
  p_dari_mitra_id integer, p_ke_mitra_id integer, p_nominal numeric,
  p_tanggal date, p_pre_order_id integer default null, p_keterangan text default null
)
returns json
language sql
as $$
insert into gabinbite.mitra_transfers (
  dari_mitra_id, ke_mitra_id, nominal, tanggal, pre_order_id, keterangan, created_at, updated_at
) values (p_dari_mitra_id, p_ke_mitra_id, p_nominal, p_tanggal, p_pre_order_id, p_keterangan, now(), now())
returning json_build_object('ok', true, 'id', id);
$$;

create or replace function public.gb_transfer_update(
  p_id integer, p_dari_mitra_id integer, p_ke_mitra_id integer, p_nominal numeric,
  p_tanggal date, p_pre_order_id integer default null, p_keterangan text default null
)
returns json
language sql
as $$
update gabinbite.mitra_transfers
set dari_mitra_id = p_dari_mitra_id, ke_mitra_id = p_ke_mitra_id,
    nominal = p_nominal, tanggal = p_tanggal, pre_order_id = p_pre_order_id,
    keterangan = p_keterangan, updated_at = now()
where id = p_id
returning json_build_object('ok', true);
$$;

create or replace function public.gb_transfer_destroy(p_id integer)
returns json
language sql
as $$
delete from gabinbite.mitra_transfers where id = p_id
returning json_build_object('ok', true);
$$;

-- 7e. penyesuaian CRUD
create or replace function public.gb_adjustment_store(
  p_mitra_id integer, p_nominal numeric, p_tanggal date,
  p_pre_order_id integer default null, p_keterangan text default null
)
returns json
language sql
as $$
insert into gabinbite.mitra_penyesuaians (
  mitra_id, pre_order_id, nominal, tanggal, keterangan, created_at, updated_at
) values (p_mitra_id, p_pre_order_id, p_nominal, p_tanggal, p_keterangan, now(), now())
returning json_build_object('ok', true, 'id', id);
$$;

create or replace function public.gb_adjustment_update(
  p_id integer, p_mitra_id integer, p_nominal numeric, p_tanggal date,
  p_pre_order_id integer default null, p_keterangan text default null
)
returns json
language sql
as $$
update gabinbite.mitra_penyesuaians
set mitra_id = p_mitra_id, nominal = p_nominal, tanggal = p_tanggal,
    pre_order_id = p_pre_order_id, keterangan = p_keterangan, updated_at = now()
where id = p_id
returning json_build_object('ok', true);
$$;

create or replace function public.gb_adjustment_destroy(p_id integer)
returns json
language sql
as $$
delete from gabinbite.mitra_penyesuaians where id = p_id
returning json_build_object('ok', true);
$$;

-- 7f. gabungan split-bill index (1 RPC utk 1 screen)
create or replace function public.gb_split_index(p_pre_order_id integer default null)
returns json
language sql
stable
as $$
select json_build_object(
  'mitras', (select coalesce(json_agg(json_build_object(
      'id', m.id, 'kode', m.kode, 'nama', m.nama, 'user_id', m.user_id)
    order by m.kode), '[]'::json)
  from gabinbite.mitras m),
  'balances', public.gb_split_balances(p_pre_order_id),
  'obligations', public.gb_split_obligations(p_pre_order_id),
  'adjustments', (select coalesce(json_agg(json_build_object(
      'id', a.id, 'mitra_id', a.mitra_id, 'nominal', a.nominal, 'tanggal', a.tanggal,
      'pre_order_id', a.pre_order_id, 'keterangan', a.keterangan,
      'mitra', json_build_object('id', am.id, 'kode', am.kode, 'nama', am.nama))
    order by a.tanggal desc, a.id desc), '[]'::json)
  from gabinbite.mitra_penyesuaians a
  join gabinbite.mitras am on am.id = a.mitra_id
  where (p_pre_order_id is null or a.pre_order_id = p_pre_order_id)),
  'transfers', (select coalesce(json_agg(json_build_object(
      'id', t.id, 'dari_mitra_id', t.dari_mitra_id, 'ke_mitra_id', t.ke_mitra_id,
      'nominal', t.nominal, 'tanggal', t.tanggal, 'pre_order_id', t.pre_order_id,
      'keterangan', t.keterangan,
      'dari_mitra', json_build_object('id', dm.id, 'kode', dm.kode, 'nama', dm.nama),
      'ke_mitra', json_build_object('id', km.id, 'kode', km.kode, 'nama', km.nama))
    order by t.tanggal desc, t.id desc), '[]'::json)
  from gabinbite.mitra_transfers t
  join gabinbite.mitras dm on dm.id = t.dari_mitra_id
  join gabinbite.mitras km on km.id = t.ke_mitra_id
  where (p_pre_order_id is null or t.pre_order_id = p_pre_order_id)),
  'batches', (select coalesce(json_agg(json_build_object(
      'id', b.id, 'kode', b.kode, 'keterangan', b.keterangan, 'status', b.status)
    order by b.created_at desc), '[]'::json)
  from gabinbite.pre_orders b)
);
$$;
