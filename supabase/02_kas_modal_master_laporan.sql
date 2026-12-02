-- ============================================================
-- GabinBite bagian 2: Kas, Modal, Batch, Koreksi Stok, Master Data,
-- Produksi, Piutang/Hutang, dan 3 Laporan (rumus identik web).
-- ============================================================

-- ============================================================
-- 8. KAS: list + metrics + store + destroy
--    (morph kasable_type disimpan sbg string pendek 'penjualan'/
--     'pembelian'/'pembayaran_piutang'/'pembayaran_hutang' —
--     data legacy ada yg NULL, scope batch mengikuti forPreOrder web:
--     hanya kas dengan morph penjualan/pembelian di batch tsb.)
-- ============================================================

-- helper: scope kas per batch (identik Kas::scopeForPreOrder)
create or replace function public.gb_kas_for_batch(p_pre_order_id integer)
returns setof gabinbite.kash
language sql
stable
as $$
  select k.*
  from gabinbite.kash k
  where p_pre_order_id is null
     or (
       (k.kasable_type = 'App\\Models\\Penjualan' and k.kasable_id in (
          select id from gabinbite.penjualans where pre_order_id = p_pre_order_id))
       or (k.kasable_type = 'App\\Models\\Pembelian' and k.kasable_id in (
          select id from gabinbite.pembelians where pre_order_id = p_pre_order_id))
     );
$$;

create or replace function public.gb_kas_index(p_pre_order_id integer default null)
returns json
language sql
stable
as $$
select json_build_object(
  'transactions', (
    select coalesce(json_agg(json_build_object(
      'id', k.id, 'kode', k.kode, 'tanggal', k.tanggal, 'keterangan', k.keterangan,
      'masuk', k.masuk, 'keluar', k.keluar, 'sumber', k.sumber,
      'sumber_dana', k.sumber_dana, 'mitra_id', k.mitra_id,
      'kasable_type', k.kasable_type, 'kasable_id', k.kasable_id,
      'created_at', k.created_at
    ) order by coalesce(k.tanggal, k.created_at::date) desc, k.created_at desc, k.id desc), '[]'::json)
    from public.gb_kas_for_batch(p_pre_order_id) k
  ),
  'mitras', (select coalesce(json_agg(json_build_object(
      'id', m.id, 'kode', m.kode, 'nama', m.nama) order by m.kode), '[]'::json)
    from gabinbite.mitras m),
  'metrics', (
    select json_build_object(
      'totalMasuk', coalesce(sum(k.masuk), 0),
      'totalKeluar', coalesce(sum(k.keluar), 0),
      'saldoSaatIni', coalesce(sum(k.masuk), 0) - coalesce(sum(k.keluar), 0))
    from public.gb_kas_for_batch(p_pre_order_id) k
  )
);
$$;

-- store penyesuaian kas manual (sumber 'lainnya')
create or replace function public.gb_kas_store(
  p_tanggal date, p_tipe_penyesuaian text, p_nominal numeric,
  p_keterangan text, p_sumber_dana text default 'simpanan_usaha',
  p_mitra_id integer default null
)
returns json
language plpgsql
as $$
declare
  v_id integer;
begin
  if p_tipe_penyesuaian not in ('masuk', 'keluar') then
    raise exception 'Tipe penyesuaian harus masuk atau keluar.';
  end if;
  if p_nominal < 0 then
    raise exception 'Nominal tidak boleh minus.';
  end if;
  if p_sumber_dana = 'pribadi' and p_mitra_id is null then
    raise exception 'Mitra wajib dipilih untuk dana pribadi.';
  end if;

  insert into gabinbite.kash (
    kode, tanggal, keterangan, masuk, keluar, sumber, sumber_dana, mitra_id,
    created_at, updated_at
  ) values (
    public.gb_next_kas_kode(), p_tanggal, p_keterangan,
    case when p_tipe_penyesuaian = 'masuk' then p_nominal else 0 end,
    case when p_tipe_penyesuaian = 'keluar' then p_nominal else 0 end,
    'lainnya', p_sumber_dana, case when p_sumber_dana = 'pribadi' then p_mitra_id end,
    now(), now()
  ) returning id into v_id;

  return json_build_object('ok', true, 'id', v_id);
end;
$$;

-- destroy: hanya sumber 'lainnya' boleh dihapus (identik web)
create or replace function public.gb_kas_destroy(p_id integer)
returns json
language plpgsql
as $$
declare
  v_sumber varchar;
begin
  select sumber into v_sumber from gabinbite.kash where id = p_id;
  if not found then
    raise exception 'Transaksi tidak ditemukan.';
  end if;
  if v_sumber <> 'lainnya' then
    raise exception 'Transaksi otomatis hanya bisa dihapus dari sumbernya (penjualan/piutang/hutang).';
  end if;
  delete from gabinbite.kash where id = p_id;
  return json_build_object('ok', true);
end;
$$;

-- ============================================================
-- 9. MODAL: index + CRUD
-- ============================================================
create or replace function public.gb_modals_index()
returns json
language sql
stable
as $$
select json_build_object(
  'modals', (select coalesce(json_agg(json_build_object(
      'id', m.id, 'keterangan', m.keterangan, 'nominal', m.nominal,
      'tipe', m.tipe, 'created_at', m.created_at)
    order by m.created_at desc), '[]'::json)
  from gabinbite.modals m),
  'metrics', (
    select json_build_object(
      'totalModalMasuk', coalesce(sum(nominal), 0),
      'modalTunai', coalesce(sum(nominal) filter (where tipe = 'Uang Tunai'), 0),
      'modalNonTunai', coalesce(sum(nominal) filter (where tipe <> 'Uang Tunai'), 0))
    from gabinbite.modals
  )
);
$$;

create or replace function public.gb_modal_store(
  p_nominal numeric, p_tipe text, p_keterangan text default null
)
returns json
language sql
as $$
insert into gabinbite.modals (nominal, tipe, keterangan, created_at, updated_at)
values (p_nominal, p_tipe, p_keterangan, now(), now())
returning json_build_object('ok', true, 'id', id);
$$;

create or replace function public.gb_modal_update(
  p_id integer, p_nominal numeric, p_tipe text, p_keterangan text default null
)
returns json
language sql
as $$
update gabinbite.modals
set nominal = p_nominal, tipe = p_tipe, keterangan = p_keterangan, updated_at = now()
where id = p_id
returning json_build_object('ok', true);
$$;

