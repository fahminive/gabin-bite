import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// Port dari resources/js/lib/route-utils.ts:
/// OSRM /trip optimasi urutan, /route pecah per leg, fallback nearest-neighbor
/// + 2-opt, persist rute aktif di SharedPreferences (kadaluarsa 24 jam).
class RouteUtils {
  static const _osrmBase = 'https://router.project-osrm.org';
  static final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 45),
  ));

  // ===== OSRM trip (optimasi urutan) =====

  /// OSRM /trip one-way. Return urutanInput (index ke list koordinat, 0=dapur)
  /// + geometri full. Null bila gagal.
  static Future<TripResult?> tripOneWay(List<LatLng> koordinat) async {
    return _trip(koordinat, roundtrip: 'false');
  }

  /// OSRM /trip pulang ke dapur.
  static Future<TripResult?> tripRoundTrip(List<LatLng> koordinat) async {
    return _trip(koordinat, roundtrip: 'true');
  }

  static Future<TripResult?> _trip(List<LatLng> koordinat,
      {required String roundtrip}) async {
    if (koordinat.length < 2) return null;
    final coordStr = koordinat.map((c) => '${c.lng},${c.lat}').join(';');
    try {
      // source=first: mulai dari dapur; geometries=geojson WAJIB (polyline
      // default bikin parse error).
      final res = await _dio.get('$_osrmBase/trip/v1/driving/$coordStr',
          queryParameters: {
            'source': 'first',
            'roundtrip': roundtrip,
            'overview': 'full',
            'geometries': 'geojson',
          });
      final data = res.data as Map<String, dynamic>;
      if (data['code'] != 'Ok') return null;
      final trips = (data['trips'] as List?) ?? [];
      if (trips.isEmpty) return null;
      final trip = trips[0] as Map<String, dynamic>;
      final waypoints = (data['waypoints'] as List)
          .asMap()
          .entries
          .map((e) => (e.value as Map<String, dynamic>)['waypoint_index'] as int)
          .toList();
      // waypoints[i].waypoint_index = posisi dalam trip utk waypoint input-i
      final urutanInput = List<int>.filled(waypoints.length, 0);
      for (var i = 0; i < waypoints.length; i++) {
        final pos = waypoints[i];
        if (pos < urutanInput.length) urutanInput[pos] = i;
      }
      final geometry = ((trip['geometry'] as Map)['coordinates'] as List)
          .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
          .toList();
      return TripResult(
        urutanInput: urutanInput,
        geometri: geometry,
        jarak: (trip['distance'] as num? ?? 0).toDouble(),
        durasi: (trip['duration'] as num? ?? 0).toDouble(),
      );
    } catch (_) {
      return null;
    }
  }

  // ===== OSRM route (garis per leg) =====

  /// Route dgn pecahan per leg (dapur->t1, t1->t2...). Geometry penuh dipecah
  /// pakai annotation.distance per node - sama persis dgn osrmLegs() di web.
  static Future<LegsResult?> legs(List<LatLng> koordinat) async {
    if (koordinat.length < 2) return null;
    final coordStr = koordinat.map((c) => '${c.lng},${c.lat}').join(';');
    try {
      final res = await _dio.get('$_osrmBase/route/v1/driving/$coordStr',
          queryParameters: {
            'overview': 'full',
            'geometries': 'geojson',
            'annotations': 'distance,duration',
            'steps': 'false',
          });
      final data = res.data as Map<String, dynamic>;
      if (data['code'] != 'Ok') return null;
      final routes = (data['routes'] as List?) ?? [];
      if (routes.isEmpty) return null;
      final route = routes[0] as Map<String, dynamic>;
      final coords = ((route['geometry'] as Map)['coordinates'] as List)
          .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
          .toList();
      final legs = (route['legs'] as List).cast<Map<String, dynamic>>();

      // nodeDist: jarak antar node berurutan dari semua leg
      final nodeDist = <double>[];
      for (final leg in legs) {
        final ann = leg['annotation'] as Map<String, dynamic>?;
        final dists = (ann?['distance'] as List?) ?? [];
        nodeDist.addAll(dists.map((d) => (d as num).toDouble()));
      }

      final geometriPerLeg = <List<LatLng>>[];
      final jarakPerTitik = <double>[];
      final durasiPerTitik = <double>[];
      double jarakKum = 0;
      double durasiKum = 0;
      var start = 0;
      for (final leg in legs) {
        final ann = leg['annotation'] as Map<String, dynamic>?;
        final nodes =
            ((ann?['distance'] as List?) ?? []).map((d) => (d as num).toDouble()).toList();
        final legDistance = (leg['distance'] as num? ?? 0).toDouble();
        final legDuration = (leg['duration'] as num? ?? 0).toDouble();
        var acc = 0.0;
        var end = start;
        for (var i = 0; i < nodes.length; i++) {
          acc += nodes[i];
          if (acc >= legDistance * 0.999 || i == nodes.length - 1) {
            end = start + i + 1;
            break;
          }
        }
        geometriPerLeg.add(coords.sublist(start, math.min(end + 1, coords.length)));
        jarakKum += legDistance;
        durasiKum += legDuration;
        jarakPerTitik.add(jarakKum);
        durasiPerTitik.add(durasiKum);
        start = end;
      }

      return LegsResult(
        geometriPerLeg: geometriPerLeg,
        jarakPerTitik: jarakPerTitik,
        durasiPerTitik: durasiPerTitik,
        jarak: (route['distance'] as num? ?? jarakKum).toDouble(),
        durasi: (route['duration'] as num? ?? durasiKum).toDouble(),
      );
    } catch (_) {
      return null;
    }
  }

  // ===== Fallback optimasi lokal (nearest neighbor + 2-opt) =====

  static double haversine(LatLng a, LatLng b) {
    const r = 6371000.0;
    final dLat = (b.lat - a.lat) * math.pi / 180;
    final dLng = (b.lng - a.lng) * math.pi / 180;
    final sLat = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(a.lat * math.pi / 180) *
            math.cos(b.lat * math.pi / 180) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return 2 * r * math.asin(math.sqrt(sLat));
  }

  /// Optimasi urutan lokal: nearest neighbor + perbaikan 2-opt.
  /// Return index ke [titikList] (0..n-1 = urutan kunjungan, tanpa dapur).
  static List<int> optimasiLokal(LatLng dapur, List<LatLng> titikList,
      {bool pulang = false}) {
    final n = titikList.length;
    if (n == 0) return [];
    // Nearest neighbor
    final sisa = List<int>.generate(n, (i) => i);
    final urutan = <int>[];
    var cur = dapur;
    while (sisa.isNotEmpty) {
      int? terbaik;
      double jarakTerbaik = double.infinity;
      for (final i in sisa) {
        final d = haversine(cur, titikList[i]);
        if (d < jarakTerbaik) {
          jarakTerbaik = d;
          terbaik = i;
        }
      }
      urutan.add(terbaik!);
      sisa.remove(terbaik);
      cur = titikList[terbaik];
    }
    // 2-opt improvement
    double total(List<int> u) {
      var t = 0.0;
      var prev = dapur;
      for (final i in u) {
        t += haversine(prev, titikList[i]);
        prev = titikList[i];
      }
      if (pulang) t += haversine(prev, dapur);
      return t;
    }

    var best = urutan;
    var bestTotal = total(urutan);
    var improved = true;
    while (improved) {
      improved = false;
      for (var i = 0; i < best.length - 1; i++) {
        for (var j = i + 1; j < best.length; j++) {
          final kandidat = [...best];
          // reverse segment i..j
          for (var k = 0; k < (j - i + 1) ~/ 2; k++) {
            final tmp = kandidat[i + k];
            kandidat[i + k] = kandidat[j - k];
            kandidat[j - k] = tmp;
          }
          final t = total(kandidat);
          if (t < bestTotal - 1) {
            best = kandidat;
            bestTotal = t;
            improved = true;
          }
        }
      }
    }
    return best;
  }

  /// Estimasi durasi bila OSRM mati: jarak garis lurus / 25 km/jam.
  static int estimasiDurasiLokal(double jarakMeter) =>
      (jarakMeter / 1000 / 25 * 3600).round();

  // ===== Persist rute aktif (SharedPreferences, kadaluarsa 24 jam) =====

  static const _ruteKey = 'gabin-rute-aktif';

  static Future<void> simpanRute({
    required int batchId,
    required List<String> urutanKunjungan,
    required double jarak,
    required int durasi,
    String? titikAktifKey,
    required String modeStart,
    required List<String> sudahSampai,
  }) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_ruteKey, jsonEncode({
      'batchId': batchId,
      'urutanKunjungan': urutanKunjungan,
      'jarak': jarak,
      'durasi': durasi,
      'titikAktifKey': titikAktifKey,
      'modeStart': modeStart,
      'sudahSampai': sudahSampai,
      'disimpanPada': DateTime.now().millisecondsSinceEpoch,
    }));
  }

  static Future<RuteTersimpan?> muatRute() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_ruteKey);
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final disimpan = (j['disimpanPada'] as num?)?.toInt() ?? 0;
      final usia = DateTime.now().millisecondsSinceEpoch - disimpan;
      if (usia > 24 * 3600 * 1000) {
        await hapusRute();
        return null;
      }
      return RuteTersimpan(
        batchId: (j['batchId'] as num).toInt(),
        urutanKunjungan: (j['urutanKunjungan'] as List).cast<String>(),
        jarak: (j['jarak'] as num?)?.toDouble() ?? 0,
        durasi: (j['durasi'] as num?)?.toInt() ?? 0,
        titikAktifKey: j['titikAktifKey'] as String?,
        modeStart: (j['modeStart'] ?? 'dapur') as String,
        sudahSampai: ((j['sudahSampai'] as List?) ?? []).cast<String>(),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> hapusRute() async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_ruteKey);
  }
}

class TripResult {
  final List<int> urutanInput;
  final List<LatLng> geometri;
  final double jarak;
  final double durasi;
  const TripResult({
    required this.urutanInput,
    required this.geometri,
    required this.jarak,
    required this.durasi,
  });
}

class LegsResult {
  final List<List<LatLng>> geometriPerLeg;
  final List<double> jarakPerTitik;
  final List<double> durasiPerTitik;
  final double jarak;
  final double durasi;
  const LegsResult({
    required this.geometriPerLeg,
    required this.jarakPerTitik,
    required this.durasiPerTitik,
    required this.jarak,
    required this.durasi,
  });
}

class RuteTersimpan {
  final int batchId;
  final List<String> urutanKunjungan;
  final double jarak;
  final int durasi;
  final String? titikAktifKey;
  final String modeStart;
  final List<String> sudahSampai;
  const RuteTersimpan({
    required this.batchId,
    required this.urutanKunjungan,
    required this.jarak,
    required this.durasi,
    this.titikAktifKey,
    required this.modeStart,
    required this.sudahSampai,
  });
}
