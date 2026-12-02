import 'package:flutter/material.dart';

import '../api/general_api.dart';
import '../widgets/ui.dart';

/// Patungan Partner (split bill): saldo partner, matriks tunggakan,
/// transfer antar mitra, penyesuaian manual. Reuse hitungan server
/// (SplitBillService::balances + memberObligations) - sama dgn web.
class SplitBillScreen extends StatefulWidget {
  const SplitBillScreen({super.key});

  @override
  State<SplitBillScreen> createState() => _SplitBillScreenState();
}

class _SplitBillScreenState extends State<SplitBillScreen> {
  Map<String, dynamic>? _data;
  int? _filterBatch;
  bool _loading = true;
  String? _error;
  // Tab: 0=saldo, 1=tunggakan, 2=transfer, 3=penyesuaian
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() => _loading = true);
    try {
      final d = await GeneralApi.splitBills(preOrderId: _filterBatch);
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
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Ui.header(context, 'Patungan Partner'),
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
                        _muat();
                      },
                    ),
                  ),
                  ..._batchList.map((b) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('${b['kode']}'),
                          selected: _filterBatch == b['id'],
                          onSelected: (_) {
                            setState(() => _filterBatch = b['id'] as int);
                            _muat();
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
                Tab(text: 'Saldo'),
                Tab(text: 'Tunggakan'),
                Tab(text: 'Transfer'),
                Tab(text: 'Penyesuaian'),
              ],
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Ui.errorState(_error!, _muat)
                      : _isi(),
            ),
          ],
        ),
      ),
    );
  }

  List<Map<String, dynamic>> get _batchList =>
      ((_data?['batches'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Widget _isi() {
    final d = _data!;
    switch (_tab) {
      case 0:
        return _saldoTab(d);
      case 1:
        return _tunggakanTab(d);
      case 2:
        return _transferTab(d);
      default:
        return _penyesuaianTab(d);
    }
  }

  // ===== TAB SALDO =====
  Widget _saldoTab(Map<String, dynamic> d) {
    final balances = ((d['balances'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return RefreshIndicator(
      onRefresh: _muat,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          if (balances.isEmpty)
            Ui.empty('Belum ada data patungan.')
          else
            ...balances.map((b) {
              final mitra = b['mitra'] as Map?;
              final saldo = (b['saldo'] as num?)?.toDouble() ?? 0;
              final dibayar = (b['total_dibayar'] as num?)?.toDouble() ?? 0;
              final bagian = (b['total_bagian'] as num?)?.toDouble() ?? 0;
              final transferMasuk = (b['transfer_masuk'] as num?)?.toDouble() ?? 0;
              final transferKeluar = (b['transfer_keluar'] as num?)?.toDouble() ?? 0;
              final penyesuaian = (b['total_penyesuaian'] as num?)?.toDouble() ?? 0;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: Ui.primary.withValues(alpha: 0.12),
                            child: Text(
                              '${mitra?['kode'] ?? '?'}',
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w800, color: Ui.primary),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${mitra?['nama'] ?? '-'}',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Ui.ink),
                            ),
                          ),
                          Text(
                            Ui.rupiah(saldo),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: saldo >= 0 ? Ui.green : Ui.red,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _baris('Dibayar (belanja pribadi)', dibayar),
                      _baris('Bagian patungan', -bagian),
                      _baris('Penyesuaian', penyesuaian),
                      _baris('Transfer masuk', transferMasuk),
                      _baris('Transfer keluar', -transferKeluar),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _baris(String label, double nilai) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.55))),
          ),
          Text(
            Ui.rupiah(nilai),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: nilai >= 0 ? Ui.ink : Ui.red,
            ),
          ),
        ],
      ),
    );
  }

  // ===== TAB TUNGGAKAN =====
  Widget _tunggakanTab(Map<String, dynamic> d) {
    final obligations = ((d['obligations'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final mitras = ((d['mitras'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    // matriks: pembayar -> mitra (belanja pribadi pembayar yang harus
    // dibayar mitra ini)
    return RefreshIndicator(
      onRefresh: _muat,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          if (obligations.isEmpty)
            Ui.empty('Tidak ada tunggakan.', icon: Icons.check_circle_outline)
          else ...[
            // header row
            Card(
              color: Ui.primary.withValues(alpha: 0.05),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    const SizedBox(width: 60, child: Text('', style: TextStyle(fontSize: 10))),
                    ...mitras.map((m) => Expanded(
                          child: Center(
                            child: Text(
                              '${m['kode']}',
                              style: const TextStyle(
                                  fontSize: 11, fontWeight: FontWeight.w800, color: Ui.primary),
                            ),
                          ),
                        )),
                    const SizedBox(width: 50),
                  ],
                ),
              ),
            ),
            ...obligations.map((o) {
              final pembayar = o['pembayar'] as Map?;
              final details = ((o['ke_mitra'] as List?) ?? []);
              final total = (o['total_hutang'] as num?)?.toDouble() ?? 0;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${pembayar?['nama'] ?? '?'} membayar',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                          Text(
                            Ui.rupiah(total),
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Ui.red),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ...details.map((dv) {
                        final m = Map<String, dynamic>.from(dv as Map);
                        final mitra = m['mitra'] as Map?;
                        final nominal = (m['nominal'] as num?)?.toDouble() ?? 0;
                        final lunas = '${m['status'] ?? ''}' == 'lunas';
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'ke ${mitra?['nama'] ?? '?'}: ${Ui.rupiah(nominal)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: lunas ? Colors.green : Ui.ink,
                                  ),
                                ),
                              ),
                              if (lunas) Ui.chip('LUNAS', Ui.green),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  // ===== TAB TRANSFER =====
  Widget _transferTab(Map<String, dynamic> d) {
    final transfers = ((d['transfers'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final mitras = ((d['mitras'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final batches = _batchList;
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _muat,
          child: transfers.isEmpty
              ? ListView(children: [SizedBox(height: MediaQuery.of(context).size.height * 0.4), Ui.empty('Belum ada transfer.')])
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 80),
                  children: transfers.map((t) {
                    final dari = t['dari_mitra'] as Map?;
                    final ke = t['ke_mitra'] as Map?;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        title: Text(
                          '${dari?['nama'] ?? '?'} - ${ke?['nama'] ?? '?'}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${Ui.tanggal(t['tanggal'] as String?)}${t['keterangan'] != null ? ' - ${t['keterangan']}' : ''}',
                          style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.5)),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              Ui.rupiah((t['nominal'] as num?)?.toDouble() ?? 0),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Ui.primary),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (v) => _transferAksi(v, t),
                              itemBuilder: (ctx) => const [
                                PopupMenuItem(value: 'edit', child: Text('Edit')),
                                PopupMenuItem(value: 'hapus', child: Text('Hapus')),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: 'add_transfer',
            onPressed: () => _formTransfer(null, mitras, batches),
            icon: const Icon(Icons.add),
            label: const Text('Transfer'),
            backgroundColor: Ui.primary,
          ),
        ),
      ],
    );
  }

  Future<void> _transferAksi(String aksi, Map<String, dynamic> t) async {
    final id = (t['id'] as num).toInt();
    if (aksi == 'hapus') {
      if (!await Ui.confirm(context, title: 'Hapus transfer?', message: 'Catatan transfer akan dihapus.')) return;
      try {
        await GeneralApi.deleteTransfer(id);
        Ui.toast(context, 'Transfer dihapus.');
        _muat();
      } catch (e) {
        if (mounted) Ui.toastError(context, e);
      }
    } else {
      _formTransfer(
        t,
        ((_data?['mitras'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        _batchList,
      );
    }
  }

  void _formTransfer(Map<String, dynamic>? existing, List<Map<String, dynamic>> mitras,
      List<Map<String, dynamic>> batches) {
    final nominal = TextEditingController(
      text: existing == null ? '' : '${(existing['nominal'] as num?)?.toDouble() ?? 0}',
    );
    final keterangan = TextEditingController(text: '${existing?['keterangan'] ?? ''}');
    final tanggal = TextEditingController(text: '${existing?['tanggal'] ?? Ui.iso(DateTime.now())}');
    int? dari = existing?['dari_mitra_id'] as int?;
    int? ke = existing?['ke_mitra_id'] as int?;
    int? batchId = existing?['pre_order_id'] as int?;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(existing == null ? 'Transfer Antar Mitra' : 'Edit Transfer',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                value: dari,
                decoration: const InputDecoration(labelText: 'Dari mitra *', border: OutlineInputBorder(), isDense: true),
                items: mitras.map((m) => DropdownMenuItem(value: m['id'] as int, child: Text('${m['nama']}'))).toList(),
                onChanged: (v) => setSheet(() => dari = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                value: ke,
                decoration: const InputDecoration(labelText: 'Ke mitra *', border: OutlineInputBorder(), isDense: true),
                items: mitras.map((m) => DropdownMenuItem(value: m['id'] as int, child: Text('${m['nama']}'))).toList(),
                onChanged: (v) => setSheet(() => ke = v),
              ),
              const SizedBox(height: 12),
              InputField(
                controller: nominal,
                label: 'Nominal *',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              InputField(controller: tanggal, label: 'Tanggal (YYYY-MM-DD) *'),
              DropdownButtonFormField<int>(
                value: batchId,
                decoration: const InputDecoration(labelText: 'Batch (opsional)', border: OutlineInputBorder(), isDense: true),
                items: [
                  const DropdownMenuItem(value: null, child: Text('- Semua batch -')),
                  ...batches.map((b) => DropdownMenuItem(value: b['id'] as int, child: Text('${b['kode']}'))),
                ],
                onChanged: (v) => setSheet(() => batchId = v),
              ),
              const SizedBox(height: 12),
              InputField(controller: keterangan, label: 'Keterangan'),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final n = double.tryParse(nominal.text.replaceAll(',', '.')) ?? 0;
                    if (dari == null || ke == null || dari == ke || n <= 0) {
                      Ui.toastError(ctx, Exception('Lengkapi mitra asal/tujuan (beda) & nominal > 0.'));
                      return;
                    }
                    final body = {
                      'dari_mitra_id': dari,
                      'ke_mitra_id': ke,
                      'nominal': n,
                      'tanggal': tanggal.text,
                      if (batchId != null) 'pre_order_id': batchId,
                      if (keterangan.text.isNotEmpty) 'keterangan': keterangan.text,
                    };
                    try {
                      if (existing == null) {
                        await GeneralApi.storeTransfer(body);
                      } else {
                        await GeneralApi.updateTransfer((existing['id'] as num).toInt(), body);
                      }
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      Ui.toast(context, 'Transfer tersimpan.');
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
      ),
    );
  }

  // ===== TAB PENYESUAIAN =====
  Widget _penyesuaianTab(Map<String, dynamic> d) {
    final adjustments = ((d['adjustments'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final mitras = ((d['mitras'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final batches = _batchList;
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _muat,
          child: adjustments.isEmpty
              ? ListView(children: [SizedBox(height: MediaQuery.of(context).size.height * 0.4), Ui.empty('Belum ada penyesuaian.')])
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 80),
                  children: adjustments.map((a) {
                    final mitra = a['mitra'] as Map?;
                    final nominal = (a['nominal'] as num?)?.toDouble() ?? 0;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        title: Text(
                          '${mitra?['nama'] ?? '?'}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${Ui.tanggal(a['tanggal'] as String?)}${a['keterangan'] != null ? ' - ${a['keterangan']}' : ''}',
                          style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.5)),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              Ui.rupiah(nominal),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: nominal >= 0 ? Ui.green : Ui.red,
                              ),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (v) => _penyesuaianAksi(v, a),
                              itemBuilder: (ctx) => const [
                                PopupMenuItem(value: 'edit', child: Text('Edit')),
                                PopupMenuItem(value: 'hapus', child: Text('Hapus')),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            heroTag: 'add_adjustment',
            onPressed: () => _formPenyesuaian(null, mitras, batches),
            icon: const Icon(Icons.add),
            label: const Text('Penyesuaian'),
            backgroundColor: Ui.primary,
          ),
        ),
      ],
    );
  }

  Future<void> _penyesuaianAksi(String aksi, Map<String, dynamic> a) async {
    final id = (a['id'] as num).toInt();
    if (aksi == 'hapus') {
      if (!await Ui.confirm(context, title: 'Hapus penyesuaian?', message: 'Catatan penyesuaian akan dihapus.')) return;
      try {
        await GeneralApi.deleteAdjustment(id);
        Ui.toast(context, 'Penyesuaian dihapus.');
        _muat();
      } catch (e) {
        if (mounted) Ui.toastError(context, e);
      }
    } else {
      _formPenyesuaian(
        a,
        ((_data?['mitras'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        _batchList,
      );
    }
  }

  void _formPenyesuaian(Map<String, dynamic>? existing, List<Map<String, dynamic>> mitras,
      List<Map<String, dynamic>> batches) {
    final nominal = TextEditingController(
      text: existing == null ? '' : '${(existing['nominal'] as num?)?.toDouble() ?? 0}',
    );
    final keterangan = TextEditingController(text: '${existing?['keterangan'] ?? ''}');
    final tanggal = TextEditingController(text: '${existing?['tanggal'] ?? Ui.iso(DateTime.now())}');
    int? mitraId = existing?['mitra_id'] as int?;
    int? batchId = existing?['pre_order_id'] as int?;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(existing == null ? 'Penyesuaian Saldo' : 'Edit Penyesuaian',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Nominal boleh minus utk mengurangi saldo mitra.',
                style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.5))),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: mitraId,
              decoration: const InputDecoration(labelText: 'Mitra *', border: OutlineInputBorder(), isDense: true),
              items: mitras.map((m) => DropdownMenuItem(value: m['id'] as int, child: Text('${m['nama']}'))).toList(),
              onChanged: (v) => setSheet(() => mitraId = v),
            ),
            const SizedBox(height: 12),
            InputField(
              controller: nominal,
              label: 'Nominal * (boleh minus, tidak boleh 0)',
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            ),
            InputField(controller: tanggal, label: 'Tanggal (YYYY-MM-DD) *'),
            DropdownButtonFormField<int>(
              value: batchId,
              decoration: const InputDecoration(labelText: 'Batch (opsional)', border: OutlineInputBorder(), isDense: true),
              items: [
                const DropdownMenuItem(value: null, child: Text('- Semua batch -')),
                ...batches.map((b) => DropdownMenuItem(value: b['id'] as int, child: Text('${b['kode']}'))),
              ],
              onChanged: (v) => setSheet(() => batchId = v),
            ),
            const SizedBox(height: 12),
            InputField(controller: keterangan, label: 'Keterangan', maxLines: 2),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  final n = double.tryParse(nominal.text.replaceAll(',', '.')) ?? 0;
                  if (mitraId == null || n == 0) {
                    Ui.toastError(ctx, Exception('Pilih mitra & isi nominal (tidak boleh 0).'));
                    return;
                  }
                  final body = {
                    'mitra_id': mitraId,
                    'nominal': n,
                    'tanggal': tanggal.text,
                    if (batchId != null) 'pre_order_id': batchId,
                    if (keterangan.text.isNotEmpty) 'keterangan': keterangan.text,
                  };
                  try {
                    if (existing == null) {
                      await GeneralApi.storeAdjustment(body);
                    } else {
                      await GeneralApi.updateAdjustment((existing['id'] as num).toInt(), body);
                    }
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    Ui.toast(context, 'Penyesuaian tersimpan.');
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
      ),
    );
  }
}