create or replace function public.gb_modal_destroy(p_id integer)
returns json
language sql
as $$
delete from gabinbite.modals where id = p_id
returning json_build_object('ok', true);
$$;

-- ============================================================
-- 10. BATCH PRE-ORDER: create + update + destroy (guard transaksi)
-- ============================================================
create or replace function public.gb_batch_store(
  p_keterangan text, p_tanggal_mulai date default null, p_tanggal_selesai date default null
)
returns json
language plpgsql
as $$
declare
  v_id integer;
  v_kode varchar;
begin
  select coalesce(max(id), 0) + 1 into v_id from gabinbite.pre_orders;
  v_kode := 'PO-B' || v_id::text;

  insert into gabinbite.pre_orders (
    kode, keterangan, tanggal_mulai, tanggal_selesai, status, created_at, updated_at
  ) values (
    v_kode, p_keterangan,
    coalesce(p_tanggal_mulai, current_date),
    coalesce(p_tanggal_selesai, current_date),
    'buka', now(), now()
  ) returning id into v_id;

  return json_build_object('ok', true, 'id', v_id, 'kode', v_kode);
end;
$$;

create or replace function public.gb_batch_update(
  p_id integer, p_keterangan text, p_status text,
  p_tanggal_mulai date default null, p_tanggal_selesai date default null
)
returns json
language plpgsql
as $$
begin
  if p_status not in ('buka', 'tutup', 'selesai') then
    raise exception 'Status harus buka/tutup/selesai.';
  end if;
  update gabinbite.pre_orders
  set keterangan = p_keterangan, status = p_status,
      tanggal_mulai = coalesce(p_tanggal_mulai, tanggal_mulai),
      tanggal_selesai = coalesce(p_tanggal_selesai, tanggal_selesai),
      updated_at = now()
  where id = p_id;
  if not found then
    raise exception 'Batch tidak ditemukan.';
  end if;
  return json_build_object('ok', true);
end;
$$;

create or replace function public.gb_batch_destroy(p_id integer)
returns json
language plpgsql
as $$
begin
  if exists (select 1 from gabinbite.pembelians where pre_order_id = p_id)
     or exists (select 1 from gabinbite.penjualans where pre_order_id = p_id) then
    raise exception 'Batch tidak dapat dihapus karena masih memiliki transaksi.';
  end if;
  delete from gabinbite.pre_orders where id = p_id;
  if not found then
    raise exception 'Batch tidak ditemukan.';
  end if;
  return json_build_object('ok', true);
end;
$$;

-- ============================================================
-- 11. KOREKSI STOK: index + store (stok produk berubah) + destroy revert
-- ============================================================
create or replace function public.gb_corrections_index()
returns json
language sql
stable
as $$
select json_build_object(
  'corrections', (select coalesce(json_agg(json_build_object(
      'id', c.id, 'produk_id', c.produk_id, 'tanggal', c.tanggal,
      'jenis_koreksi', c.jenis_koreksi, 'qty', c.qty, 'keterangan', c.keterangan,
      'created_at', c.created_at,
      'produk', case when pr.id is null then null
        else json_build_object('id', pr.id, 'kode', pr.kode, 'nama_produk', pr.nama_produk) end
    ) order by coalesce(c.tanggal, c.created_at::date) desc, c.id desc), '[]'::json)
  from gabinbite.koreksi_stoks c
  left join gabinbite.produks pr on pr.id = c.produk_id),
  'metrics', (
    select json_build_object(
      'totalMasukBulanIni', coalesce(sum(qty) filter (where jenis_koreksi = 'masuk'), 0),
      'totalKeluarBulanIni', coalesce(sum(qty) filter (where jenis_koreksi = 'keluar'), 0),
      'totalTransaksiBulanIni', count(*))
    from gabinbite.koreksi_stoks
    where tanggal >= date_trunc('month', current_date)::date
      and tanggal < (date_trunc('month', current_date) + interval '1 month')::date
  )
);
$$;

create or replace function public.gb_correction_store(
  p_tanggal date, p_produk_id integer, p_jenis_koreksi text, p_qty integer,
  p_keterangan text default null
)
returns json
language plpgsql
as $$
begin
  if p_jenis_koreksi not in ('masuk', 'keluar') then
    raise exception 'Jenis koreksi harus masuk atau keluar.';
  end if;
  if not exists (select 1 from gabinbite.produks where id = p_produk_id) then
    raise exception 'Produk tidak ditemukan.';
  end if;

  insert into gabinbite.koreksi_stoks (
    produk_id, tanggal, jenis_koreksi, qty, keterangan, created_at, updated_at
  ) values (p_produk_id, p_tanggal, p_jenis_koreksi, p_qty, coalesce(p_keterangan, ''), now(), now());

  update gabinbite.produks
  set stok = case when p_jenis_koreksi = 'masuk' then stok + p_qty else stok - p_qty end
  where id = p_produk_id;

  return json_build_object('ok', true);
end;
$$;

create or replace function public.gb_correction_destroy(p_id integer)
returns json
language plpgsql
as $$
declare
  v_jenis varchar;
  v_qty integer;
  v_produk integer;
begin
  select jenis_koreksi, qty, produk_id into v_jenis, v_qty, v_produk
  from gabinbite.koreksi_stoks where id = p_id;
  if not found then
    raise exception 'Koreksi tidak ditemukan.';
  end if;

  -- revert (identik web)
  update gabinbite.produks
  set stok = case when v_jenis = 'masuk' then stok - v_qty else stok + v_qty end
  where id = v_produk;

  delete from gabinbite.koreksi_stoks where id = p_id;
  return json_build_object('ok', true);
end;
$$;

-- ============================================================
-- 12. MASTER DATA (5 modul CRUD; stok & HPP tidak editable via form)
-- ============================================================

-- ===== Bahan baku =====
create or replace function public.gb_materials_list()
returns json
language sql
stable
as $$
select coalesce(json_agg(json_build_object(
  'id', b.id, 'kode', b.kode, 'nama_bahan', b.nama_bahan, 'stok', b.stok,
  'satuan', b.satuan, 'netto_pcs', b.netto_pcs, 'harga_satuan', b.harga_satuan,
  'created_at', b.created_at)
order by b.kode), '[]'::json)
from gabinbite.bahan_bakus b;
$$;

create or replace function public.gb_material_store(
  p_nama_bahan text, p_satuan text, p_harga_satuan numeric,
  p_netto_pcs numeric default null, p_stok numeric default 0
)
returns json
language plpgsql
as $$
declare
  v_id integer;
  v_kode varchar;
