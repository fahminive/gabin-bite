import 'package:flutter/material.dart';

import '../api/general_api.dart';
import '../widgets/ui.dart';

/// Laporan 3 tab: Arus Kas, Laba Rugi, Neraca. Data & rumus 100% dari
/// server (reuse method web via reflection) - mobile hanya menampilkan.
class LaporanScreen extends StatefulWidget {
  const LaporanScreen({super.key});

  @override
  State<LaporanScreen> createState() => _LaporanScreenState();
}

class _LaporanScreenState extends State<LaporanScreen> {
  List<Map<String, dynamic>> _batches = [];
  int? _filterBatch;
  // 0=arus kas, 1=laba rugi, 2=neraca
  int _tab = 0;
  Map<String, dynamic>? _arusKas;
  Map<String, dynamic>? _labaRugi;
  Map<String, dynamic>? _neraca;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() => _loading = true);
    try {
      _batches = await GeneralApi.preOrders();
      if (!mounted) return;
      setState(() => _loading = false);
      await _muatLaporan();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _muatLaporan() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        GeneralApi.cashFlow(preOrderId: _filterBatch),
        GeneralApi.incomeStatement(preOrderId: _filterBatch),
        GeneralApi.balanceSheet(preOrderId: _filterBatch),
      ]);
      if (!mounted) return;
      setState(() {
        _arusKas = results[0];
        _labaRugi = results[1];
        _neraca = results[2];
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Ui.header(context, 'Laporan Cuan'),
            // Filter batch
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: const Text('Semua Batch'),
                      selected: _filterBatch == null,
                      onSelected: (_) {
                        setState(() => _filterBatch = null);
                        _muatLaporan();
                      },
                    ),
                  ),
                  ..._batches.map((b) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('${b['kode']}'),
                          selected: _filterBatch == b['id'],
                          onSelected: (_) {
                            setState(() => _filterBatch = b['id'] as int);
                            _muatLaporan();
                          },
                        ),
                      )),
                ],
              ),
            ),
            TabBar(
              onTap: (i) => setState(() => _tab = i),
              labelColor: Ui.primary,
              unselectedLabelColor: Colors.black.withValues(alpha: 0.5),
              indicatorColor: Ui.primary,
              labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              tabs: const [
                Tab(text: 'Arus Kas'),
                Tab(text: 'Laba Rugi'),
                Tab(text: 'Neraca'),
              ],
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Ui.errorState(_error!, _muatLaporan)
                      : IndexedStack(
                          index: _tab,
                          children: [
                            _ArusKasTab(data: _arusKas),
                            _LabaRugiTab(data: _labaRugi),
                            _NeracaTab(data: _neraca, batches: _batches),
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============ ARUS KAS ============
class _ArusKasTab extends StatelessWidget {
  final Map<String, dynamic>? data;
  const _ArusKasTab({this.data});

  @override
  Widget build(BuildContext context) {
    if (data == null) return Ui.empty('Pilih periode.');
    final d = data!;
    final inflow = Map<String, dynamic>.from((d['inflows'] as Map?) ?? {});
    final outflow = Map<String, dynamic>.from((d['outflows'] as Map?) ?? {});
    final totalMasuk = (d['totalInflow'] as num?)?.toDouble() ?? 0;
    final totalKeluar = (d['totalOutflow'] as num?)?.toDouble() ?? 0;
    final saldoAwal = (d['saldoAwal'] as num?)?.toDouble() ?? 0;
    final saldoAkhir = (d['saldoAkhir'] as num?)?.toDouble() ?? 0;

    final masukRows = _flatten(inflow);
    final keluarRows = _flatten(outflow);

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        Row(
          children: [
            Ui.metricCard('Saldo Awal', Ui.rupiah(saldoAwal)),
            const SizedBox(width: 8),
            Ui.metricCard('Saldo Akhir', Ui.rupiah(saldoAkhir),
                valueColor: saldoAkhir >= 0 ? Ui.green : Ui.red),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Ui.metricCard('Masuk', Ui.rupiah(totalMasuk), valueColor: Ui.green),
            const SizedBox(width: 8),
            Ui.metricCard('Keluar', Ui.rupiah(totalKeluar), valueColor: Ui.red),
          ],
        ),
        const SizedBox(height: 12),
        _section('Kas Masuk', masukRows, Ui.green),
        const SizedBox(height: 10),
        _section('Kas Keluar', keluarRows, Ui.red),
      ],
    );
  }

  // inflows: {"penjualan": {"simpanan_usaha": x, "total": y}, ...}
  List<(String, double)> _flatten(Map<String, dynamic> group) {
    final rows = <(String, double)>[];
    group.forEach((sumber, v) {
      if (v is Map) {
        final m = Map<String, dynamic>.from(v);
        m.forEach((dana, nominal) {
          if (dana == 'total') return;
          if (nominal is num && nominal != 0) {
            rows.add((sumber == 'lainnya' ? 'Penyesuaian ($dana)' : '$sumber ($dana)', nominal.toDouble()));
          }
        });
      }
    });
    return rows;
  }

  Widget _section(String title, List<(String, double)> rows, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(color == Ui.green ? Icons.south : Icons.north, size: 14, color: color),
                const SizedBox(width: 6),
                Text(title,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: color)),
              ],
            ),
            const SizedBox(height: 8),
            if (rows.isEmpty)
              Text('-', style: TextStyle(fontSize: 12, color: Colors.black.withValues(alpha: 0.4)))
            else
              ...rows.map((r) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.$1.replaceAll('_', ' '),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        Text(
                          Ui.rupiah(r.$2),
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
                        ),
                      ],
                    ),
                  )),
          ],
        ),
      ),
    );
  }
}

