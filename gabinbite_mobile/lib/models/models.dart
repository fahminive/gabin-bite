/// Model titik koordinat sederhana (dipakai lintas screen).
class LatLng {
  final double lat;
  final double lng;
  const LatLng(this.lat, this.lng);

  factory LatLng.fromJson(Map<String, dynamic> j) =>
      LatLng((j['lat'] as num).toDouble(), (j['lng'] as num).toDouble());

  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng};
}

/// Dapur (asal rute).
class Dapur {
  final String nama;
  final LatLng titik;
  const Dapur({required this.nama, required this.titik});

  factory Dapur.fromJson(Map<String, dynamic> j) => Dapur(
        nama: (j['nama'] ?? 'Dapur') as String,
        titik: LatLng(
          (j['latitude'] as num).toDouble(),
          (j['longitude'] as num).toDouble(),
        ),
      );

  double get latitude => titik.lat;
  double get longitude => titik.lng;
}

/// Batch PO (pre-order).
class Batch {
  final int id;
  final String kode;
  final String? keterangan;
  final String status;
  const Batch({required this.id, required this.kode, this.keterangan, required this.status});

  factory Batch.fromJson(Map<String, dynamic> j) => Batch(
        id: (j['id'] as num).toInt(),
        kode: (j['kode'] ?? '') as String,
        keterangan: j['keterangan'] as String?,
        status: (j['status'] ?? '') as String,
      );
}

/// Stop pengantaran (penjualan belum diserahan).
class Stop {
  final int id;
  final String nama;
  final String? alamat;
  final String? telepon;
  final String? linkGmaps;
  final double? latitude;
  final double? longitude;
  final bool punyaTitik;
  final String statusPenyerahan;
  final double total;

  const Stop({
    required this.id,
    required this.nama,
    this.alamat,
    this.telepon,
    this.linkGmaps,
    this.latitude,
    this.longitude,
    required this.punyaTitik,
    required this.statusPenyerahan,
    required this.total,
  });

  factory Stop.fromJson(Map<String, dynamic> j) => Stop(
        id: (j['id'] as num).toInt(),
        nama: (j['nama'] ?? '') as String,
        alamat: j['alamat'] as String?,
        telepon: j['telepon'] as String?,
        linkGmaps: j['link_gmaps'] as String?,
        latitude: j['latitude'] == null ? null : (j['latitude'] as num).toDouble(),
        longitude: j['longitude'] == null ? null : (j['longitude'] as num).toDouble(),
        punyaTitik: (j['punya_titik'] ?? false) as bool,
        statusPenyerahan: (j['status_penyerahan'] ?? 'belum_diberikan') as String,
        total: (j['total'] as num?)?.toDouble() ?? 0,
      );

  LatLng? get titik =>
      latitude == null || longitude == null ? null : LatLng(latitude!, longitude!);
}

/// Kebutuhan produksi per varian produk.
class ProductionNeed {
  final int produkId;
  final String produkKode;
  final String namaProduk;
  final String satuan;
  final int stokJadi;
  final int totalPcs;
  final int perluProduksi;
  final int jumlahPesanan;

  const ProductionNeed({
    required this.produkId,
    required this.produkKode,
    required this.namaProduk,
    required this.satuan,
    required this.stokJadi,
    required this.totalPcs,
    required this.perluProduksi,
    required this.jumlahPesanan,
  });

  factory ProductionNeed.fromJson(Map<String, dynamic> j) => ProductionNeed(
        produkId: (j['produk_id'] as num).toInt(),
        produkKode: (j['produk_kode'] ?? '') as String,
        namaProduk: (j['nama_produk'] ?? '') as String,
        satuan: (j['satuan'] ?? 'pcs') as String,
        stokJadi: (j['stok_jadi'] as num?)?.toInt() ?? 0,
        totalPcs: (j['total_pcs'] as num?)?.toInt() ?? 0,
        perluProduksi: (j['perlu_produksi'] as num?)?.toInt() ?? 0,
        jumlahPesanan: (j['jumlah_pesanan'] as num?)?.toInt() ?? 0,
      );
}