begin
  select coalesce(max(id), 0) + 1 into v_id from gabinbite.bahan_bakus;
  v_kode := 'BB-' || lpad(v_id::text, 4, '0');

  insert into gabinbite.bahan_bakus (
    kode, nama_bahan, stok, satuan, netto_pcs, harga_satuan, created_at, updated_at
  ) values (v_kode, p_nama_bahan, p_stok, p_satuan, p_netto_pcs, p_harga_satuan, now(), now())
  returning id into v_id;

  return json_build_object('ok', true, 'id', v_id, 'kode', v_kode);
end;
$$;

create or replace function public.gb_material_update(
  p_id integer, p_nama_bahan text, p_satuan text, p_harga_satuan numeric,
  p_netto_pcs numeric default null
)
returns json
language sql
as $$
-- stok TIDAK diupdate (identik web: hanya via pembelian/koreksi/produksi)
update gabinbite.bahan_bakus
set nama_bahan = p_nama_bahan, satuan = p_satuan, harga_satuan = p_harga_satuan,
    netto_pcs = coalesce(p_netto_pcs, netto_pcs), updated_at = now()
where id = p_id
returning json_build_object('ok', true);
$$;

create or replace function public.gb_material_destroy(p_id integer)
returns json
language sql
as $$
delete from gabinbite.bahan_bakus where id = p_id
returning json_build_object('ok', true);
$$;

-- ===== Produk (dgn resep; HPP auto dari resep) =====
create or replace function public.gb_products_list()
returns json
language sql
stable
as $$
select coalesce(json_agg(json_build_object(
  'id', p.id, 'kode', p.kode, 'nama_produk', p.nama_produk, 'satuan', p.satuan,
  'stok', p.stok, 'hpp', p.hpp, 'harga_jual', p.harga_jual,
  'terjual_seumur_hidup', coalesce(t.terjual, 0),
  'belum_diserahkan', coalesce(u.belum, 0),
  'recipe', coalesce((
    select json_agg(json_build_object(
      'bahan_baku_id', r.bahan_baku_id, 'nama_bahan', bb.nama_bahan,
      'satuan', bb.satuan, 'qty', r.qty) order by r.id)
    from gabinbite.reseps r
    left join gabinbite.bahan_bakus bb on bb.id = r.bahan_baku_id
    where r.produk_id = p.id
  ), '[]'::json)
) order by p.kode), '[]'::json)
from gabinbite.produks p
left join lateral (
  select sum(dp.qty) terjual
  from gabinbite.detail_penjualans dp
  join gabinbite.penjualans pj on pj.id = dp.penjualan_id
  where dp.produk_id = p.id
    and (pj.tanggal_diberikan is not null or pj.status_penyerahan = 'sudah_diberikan')
) t on true
left join lateral (
  select sum(dp.qty) belum
  from gabinbite.detail_penjualans dp
  join gabinbite.penjualans pj on pj.id = dp.penjualan_id
  where dp.produk_id = p.id and pj.status_penyerahan = 'belum_diberikan'
) u on true;
$$;

-- helper HPP dari resep
create or replace function public.gb_hitung_hpp(p_produk_id integer)
returns numeric
language sql
stable
as $$
select coalesce(sum(bb.harga_satuan * r.qty), 0)
from gabinbite.reseps r
join gabinbite.bahan_bakus bb on bb.id = r.bahan_baku_id
where r.produk_id = p_produk_id;
$$;

create or replace function public.gb_product_store(
  p_nama_produk text, p_harga_jual numeric, p_satuan text default null,
  p_recipe jsonb default '[]'::jsonb
)
returns json
language plpgsql
as $$
declare
  v_id integer;
  v_kode varchar;
  v_item jsonb;
begin
  if p_recipe is null or jsonb_array_length(p_recipe) = 0 then
    raise exception 'Resep minimal satu bahan.';
  end if;
  if p_satuan is null then
    raise exception 'Satuan wajib diisi.';
  end if;

  select coalesce(max(id), 0) + 1 into v_id from gabinbite.produks;
  v_kode := 'PRD-' || lpad(v_id::text, 4, '0');

  insert into gabinbite.produks (
    kode, nama_produk, stok, satuan, hpp, harga_jual, created_at, updated_at
  ) values (v_kode, p_nama_produk, 0, p_satuan, 0, p_harga_jual, now(), now())
  returning id into v_id;

  for v_item in select * from jsonb_array_elements(p_recipe)
  loop
    if not exists (select 1 from gabinbite.bahan_bakus where id = (v_item->>'bahan_baku_id')::int) then
      raise exception 'Bahan baku % tidak ditemukan.', v_item->>'bahan_baku_id';
    end if;
    insert into gabinbite.reseps (produk_id, bahan_baku_id, qty, created_at, updated_at)
    values (v_id, (v_item->>'bahan_baku_id')::int, (v_item->>'qty')::numeric, now(), now());
  end loop;

  -- HPP auto dari resep (input user diabaikan, identik web)
  update gabinbite.produks
  set hpp = round(public.gb_hitung_hpp(v_id), 2)
  where id = v_id;

  return json_build_object('ok', true, 'id', v_id, 'kode', v_kode);
end;
$$;

create or replace function public.gb_product_update(
  p_id integer, p_nama_produk text, p_harga_jual numeric,
  p_satuan text default null, p_recipe jsonb default '[]'::jsonb
)
returns json
language plpgsql
as $$
declare
  v_item jsonb;
begin
  if p_recipe is null or jsonb_array_length(p_recipe) = 0 then
    raise exception 'Resep minimal satu bahan.';
  end if;

  update gabinbite.produks
  set nama_produk = p_nama_produk, harga_jual = p_harga_jual,
      satuan = coalesce(p_satuan, satuan), updated_at = now()
  where id = p_id;
  if not found then
    raise exception 'Produk tidak ditemukan.';
  end if;

  -- full sync resep (identik web)
  delete from gabinbite.reseps where produk_id = p_id;
  for v_item in select * from jsonb_array_elements(p_recipe)
  loop
    insert into gabinbite.reseps (produk_id, bahan_baku_id, qty, created_at, updated_at)
    values (p_id, (v_item->>'bahan_baku_id')::int, (v_item->>'qty')::numeric, now(), now());
  end loop;

  update gabinbite.produks
  set hpp = round(public.gb_hitung_hpp(p_id), 2)
  where id = p_id;

  return json_build_object('ok', true);
end;
$$;

