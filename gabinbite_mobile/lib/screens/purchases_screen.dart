import 'package:flutter/material.dart';

import '../api/general_api.dart';
import '../widgets/ui.dart';

/// Daftar pembelian bahan + form buat baru (sumber dana pribadi/usaha,
/// trigger split bill di server).
class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({super.key});

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> {
  List<Map<String, dynamic>> _purchases = [];
  List<Map<String, dynamic>> _batches = [];
  int? _filterBatch;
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
      final futures = await Future.wait([
        GeneralApi.purchases(preOrderId: _filterBatch),
        GeneralApi.preOrders(),
      ]);
      if (!mounted) return;
      setState(() {
        _purchases = futures[0] as List<Map<String, dynamic>>;
        _batches = futures[1] as List<Map<String, dynamic>>;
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
            Ui.header(context, 'Pembelian Bahan', actions: [
              IconButton(
                icon: const Icon(Icons.add_circle, color: Ui.primary),
                onPressed: _bukaForm,
              ),
            ]),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: const Text('Semua'),
                      selected: _filterBatch == null,
                      onSelected: (_) {
                        setState(() => _filterBatch = null);
                        _muat();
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
                            _muat();
                          },
                        ),
                      )),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Ui.errorState(_error!, _muat)
                      : _purchases.isEmpty
                          ? Ui.empty('Belum ada pembelian.', icon: Icons.shopping_cart_outlined)
                          : RefreshIndicator(
                              onRefresh: _muat,
                              child: ListView.builder(
                                padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                                itemCount: _purchases.length,
                                itemBuilder: (ctx, i) => _kartu(_purchases[i]),
                              ),
                            ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _bukaForm,
        icon: const Icon(Icons.add),
        label: const Text('Belanja'),
        backgroundColor: Ui.primary,
      ),
    );
  }

  Widget _kartu(Map<String, dynamic> p) {
    final pemasok = p['pemasok'] as Map?;
    final mitra = p['mitra'] as Map?;
    final batch = p['pre_order'] as Map?;
    final details = ((p['detail_pembelians'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final sumber = '${p['sumber_dana'] ?? 'simpanan_usaha'}';
    final splits = ((p['split_tagihans'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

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
                    '${p['nama_pembelian'] ?? '-'}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Ui.ink),
                  ),
                ),
                Ui.chip(
                  sumber == 'pribadi' ? 'Dana Pribadi' : 'Simpanan Usaha',
                  sumber == 'pribadi' ? Colors.orange : Ui.primary,
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${pemasok?['nama_pemasok'] ?? '?'} - ${batch?['kode'] ?? 'tanpa batch'}${sumber == 'pribadi' && mitra != null ? ' - ${mitra['nama'] ?? ''}' : ''}',
              style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.55)),
            ),
            const SizedBox(height: 6),
            ...details.map((d) {
              final b = d['bahan_baku'] as Map?;
              return Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${b?['nama_bahan'] ?? '?'} - ${Ui.qty(d['qty'])} ${d['satuan'] ?? ''} x ${Ui.rupiah((d['harga_satuan'] as num?)?.toDouble() ?? 0)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    Text(
                      Ui.rupiah((d['subtotal'] as num?)?.toDouble() ?? 0),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              );
            }),
            if (splits.isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: splits.map((sp) {
                  final m = sp['mitra'] as Map?;
                  final status = '${sp['status'] ?? 'belum_lunas'}';
                  return Ui.chip(
                    '${m?['nama'] ?? '?'}: ${Ui.rupiah((sp['nominal'] as num?)?.toDouble() ?? 0)} ${status == 'lunas' ? '(lunas)' : ''}',
                    status == 'lunas' ? Ui.green : Colors.orange,
                  );
                }).toList(),
              ),
            ],
            const Divider(height: 14),
            Row(
              children: [
                Text(
                  Ui.rupiah((p['total'] as num?)?.toDouble() ?? 0),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Ui.primary),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => _hapus(p),
                  child: Text('Hapus', style: TextStyle(fontSize: 12, color: Ui.red)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _hapus(Map<String, dynamic> p) async {
    if (!await Ui.confirm(context,
        title: 'Hapus pembelian?',
        message: 'Stok bahan dikembalikan dan tagihan patungan terkait dihapus.')) {
      return;
    }
    try {
      await GeneralApi.deletePurchase((p['id'] as num).toInt());
      Ui.toast(context, 'Pembelian dihapus.');
      _muat();
    } catch (e) {
      if (mounted) Ui.toastError(context, e);
    }
  }

  Future<void> _bukaForm() async {
    try {
      final data = await GeneralApi.purchasesCreateData();
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => _PurchaseFormScreen(data: data, onDone: _muat),
      ));
    } catch (e) {
      if (mounted) Ui.toastError(context, e);
    }
  }
}

/// Form pembelian: pemasok, sumber dana (pribadi wajib mitra), batch aktif,
/// multi item bahan dgn harga satuan (HPP bahan ikut ter-update di server
/// lewat harga_satuan pembelian).
class _PurchaseFormScreen extends StatefulWidget {
  final Map<String, dynamic> data;
  final Future<void> Function() onDone;
  const _PurchaseFormScreen({required this.data, required this.onDone});

  @override
  State<_PurchaseFormScreen> createState() => __PurchaseFormScreenState();
}

class __PurchaseFormScreenState extends State<_PurchaseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nama = TextEditingController();

  List<Map<String, dynamic>> suppliers = [];
  List<Map<String, dynamic>> materials = [];
  List<Map<String, dynamic>> paymentMethods = [];
  List<Map<String, dynamic>> mitras = [];
  List<Map<String, dynamic>> batches = [];

  int? _pemasokId;
  int? _metodeId;
  int? _batchId;
  int? _mitraId;
  String _sumberDana = 'simpanan_usaha';
  final Map<int, double> _qty = {};
  final Map<int, double> _harga = {};

  @override
  void initState() {
    super.initState();
    suppliers = ((widget.data['suppliers'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    materials = ((widget.data['materials'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    paymentMethods = ((widget.data['payment_methods'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    mitras = ((widget.data['mitras'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    batches = ((widget.data['batches'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    if (paymentMethods.isNotEmpty) _metodeId = paymentMethods.first['id'] as int;
  }

  double get _total {
    var t = 0.0;
    _qty.forEach((id, q) {
      t += q * (_harga[id] ?? _hargaBahan(id));
    });
    return t;
  }

  double _hargaBahan(int id) {
    final b = materials.where((e) => e['id'] == id).firstOrNull;
    return (b?['harga_satuan'] as num?)?.toDouble() ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Ui.header(context, 'Belanja Bahan'),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    InputField(controller: _nama, label: 'Nama pembelian *'),
                    DropdownButtonFormField<int>(
                      value: _pemasokId,
                      decoration: const InputDecoration(
                        labelText: 'Pemasok *',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: suppliers
                          .map((s) => DropdownMenuItem(
                                value: s['id'] as int,
                                child: Text('${s['kode']} - ${s['nama_pemasok']}'),
                              ))
                          .toList(),
                      onChanged: (v) => setState(() => _pemasokId = v),
                      validator: (v) => v == null ? 'Pilih pemasok' : null,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: _metodeId,
                      decoration: const InputDecoration(
                        labelText: 'Metode pembayaran *',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: paymentMethods
                          .map((m) => DropdownMenuItem(
                                value: m['id'] as int,
                                child: Text('${m['nama_metode']}'),
                              ))
                          .toList(),
                      onChanged: (v) => setState(() => _metodeId = v),
                      validator: (v) => v == null ? 'Pilih metode pembayaran' : null,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: _batchId,
                      decoration: const InputDecoration(
                        labelText: 'Batch pre-order (aktif)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('- Tanpa batch -')),
                        ...batches.map((b) => DropdownMenuItem(
                              value: b['id'] as int,
                              child: Text('${b['kode']} - ${b['keterangan'] ?? ''}'),
                            )),
                      ],
                      onChanged: (v) => setState(() => _batchId = v),
                    ),
                    const SizedBox(height: 12),

                    // Sumber dana
                    const Text('Sumber Dana *',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: _sumberChoice(
                            'Simpanan Usaha',
                            'simpanan_usaha',
                            Icons.business_center_outlined,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _sumberChoice('Dana Pribadi', 'pribadi', Icons.person_outline),
                        ),
                      ],
                    ),
                    if (_sumberDana == 'pribadi') ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<int>(
                        value: _mitraId,
                        decoration: const InputDecoration(
                          labelText: 'Mitra pembayar * (wajib utk dana pribadi)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: mitras
                            .map((m) => DropdownMenuItem(
                                  value: m['id'] as int,
                                  child: Text('${m['kode']} - ${m['nama']}'),
                                ))
                            .toList(),
                        onChanged: (v) => setState(() => _mitraId = v),
                        validator: (v) =>
                            _sumberDana == 'pribadi' && v == null ? 'Pilih mitra' : null,
                      ),
                    ],
                    const SizedBox(height: 16),

                    const Text('Bahan Baku',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Ui.ink)),
                    const SizedBox(height: 6),
                    ...materials.map((b) {
                      final id = b['id'] as int;
                      final qty = _qty[id] ?? 0;
                      final stok = (b['stok'] as num?)?.toDouble() ?? 0;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${b['nama_bahan']}',
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  Text('stok ${Ui.qty(stok)} ${b['satuan'] ?? ''}',
                                      style: const TextStyle(fontSize: 11)),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  _stepperBtn(id, -1, qty),
                                  Expanded(
                                    child: TextFormField(
                                      initialValue: qty == 0 ? '' : Ui.qty(qty),
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      decoration: const InputDecoration(
                                        labelText: 'Qty masuk stok *',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                      onChanged: (v) {
                                        final n = double.tryParse(v.replaceAll(',', '.'));
                                        setState(() {
                                          if (n == null || n <= 0) {
                                            _qty.remove(id);
                                          } else {
                                            _qty[id] = n;
                                            _harga.putIfAbsent(id, () => _hargaBahan(id));
                                          }
                                        });
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: TextFormField(
                                      initialValue: Ui.qty(_hargaBahan(id)),
                                      keyboardType:
                                          const TextInputType.numberWithOptions(decimal: true),
                                      decoration: const InputDecoration(
                                        labelText: 'Harga satuan *',
                                        border: OutlineInputBorder(),
                                        isDense: true,
                                      ),
                                      onChanged: (v) =>
                                          _harga[id] = double.tryParse(v.replaceAll(',', '.')) ??
                                              _hargaBahan(id),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),

                    const Divider(height: 24),
                    Row(
                      children: [
                        const Text('Total', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                        const Spacer(),
                        Text(
                          Ui.rupiah(_total),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Ui.primary),
                        ),
                      ],
                    ),
                    if (_sumberDana == 'pribadi') ...[
                      const SizedBox(height: 6),
                      Text(
                        'Dana pribadi otomatis dipecah jadi tagihan patungan untuk semua mitra.',
                        style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.5)),
                      ),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _simpan,
                        child: const Text('Simpan Pembelian'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sumberChoice(String label, String value, IconData icon) {
    final aktif = _sumberDana == value;
    return GestureDetector(
      onTap: () => setState(() => _sumberDana = value),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: aktif ? Ui.primary.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: aktif ? Ui.primary : Colors.black.withValues(alpha: 0.15),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: aktif ? Ui.primary : Colors.black.withValues(alpha: 0.5)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: aktif ? FontWeight.w800 : FontWeight.w500,
                color: aktif ? Ui.primary : Colors.black.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepperBtn(int id, int delta, double qty) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() {
        final baru = (qty + delta).clamp(0, double.infinity).toDouble();
        if (baru <= 0) {
          _qty.remove(id);
        } else {
          _qty[id] = baru;
          _harga.putIfAbsent(id, () => _hargaBahan(id));
        }
      }),
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Ui.primary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(delta > 0 ? Icons.add : Icons.remove, size: 16, color: Ui.primary),
      ),
    );
  }

  Future<void> _simpan() async {
    if (!_formKey.currentState!.validate()) return;
    final items = _qty.entries
        .where((e) => e.value > 0)
        .map((e) => {
              'bahan_baku_id': e.key,
              'qty_masuk_stok': e.value,
              'harga_satuan': _harga[e.key] ?? _hargaBahan(e.key),
            })
        .toList();
    if (_nama.text.isEmpty) {
      Ui.toast(context, 'Nama pembelian wajib diisi.');
      return;
    }
    if (items.isEmpty) {
      Ui.toast(context, 'Isi minimal satu bahan dengan qty > 0.');
      return;
    }
    try {
      await GeneralApi.storePurchase({
        'pemasok_id': _pemasokId,
        'metode_pembayaran_id': _metodeId,
        'sumber_dana': _sumberDana,
        if (_sumberDana == 'pribadi') 'mitra_id': _mitraId,
        'nama_pembelian': _nama.text,
        if (_batchId != null) 'pre_order_id': _batchId,
        'items': items,
      });
      if (!mounted) return;
      Ui.toast(context, 'Pembelian tersimpan, stok bahan bertambah.');
      Navigator.pop(context);
      widget.onDone();
    } catch (e) {
      if (mounted) Ui.toastError(context, e);
    }
  }
}

extension _First<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
