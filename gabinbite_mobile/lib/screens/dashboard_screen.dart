import 'package:flutter/material.dart';

import '../api/general_api.dart';
import '../widgets/ui.dart';

/// Dashboard ala web (Ruang Utama): ringkasan cuan per batch (basis serah
/// terima), stok kritis, produk terlaris.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() => _loading = true);
    try {
      final d = await GeneralApi.dashboard();
      if (!mounted) return;
      setState(() {
        _data = d;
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
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Ui.errorState(_error!, _muat);
    final d = _data!;
    final summary = Map<String, dynamic>.from(d['summary'] as Map);
    final batchTrend = ((d['batchTrend'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final topProduk = ((d['topProduk'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final lowBahan = ((d['lowStockBahan'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final lowProduk = ((d['lowStockProduk'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final pendapatan = (summary['pendapatan'] as num?)?.toDouble() ?? 0;
    final hpp = (summary['hpp'] as num?)?.toDouble() ?? 0;
    final laba = (summary['laba'] as num?)?.toDouble() ?? 0;
    final margin = (summary['margin'] as num?)?.toDouble() ?? 0;

    return RefreshIndicator(
      onRefresh: _muat,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
        children: [
          // Ringkasan cuan
          Card(
            color: Ui.primary.withValues(alpha: 0.06),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Ringkasan Cuan',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Ui.ink),
                      ),
                      const Spacer(),
                      Ui.chip(
                        'Basis serah terima',
                        Ui.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Ui.metricCard('Pendapatan', Ui.rupiah(pendapatan)),
                      Ui.metricCard('HPP', Ui.rupiah(hpp)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Ui.metricCard('Laba', Ui.rupiah(laba),
                          valueColor: laba >= 0 ? Ui.green : Ui.red),
                      Ui.metricCard('Margin', '${margin.toStringAsFixed(1)}%',
                          valueColor: margin >= 0 ? Ui.green : Ui.red),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Tren per batch
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 6),
            child: Text('Cuan per Batch',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Ui.ink)),
          ),
          if (batchTrend.isEmpty)
            Ui.empty('Belum ada batch.', icon: Icons.bar_chart_outlined)
          else
            ...batchTrend.map((b) {
              final pendapatan = (b['pendapatan'] as num?)?.toDouble() ?? 0;
              final hpp = (b['hpp'] as num?)?.toDouble() ?? 0;
              final laba = (b['laba'] as num?)?.toDouble() ?? 0;
              final margin = pendapatan > 0 ? (laba / pendapatan) * 100 : 0.0;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${b['kode'] ?? '-'}',
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w800, color: Ui.ink),
                            ),
                          ),
                          Ui.chip(
                            '${b['trx']} trx',
                            Ui.primary,
                          ),
                          const SizedBox(width: 6),
                          Ui.chip(
                            '${b['status'] ?? '-'}',
                            Ui.warnaStatusBatch('${b['status'] ?? ''}'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Bar proporsi laba vs hpp
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          height: 8,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: pendapatan > 0 ? (laba / pendapatan).clamp(0, 1) : 0),
                            duration: const Duration(milliseconds: 500),
                            builder: (ctx, v, _) => LinearProgressIndicator(
                              value: v,
                              backgroundColor: Ui.red.withValues(alpha: 0.25),
                              color: Ui.green,
                              minHeight: 8,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _kpi('Pendapatan', Ui.rupiah(pendapatan), Ui.ink),
                          _kpi('HPP', Ui.rupiah(hpp), Ui.red),
                          _kpi('Laba', Ui.rupiah(laba), laba >= 0 ? Ui.green : Ui.red),
                          _kpi('Margin', '${margin.toStringAsFixed(0)}%',
                              margin >= 0 ? Ui.green : Ui.red),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),

          const SizedBox(height: 10),

          // Produk terlaris
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 6),
            child: Text('Produk Terlaris',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Ui.ink)),
          ),
          if (topProduk.isEmpty)
            Ui.empty('Belum ada penjualan diserahkan.', icon: Icons.local_fire_department_outlined)
          else
            Card(
              child: Column(
                children: [
                  for (final (i, p) in topProduk.indexed)
                    ListTile(
                      leading: CircleAvatar(
                        radius: 14,
                        backgroundColor: Ui.primary.withValues(alpha: 0.12),
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Ui.primary),
                        ),
                      ),
                      title: Text('${p['nama'] ?? '-'}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      subtitle: Text('${p['qty']} pcs',
                          style: const TextStyle(fontSize: 11)),
                      trailing: Text(
                        Ui.rupiah((p['omzet'] as num?)?.toDouble() ?? 0),
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Ui.green),
                      ),
                    ),
                ],
              ),
            ),

          const SizedBox(height: 10),

          // Stok kritis
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 6),
            child: Text('Stok Kritis',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Ui.ink)),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Bahan Baku (5 terendah)',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  if (lowBahan.isEmpty)
                    Text('-', style: TextStyle(fontSize: 12, color: Colors.black.withValues(alpha: 0.4)))
                  else
                    ...lowBahan.map((b) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text('${b['kode']} - ${b['nama']}',
                                    style: const TextStyle(fontSize: 12)),
                              ),
                              Text(
                                '${Ui.qty(b['stok'])} ${b['satuan'] ?? ''}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: ((b['stok'] as num?)?.toDouble() ?? 0) <= 10 ? Ui.red : Ui.ink,
                                ),
                              ),
                            ],
                          ),
                        )),
                  const Divider(height: 20),
                  const Text('Produk (5 terendah)',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  if (lowProduk.isEmpty)
                    Text('-', style: TextStyle(fontSize: 12, color: Colors.black.withValues(alpha: 0.4)))
                  else
                    ...lowProduk.map((p) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text('${p['kode']} - ${p['nama']}',
                                    style: const TextStyle(fontSize: 12)),
                              ),
                              Text(
                                '${Ui.qty(p['stok'])} ${p['satuan'] ?? ''}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: ((p['stok'] as num?)?.toDouble() ?? 0) <= 5 ? Ui.red : Ui.ink,
                                ),
                              ),
                            ],
                          ),
                        )),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpi(String label, String value, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(fontSize: 9, color: Colors.black.withValues(alpha: 0.45))),
          Text(
            value,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
          ),
        ],
      ),
    );
  }
}
