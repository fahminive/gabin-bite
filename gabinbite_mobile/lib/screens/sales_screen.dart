import 'package:flutter/material.dart';

import '../api/general_api.dart';
import '../widgets/ui.dart';

/// Daftar penjualan (PO) + form buat baru + aksi fulfill/status/hapus.
/// Logika guard batch buka & alur status mengikuti API (= controller web).
class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  List<Map<String, dynamic>> _sales = [];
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
        GeneralApi.sales(preOrderId: _filterBatch),
        GeneralApi.preOrders(),
      ]);
      if (!mounted) return;
      setState(() {
        _sales = futures[0] as List<Map<String, dynamic>>;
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
            Ui.header(context, 'Penjualan (PO)', actions: [
              IconButton(
                icon: const Icon(Icons.add_circle, color: Ui.primary),
                tooltip: 'Buat penjualan',
                onPressed: _bukaForm,
              ),
            ]),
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
                      : _sales.isEmpty
                          ? Ui.empty('Belum ada penjualan.', icon: Icons.receipt_long_outlined)
                          : RefreshIndicator(
                              onRefresh: _muat,
                              child: ListView.builder(
                                padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                                itemCount: _sales.length,
                                itemBuilder: (ctx, i) => _kartu(_sales[i]),
                              ),
                            ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _bukaForm,
        icon: const Icon(Icons.add),
        label: const Text('PO Baru'),
        backgroundColor: Ui.primary,
      ),
    );
  }

  Widget _kartu(Map<String, dynamic> s) {
    final pelanggan = s['pelanggan'] as Map?;
    final details = ((s['detail_penjualans'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final batch = s['pre_order'] as Map?;
    final statusBayar = '${s['status_pembayaran'] ?? 'belum_bayar'}';
    final statusSerah = '${s['status_penyerahan'] ?? 'belum_diberikan'}';
    final total = (s['total'] as num?)?.toDouble() ?? 0;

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
                    '${s['no_faktur'] ?? '-'}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Ui.ink),
                  ),
                ),
                Ui.chip(statusBayar == 'sudah_bayar' ? 'Lunas' : 'Belum Bayar',
                    statusBayar == 'sudah_bayar' ? Ui.green : Ui.red),
                const SizedBox(width: 6),
                Ui.chip(statusSerah == 'sudah_diberikan' ? 'Diterima' : 'PO',
                    statusSerah == 'sudah_diberikan' ? Ui.primary : Colors.orange),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${pelanggan?['nama_pelanggan'] ?? s['nama_lengkap'] ?? 'Tanpa nama'} - ${batch?['kode'] ?? 'tanpa batch'}',
              style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.55)),
            ),
            const SizedBox(height: 6),
            // Item ringkas
            ...details.map((d) {
              final p = d['produk'] as Map?;
              return Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${p?['nama_produk'] ?? '?'} x${Ui.qty(d['qty'])}',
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
            const Divider(height: 14),
            Row(
              children: [
                Text(
                  Ui.rupiah(total),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Ui.primary),
                ),
                const Spacer(),
                PopupMenuButton<String>(
                  onSelected: (v) => _aksi(v, s),
                  itemBuilder: (ctx) => [
                    if (statusSerah != 'sudah_diberikan')
                      const PopupMenuItem(value: 'fulfill', child: Text('Serahkan (fulfill)')),
                    const PopupMenuItem(value: 'status', child: Text('Ubah status')),
                    const PopupMenuItem(value: 'hapus', child: Text('Hapus', style: TextStyle(color: Colors.red))),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _aksi(String aksi, Map<String, dynamic> s) async {
    final id = (s['id'] as num).toInt();
    switch (aksi) {
      case 'fulfill':
        if (!await Ui.confirm(context,
            title: 'Serahkan pesanan?',
            message: 'Stok produk akan dipotong sesuai qty pesanan.')) {
          return;
        }
        try {
          await GeneralApi.fulfillSale(id);
          Ui.toast(context, 'Pesanan diselesaikan, stok dipotong.');
          _muat();
        } catch (e) {
          if (mounted) Ui.toastError(context, e);
        }
      case 'status':
        _formStatus(s);
      case 'hapus':
        if (!await Ui.confirm(context,
            title: 'Hapus penjualan?',
            message: 'Stok akan dikembalikan bila sudah diberikan; kas terkait dihapus.')) {
          return;
        }
        try {
          await GeneralApi.deleteSale(id);
          Ui.toast(context, 'Penjualan dihapus.');
          _muat();
        } catch (e) {
          if (mounted) Ui.toastError(context, e);
        }
    }
  }

  void _formStatus(Map<String, dynamic> s) {
    String bayar = '${s['status_pembayaran'] ?? 'belum_bayar'}';
    String serah = '${s['status_penyerahan'] ?? 'belum_diberikan'}';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16,
              16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Status - ${s['no_faktur'] ?? ''}',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Text('Status Pembayaran',
                  style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.5))),
              RadioGroup<String>(
                groupValue: bayar,
                onChanged: (v) => setSheet(() => bayar = v ?? bayar),
                child: Column(
                  children: [
                    RadioListTile<String>(
                      value: 'belum_bayar',
                      title: const Text('Belum bayar', style: TextStyle(fontSize: 13)),
                      dense: true,
                    ),
                    RadioListTile<String>(
                      value: 'sudah_bayar',
                      title: const Text('Sudah bayar (kas masuk)', style: TextStyle(fontSize: 13)),
                      dense: true,
                    ),
                  ],
                ),
              ),
              Text('Status Penyerahan',
                  style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.5))),
              RadioGroup<String>(
                groupValue: serah,
                onChanged: (v) => setSheet(() => serah = v ?? serah),
                child: Column(
                  children: [
                    RadioListTile<String>(
                      value: 'belum_diberikan',
                      title: const Text('Belum diberikan (stok dikembalikan)', style: TextStyle(fontSize: 13)),
                      dense: true,
                    ),
                    RadioListTile<String>(
                      value: 'sudah_diberikan',
                      title: const Text('Sudah diberikan (stok dipotong)', style: TextStyle(fontSize: 13)),
                      dense: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    try {
                      await GeneralApi.updateSaleStatus((s['id'] as num).toInt(),
                          statusPembayaran: bayar, statusPenyerahan: serah);
                      Ui.toast(context, 'Status diperbarui.');
                      _muat();
                    } catch (e) {
                      if (mounted) Ui.toastError(context, e);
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

  Future<void> _bukaForm() async {
    try {
      Ui.toast(context, 'Memuat data...');
      final data = await GeneralApi.salesCreateData();
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => _SaleFormScreen(data: data, onDone: _muat),
      ));
    } catch (e) {
      if (mounted) Ui.toastError(context, e);
    }
  }
}

/// Form buat penjualan baru: pelanggan, alamat (+link gmaps manual),
/// batch aktif, metode bayar, multi item produk.
class _SaleFormScreen extends StatefulWidget {
  final Map<String, dynamic> data;
  final Future<void> Function() onDone;
  const _SaleFormScreen({required this.data, required this.onDone});

  @override
  State<_SaleFormScreen> createState() => __SaleFormScreenState();
}

class __SaleFormScreenState extends State<_SaleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nama = TextEditingController();
  final _alamat = TextEditingController();
  final _telepon = TextEditingController();
  final _lat = TextEditingController();
  final _lng = TextEditingController();

  List<Map<String, dynamic>> customers = [];
  List<Map<String, dynamic>> products = [];
  List<Map<String, dynamic>> paymentMethods = [];
  List<Map<String, dynamic>> batches = [];

  int? _pelangganId;
  int? _metodeId;
  int? _batchId;
  String _statusBayar = 'belum_bayar';
  String _statusSerah = 'belum_diberikan';
  // produkId -> (qty, harga)
  final Map<int, int> _qty = {};
  final Map<int, double> _harga = {};

  @override
  void initState() {
    super.initState();
    customers = ((widget.data['customers'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    products = ((widget.data['products'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    paymentMethods = ((widget.data['payment_methods'] as List?) ?? [])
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
      t += q * (_harga[id] ?? _hppProduk(id));
    });
    return t;
  }

  double _hppProduk(int id) {
    final p = products.where((e) => e['id'] == id).firstOrNull;
    return (p?['harga_jual'] as num?)?.toDouble() ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final dipilih = _qty.keys.where((id) => (_qty[id] ?? 0) > 0).toList();
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Ui.header(context, 'PO Baru'),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    // Pelanggan pilih atau isi manual
                    DropdownButtonFormField<int>(
                      value: _pelangganId,
                      decoration: const InputDecoration(
                        labelText: 'Pelanggan terdaftar (opsional)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('- Tanpa pelanggan -')),
                        ...customers.map((c) => DropdownMenuItem(
                              value: c['id'] as int,
                              child: Text('${c['kode']} - ${c['nama_pelanggan']}'),
                            )),
                      ],
                      onChanged: (v) => setState(() => _pelangganId = v),
                    ),
                    const SizedBox(height: 12),
                    if (_pelangganId == null) ...[
                      InputField(controller: _nama, label: 'Nama lengkap'),
                    ],
                    InputField(controller: _alamat, label: 'Alamat (opsional)', maxLines: 2),
                    InputField(controller: _telepon, label: 'No. telepon (opsional)', keyboardType: TextInputType.phone),
                    Row(
                      children: [
                        Expanded(
                          child: InputField(
                            controller: _lat,
                            label: 'Latitude',
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: InputField(
                            controller: _lng,
                            label: 'Longitude',
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          ),
                        ),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Tip: koordinat bisa diambil dari link Google Maps (paste di alamat, lalu isi manual).',
                        style: TextStyle(fontSize: 10),
                      ),
                    ),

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
                    const SizedBox(height: 16),

                    const Text('Produk',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Ui.ink)),
                    const SizedBox(height: 6),
                    ...products.map((p) {
                      final id = p['id'] as int;
                      final qty = _qty[id] ?? 0;
                      final stok = (p['stok'] as num?)?.toInt() ?? 0;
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
                                      '${p['nama_produk']}',
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  Text('stok $stok',
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: stok > 0 ? Ui.green : Ui.red)),
                                ],
                              ),
                              Text(
                                'jual ${Ui.rupiah((p['harga_jual'] as num?)?.toDouble() ?? 0)} / hpp ${Ui.rupiah((p['hpp'] as num?)?.toDouble() ?? 0)}',
                                style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.55)),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  _stepperBtn(id, -1, qty),
                                  SizedBox(
                                    width: 44,
                                    child: Text(
                                      '$qty',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                  _stepperBtn(id, 1, qty),
                                  const Spacer(),
                                  if (qty > 0)
                                    SizedBox(
                                      width: 130,
                                      child: TextFormField(
                                        initialValue:
                                            ((_harga[id] ?? _hppProduk(id)) as num).toString(),
                                        keyboardType:
                                            const TextInputType.numberWithOptions(decimal: true),
                                        decoration: const InputDecoration(
                                          labelText: 'Harga satuan',
                                          border: OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                        onChanged: (v) =>
                                            _harga[id] = double.tryParse(v) ?? _hppProduk(id),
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
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _statusChoice('Belum bayar', _statusBayar == 'belum_bayar',
                              (v) => setState(() => _statusBayar = v ? 'belum_bayar' : 'sudah_bayar')),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _statusChoice('Sudah bayar', _statusBayar == 'sudah_bayar',
                              (v) => setState(() => _statusBayar = v ? 'sudah_bayar' : 'belum_bayar')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _statusChoice('Belum diberikan', _statusSerah == 'belum_diberikan',
                              (v) => setState(() => _statusSerah = v ? 'belum_diberikan' : 'sudah_diberikan')),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _statusChoice('Sudah diberikan', _statusSerah == 'sudah_diberikan',
                              (v) => setState(() => _statusSerah = v ? 'sudah_diberikan' : 'belum_diberikan')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _simpan,
                        child: const Text('Simpan Penjualan'),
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

  Widget _stepperBtn(int id, int delta, int qty) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() {
        final baru = (qty + delta).clamp(0, 9999);
        if (baru == 0) {
          _qty.remove(id);
        } else {
          _qty[id] = baru;
          _harga.putIfAbsent(id, () => _hppProduk(id));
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

  Widget _statusChoice(String label, bool aktif, void Function(bool) onPick) {
    return GestureDetector(
      onTap: () => onPick(true),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: aktif ? Ui.primary.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: aktif ? Ui.primary : Colors.black.withValues(alpha: 0.15),
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontWeight: aktif ? FontWeight.w800 : FontWeight.w500,
            color: aktif ? Ui.primary : Colors.black.withValues(alpha: 0.6),
          ),
        ),
      ),
    );
  }

  Future<void> _simpan() async {
    if (!_formKey.currentState!.validate()) return;
    final items = _qty.entries
        .where((e) => e.value > 0)
        .map((e) => {
              'produk_id': e.key,
              'qty': e.value,
              'harga_satuan': _harga[e.key] ?? _hppProduk(e.key),
            })
        .toList();
    if (items.isEmpty) {
      Ui.toast(context, 'Pilih minimal satu produk dengan qty > 0.');
      return;
    }
    try {
      await GeneralApi.storeSale({
        if (_pelangganId != null) 'pelanggan_id': _pelangganId,
        if (_pelangganId == null && _nama.text.isNotEmpty) 'nama_lengkap': _nama.text,
        if (_alamat.text.isNotEmpty) 'alamat': _alamat.text,
        if (_telepon.text.isNotEmpty) 'no_telepon': _telepon.text,
        if (_lat.text.isNotEmpty) 'latitude': double.tryParse(_lat.text),
        if (_lng.text.isNotEmpty) 'longitude': double.tryParse(_lng.text),
        'metode_pembayaran_id': _metodeId,
        if (_batchId != null) 'pre_order_id': _batchId,
        'items': items,
        'status_pembayaran': _statusBayar,
        'status_penyerahan': _statusSerah,
      });
      if (!mounted) return;
      Ui.toast(context, 'Penjualan tersimpan.');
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