create or replace function public.gb_product_destroy(p_id integer)
returns json
language plpgsql
as $$
begin
  delete from gabinbite.reseps where produk_id = p_id;
  delete from gabinbite.produks where id = p_id;
  return json_build_object('ok', true);
end;
$$;

-- ===== Pemasok =====
create or replace function public.gb_suppliers_list()
returns json
language sql
stable
as $$
select coalesce(json_agg(json_build_object(
  'id', s.id, 'kode', s.kode, 'nama_pemasok', s.nama_pemasok,
  'no_telepon', s.no_telepon, 'alamat', s.alamat, 'keterangan', s.keterangan)
order by s.kode), '[]'::json)
from gabinbite.pemasoks s;
$$;

create or replace function public.gb_supplier_store(
  p_nama_pemasok text, p_no_telepon text default null, p_alamat text default null,
  p_keterangan text default null
)
returns json
language plpgsql
as $$
declare
  v_id integer;
  v_kode varchar;
begin
  select coalesce(max(id), 0) + 1 into v_id from gabinbite.pemasoks;
  v_kode := 'SPL-' || lpad(v_id::text, 4, '0');
  insert into gabinbite.pemasoks (
    kode, nama_pemasok, no_telepon, alamat, keterangan, created_at, updated_at
  ) values (v_kode, p_nama_pemasok, p_no_telepon, p_alamat, p_keterangan, now(), now())
  returning id into v_id;
  return json_build_object('ok', true, 'id', v_id);
end;
$$;

create or replace function public.gb_supplier_update(
  p_id integer, p_nama_pemasok text, p_no_telepon text default null,
  p_alamat text default null, p_keterangan text default null
)
returns json
language sql
as $$
update gabinbite.pemasoks
set nama_pemasok = p_nama_pemasok,
    no_telepon = coalesce(p_no_telepon, no_telepon),
    alamat = coalesce(p_alamat, alamat),
    keterangan = coalesce(p_keterangan, keterangan),
    updated_at = now()
where id = p_id
returning json_build_object('ok', true);
$$;

create or replace function public.gb_supplier_destroy(p_id integer)
returns json
language sql
as $$
delete from gabinbite.pemasoks where id = p_id
returning json_build_object('ok', true);
$$;

-- ===== Pelanggan =====
create or replace function public.gb_customers_list()
returns json
language sql
stable
as $$
select coalesce(json_agg(json_build_object(
  'id', c.id, 'kode', c.kode, 'nama_pelanggan', c.nama_pelanggan,
  'penjualans_count', coalesce(p.cnt, 0))
order by c.kode), '[]'::json)
from gabinbite.pelanggans c
left join lateral (
  select count(*) cnt from gabinbite.penjualans pj where pj.pelanggan_id = c.id
) p on true;
$$;

create or replace function public.gb_customer_store(p_nama_pelanggan text)
returns json
language plpgsql
as $$
declare
  v_id integer;
  v_kode varchar;
begin
  select coalesce(max(id), 0) + 1 into v_id from gabinbite.pelanggans;
  v_kode := 'PLG-' || lpad(v_id::text, 4, '0');
  insert into gabinbite.pelanggans (kode, nama_pelanggan, created_at, updated_at)
  values (v_kode, p_nama_pelanggan, now(), now())
  returning id into v_id;
  return json_build_object('ok', true, 'id', v_id);
end;
$$;

create or replace function public.gb_customer_update(p_id integer, p_nama_pelanggan text)
returns json
language sql
as $$
update gabinbite.pelanggans
set nama_pelanggan = p_nama_pelanggan, updated_at = now()
where id = p_id
returning json_build_object('ok', true);
$$;

create or replace function public.gb_customer_destroy(p_id integer)
returns json
language sql
as $$
delete from gabinbite.pelanggans where id = p_id
returning json_build_object('ok', true);
$$;

-- ===== Metode pembayaran =====
create or replace function public.gb_payment_methods_list()
returns json
language sql
stable
as $$
select coalesce(json_agg(json_build_object(
  'id', m.id, 'kode', m.kode, 'nama_metode', m.nama_metode)
order by m.nama_metode), '[]'::json)
from gabinbite.metode_pembayarans m;
$$;

create or replace function public.gb_payment_method_store(p_nama_metode text)
returns json
language plpgsql
as $$
declare
  v_id integer;
  v_kode varchar;
begin
  select coalesce(max(id), 0) + 1 into v_id from gabinbite.metode_pembayarans;
  v_kode := 'MP-' || lpad(v_id::text, 4, '0');
  insert into gabinbite.metode_pembayarans (kode, nama_metode, created_at, updated_at)
  values (v_kode, p_nama_metode, now(), now())
  returning id into v_id;
  return json_build_object('ok', true, 'id', v_id);
end;
$$;

create or replace function public.gb_payment_method_update(p_id integer, p_nama_metode text)
returns json
language sql
as $$
update gabinbite.metode_pembayarans
set nama_metode = p_nama_metode, updated_at = now()
where id = p_id
returning json_build_object('ok', true);
$$;

create or replace function public.gb_payment_method_destroy(p_id integer)
returns json
language sql
as $$
delete from gabinbite.metode_pembayarans where id = p_id
returning json_build_object('ok', true);
$$;

-- ============================================================
-- 13. PRODUKSI: needs + store (transaksional: potong bahan, tambah produk)
-- ============================================================
create or replace function public.gb_produksi_needs(p_pre_order_id integer default null)
returns json
language plpgsql
stable
as $$
declare
  v_batch_id integer;
begin
  select coalesce(
    p_pre_order_id,
    (select id from gabinbite.pre_orders where status = 'buka' order by tanggal_mulai desc limit 1)
  ) into v_batch_id;

  if v_batch_id is null then
    return json_build_object('batch', null, 'needs', '[]'::json);
  end if;

  return json_build_object(
    'batch', (select json_build_object('id', po.id, 'kode', po.kode, 'status', po.status)
      from gabinbite.pre_orders po where po.id = v_batch_id),
    'needs', (
      select coalesce(json_agg(json_build_object(
        'produk_id', x.produk_id, 'produk_kode', x.produk_kode,
        'nama_produk', x.nama_produk, 'satuan', x.satuan,
        'stok_jadi', x.stok_jadi, 'total_pcs', x.total_pcs,
        'perlu_produksi', greatest(0, x.total_pcs - x.stok_jadi),
        'jumlah_pesanan', x.jumlah_pesanan)
      order by x.total_pcs desc), '[]'::json)
      from (
        select pr.id produk_id, pr.kode produk_kode, pr.nama_produk, pr.satuan,
               pr.stok::int stok_jadi, sum(dp.qty)::int total_pcs,
               count(distinct pj.id)::int jumlah_pesanan
        from gabinbite.detail_penjualans dp
        join gabinbite.penjualans pj on pj.id = dp.penjualan_id
        join gabinbite.produks pr on pr.id = dp.produk_id
        where pj.pre_order_id = v_batch_id and pj.status_penyerahan = 'belum_diberikan'
        group by pr.id
      ) x
    )
  );
