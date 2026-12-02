import '../models/models.dart';
import 'api_client.dart';

/// Service endpoints delivery-route (batches, stops, dapur, complete...).
class DeliveryApi {
  /// Semua batch PO.
  static Future<List<Batch>> batches() async {
    final res = await ApiClient.instance.dio.get(
      '/api/v1/delivery-route/batches',
    );
    final list = (res.data['batches'] as List?) ?? [];
    return list
        .map((j) => Batch.fromJson(Map<String, dynamic>.from(j as Map)))
        .toList();
  }

  /// Stops belum_diberikan utk batch.
  static Future<List<Stop>> stops(int batchId) async {
    final res = await ApiClient.instance.dio.get(
      '/api/v1/delivery-route/batches/$batchId/stops',
    );
    final list = (res.data['stops'] as List?) ?? [];
    return list
        .map((j) => Stop.fromJson(Map<String, dynamic>.from(j as Map)))
        .toList();
  }

  /// Lokasi dapur.
  static Future<Dapur?> dapur() async {
    final res = await ApiClient.instance.dio.get(
      '/api/v1/delivery-route/dapur',
    );
    final j = res.data['dapur'];
    if (j == null) return null;
    return Dapur.fromJson(Map<String, dynamic>.from(j as Map));
  }

  /// Simpan titik (hasil geocode / pin manual).
  static Future<void> setPoint({
    required int id,
    required LatLng titik,
    String? alamat,
  }) async {
    await ApiClient.instance.dio.post(
      '/api/v1/delivery-route/stops/point',
      data: {
        'id': id,
        'latitude': titik.lat,
        'longitude': titik.lng,
        'alamat': ?alamat,
      },
    );
  }

  /// Tandai stop sampai (potong stok + status sudah_diberikan).
  static Future<void> completeStop({
    required int id,
    LatLng? titik,
    String? alamat,
  }) async {
    await ApiClient.instance.dio.post(
      '/api/v1/delivery-route/stops/complete',
      data: {
        'id': id,
        if (titik != null) 'latitude': titik.lat,
        if (titik != null) 'longitude': titik.lng,
        'alamat': ?alamat,
      },
    );
  }

  /// Resolve link gmaps / geocode alamat teks server-side.
  /// Return titik + alamat teks (utk sinkron ke penjualans).
  static Future<ResolveResult?> resolveGmaps({String? url, String? q}) async {
    final res = await ApiClient.instance.dio.post(
      '/api/v1/delivery-route/resolve-gmaps',
      data: {'url': ?url, 'q': ?q},
    );
    final titik = res.data['titik'];
    final alamat = res.data['alamat'];
    if (titik == null) {
      return alamat == null
          ? null
          : ResolveResult(titik: null, alamat: alamat as String);
    }
    return ResolveResult(
      titik: LatLng.fromJson(Map<String, dynamic>.from(titik as Map)),
      alamat: alamat is String ? alamat : null,
    );
  }
}

class ResolveResult {
  final LatLng? titik;
  final String? alamat;
  const ResolveResult({this.titik, this.alamat});
}
