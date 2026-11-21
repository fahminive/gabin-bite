import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' as ll;

import '../api/api_client.dart';
import '../api/delivery_api.dart';
import '../api/route_utils.dart';
import '../models/models.dart';

/// Rute Pengantaran: pilih batch -> lihat stops -> optimasi urutan (OSRM
/// /trip) -> start antar mode GPS/Dapur -> tandai sampai (completeStop).
///
/// Port dari resources/js/pages/DeliveryRoute/Index.tsx (versi mobile).
class DeliveryRouteScreen extends StatefulWidget {
  const DeliveryRouteScreen({super.key});

  @override
  State<DeliveryRouteScreen> createState() => _DeliveryRouteScreenState();
}

class _DeliveryRouteScreenState extends State<DeliveryRouteScreen> {
  // Data
  List<Batch> _batches = [];
  Batch? _batchPilih;
  Dapur? _dapur;
  List<Stop> _stops = [];
  final Set<int> _terpilih = {}; // id stop
  final Map<int, LatLng> _titik = {}; // id stop -> titik
  final Map<String, int> _keyToId = {}; // key urutan -> id stop
  final Map<int, String> _idToKey = {};

  // Hasil optimasi
  bool _menghitung = false;
  bool _pulangKeDapur = false;
  List<String> _urutanKunjungan = []; // key "s<id>"
  List<LatLng> _geometri = [];
  List<List<LatLng>> _garisPerTitik = [];
  List<double> _jarakPerTitik = [];
  double _jarak = 0;
  int _durasi = 0;

  // Start antar
  bool _jalankan = false;
  String _modeStart = 'dapur'; // 'gps' | 'dapur'
  String? _titikAktifKey;
  final Set<String> _selesaiSampai = {};
  Position? _posisiSaya;
  Stream<Position>? _gpsStream;

  bool _loading = true;
  String? _error;
  final _mapController = MapController();

  @override
  void initState() {
    super.initState();
    _muatAwal();
  }

  @override
  void dispose() {
    _gpsStream?.listen((_) {}).cancel();
    super.dispose();
  }