end;
$$;

create or replace function public.gb_produksi_store(
  p_tanggal date, p_produk_id integer, p_qty_hasil integer,
  p_items jsonb, p_keterangan text default null
)
returns json
language plpgsql
as $$
declare
  v_id integer;
  v_item jsonb;
  v_stok_bahan numeric;
begin
  if p_items is null or jsonb_array_length(p_items) = 0 then
    raise exception 'Items minimal satu bahan.';
  end if;

  -- validasi stok bahan cukup
  for v_item in select * from jsonb_array_elements(p_items)
  loop
    select stok into v_stok_bahan from gabinbite.bahan_bakus where id = (v_item->>'bahan_baku_id')::int;
    if v_stok_bahan is null or (v_item->>'qty_bahan_dipakai')::numeric > v_stok_bahan then
      raise exception 'Stok bahan baku tidak mencukupi (ID %).', v_item->>'bahan_baku_id';
    end if;
  end loop;

  insert into gabinbite.produksis (
    tanggal, produk_id, qty_hasil, keterangan, created_at, updated_at
  ) values (p_tanggal, p_produk_id, p_qty_hasil, coalesce(p_keterangan, ''), now(), now())
  returning id into v_id;

  for v_item in select * from jsonb_array_elements(p_items)
  loop
    insert into gabinbite.pemakaian_bahans (
      produksi_id, bahan_baku_id, qty_bahan_dipakai, created_at, updated_at
    ) values (v_id, (v_item->>'bahan_baku_id')::int, (v_item->>'qty_bahan_dipakai')::numeric, now(), now());

    update gabinbite.bahan_bakus
    set stok = stok - (v_item->>'qty_bahan_dipakai')::numeric
    where id = (v_item->>'bahan_baku_id')::int;
  end loop;

  update gabinbite.produks
  set stok = stok + p_qty_hasil
  where id = p_produk_id;

  return json_build_object('ok', true, 'id', v_id);
end;
$$;

-- ============================================================
-- 14. PIUTANG & HUTANG: list + bayar cicilan
--     Piutang: tidak cek saldo kas (identik web).
--     Hutang: WAJIB saldo kas cukup (identik web).
--     Kas morph ke pembayaran (tanggal = COALESCE(tanggal, created_at)).
-- ============================================================
create or replace function public.gb_receivables_list()
returns json
language sql
stable
as $$
select coalesce(json_agg(json_build_object(
  'id', pi.id, 'penjualan_id', pi.penjualan_id, 'nominal', pi.nominal,
  'status', pi.status, 'tgl_jatuh_tempo', pi.tgl_jatuh_tempo,
  'penjualan', case when pj.id is null then null else json_build_object(
      'id', pj.id, 'no_faktur', pj.no_faktur, 'nama_lengkap', pj.nama_lengkap,
      'pelanggan', case when pl.id is null then null
        else json_build_object('nama_pelanggan', pl.nama_pelanggan) end
    ) end,
  'pembayaran_piutangs', (
    select coalesce(json_agg(json_build_object(
      'id', pp.id, 'nominal_bayar', pp.nominal_bayar, 'tanggal', pp.tanggal,
      'created_at', pp.created_at) order by pp.id), '[]'::json)
    from gabinbite.pembayaran_piutangs pp where pp.piutang_id = pi.id
  ))
order by pi.created_at desc), '[]'::json)
from gabinbite.piutangs pi
left join gabinbite.penjualans pj on pj.id = pi.penjualan_id
left join gabinbite.pelanggans pl on pl.id = pj.pelanggan_id;
$$;

create or replace function public.gb_bayar_piutang(
  p_piutang_id integer, p_tanggal date, p_nominal_bayar numeric
)
returns json
language plpgsql
as $$
declare
  v_nominal numeric;
  v_sudah numeric;
  v_sisa numeric;
  v_id integer;
  v_faktur varchar;
begin
  select nominal into v_nominal from gabinbite.piutangs where id = p_piutang_id;
  if not found then
    raise exception 'Piutang tidak ditemukan.';
  end if;

  select coalesce(sum(nominal_bayar), 0) into v_sudah
  from gabinbite.pembayaran_piutangs where piutang_id = p_piutang_id;
  v_sisa := v_nominal - v_sudah;

  if p_nominal_bayar > v_sisa then
    raise exception 'Nominal bayar tidak boleh melebihi sisa piutang. Maksimal: %.',
      to_char(v_sisa, 'FM999999999999999');
  end if;

  insert into gabinbite.pembayaran_piutangs (
    piutang_id, nominal_bayar, tanggal, created_at, updated_at
  ) values (p_piutang_id, p_nominal_bayar, p_tanggal, now(), now())
  returning id into v_id;

  select no_faktur into v_faktur from gabinbite.penjualans where id = (
    select penjualan_id from gabinbite.piutangs where id = p_piutang_id);

  insert into gabinbite.kash (
    kode, tanggal, keterangan, masuk, keluar, sumber,
    kasable_type, kasable_id, created_at, updated_at
  ) values (
    public.gb_next_kas_kode(), p_tanggal,
    'Penerimaan Cicilan Piutang dari Penjualan: ' || coalesce(v_faktur, '-'),
    p_nominal_bayar, 0, 'piutang', 'App\\Models\\PembayaranPiutang', v_id, now(), now()
  );

  -- tandai lunas bila total bayar >= nominal
  select coalesce(sum(nominal_bayar), 0) into v_sudah
  from gabinbite.pembayaran_piutangs where piutang_id = p_piutang_id;
  if v_sudah >= v_nominal then
    update gabinbite.piutangs set status = 'lunas', updated_at = now() where id = p_piutang_id;
  end if;

  return json_build_object('ok', true);
end;
$$;

