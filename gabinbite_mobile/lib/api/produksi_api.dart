import '../models/models.dart';
import 'api_client.dart';

/// Service endpoints produksi.
class ProduksiApi {
  /// Kebutuhan produksi per batch (stok_jadi vs perlu_produksi).
  static Future<NeedsResult> needs({int? batchId}) async {
    final res = await ApiClient.instance.dio.get(
      '/api/v1/produksi/needs',
      queryParameters: {'pre_order_id': ?batchId},
    );
    final batch = res.data['batch'];
    final list = (res.data['needs'] as List?) ?? [];
    return NeedsResult(
      batch: batch == null
          ? null
          : Batch.fromJson(Map<String, dynamic>.from(batch as Map)),
      needs: list
          .map(
            (j) => ProductionNeed.fromJson(Map<String, dynamic>.from(j as Map)),
          )
          .toList(),
    );
  }

  /// Simpan produksi (potong stok bahan, tambah stok jadi).
  static Future<void> store({
    required DateTime tanggal,
    required int produkId,
    required int qtyHasil,
    required List<ProduksiItem> items,
    String? keterangan,
  }) async {
    await ApiClient.instance.dio.post(
      '/api/v1/produksi',
      data: {
        'tanggal':
            '${tanggal.year}-${tanggal.month.toString().padLeft(2, '0')}-${tanggal.day.toString().padLeft(2, '0')}',
        'produk_id': produkId,
        'qty_hasil': qtyHasil,
        if (keterangan != null && keterangan.isNotEmpty)
          'keterangan': keterangan,
        'items': items
            .map(
              (i) => {
                'bahan_baku_id': i.bahanBakuId,
                'qty_bahan_dipakai': i.qtyBahanDipakai,
              },
            )
            .toList(),
      },
    );
  }
}

class ProduksiItem {
  final int bahanBakuId;
  final double qtyBahanDipakai;
  const ProduksiItem({
    required this.bahanBakuId,
    required this.qtyBahanDipakai,
  });
}

class NeedsResult {
  final Batch? batch;
  final List<ProductionNeed> needs;
  const NeedsResult({this.batch, required this.needs});
}