  Future<void> _muatAwal() async {
    try {
      final batches = await DeliveryApi.batches();
      final dapur = await DeliveryApi.dapur();
      if (!mounted) return;
      setState(() {
        _batches = batches;
        _dapur = dapur;
        _batchPilih = batches.isEmpty ? null : batches.first;
        _loading = false;
      });
      if (_batchPilih != null) await _muatStops();
      // Coba restore rute tersimpan
      final simpanan = await RouteUtils.muatRute();
      if (simpanan != null && _batchPilih != null && simpanan.batchId == _batchPilih!.id) {
        await _restoreRute(simpanan);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = ApiClient.errorMessage(e);
      });
    }
  }

  Future<void> _muatStops() async {
    if (_batchPilih == null) return;
    setState(() => _loading = true);
    try {
      final stops = await DeliveryApi.stops(_batchPilih!.id);
      if (!mounted) return;
      setState(() {
        _stops = stops;
        _terpilih.clear();
        _titik.clear();
        _keyToId.clear();
        _idToKey.clear();
        for (final s in stops) {
          if (s.titik != null) _titik[s.id] = s.titik!;
          // default: semua yang punya titik terpilih
          if (s.punyaTitik) _terpilih.add(s.id);
        }
        _resetHasil();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = ApiClient.errorMessage(e);
      });
    }
  }

  void _resetHasil() {
    _urutanKunjungan = [];
    _geometri = [];
    _garisPerTitik = [];
    _jarakPerTitik = [];
    _jarak = 0;
    _durasi = 0;
    _jalankan = false;
    _titikAktifKey = null;
    _selesaiSampai.clear();
    _posisiSaya = null;
  }

  Future<void> _restoreRute(RuteTersimpan s) async {
    // Mapping key -> id dari stops saat ini
    for (final key in s.urutanKunjungan) {
      final id = int.tryParse(key.replaceFirst('s', ''));
      if (id != null && _stops.any((st) => st.id == id)) {
        _keyToId[key] = id;
        _idToKey[id] = key;
      }
    }
    if (!mounted) return;
    setState(() {
      _urutanKunjungan = s.urutanKunjungan
          .where((k) => _keyToId.containsKey(k))
          .toList();
      _jarak = s.jarak;
      _durasi = s.durasi;
      _selesaiSampai.addAll(s.sudahSampai);
      _titikAktifKey = s.titikAktifKey;
      _modeStart = s.modeStart;
      _jalankan = s.titikAktifKey != null;
      // Garis kosong -> refresh via OSRM
    });
    await _refreshLegs();
  }

  // ===== GPS =====

  Future<Position?> _gpsSekarang() async {
    try {
      var serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) return null;
      }
      if (permission == LocationPermission.deniedForever) return null;
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
    } catch (_) {
      return null;
    }
  }

  void _mulaiGpsWatch() {
    _gpsStream?.listen((_) {}).cancel();
    _gpsStream = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 8,
      ),
    );
    _gpsStream!.listen((pos) {
      if (!mounted) return;
      setState(() => _posisiSaya = pos);
    });
  }

  // ===== Optimasi rute =====

  Future<void> _hitungRute() async {
    if (_dapur == null || _terpilih.isEmpty) {
      _snack('Pilih minimal satu titik dengan koordinat.');
      return;
    }
    setState(() {
      _menghitung = true;
      _resetHasil();
    });
    try {
      final dipilih = _stops.where((s) => _terpilih.contains(s.id)).toList();
      final koordinat = [
        LatLng(_dapur!.latitude, _dapur!.longitude),
        ...dipilih.map((s) => _titik[s.id]!),
      ];

      TripResult? rute = _pulangKeDapur
          ? await RouteUtils.tripRoundTrip(koordinat)
          : await RouteUtils.tripOneWay(koordinat);

      List<int> urutanInput;
      if (rute != null) {
        urutanInput = rute.urutanInput;
        _geometri = rute.geometri;
        _jarak = rute.jarak;
        _durasi = rute.durasi.round();
      } else {
        // Fallback lokal: nearest neighbor + 2-opt
        urutanInput = RouteUtils.optimasiLokal(
          koordinat[0],
          dipilih.map((s) => _titik[s.id]!).toList(),
          pulang: _pulangKeDapur,
        );
        var cur = koordinat[0];
        final semua = [cur, ...urutanInput.map((i) => koordinat[i + 1])];
        if (_pulangKeDapur) semua.add(cur);
        _jarak = 0;
        for (var i = 0; i < semua.length - 1; i++) {
          _jarak += RouteUtils.haversine(semua[i], semua[i + 1]);
        }
        _durasi = RouteUtils.estimasiDurasiLokal(_jarak);
      }

      // Urutan final (key "s<id>")
      _urutanKunjungan =
          urutanInput.map((i) => 's${dipilih[i].id}').toList();
      _rebuildKeyMap();

      // Legs per titik
      await _refreshLegs(fallbackLurus: true);
      if (!mounted) return;
      setState(() {
        _menghitung = false;
        _titikAktifKey = null;
        _jalankan = false;
      });
      _simpan();
    } catch (e) {
      if (!mounted) return;
      setState(() => _menghitung = false);
      _snack('Gagal menghitung rute: $e');
    }
  }

  void _rebuildKeyMap() {
    _keyToId.clear();
    _idToKey.clear();
    for (final key in _urutanKunjungan) {
      final id = int.tryParse(key.replaceFirst('s', ''));
      if (id != null) {
        _keyToId[key] = id;
        _idToKey[id] = key;
      }
    }
  }

  Future<void> _refreshLegs({bool fallbackLurus = false}) async {
    if (_dapur == null || _urutanKunjungan.isEmpty) return;
    final koordinat = [
      LatLng(_dapur!.latitude, _dapur!.longitude),
      ..._urutanKunjungan
          .map((k) => _titik[_keyToId[k]])
          .whereType<LatLng>(),
      if (_pulangKeDapur) LatLng(_dapur!.latitude, _dapur!.longitude),
    ];
    var legs = await RouteUtils.legs(koordinat);
    // Retry sekali (OSRM publik kadang rate-limit)
    legs ??= await Future.delayed(
      const Duration(seconds: 2),
      () => RouteUtils.legs(koordinat),
    );
    if (!mounted) return;
    if (legs != null) {
      setState(() {
        _garisPerTitik = legs!.geometriPerLeg;
        _jarakPerTitik = legs.jarakPerTitik;
        _geometri = legs.geometriPerLeg.expand((l) => l).toList();
        _jarak = legs.jarak;
        _durasi = legs.durasi.round();
      });
    } else if (fallbackLurus && _garisPerTitik.isEmpty) {
      // OSRM gagal total: garis lurus antar titik (tetap ada gambaran arah)
      setState(() {
        _garisPerTitik = [
          for (var i = 0; i < koordinat.length - 1; i++) [koordinat[i], koordinat[i + 1]],
        ];
        _geometri = koordinat;
      });
    }
    _simpan();
  }

  Future<void> _simpan() async {
    if (_urutanKunjungan.isEmpty) return;
    await RouteUtils.simpanRute(
      batchId: _batchPilih?.id ?? 0,
      urutanKunjungan: _urutanKunjungan,
      jarak: _jarak,
      durasi: _durasi,
      titikAktifKey: _titikAktifKey,
      modeStart: _modeStart,
      sudahSampai: _selesaiSampai.toList(),
    );
  }

  // ===== Start antar =====

  Future<void> _mulaiAntar() async {
    if (_urutanKunjungan.isEmpty) return;
    if (_modeStart == 'gps' && _posisiSaya == null) {
      final pos = await _gpsSekarang();
      if (pos == null) {
        _snack('Mode GPS butuh izin lokasi. Nyalakan GPS atau pakai Mode Dapur.');
        return;
      }
      setState(() => _posisiSaya = pos);
      _mulaiGpsWatch();
    }
    final pertama = _urutanKunjungan.where((k) => !_selesaiSampai.contains(k)).firstOrNull;
    if (pertama == null) return;
    setState(() {
      _jalankan = true;
      _titikAktifKey = pertama;
    });
    _simpan();
  }

  void _berhentiAntar() {
    setState(() {
      _jalankan = false;
      _titikAktifKey = null;
    });
    _simpan();
  }

  Future<void> _tandaiSampai(String key) async {
    final id = _keyToId[key];
    if (id == null) return;
    try {
      await DeliveryApi.completeStop(
        id: id,
        titik: _titik[id],
      );
      if (!mounted) return;
      setState(() {
        _selesaiSampai.add(key);
        _urutanKunjungan.remove(key); // lanjut otomatis titik berikutnya
        _keyToId.remove(key);
        _idToKey.remove(id);
        final berikut = _urutanKunjungan.where((k) => !_selesaiSampai.contains(k)).firstOrNull;
        _titikAktifKey = berikut;
        if (berikut == null) _jalankan = false;
      });
      _snack('Titik selesai. Stok terpotong.');
      await _refreshLegs();
    } catch (e) {
      _snack('Gagal: ${ApiClient.errorMessage(e)}');
    }
  }

  /// Geser urutan manual: [dari] pindah ke [ke].
  Future<void> _geserUrutan(int dari, int ke) async {
    if (dari < 0 || ke >= _urutanKunjungan.length || dari == ke) return;
    setState(() {
      final key = _urutanKunjungan.removeAt(dari);
      _urutanKunjungan.insert(ke, key);
    });
    _rebuildKeyMap();
    await _refreshLegs();
  }

  // ===== Garis mode GPS (potong + pangkas ala gmaps) =====

  List<List<LatLng>> get _garisTampil {
    if (_modeStart != 'gps' || !_jalankan || _posisiSaya == null || _garisPerTitik.isEmpty) {
      return _garisPerTitik;
    }
    final posisi = LatLng(_posisiSaya!.latitude, _posisiSaya!.longitude);
    // 1. Leg penuh yang ujung akhirnya sudah dilewati (<50m)
    var potongan = 0;
    for (final leg in _garisPerTitik) {
      if (leg.isEmpty) continue;
      if (RouteUtils.haversine(posisi, leg.last) < 50) {
        potongan++;
      } else {
        break;
      }
    }
    final sisa = _garisPerTitik.sublist(potongan).map((l) => [...l]).toList();
    // 2. Pangkas leg berjalan via proyeksi GPS ke segmen
    if (sisa.isNotEmpty && sisa.first.length >= 2) {
      final leg = sisa.first;
      final cosLat = math.cos(posisi.lat * math.pi / 180);
      final px = posisi.lng * cosLat;
      final py = posisi.lat;
      var terbaikI = 0;
      var terbaikT = 0.0;
      var terbaikJarak = double.infinity;
      for (var i = 0; i < leg.length - 1; i++) {
        final ax = leg[i].lng * cosLat;
        final ay = leg[i].lat;
        final bx = leg[i + 1].lng * cosLat;
        final by = leg[i + 1].lat;
        final dx = bx - ax;
        final dy = by - ay;
        final len2 = dx * dx + dy * dy;
        final t = len2 > 0
            ? (((px - ax) * dx + (py - ay) * dy) / len2).clamp(0.0, 1.0)
            : 0.0;
        final jarak = _dist(px - (ax + t * dx), py - (ay + t * dy)) * 111320;
        if (jarak < terbaikJarak) {
          terbaikJarak = jarak;
          terbaikI = i;
          terbaikT = t;
        }
      }
      // GPS menginjak leg ini (<60m) & sudah maju dari awal
      if (terbaikJarak < 60 && terbaikT > 0.05 && terbaikI + terbaikT < leg.length - 1) {
        final proj = LatLng(
          leg[terbaikI].lat + (leg[terbaikI + 1].lat - leg[terbaikI].lat) * terbaikT,
          leg[terbaikI].lng + (leg[terbaikI + 1].lng - leg[terbaikI].lng) * terbaikT,
        );
        sisa[0] = [proj, ...leg.sublist(terbaikI + 1)];
      }
    }
    return sisa;
  }

  static double _dist(double dx, double dy) => math.sqrt(dx * dx + dy * dy);

  // ===== UI helpers =====

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String get _jarakTeks {
    if (_jarak <= 0) return '-';
    return _jarak >= 1000
        ? '${(_jarak / 1000).toStringAsFixed(1)} km'
        : '${_jarak.round()} m';
  }

  String get _durasiTeks {
    if (_durasi <= 0) return '-';
    final m = (_durasi / 60).round();
    if (m < 60) return '$m mnt';
    return '${m ~/ 60} j ${m % 60} mnt';
  }

  /// Sisa jarak rute ke titik aktif (kumulatif per leg).
  String? get _jarakSampaiTitikAktif {
    if (_titikAktifKey == null || _jarakPerTitik.isEmpty) return null;
    final i = _urutanKunjungan.indexOf(_titikAktifKey!);
    if (i < 0 || i >= _jarakPerTitik.length) return null;
    final nilai = _jarakPerTitik[i];
    return nilai >= 1000 ? '${(nilai / 1000).toStringAsFixed(1)} km' : '${nilai.round()} m';
  }

  Stop? _stopDariKey(String key) {
    final id = _keyToId[key];
    if (id == null) return null;
    return _stops.where((s) => s.id == id).firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _batches.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _batches.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 40, color: Colors.red),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _muatAwal, child: const Text('Coba lagi')),
            ],
          ),
        ),
      );
    }
    return SafeArea(
      child: Column(
        children: [
          // Header: pilih batch + status
          _header(),
          // Peta
          _peta(),
          // Panel bawah: kontrol
          Expanded(child: _panel()),
        ],
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<Batch>(
              initialValue: _batchPilih,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Batch PO',
                filled: true,
                fillColor: Colors.white,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              items: _batches
                  .map((b) => DropdownMenuItem(
                        value: b,
                        child: Text('${b.kode} - ${b.keterangan ?? ''}',
                            overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (b) {
                if (b == null || b.id == _batchPilih?.id) return;
                setState(() => _batchPilih = b);
                RouteUtils.hapusRute();
                _muatStops();
              },
            ),
          ),
          const SizedBox(width: 8),
          // Toggle pulang ke dapur
          FilterChip(
            label: const Text('↩ Dapur'),
            selected: _pulangKeDapur,
            onSelected: (v) => setState(() => _pulangKeDapur = v),
          ),
        ],
      ),
    );
  }

  Widget _peta() {
    final pusat = _dapur != null
        ? ll.LatLng(_dapur!.latitude, _dapur!.longitude)
        : const ll.LatLng(-7.42, 109.23); // Purwokerto default
    final markers = <Marker>[];
    // Dapur
    if (_dapur != null) {
      markers.add(Marker(
        point: ll.LatLng(_dapur!.latitude, _dapur!.longitude),
        width: 40,
        height: 40,
        child: const Icon(Icons.store, color: Color(0xFF7C3AED), size: 34),
      ));
    }
    // Stops dgn nomor urutan (kalau sudah ada hasil) / nomor urut list
    final pakaiUrutan = _urutanKunjungan.isNotEmpty;
    final listTampil = pakaiUrutan
        ? _urutanKunjungan
            .asMap()
            .entries
            .map((e) => (key: e.value, nomor: e.key + 1))
            .toList()
        : _stops
            .where((s) => _terpilih.contains(s.id) && s.titik != null)
            .map((s) => (key: 's${s.id}', nomor: 0))
            .toList();
    for (final (i, item) in listTampil.indexed) {
      final stop = _stopDariKey(item.key);
      if (stop == null || stop.titik == null) continue;
      final aktif = _titikAktifKey == item.key;
      final selesai = _selesaiSampai.contains(item.key);
      markers.add(Marker(
        point: ll.LatLng(stop.latitude!, stop.longitude!),
        width: 40,
        height: 48,
        child: Column(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selesai
                    ? Colors.grey
                    : aktif
                        ? const Color(0xFFE94F87)
                        : const Color(0xFF7C3AED),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: Text(
                pakaiUrutan ? '${item.nomor}' : '${i + 1}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ));
    }
    // Posisi GPS
    if (_posisiSaya != null) {
      markers.add(Marker(
        point: ll.LatLng(_posisiSaya!.latitude, _posisiSaya!.longitude),
        width: 24,
        height: 24,
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.blue.withValues(alpha: 0.35),
            border: Border.all(color: Colors.blue, width: 2),
          ),
        ),
      ));
    }

    final garis = _garisTampil;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 260,
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: pusat,
              initialZoom: 14,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'id.gabinbite.mobile',
              ),
              // Garis utama rute (penuh, saat belum start antar)
              if (!pakaiUrutan && _geometri.length > 1)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _geometri.map((p) => ll.LatLng(p.lat, p.lng)).toList(),
                      color: const Color(0xFF23150F).withValues(alpha: 0.4),
                      strokeWidth: 4,
                      pattern: StrokePattern.dashed(segments: [8, 6]),
                    ),
                  ],
                ),
              // Garis per leg (warna aktif tebal, sisanya putus-putus)
              if (pakaiUrutan && garis.isNotEmpty)
                PolylineLayer(
                  polylines: [
                    for (final (i, leg) in garis.indexed)
                      if (leg.length > 1)
                        Polyline(
                          points: leg.map((p) => ll.LatLng(p.lat, p.lng)).toList(),
                          color: (_titikAktifKey == null || _jalankan == false)
                              ? const Color(0xFF23150F).withValues(alpha: 0.45)
                              : i == _indexLegAktif
                                  ? const Color(0xFFE94F87)
                                  : const Color(0xFF23150F).withValues(alpha: 0.45),
                          strokeWidth: (_titikAktifKey != null && _jalankan && i == _indexLegAktif)
                              ? 6
                              : 3.5,
                          pattern: (_titikAktifKey != null && _jalankan && i == _indexLegAktif)
                              ? const StrokePattern.solid()
                              : StrokePattern.dashed(segments: [2, 6]),
                        ),
                  ],
                ),
              MarkerLayer(markers: markers),
            ],
          ),
        ),
      ),
    );
  }

  int get _indexLegAktif {
    if (_titikAktifKey == null) return -1;
    final i = _urutanKunjungan.indexOf(_titikAktifKey!);
    return i; // leg ke-i = dapur/titik(i-1) -> titik(i)
  }

  Widget _panel() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Column(
        children: [
          // Ringkasan + tombol hitung/start
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              children: [
                Row(
                  children: [
                    _stat('Jarak', _jarakTeks),
                    _stat('Durasi', _durasiTeks),
                    _stat('Titik', '${_urutanKunjungan.isEmpty ? _terpilih.length : _urutanKunjungan.length}'),
                    _stat('Sampai', '${_selesaiSampai.length}'),
                  ],
                ),
                if (_jalankan && _titikAktifKey != null && _jarakSampaiTitikAktif != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'sisa ke titik aktif: $_jarakSampaiTitikAktif',
                    style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.55)),
                  ),
                ],
                const SizedBox(height: 10),
                if (!_jalankan) ...[
                  Row(
                    children: [
                      // Pilih mode start
                      Expanded(
                        child: SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(value: 'dapur', label: Text('Dapur'), icon: Icon(Icons.storefront, size: 16)),
                            ButtonSegment(value: 'gps', label: Text('GPS'), icon: Icon(Icons.my_location, size: 16)),
                          ],
                          selected: {_modeStart},
                          onSelectionChanged: (s) => setState(() => _modeStart = s.first),
                          style: ButtonStyle(
                            visualDensity: VisualDensity.compact,
                            textStyle: WidgetStatePropertyAll(TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.black.withValues(alpha: 0.7),
                            )),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _menghitung || _terpilih.isEmpty
                            ? null
                            : (_urutanKunjungan.isEmpty ? _hitungRute : _mulaiAntar),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF7C3AED),
                        ),
                        icon: _menghitung
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Icon(_urutanKunjungan.isEmpty ? Icons.calculate_outlined : Icons.play_arrow),
                        label: Text(
                          _urutanKunjungan.isEmpty ? 'Hitung Rute' : 'Start Antar',
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _berhentiAntar,
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.red.shade400,
                          ),
                          icon: const Icon(Icons.stop),
                          label: const Text('Berhenti'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          // Daftar urutan kunjungan
          Expanded(child: _daftarUrutan()),
        ],
      ),
    );
  }

  Widget _stat(String label, String nilai) {
    return Expanded(
      child: Column(
        children: [
          Text(
            nilai,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Color(0xFF23150F),
            ),
          ),
          Text(label, style: TextStyle(fontSize: 10, color: Colors.black.withValues(alpha: 0.5))),
        ],
      ),
    );
  }

  Widget _daftarUrutan() {
    if (_urutanKunjungan.isEmpty) {
      // Daftar stops utk pilih
      if (_stops.isEmpty) {
        return Center(
          child: Text(
            _loading ? 'Memuat...' : 'Belum ada pengantaran di batch ini.',
            style: TextStyle(color: Colors.black.withValues(alpha: 0.5)),
          ),
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: _stops.length,
        itemBuilder: (ctx, i) {
          final s = _stops[i];
          final dipilih = _terpilih.contains(s.id);
          return CheckboxListTile(
            value: dipilih,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(s.nama, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            subtitle: Text(
              s.punyaTitik ? (s.alamat ?? 'Koordinat tersimpan') : 'Belum ada titik - paste link gmaps di web',
              style: const TextStyle(fontSize: 12),
            ),
            onChanged: s.punyaTitik
                ? (v) => setState(() {
                      v == true ? _terpilih.add(s.id) : _terpilih.remove(s.id);
                    })
                : null,
          );
        },
      );
    }
    // Daftar urutan dgn tombol naik/turun + tandai sampai
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: _urutanKunjungan.length,
      itemBuilder: (ctx, i) {
        final key = _urutanKunjungan[i];
        final stop = _stopDariKey(key);
        if (stop == null) return const SizedBox.shrink();
        final aktif = _titikAktifKey == key;
        final selesai = _selesaiSampai.contains(key);
        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          decoration: BoxDecoration(
            color: aktif ? const Color(0xFFE94F87).withValues(alpha: 0.08) : Colors.grey.shade50,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: aktif ? const Color(0xFFE94F87).withValues(alpha: 0.4) : Colors.transparent,
            ),
          ),
          child: ListTile(
            dense: true,
            leading: CircleAvatar(
              radius: 15,
              backgroundColor: selesai
                  ? Colors.grey
                  : aktif
                      ? const Color(0xFFE94F87)
                      : const Color(0xFF7C3AED),
              child: Text(
                '${i + 1}',
                style: const TextStyle(
                    color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
            title: Text(
              stop.nama,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                decoration: selesai ? TextDecoration.lineThrough : null,
                color: selesai ? Colors.black38 : Colors.black87,
              ),
            ),
            subtitle: Text(
              stop.alamat ?? '-',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11),
            ),
            trailing: selesai
                ? const Icon(Icons.check_circle, color: Colors.grey, size: 22)
                : Wrap(
                    spacing: 0,
                    children: [
                      if (i > 0)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.arrow_upward, size: 18),
                          onPressed: () => _geserUrutan(i, i - 1),
                        ),
                      if (i < _urutanKunjungan.length - 1)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.arrow_downward, size: 18),
                          onPressed: () => _geserUrutan(i, i + 2 > _urutanKunjungan.length ? i : i + 1),
                        ),
                      if (aktif)
                        FilledButton(
                          onPressed: () => _tandaiSampai(key),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.green.shade600,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            minimumSize: const Size(0, 34),
                          ),
                          child: const Text('Sampai', style: TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