create or replace function public.gb_payables_list()
returns json
language sql
stable
as $$
select coalesce(json_agg(json_build_object(
  'id', h.id, 'pembelian_id', h.pembelian_id, 'nominal', h.nominal,
  'status', h.status, 'tgl_jatuh_tempo', h.tgl_jatuh_tempo,
  'pembelian', case when pb.id is null then null else json_build_object(
      'id', pb.id, 'nama_pembelian', pb.nama_pembelian,
      'pemasok', case when ps.id is null then null
        else json_build_object('nama_pemasok', ps.nama_pemasok) end
    ) end,
  'pembayaran_hutangs', (
    select coalesce(json_agg(json_build_object(
      'id', ph.id, 'nominal_bayar', ph.nominal_bayar, 'tanggal', ph.tanggal,
      'created_at', ph.created_at) order by ph.id), '[]'::json)
    from gabinbite.pembayaran_hutangs ph where ph.hutang_id = h.id
  ))
order by h.created_at desc), '[]'::json)
from gabinbite.hutangs h
left join gabinbite.pembelians pb on pb.id = h.pembelian_id
left join gabinbite.pemasoks ps on ps.id = pb.pemasok_id;
$$;

create or replace function public.gb_bayar_hutang(
  p_hutang_id integer, p_tanggal date, p_nominal_bayar numeric
)
returns json
language plpgsql
as $$
declare
  v_nominal numeric;
  v_sudah numeric;
  v_sisa numeric;
  v_saldo numeric;
  v_id integer;
  v_nama_pembelian text;
begin
  select nominal into v_nominal from gabinbite.hutangs where id = p_hutang_id;
  if not found then
    raise exception 'Hutang tidak ditemukan.';
  end if;

  select coalesce(sum(nominal_bayar), 0) into v_sudah
  from gabinbite.pembayaran_hutangs where hutang_id = p_hutang_id;
  v_sisa := v_nominal - v_sudah;

  if p_nominal_bayar > v_sisa then
    raise exception 'Nominal bayar tidak boleh melebihi sisa hutang. Maksimal: %.',
      to_char(v_sisa, 'FM999999999999999');
  end if;

  -- WAJIB cek saldo kas cukup (identik web)
  select coalesce(sum(masuk), 0) - coalesce(sum(keluar), 0) into v_saldo
  from gabinbite.kash;
  if p_nominal_bayar > v_saldo then
    raise exception 'Saldo kas tidak mencukupi. Saldo saat ini: %.',
      to_char(v_saldo, 'FM999999999999999');
  end if;

  insert into gabinbite.pembayaran_hutangs (
    hutang_id, nominal_bayar, tanggal, created_at, updated_at
  ) values (p_hutang_id, p_nominal_bayar, p_tanggal, now(), now())
  returning id into v_id;

  select nama_pembelian into v_nama_pembelian from gabinbite.pembelians where id = (
    select pembelian_id from gabinbite.hutangs where id = p_hutang_id);

  insert into gabinbite.kash (
    kode, tanggal, keterangan, masuk, keluar, sumber,
    kasable_type, kasable_id, created_at, updated_at
  ) values (
    public.gb_next_kas_kode(), p_tanggal,
    'Pembayaran Cicilan Hutang' || coalesce(': ' || v_nama_pembelian, ''),
    0, p_nominal_bayar, 'hutang', 'App\\Models\\PembayaranHutang', v_id, now(), now()
  );

  select coalesce(sum(nominal_bayar), 0) into v_sudah
  from gabinbite.pembayaran_hutangs where hutang_id = p_hutang_id;
  if v_sudah >= v_nominal then
    update gabinbite.hutangs set status = 'lunas', updated_at = now() where id = p_hutang_id;
  end if;

  return json_build_object('ok', true);
end;
$$;

-- ============================================================
-- 15. LAPORAN: 3 rumus utama (identik LaporanController)
--     - basis serah terima: tanggal_diberikan IS NOT NULL OR status 'sudah_diberikan'
--     - kas filter: (tanggal ?? DATE(created_at))
-- ============================================================

-- helper kas antara dua tanggal
create or replace function public.gb_kas_between(
  p_start date, p_end date, p_pre_order_id integer default null
)
returns setof gabinbite.kash
language sql
stable
as $$
  select k.* from public.gb_kas_for_batch(p_pre_order_id) k
  where (k.tanggal is not null and k.tanggal between p_start and p_end)
     or (k.tanggal is null and k.created_at::date between p_start and p_end);
$$;

-- helper kas sebelum tanggal (saldo awal)
create or replace function public.gb_kas_before(
  p_date date, p_pre_order_id integer default null
)
returns setof gabinbite.kash
language sql
stable
as $$
  select k.* from public.gb_kas_for_batch(p_pre_order_id) k
  where (k.tanggal is not null and k.tanggal < p_date)
     or (k.tanggal is null and k.created_at::date < p_date);
$$;

-- helper: default range (min/max dari kas & penjualan, fallback bulan ini)
create or replace function public.gb_default_range()
returns table (start_date date, end_date date)
language sql
stable
as $$
  with bounds as (
    select min(d) d from (
      select min(coalesce(tanggal, created_at::date)) d from gabinbite.kash
      union all
      select min(created_at::date) from gabinbite.penjualans
    ) x
  ), maxb as (
    select max(d) d from (
      select max(coalesce(tanggal, created_at::date)) d from gabinbite.kash
      union all
      select max(created_at::date) from gabinbite.penjualans
    ) y
  )
  select
    coalesce((select d from bounds), date_trunc('month', current_date)::date),
    coalesce((select d from maxb), (date_trunc('month', current_date) + interval '1 month - 1 day')::date);
$$;

-- ===== 15a. ARUS KAS =====
create or replace function public.gb_cash_flow(
  p_start date default null, p_end date default null, p_pre_order_id integer default null
)
returns json
language plpgsql
stable
as $$
declare
  v_start date;
  v_end date;
  v_saldo_awal numeric;
  v_inflows json;
  v_outflows json;
  v_total_in numeric;
  v_total_out numeric;
  v_saldo_akhir numeric;
  v_setoran_modal numeric;
  v_dana_pribadi_net numeric;
  v_uang_muka numeric;
  v_persediaan_bahan numeric;
  v_persediaan_produk numeric;
  v_cuan_kas numeric;
  v_laba_akrual numeric;