// ============ LABA RUGI ============
class _LabaRugiTab extends StatelessWidget {
  final Map<String, dynamic>? data;
  const _LabaRugiTab({this.data});

  @override
  Widget build(BuildContext context) {
    if (data == null) return Ui.empty('Pilih periode.');
    final d = data!;
    final pendapatan = (d['totalPendapatan'] as num?)?.toDouble() ?? 0;
    final hpp = (d['totalHpp'] as num?)?.toDouble() ?? 0;
    final labaKotor = (d['labaKotor'] as num?)?.toDouble() ?? (pendapatan - hpp);
    final operasional = (d['totalOperasional'] as num?)?.toDouble() ?? 0;
    final labaSebelumPajak = (d['labaSebelumPajak'] as num?)?.toDouble() ?? (labaKotor - operasional);
    final pajak = (d['pajak'] as num?)?.toDouble() ?? 0;
    final labaBersih = (d['labaBersihSetelahPajak'] as num?)?.toDouble() ?? (labaSebelumPajak - pajak);
    final perVarian = ((d['perVarian'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final profitSharing = ((d['profitSharing'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        // Ringkasan
        Card(
          color: Ui.primary.withValues(alpha: 0.06),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                _row('Pendapatan (diserahkan)', Ui.rupiah(pendapatan)),
                _row('HPP', '- ${Ui.rupiah(hpp)}', warna: Ui.red),
                const Divider(height: 14),
                _row('Laba Kotor', Ui.rupiah(labaKotor), bold: true),
                _row('Beban (koreksi stok)', operasional != 0 ? Ui.rupiah(operasional) : 'Rp 0',
                    warna: operasional > 0 ? Ui.red : null),
                const Divider(height: 14),
                _row('Laba Sebelum Pajak', Ui.rupiah(labaSebelumPajak), bold: true),
                _row('Pajak (patungan ${'${(d['pajakPersen'] ?? 0)}'}%)',
                    '- ${Ui.rupiah(pajak)}', warna: Ui.red),
                const Divider(height: 14),
                _row('LABA BERSIH', Ui.rupiah(labaBersih),
                    bold: true, besar: true, warna: labaBersih >= 0 ? Ui.green : Ui.red),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Per varian produk
        const Padding(
          padding: EdgeInsets.fromLTRB(4, 4, 4, 6),
          child: Text('Per Varian Produk',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Ui.ink)),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                ...perVarian.map((v) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Text('${v['produk'] ?? '-'}',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          ),
                          Expanded(
                            child: Text('${Ui.qty(v['qty_terjual'])}x',
                                style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.6))),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              Ui.rupiah((v['pendapatan'] as num?)?.toDouble() ?? 0),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              Ui.rupiah((v['hpp'] as num?)?.toDouble() ?? 0),
                              style: TextStyle(fontSize: 11, color: Ui.red),
                            ),
                          ),
                        ],
                      ),
                    )),
                if (perVarian.isEmpty)
                  Text('-', style: TextStyle(fontSize: 12, color: Colors.black.withValues(alpha: 0.4))),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Profit sharing
        if (profitSharing.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 4, 4, 6),
            child: Text('Bagi Cuan (profit sharing)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Ui.ink)),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: profitSharing
                    .map((p) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text('${p['mitra'] ?? '-'}',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                              ),
                              Text(
                                Ui.rupiah((p['share'] as num?)?.toDouble() ?? 0),
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Ui.green),
                              ),
                            ],
                          ),
                        ))
                    .toList(),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _row(String label, String value, {bool bold = false, bool besar = false, Color? warna}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: besar ? 14 : 12,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                color: Colors.black.withValues(alpha: 0.75),
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: besar ? 16 : 12,
              fontWeight: bold || besar ? FontWeight.w900 : FontWeight.w700,
              color: warna ?? Ui.ink,
            ),
          ),
        ],
      ),
    );
  }
}

