import 'package:flutter/material.dart';

import '../api/general_api.dart';
import '../widgets/ui.dart';

/// Batch Pre-Order: daftar batch + status + jumlah transaksi + total,
/// buka/tutup batch, tambah & hapus (guard transaksi di server).
class BatchesScreen extends StatefulWidget {
  const BatchesScreen({super.key});

  @override
  State<BatchesScreen> createState() => _BatchesScreenState();
}

class _BatchesScreenState extends State<BatchesScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() => _loading = true);
    try {
      final rows = await GeneralApi.preOrders();
      if (!mounted) return;
      setState(() {
        _items = rows;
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
            Ui.header(context, 'Batch Pre-Order', actions: [
              IconButton(
                icon: const Icon(Icons.add_circle, color: Ui.primary),
                onPressed: () => _form(null),
              ),
            ]),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Ui.errorState(_error!, _muat)
                      : RefreshIndicator(
                          onRefresh: _muat,
                          child: _items.isEmpty
                              ? ListView(children: [
                                  SizedBox(height: MediaQuery.of(context).size.height * 0.4),
                                  Ui.empty('Belum ada batch.', icon: Icons.inventory_2_outlined),
                                ])
                              : ListView(
                                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                                  children: _items.map(_kartu).toList(),
                                ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kartu(Map<String, dynamic> b) {
    final status = '${b['status'] ?? 'buka'}';
    final totalJual = (b['total_penjualan'] as num?)?.toDouble() ?? 0;
    final totalBeli = (b['total_pembelian'] as num?)?.toDouble() ?? 0;
    final laba = totalJual - totalBeli;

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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${b['kode']}',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Ui.ink),
                      ),
                      if ((b['keterangan'] as String?)?.isNotEmpty == true)
                        Text('${b['keterangan']}',
                            style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.55))),
                    ],
                  ),
                ),
                Ui.chip(Ui.labelStatusBatch(status), Ui.warnaStatusBatch(status)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _stat('Penjualan', '${b['jumlah_penjualan']} trx', Ui.ink)),
                Expanded(child: _stat('Omzet', Ui.rupiah(totalJual), Ui.green)),
                Expanded(child: _stat('Belanja', Ui.rupiah(totalBeli), Ui.red)),
                Expanded(child: _stat('Selisih', Ui.rupiah(laba), laba >= 0 ? Ui.green : Ui.red)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                // Toggle buka/tutup
                if (status != 'selesai')
                  TextButton.icon(
                    onPressed: () => _toggleStatus(b),
                    icon: Icon(
                      status == 'buka' ? Icons.lock_outline : Icons.lock_open_outlined,
                      size: 16,
                    ),
                    label: Text(status == 'buka' ? 'Tutup batch' : 'Buka batch',
                        style: const TextStyle(fontSize: 12)),
                  ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => _form(b),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit', style: TextStyle(fontSize: 12)),
                ),
                TextButton.icon(
                  onPressed: () => _hapus(b),
                  icon: Icon(Icons.delete_outline, size: 16, color: Ui.red),
                  label: Text('Hapus', style: TextStyle(fontSize: 12, color: Ui.red)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 9, color: Colors.black.withValues(alpha: 0.45))),
        Text(
          value,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color),
        ),
      ],
    );
  }

  Future<void> _toggleStatus(Map<String, dynamic> b) async {
    final status = '${b['status']}';
    final baru = status == 'buka' ? 'tutup' : 'buka';
    if (!await Ui.confirm(context,
        title: baru == 'tutup' ? 'Tutup batch?' : 'Buka batch?',
        message: baru == 'tutup'
            ? 'Transaksi baru tidak bisa masuk batch yang ditutup.'
            : 'Batch kembali aktif menerima transaksi.')) {
      return;
    }
    try {
      await GeneralApi.updateBatch((b['id'] as num).toInt(), {
        'keterangan': b['keterangan'] ?? '',
        'status': baru,
      });
      Ui.toast(context, 'Batch ${baru == 'tutup' ? 'ditutup' : 'dibuka'}.');
      _muat();
    } catch (e) {
      if (mounted) Ui.toastError(context, e);
    }
  }

  Future<void> _hapus(Map<String, dynamic> b) async {
    if (!await Ui.confirm(context,
        title: 'Hapus batch?',
        message: 'Batch dgn transaksi tidak bisa dihapus (dicek server).')) {
      return;
    }
    try {
      await GeneralApi.deleteBatch((b['id'] as num).toInt());
      Ui.toast(context, 'Batch dihapus.');
      _muat();
    } catch (e) {
      if (mounted) Ui.toastError(context, e);
    }
  }

  void _form(Map<String, dynamic>? existing) {
    final keterangan = TextEditingController(text: '${existing?['keterangan'] ?? ''}');
    final tglMulai = TextEditingController(
      text: existing == null
          ? Ui.iso(DateTime.now())
          : '${existing['tanggal_mulai'] ?? Ui.iso(DateTime.now())}',
    );
    final tglSelesai = TextEditingController(
      text: existing == null
          ? Ui.iso(DateTime.now())
          : '${existing['tanggal_selesai'] ?? Ui.iso(DateTime.now())}',
    );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(existing == null ? 'Batch Baru' : 'Edit Batch',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(existing == null ? 'Kode auto PO-B{id}' : 'Kode: ${existing['kode']}',
                style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.5))),
            const SizedBox(height: 12),
            InputField(controller: keterangan, label: 'Keterangan *'),
            InputField(controller: tglMulai, label: 'Tanggal mulai (YYYY-MM-DD)'),
            InputField(controller: tglSelesai, label: 'Tanggal selesai (YYYY-MM-DD)'),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  if (keterangan.text.isEmpty) {
                    Ui.toastError(ctx, Exception('Keterangan wajib diisi.'));
                    return;
                  }
                  try {
                    if (existing == null) {
                      await GeneralApi.storeBatch({
                        'keterangan': keterangan.text,
                        'tanggal_mulai': tglMulai.text,
                        'tanggal_selesai': tglSelesai.text,
                      });
                    } else {
                      await GeneralApi.updateBatch((existing['id'] as num).toInt(), {
                        'keterangan': keterangan.text,
                        'tanggal_mulai': tglMulai.text,
                        'tanggal_selesai': tglSelesai.text,
                        'status': existing['status'] ?? 'buka',
                      });
                    }
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    Ui.toast(context, 'Batch tersimpan.');
                    _muat();
                  } catch (e) {
                    if (ctx.mounted) Ui.toastError(ctx, e);
                  }
                },
                child: const Text('Simpan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