begin
  if p_start is null or p_end is null then
    select * into v_start, v_end from public.gb_default_range();
  else
    v_start := p_start;
    v_end := p_end;
  end if;

  -- saldo awal: kas sebelum start
  select coalesce(sum(masuk), 0) - coalesce(sum(keluar), 0) into v_saldo_awal
  from public.gb_kas_before(v_start, p_pre_order_id);

  -- inflow per sumber + sumber_dana
  select coalesce(json_object_agg(grp, val), '{}'::json), coalesce(sum(val), 0)
  into v_inflows, v_total_in
  from (
    select
      case
        when k.sumber in ('penjualan', 'piutang', 'modal') then k.sumber
        when k.sumber_dana = 'simpanan_usaha' then 'cashUsaha'
        when k.sumber_dana = 'pribadi' then 'cashPribadi'
        else 'cashLainnya'
      end grp,
      sum(k.masuk) val
    from public.gb_kas_between(v_start, v_end, p_pre_order_id) k
    where k.masuk > 0
    group by 1
  ) i;

  -- outflow
  select coalesce(json_object_agg(grp, val), '{}'::json), coalesce(sum(val), 0)
  into v_outflows, v_total_out
  from (
    select
      case
        when k.sumber in ('pembelian', 'hutang') then k.sumber
        when k.sumber_dana = 'simpanan_usaha' then 'cashUsaha'
        when k.sumber_dana = 'pribadi' then 'cashPribadi'
        else 'cashLainnya'
      end grp,
      sum(k.keluar) val
    from public.gb_kas_between(v_start, v_end, p_pre_order_id) k
    where k.keluar > 0
    group by 1
  ) o;

  v_saldo_akhir := v_saldo_awal + v_total_in - v_total_out;

  -- bridge "Saldo Kas → Cuan"
  v_setoran_modal := coalesce((v_inflows->>'modal')::numeric, 0);
  v_dana_pribadi_net := coalesce((v_inflows->>'cashPribadi')::numeric, 0)
    - coalesce((v_outflows->>'cashPribadi')::numeric, 0);

  select coalesce(sum(total), 0) into v_uang_muka
  from gabinbite.penjualans pj
  where (p_pre_order_id is null or pj.pre_order_id = p_pre_order_id)
    and pj.status_pembayaran = 'sudah_bayar'
    and pj.tanggal_diberikan is null
    and pj.status_penyerahan = 'belum_diberikan';

  select coalesce(sum(stok * harga_satuan), 0) into v_persediaan_bahan from gabinbite.bahan_bakus;
  select coalesce(sum(stok * hpp), 0) into v_persediaan_produk from gabinbite.produks;

  v_cuan_kas := v_saldo_akhir - v_setoran_modal - v_dana_pribadi_net
    - v_uang_muka - v_persediaan_bahan - v_persediaan_produk;

  -- laba akrual utk pembanding (dari income statement)
  select (public.gb_income_statement(v_start, v_end, p_pre_order_id)->>'labaBersih')::numeric
  into v_laba_akrual;

  return json_build_object(
    'startDate', v_start, 'endDate', v_end, 'preOrderId', p_pre_order_id,
    'saldoAwal', v_saldo_awal,
    'inflows', v_inflows,
    'outflows', v_outflows,
    'totalInflow', v_total_in,
    'totalOutflow', v_total_out,
    'saldoAkhir', v_saldo_akhir,
    'bridge', json_build_object(
      'saldoAkhir', v_saldo_akhir,
      'setoranModal', v_setoran_modal,
      'danaPribadiNet', v_dana_pribadi_net,
      'uangMukaBelumSerahkan', v_uang_muka,
      'persediaanBahan', v_persediaan_bahan,
      'persediaanProduk', v_persediaan_produk,
      'cuanKas', v_cuan_kas,
      'labaAkrual', v_laba_akrual
    )
  );
end;
$$;

-- ===== 15b. LABA RUGI =====
create or replace function public.gb_income_statement(
  p_start date default null, p_end date default null, p_pre_order_id integer default null
)
returns json
language plpgsql
stable
as $$
declare
  v_start date;
  v_end date;
  v_pendapatan numeric;
  v_hpp numeric;
  v_uang_muka numeric;
  v_koreksi_loss numeric;
  v_koreksi_gain numeric;
  v_operasional numeric;
  v_laba_kotor numeric;
  v_laba_sebelum_pajak numeric;
  v_laba_bersih numeric;
  v_partner_count integer;
begin
  if p_start is null or p_end is null then
    select * into v_start, v_end from public.gb_default_range();
  else
    v_start := p_start;
    v_end := p_end;
  end if;

  -- pendapatan: basis serah terima + filter created_at antara start..end
  select coalesce(sum(pj.total), 0) into v_pendapatan
  from gabinbite.penjualans pj
  where pj.created_at::date between v_start and v_end
    and (p_pre_order_id is null or pj.pre_order_id = p_pre_order_id)
    and (pj.tanggal_diberikan is not null or pj.status_penyerahan = 'sudah_diberikan');

  select coalesce(sum(dp.qty * pr.hpp), 0) into v_hpp
  from gabinbite.detail_penjualans dp
  join gabinbite.penjualans pj on pj.id = dp.penjualan_id
  join gabinbite.produks pr on pr.id = dp.produk_id
  where pj.created_at::date between v_start and v_end
    and (p_pre_order_id is null or pj.pre_order_id = p_pre_order_id)
    and (pj.tanggal_diberikan is not null or pj.status_penyerahan = 'sudah_diberikan');

  -- uang muka (bayar tapi belum serah)
  select coalesce(sum(pj.total), 0) into v_uang_muka
  from gabinbite.penjualans pj
  where pj.created_at::date between v_start and v_end
    and (p_pre_order_id is null or pj.pre_order_id = p_pre_order_id)
    and pj.status_pembayaran = 'sudah_bayar'
    and pj.tanggal_diberikan is null
    and pj.status_penyerahan = 'belum_diberikan';

  -- koreksi stok (loss/gain by created_at)
  select coalesce(sum(c.qty * pr.hpp), 0) into v_koreksi_loss
  from gabinbite.koreksi_stoks c
  join gabinbite.produks pr on pr.id = c.produk_id
  where c.jenis_koreksi = 'keluar' and c.created_at::date between v_start and v_end;

  select coalesce(sum(c.qty * pr.hpp), 0) into v_koreksi_gain
  from gabinbite.koreksi_stoks c
  join gabinbite.produks pr on pr.id = c.produk_id
  where c.jenis_koreksi = 'masuk' and c.created_at::date between v_start and v_end;

  v_operasional := v_koreksi_loss - v_koreksi_gain;
  v_laba_kotor := v_pendapatan - v_hpp;
  v_laba_sebelum_pajak := v_laba_kotor - v_operasional;
  v_laba_bersih := v_laba_sebelum_pajak;  -- pajak = 0 di web

  perform public.gb_ensure_trio();
  select count(*) into v_partner_count from gabinbite.mitras;
  v_partner_count := greatest(v_partner_count, 1);

  return json_build_object(
    'startDate', v_start, 'endDate', v_end, 'preOrderId', p_pre_order_id,
    'pendapatan', v_pendapatan,
    'hpp', v_hpp,
    'hppDetail', json_build_object(
      'koreksiStokLoss', v_koreksi_loss,
      'koreksiStokGain', v_koreksi_gain,
      'perVarian', (
        select coalesce(json_agg(json_build_object(
          'produk_id', x.produk_id, 'kode', x.kode, 'nama_produk', x.nama_produk,
          'satuan', x.satuan, 'qty_terjual', x.qty_terjual,
          'pendapatan', x.pendapatan, 'hpp', x.hpp,
          'harga_rata', case when x.qty_terjual > 0
            then x.pendapatan / x.qty_terjual else 0 end)
        order by x.kode), '[]'::json)
        from (
          select pr.id produk_id, pr.kode, pr.nama_produk, pr.satuan,
                 sum(dp.qty) qty_terjual, sum(dp.subtotal) pendapatan,
                 sum(dp.qty * pr.hpp) hpp
          from gabinbite.detail_penjualans dp
          join gabinbite.penjualans pj on pj.id = dp.penjualan_id
          join gabinbite.produks pr on pr.id = dp.produk_id
          where pj.created_at::date between v_start and v_end
            and (p_pre_order_id is null or pj.pre_order_id = p_pre_order_id)
            and (pj.tanggal_diberikan is not null or pj.status_penyerahan = 'sudah_diberikan')
          group by pr.id
        ) x
      )
    ),
    'labaKotor', v_laba_kotor,
    'operasional', v_operasional,
    'labaBersihSebelumPajak', v_laba_sebelum_pajak,
    'bebanPajak', 0,
    'labaBersih', v_laba_bersih,
    'uangMukaBelumSerah', v_uang_muka,
    'profitSharing', (
      select json_agg(json_build_object('id', m.id, 'nama', m.nama, 'kode', m.kode,
        'share', round(v_laba_bersih / v_partner_count, 2)))
      from gabinbite.mitras m
    )
  );