// ============ NERACA ============
class _NeracaTab extends StatelessWidget {
  final Map<String, dynamic>? data;
  final List<Map<String, dynamic>> batches;
  const _NeracaTab({this.data, required this.batches});

  @override
  Widget build(BuildContext context) {
    if (data == null) return Ui.empty('Pilih periode.');
    final d = data!;
    final aset = Map<String, dynamic>.from((d['assets'] as Map?) ?? {});
    final kewajiban = Map<String, dynamic>.from((d['liabilities'] as Map?) ?? {});
    final ekuitas = Map<String, dynamic>.from((d['equity'] as Map?) ?? {});
    final totalAset = (d['totalAssets'] as num?)?.toDouble() ?? 0;
    final totalKewajiban = (d['totalLiabilities'] as num?)?.toDouble() ?? 0;
    final totalEkuitas = (d['totalEquity'] as num?)?.toDouble() ?? 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        Text('Per ${d['date'] ?? '-'}',
            style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.5))),
        const SizedBox(height: 8),
        _grp('ASET', aset, totalAset, Ui.primary),
        const SizedBox(height: 10),
        _grp('KEWAJIBAN', kewajiban, totalKewajiban, Ui.red),
        const SizedBox(height: 10),
        _grp('EKUITAS', ekuitas, totalEkuitas, Ui.green),
        const SizedBox(height: 12),
        Card(
          color: Ui.primary.withValues(alpha: 0.06),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Expanded(child: Text('Aset = Kewajiban + Ekuitas',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700))),
                Text(
                  '${Ui.rupiah(totalKewajiban + totalEkuitas)} ${((totalAset - (totalKewajiban + totalEkuitas)).abs() < 1) ? '=' : '!='}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: ((totalAset - (totalKewajiban + totalEkuitas)).abs() < 1) ? Ui.green : Ui.red,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _grp(String title, Map<String, dynamic> items, double total, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: color, letterSpacing: 0.5)),
            const SizedBox(height: 8),
            ...items.entries.map((e) {
              if (e.value is Map) {
                // sub-breakdown
                final sub = Map<String, dynamic>.from(e.value as Map);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text('${e.key}'.replaceAll('_', ' '),
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                        Text(
                          Ui.rupiah((sub['total'] as num?)?.toDouble() ?? 0),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                    ...sub.entries.where((s) => s.key != 'total').map((s) => Padding(
                          padding: const EdgeInsets.only(left: 14, bottom: 2),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text('${s.key}'.replaceAll('_', ' '),
                                    style: TextStyle(
                                        fontSize: 11, color: Colors.black.withValues(alpha: 0.55))),
                              ),
                              Text(
                                Ui.rupiah(s.value is num ? (s.value as num).toDouble() : 0),
                                style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.7)),
                              ),
                            ],
                          ),
                        )),
                    const SizedBox(height: 6),
                  ],
                );
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('${e.key}'.replaceAll('_', ' '),
                          style: const TextStyle(fontSize: 12)),
                    ),
                    Text(
                      Ui.rupiah(e.value is num ? (e.value as num).toDouble() : 0),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              );
            }),
            const Divider(height: 14),
            Row(
              children: [
                Text('Total', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color)),
                const Spacer(),
                Text(
                  Ui.rupiah(total),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: color),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
