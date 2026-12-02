import 'package:flutter/material.dart';

import '../api/general_api.dart';
import '../widgets/ui.dart';

/// Piutang & Hutang: daftar tagihan + bayar cicilan (validasi sisa &
/// saldo kas utk hutang dilakukan server, sama dgn web).
class ReceivablesPayablesScreen extends StatefulWidget {
  const ReceivablesPayablesScreen({super.key});

  @override
  State<ReceivablesPayablesScreen> createState() => _ReceivablesPayablesScreenState();
}

class _ReceivablesPayablesScreenState extends State<ReceivablesPayablesScreen> {
  List<Map<String, dynamic>> _receivables = [];
  List<Map<String, dynamic>> _payables = [];
  bool _loading = true;
  String? _error;
  // 0 = piutang, 1 = hutang
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() => _loading = true);
    try {
      final rows = await Future.wait([
        GeneralApi.receivables(),
        GeneralApi.payables(),
      ]);
      if (!mounted) return;
      setState(() {
        _receivables = rows[0];
        _payables = rows[1];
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
            Ui.header(context, 'Piutang & Hutang'),
            TabBar(
              onTap: (i) => setState(() => _tab = i),
              labelColor: Ui.primary,
              unselectedLabelColor: Colors.black.withValues(alpha: 0.5),
              indicatorColor: Ui.primary,
              labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              tabs: const [
                Tab(text: 'Piutang (masuk)'),
                Tab(text: 'Hutang (keluar)'),
              ],
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Ui.errorState(_error!, _muat)
                      : _tab == 0
                          ? _listPiutang()
                          : _listHutang(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _listPiutang() {
    return RefreshIndicator(
      onRefresh: _muat,
      child: _receivables.isEmpty
          ? ListView(children: [const SizedBox(height: 200), Ui.empty('Tidak ada piutang.', icon: Icons.handshake_outlined)])
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              children: _receivables.map((r) {
                final penjualan = r['penjualan'] as Map?;
                final bayars = ((r['pembayaran_piutangs'] as List?) ?? [])
                    .map((e) => Map<String, dynamic>.from(e as Map))
                    .toList();
                final nominal = (r['nominal'] as num?)?.toDouble() ?? 0;
                final dibayar = bayars.fold<double>(0, (t, b) => t + ((b['nominal_bayar'] as num?)?.toDouble() ?? 0));
                final sisa = nominal - dibayar;
                final lunas = '${r['status'] ?? ''}' == 'lunas' || sisa <= 0;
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
                                '${penjualan?['no_faktur'] ?? '-'} - ${penjualan?['pelanggan']?['nama_pelanggan'] ?? penjualan?['nama_lengkap'] ?? 'Tanpa nama'}',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Ui.ink),
                              ),
                            ),
                            Ui.chip(lunas ? 'LUNAS' : 'Sisa ${Ui.rupiah(sisa)}', lunas ? Ui.green : Colors.orange),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('Total tagihan: ${Ui.rupiah(nominal)}',
                            style: const TextStyle(fontSize: 12)),
                        if (bayars.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          ...bayars.map((b) => Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Text(
                                  '- ${Ui.tanggal(b['tanggal'] as String?)}: ${Ui.rupiah((b['nominal_bayar'] as num?)?.toDouble() ?? 0)}',
                                  style: TextStyle(fontSize: 11, color: Ui.green),
                                ),
                              )),
                        ],
                        if (!lunas)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => _formBayar(r, false),
                              icon: const Icon(Icons.payments_outlined, size: 16),
                              label: const Text('Bayar cicilan'),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }

  Widget _listHutang() {
    return RefreshIndicator(
      onRefresh: _muat,
      child: _payables.isEmpty
          ? ListView(children: [const SizedBox(height: 200), Ui.empty('Tidak ada hutang.', icon: Icons.receipt_outlined)])
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              children: _payables.map((h) {
                final pembelian = h['pembelian'] as Map?;
                final bayars = ((h['pembayaran_hutangs'] as List?) ?? [])
                    .map((e) => Map<String, dynamic>.from(e as Map))
                    .toList();
                final nominal = (h['nominal'] as num?)?.toDouble() ?? 0;
                final dibayar = bayars.fold<double>(0, (t, b) => t + ((b['nominal_bayar'] as num?)?.toDouble() ?? 0));
                final sisa = nominal - dibayar;
                final lunas = '${h['status'] ?? ''}' == 'lunas' || sisa <= 0;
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
                                '${pembelian?['nama_pembelian'] ?? '-'} - ${pembelian?['pemasok']?['nama_pemasok'] ?? '?'}',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Ui.ink),
                              ),
                            ),
                            Ui.chip(lunas ? 'LUNAS' : 'Sisa ${Ui.rupiah(sisa)}', lunas ? Ui.green : Colors.orange),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('Total tagihan: ${Ui.rupiah(nominal)}',
                            style: const TextStyle(fontSize: 12)),
                        if (bayars.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          ...bayars.map((b) => Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Text(
                                  '- ${Ui.tanggal(b['tanggal'] as String?)}: ${Ui.rupiah((b['nominal_bayar'] as num?)?.toDouble() ?? 0)}',
                                  style: TextStyle(fontSize: 11, color: Ui.red),
                                ),
                              )),
                        ],
                        if (!lunas)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => _formBayar(h, true),
                              icon: const Icon(Icons.payments_outlined, size: 16),
                              label: const Text('Bayar cicilan'),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
    );
  }

  void _formBayar(Map<String, dynamic> tagihan, bool isHutang) {
    final nominal = TextEditingController();
    final tanggal = TextEditingController(text: Ui.iso(DateTime.now()));
    final sisa = (tagihan['nominal'] as num).toDouble() -
        ((isHutang
                ? (tagihan['pembayaran_hutangs'] as List?) ?? []
                : (tagihan['pembayaran_piutangs'] as List?) ?? [])
            .fold<double>(0, (t, b) => t + (((b as Map)['nominal_bayar'] as num?)?.toDouble() ?? 0)));

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(isHutang ? 'Bayar Cicilan Hutang' : 'Bayar Cicilan Piutang',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Sisa tagihan: ${Ui.rupiah(sisa)}',
                style: TextStyle(fontSize: 12, color: Colors.black.withValues(alpha: 0.6))),
            if (isHutang)
              Text('Hutang wajib saldo kas mencukupi (dicek server).',
                  style: TextStyle(fontSize: 11, color: Ui.red)),
            const SizedBox(height: 12),
            InputField(controller: tanggal, label: 'Tanggal (YYYY-MM-DD) *'),
            InputField(
              controller: nominal,
              label: 'Nominal bayar * (maks ${Ui.rupiah(sisa)})',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  final n = double.tryParse(nominal.text.replaceAll(',', '.')) ?? 0;
                  if (n < 1) {
                    Ui.toastError(ctx, Exception('Nominal minimal Rp 1.'));
                    return;
                  }
                  try {
                    if (isHutang) {
                      await GeneralApi.bayarHutang((tagihan['id'] as num).toInt(),
                          tanggal: tanggal.text, nominal: n);
                    } else {
                      await GeneralApi.bayarPiutang((tagihan['id'] as num).toInt(),
                          tanggal: tanggal.text, nominal: n);
                    }
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    Ui.toast(context, 'Cicilan tercatat.');
                    _muat();
                  } catch (e) {
                    if (ctx.mounted) Ui.toastError(ctx, e);
                  }
                },
                child: const Text('Bayar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