end;
$$;

-- ===== 15c. NERACA =====
create or replace function public.gb_balance_sheet(
  p_date date default null, p_pre_order_id integer default null
)
returns json
language plpgsql
stable
as $$
declare
  v_date date;
  v_kas numeric;
  v_persediaan_bahan numeric;
  v_persediaan_produk numeric;
  v_total_aset numeric;
  v_modal numeric;
  v_pendapatan_kum numeric;
  v_hpp_kum numeric;
  v_koreksi_loss_kum numeric;
  v_koreksi_gain_kum numeric;
  v_laba_ditahan numeric;
  v_total_ekuitas numeric;
  v_total_ke_ekuitas numeric;
begin
  if p_date is null then
    select greatest(
      coalesce((select max(coalesce(tanggal, created_at::date)) from gabinbite.kash), current_date),
      coalesce((select max(created_at::date) from gabinbite.penjualans), current_date)
    ) into v_date;
  else
    v_date := p_date;
  end if;

  -- kas on-or-before date
  select coalesce(sum(masuk), 0) - coalesce(sum(keluar), 0) into v_kas
  from public.gb_kas_before(v_date + 1, p_pre_order_id);

  select coalesce(sum(stok * harga_satuan), 0) into v_persediaan_bahan from gabinbite.bahan_bakus;
  select coalesce(sum(stok * hpp), 0) into v_persediaan_produk from gabinbite.produks;
  v_total_aset := v_kas + v_persediaan_bahan + v_persediaan_produk;

  -- modal: dibuat <= date
  select coalesce(sum(nominal), 0) into v_modal
  from gabinbite.modals where created_at::date <= v_date;

  -- laba ditahan: kumulatif serah terima s.d. date
  select coalesce(sum(pj.total), 0) into v_pendapatan_kum
  from gabinbite.penjualans pj
  where pj.created_at::date <= v_date
    and (p_pre_order_id is null or pj.pre_order_id = p_pre_order_id)
    and (pj.tanggal_diberikan is not null or pj.status_penyerahan = 'sudah_diberikan');

  select coalesce(sum(dp.qty * pr.hpp), 0) into v_hpp_kum
  from gabinbite.detail_penjualans dp
  join gabinbite.penjualans pj on pj.id = dp.penjualan_id
  join gabinbite.produks pr on pr.id = dp.produk_id
  where pj.created_at::date <= v_date
    and (p_pre_order_id is null or pj.pre_order_id = p_pre_order_id)
    and (pj.tanggal_diberikan is not null or pj.status_penyerahan = 'sudah_diberikan');

  select coalesce(sum(c.qty * pr.hpp), 0) into v_koreksi_loss_kum
  from gabinbite.koreksi_stoks c
  join gabinbite.produks pr on pr.id = c.produk_id
  where c.jenis_koreksi = 'keluar' and c.created_at::date <= v_date;

  select coalesce(sum(c.qty * pr.hpp), 0) into v_koreksi_gain_kum
  from gabinbite.koreksi_stoks c
  join gabinbite.produks pr on pr.id = c.produk_id
  where c.jenis_koreksi = 'masuk' and c.created_at::date <= v_date;

  v_laba_ditahan := v_pendapatan_kum - v_hpp_kum - (v_koreksi_loss_kum - v_koreksi_gain_kum);
  v_total_ekuitas := v_modal + v_laba_ditahan;
  v_total_ke_ekuitas := v_total_ekuitas;  -- hutang = 0 di web

  return json_build_object(
    'date', v_date, 'preOrderId', p_pre_order_id,
    'assets', json_build_object(
      'kas', v_kas,
      'piutang', 0,
      'persediaanBahan', v_persediaan_bahan,
      'persediaanProduk', v_persediaan_produk,
      'totalAsetLancar', v_total_aset,
      'totalAset', v_total_aset
    ),
    'liabilities', json_build_object(
      'hutang', 0, 'hutangPajak', 0, 'totalHutang', 0
    ),
    'equity', json_build_object(
      'modal', v_modal,
      'labaDitahan', v_laba_ditahan,
      'totalEkuitas', v_total_ekuitas
    ),
    'totalAssets', v_total_aset,
    'totalLiabilities', 0,
    'totalEquity', v_total_ekuitas,
    'totalKewajibanDanEkuitas', v_total_ke_ekuitas,
    'isBalanced', abs(v_total_aset - v_total_ke_ekuitas) < 0.01
  );
end;
$$;
