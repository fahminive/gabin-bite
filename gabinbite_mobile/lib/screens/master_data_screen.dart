import 'package:flutter/material.dart';

import '../api/general_api.dart';
import '../widgets/ui.dart';

/// Data Dapur: 5 tab master data (bahan baku, produk + resep, pemasok,
/// pelanggan, metode bayar). Stok TIDAK bisa diedit via form (sesuai web) -
/// hanya berubah via pembelian/produksi/koreksi.
class MasterDataScreen extends StatefulWidget {
  const MasterDataScreen({super.key});

  @override
  State<MasterDataScreen> createState() => _MasterDataScreenState();
}

class _MasterDataScreenState extends State<MasterDataScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Ui.header(context, 'Data Dapur'),
            TabBar(
              onTap: (i) => setState(() => _tab = i),
              labelColor: Ui.primary,
              unselectedLabelColor: Colors.black.withValues(alpha: 0.5),
              indicatorColor: Ui.primary,
              isScrollable: true,
              labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              tabs: const [
                Tab(text: 'Bahan Baku'),
                Tab(text: 'Produk'),
                Tab(text: 'Pemasok'),
                Tab(text: 'Pelanggan'),
                Tab(text: 'Metode Bayar'),
              ],
            ),
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: const [
                  _MaterialsTab(),
                  _ProductsTab(),
                  _SuppliersTab(),
                  _CustomersTab(),
                  _PaymentMethodsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ===== TAB BAHAN BAKU =====
class _MaterialsTab extends StatefulWidget {
  const _MaterialsTab();

  @override
  State<_MaterialsTab> createState() => __MaterialsTabState();
}

class __MaterialsTabState extends State<_MaterialsTab> {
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
      final rows = await GeneralApi.materials();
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
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Ui.errorState(_error!, _muat);
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_material',
        onPressed: () => _form(null),
        icon: const Icon(Icons.add),
        label: const Text('Bahan'),
        backgroundColor: Ui.primary,
      ),
      body: RefreshIndicator(
        onRefresh: _muat,
        child: _items.isEmpty
            ? ListView(children: [SizedBox(height: MediaQuery.of(context).size.height * 0.4), Ui.empty('Belum ada bahan baku.')])
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 80),
                itemCount: _items.length,
                itemBuilder: (ctx, i) {
                  final b = _items[i];
                  final stok = (b['stok'] as num?)?.toDouble() ?? 0;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      title: Text(
                        '${b['nama_bahan']}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Ui.ink),
                      ),
                      subtitle: Text(
                        '${b['kode']} - stok ${Ui.qty(stok)} ${b['satuan'] ?? ''} - ${Ui.rupiah((b['harga_satuan'] as num?)?.toDouble() ?? 0)}',
                        style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.55)),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                Ui.qty(stok),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: stok <= 10 ? Ui.red : Ui.green,
                                ),
                              ),
                              Text('${b['satuan'] ?? ''}', style: TextStyle(fontSize: 9, color: Colors.black.withValues(alpha: 0.4))),
                            ],
                          ),
                          PopupMenuButton<String>(
                            onSelected: (v) => _aksi(v, b),
                            itemBuilder: (ctx) => const [
                              PopupMenuItem(value: 'edit', child: Text('Edit')),
                              PopupMenuItem(value: 'hapus', child: Text('Hapus')),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<void> _aksi(String aksi, Map<String, dynamic> b) async {
    if (aksi == 'edit') {
      _form(b);
    } else {
      if (!await Ui.confirm(context, title: 'Hapus bahan?', message: 'Bahan akan dihapus dari master data.')) return;
      try {
        await GeneralApi.deleteMaterial((b['id'] as num).toInt());
        Ui.toast(context, 'Bahan dihapus.');
        _muat();
      } catch (e) {
        if (mounted) Ui.toastError(context, e);
      }
    }
  }

  void _form(Map<String, dynamic>? existing) {
    final nama = TextEditingController(text: '${existing?['nama_bahan'] ?? ''}');
    final satuan = TextEditingController(text: '${existing?['satuan'] ?? ''}');
    final netto = TextEditingController(text: existing == null ? '' : '${existing['netto_pcs'] ?? ''}');
    final harga = TextEditingController(
      text: existing == null ? '' : '${(existing['harga_satuan'] as num?)?.toDouble() ?? 0}',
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
            Text(existing == null ? 'Tambah Bahan Baku' : 'Edit Bahan Baku',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            if (existing == null)
              const Text('Kode auto BB-####', style: TextStyle(fontSize: 11))
            else
              Text('Kode: ${existing['kode']} - stok hanya berubah via pembelian/koreksi/produksi',
                  style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.5))),
            const SizedBox(height: 12),
            InputField(controller: nama, label: 'Nama bahan *'),
            InputField(controller: satuan, label: 'Satuan * (gr/ml/pcs)'),
            InputField(
              controller: netto,
              label: 'Netto per pcs (opsional)',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
            InputField(
              controller: harga,
              label: 'Harga satuan *',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  if (nama.text.length < 3 || satuan.text.isEmpty) {
                    Ui.toastError(ctx, Exception('Nama min. 3 huruf & satuan wajib.'));
                    return;
                  }
                  final h = double.tryParse(harga.text.replaceAll(',', '.')) ?? 0;
                  if (h <= 0) {
                    Ui.toastError(ctx, Exception('Harga satuan wajib > 0.'));
                    return;
                  }
                  final body = {
                    'nama_bahan': nama.text,
                    'satuan': satuan.text,
                    'harga_satuan': h,
                    if (netto.text.isNotEmpty) 'netto_pcs': double.tryParse(netto.text.replaceAll(',', '.')),
                  };
                  try {
                    if (existing == null) {
                      await GeneralApi.storeMaterial(body);
                    } else {
                      await GeneralApi.updateMaterial((existing['id'] as num).toInt(), body);
                    }
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    Ui.toast(context, 'Bahan baku tersimpan.');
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

/// ===== TAB PRODUK (dgn resep & HPP) =====
class _ProductsTab extends StatefulWidget {
  const _ProductsTab();

  @override
  State<_ProductsTab> createState() => __ProductsTabState();
}

class __ProductsTabState extends State<_ProductsTab> {
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _materials = [];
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
      final rows = await GeneralApi.products();
      final mats = await GeneralApi.materials();
      if (!mounted) return;
      setState(() {
        _items = rows;
        _materials = mats;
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
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_product',
        onPressed: () => _form(null),
        icon: const Icon(Icons.add),
        label: const Text('Produk'),
        backgroundColor: Ui.primary,
      ),
      body: RefreshIndicator(
        onRefresh: _muat,
        child: _items.isEmpty
            ? ListView(children: [SizedBox(height: MediaQuery.of(context).size.height * 0.4), Ui.empty('Belum ada produk.')])
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 80),
                itemCount: _items.length,
                itemBuilder: (ctx, i) {
                  final p = _items[i];
                  final recipe = ((p['recipe'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
                  final hpp = (p['hpp'] as num?)?.toDouble() ?? 0;
                  final harga = (p['harga_jual'] as num?)?.toDouble() ?? 0;
                  final margin = harga > 0 ? ((harga - hpp) / harga * 100) : 0.0;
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
                                  '${p['nama_produk']}',
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Ui.ink),
                                ),
                              ),
                              Ui.chip('${p['stok']} stok', ((p['stok'] as num?)?.toInt() ?? 0) > 0 ? Ui.green : Ui.red),
                            ],
                          ),
                          Text(
                            '${p['kode']} - terjual ${p['terjual_seumur_hidup']} - belum diserahkan ${p['belum_diserahkan']}',
                            style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.55)),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('HPP (auto)', style: TextStyle(fontSize: 9, color: Colors.black.withValues(alpha: 0.45))),
                                    Text(Ui.rupiah(hpp), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Harga jual', style: TextStyle(fontSize: 9, color: Colors.black.withValues(alpha: 0.45))),
                                    Text(Ui.rupiah(harga), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Ui.primary)),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Margin', style: TextStyle(fontSize: 9, color: Colors.black.withValues(alpha: 0.45))),
                                    Text(
                                      '${margin.toStringAsFixed(0)}%',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: margin >= 0 ? Ui.green : Ui.red,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (recipe.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: recipe
                                  .map((r) => Ui.chip(
                                        '${r['nama_bahan'] ?? '?'}: ${Ui.qty(r['qty'])}${r['satuan'] ?? ''}',
                                        Colors.blueGrey,
                                      ))
                                  .toList(),
                            ),
                          ],
                          Align(
                            alignment: Alignment.centerRight,
                            child: PopupMenuButton<String>(
                              onSelected: (v) => _aksi(v, p),
                              itemBuilder: (ctx) => const [
                                PopupMenuItem(value: 'edit', child: Text('Edit')),
                                PopupMenuItem(value: 'hapus', child: Text('Hapus')),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<void> _aksi(String aksi, Map<String, dynamic> p) async {
    if (aksi == 'edit') {
      _form(p);
    } else {
      if (!await Ui.confirm(context, title: 'Hapus produk?', message: 'Produk dan resepnya akan dihapus.')) return;
      try {
        await GeneralApi.deleteProduct((p['id'] as num).toInt());
        Ui.toast(context, 'Produk dihapus.');
        _muat();
      } catch (e) {
        if (mounted) Ui.toastError(context, e);
      }
    }
  }

  void _form(Map<String, dynamic>? existing) {
    final nama = TextEditingController(text: '${existing?['nama_produk'] ?? ''}');
    final satuan = TextEditingController(text: '${existing?['satuan'] ?? ''}');
    final harga = TextEditingController(
      text: existing == null ? '' : '${(existing['harga_jual'] as num?)?.toDouble() ?? 0}',
    );
    // recipe: list of (bahan_baku_id, qty)
    final List<Map<String, dynamic>> recipe = existing == null
        ? []
        : ((existing['recipe'] as List?) ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .map((r) => {'bahan_baku_id': r['bahan_baku_id'], 'qty': r['qty']})
            .toList();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          double hppPreview() {
            var hpp = 0.0;
            for (final r in recipe) {
              final b = _materials.where((m) => m['id'] == r['bahan_baku_id']).firstOrNull;
              hpp += ((b?['harga_satuan'] as num?)?.toDouble() ?? 0) * ((r['qty'] as num?)?.toDouble() ?? 0);
            }
            return hpp;
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(existing == null ? 'Tambah Produk' : 'Edit Produk',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  const Text('HPP dihitung otomatis dari resep (harga bahan x qty).',
                      style: TextStyle(fontSize: 11)),
                  const SizedBox(height: 12),
                  InputField(controller: nama, label: 'Nama produk *'),
                  InputField(controller: satuan, label: 'Satuan (pcs)'),
                  InputField(
                    controller: harga,
                    label: 'Harga jual *',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text('Resep', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      Text('HPP: ${Ui.rupiah(hppPreview())}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Ui.primary)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ...recipe.indexed.map((entry) {
                    final (i, r) = entry;
                    final bahan = _materials.where((m) => m['id'] == r['bahan_baku_id']).firstOrNull;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<int>(
                              value: r['bahan_baku_id'] as int?,
                              decoration: const InputDecoration(labelText: 'Bahan', border: OutlineInputBorder(), isDense: true),
                              items: _materials
                                  .map((m) => DropdownMenuItem(
                                        value: m['id'] as int,
                                        child: Text('${m['nama_bahan']}', overflow: TextOverflow.ellipsis),
                                      ))
                                  .toList(),
                              onChanged: (v) => setSheet(() => r['bahan_baku_id'] = v),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: TextFormField(
                              initialValue: '${r['qty'] ?? ''}',
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: InputDecoration(
                                labelText: 'Qty ${bahan?['satuan'] ?? ''}',
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                              onChanged: (v) =>
                                  r['qty'] = double.tryParse(v.replaceAll(',', '.')) ?? 0,
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.close, size: 18, color: Ui.red),
                            onPressed: () => setSheet(() => recipe.removeAt(i)),
                          ),
                        ],
                      ),
                    );
                  }),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => setSheet(() => recipe.add({'bahan_baku_id': null, 'qty': 0})),
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Tambah bahan'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () async {
                        if (nama.text.length < 3) {
                          Ui.toastError(ctx, Exception('Nama produk min. 3 huruf.'));
                          return;
                        }
                        final h = double.tryParse(harga.text.replaceAll(',', '.')) ?? -1;
                        if (h < 0) {
                          Ui.toastError(ctx, Exception('Harga jual tidak valid.'));
                          return;
                        }
                        final validRecipe = recipe
                            .where((r) => r['bahan_baku_id'] != null && (r['qty'] as num) > 0)
                            .map((r) => {'bahan_baku_id': r['bahan_baku_id'], 'qty': r['qty']})
                            .toList();
                        if (validRecipe.isEmpty) {
                          Ui.toastError(ctx, Exception('Resep minimal 1 bahan dgn qty > 0.'));
                          return;
                        }
                        final body = {
                          'nama_produk': nama.text,
                          'harga_jual': h,
                          if (satuan.text.isNotEmpty) 'satuan': satuan.text,
                          'recipe': validRecipe,
                        };
                        try {
                          if (existing == null) {
                            await GeneralApi.storeProduct(body);
                          } else {
                            await GeneralApi.updateProduct((existing['id'] as num).toInt(), body);
                          }
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx);
                          Ui.toast(context, 'Produk tersimpan (HPP auto).');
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
        },
      ),
    );
  }
}

/// ===== TAB PEMASOK =====
class _SuppliersTab extends StatefulWidget {
  const _SuppliersTab();

  @override
  State<_SuppliersTab> createState() => __SuppliersTabState();
}

class __SuppliersTabState extends State<_SuppliersTab> {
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
      final rows = await GeneralApi.suppliers();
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
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Ui.errorState(_error!, _muat);
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_supplier',
        onPressed: () => _form(null),
        icon: const Icon(Icons.add),
        label: const Text('Pemasok'),
        backgroundColor: Ui.primary,
      ),
      body: RefreshIndicator(
        onRefresh: _muat,
        child: _items.isEmpty
            ? ListView(children: [SizedBox(height: MediaQuery.of(context).size.height * 0.4), Ui.empty('Belum ada pemasok.')])
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 80),
                itemCount: _items.length,
                itemBuilder: (ctx, i) {
                  final s = _items[i];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      title: Text('${s['nama_pemasok']}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Ui.ink)),
                      subtitle: Text(
                        '${s['kode']}${s['no_telepon'] != null ? ' - ${s['no_telepon']}' : ''}${s['alamat'] != null ? ' - ${s['alamat']}' : ''}',
                        style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.55)),
                        maxLines: 2,
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) => _aksi(v, s),
                        itemBuilder: (ctx) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(value: 'hapus', child: Text('Hapus')),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<void> _aksi(String aksi, Map<String, dynamic> s) async {
    if (aksi == 'edit') {
      _form(s);
    } else {
      if (!await Ui.confirm(context, title: 'Hapus pemasok?', message: 'Pemasok akan dihapus.')) return;
      try {
        await GeneralApi.deleteSupplier((s['id'] as num).toInt());
        Ui.toast(context, 'Pemasok dihapus.');
        _muat();
      } catch (e) {
        if (mounted) Ui.toastError(context, e);
      }
    }
  }

  void _form(Map<String, dynamic>? existing) {
    final nama = TextEditingController(text: '${existing?['nama_pemasok'] ?? ''}');
    final telepon = TextEditingController(text: '${existing?['no_telepon'] ?? ''}');
    final alamat = TextEditingController(text: '${existing?['alamat'] ?? ''}');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(existing == null ? 'Tambah Pemasok' : 'Edit Pemasok',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            InputField(controller: nama, label: 'Nama pemasok *'),
            InputField(controller: telepon, label: 'No. telepon', keyboardType: TextInputType.phone),
            InputField(controller: alamat, label: 'Alamat', maxLines: 2),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  if (nama.text.length < 3) {
                    Ui.toastError(ctx, Exception('Nama pemasok min. 3 huruf.'));
                    return;
                  }
                  final body = {
                    'nama_pemasok': nama.text,
                    if (telepon.text.isNotEmpty) 'no_telepon': telepon.text,
                    if (alamat.text.isNotEmpty) 'alamat': alamat.text,
                  };
                  try {
                    if (existing == null) {
                      await GeneralApi.storeSupplier(body);
                    } else {
                      await GeneralApi.updateSupplier((existing['id'] as num).toInt(), body);
                    }
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    Ui.toast(context, 'Pemasok tersimpan.');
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

/// ===== TAB PELANGGAN =====
class _CustomersTab extends StatefulWidget {
  const _CustomersTab();

  @override
  State<_CustomersTab> createState() => __CustomersTabState();
}

class __CustomersTabState extends State<_CustomersTab> {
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
      final rows = await GeneralApi.customers();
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
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Ui.errorState(_error!, _muat);
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_customer',
        onPressed: () => _form(null),
        icon: const Icon(Icons.add),
        label: const Text('Pelanggan'),
        backgroundColor: Ui.primary,
      ),
      body: RefreshIndicator(
        onRefresh: _muat,
        child: _items.isEmpty
            ? ListView(children: [SizedBox(height: MediaQuery.of(context).size.height * 0.4), Ui.empty('Belum ada pelanggan.')])
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 80),
                itemCount: _items.length,
                itemBuilder: (ctx, i) {
                  final c = _items[i];
                  final penjualans = (c['penjualans'] as List?) ?? [];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      title: Text('${c['nama_pelanggan']}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Ui.ink)),
                      subtitle: Text(
                        '${c['kode']} - ${penjualans.length} pesanan',
                        style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.55)),
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) => _aksi(v, c),
                        itemBuilder: (ctx) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(value: 'hapus', child: Text('Hapus')),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<void> _aksi(String aksi, Map<String, dynamic> c) async {
    if (aksi == 'edit') {
      _form(c);
    } else {
      if (!await Ui.confirm(context, title: 'Hapus pelanggan?', message: 'Pelanggan akan dihapus.')) return;
      try {
        await GeneralApi.deleteCustomer((c['id'] as num).toInt());
        Ui.toast(context, 'Pelanggan dihapus.');
        _muat();
      } catch (e) {
        if (mounted) Ui.toastError(context, e);
      }
    }
  }

  void _form(Map<String, dynamic>? existing) {
    final nama = TextEditingController(text: '${existing?['nama_pelanggan'] ?? ''}');
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(existing == null ? 'Tambah Pelanggan' : 'Edit Pelanggan',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            InputField(controller: nama, label: 'Nama pelanggan *'),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  if (nama.text.isEmpty) {
                    Ui.toastError(ctx, Exception('Nama pelanggan wajib diisi.'));
                    return;
                  }
                  try {
                    if (existing == null) {
                      await GeneralApi.storeCustomer(nama.text);
                    } else {
                      await GeneralApi.updateCustomer((existing['id'] as num).toInt(), nama.text);
                    }
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    Ui.toast(context, 'Pelanggan tersimpan.');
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

/// ===== TAB METODE BAYAR =====
class _PaymentMethodsTab extends StatefulWidget {
  const _PaymentMethodsTab();

  @override
  State<_PaymentMethodsTab> createState() => __PaymentMethodsTabState();
}

class __PaymentMethodsTabState extends State<_PaymentMethodsTab> {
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
      final rows = await GeneralApi.paymentMethods();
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
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Ui.errorState(_error!, _muat);
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_payment',
        onPressed: () => _form(null),
        icon: const Icon(Icons.add),
        label: const Text('Metode'),
        backgroundColor: Ui.primary,
      ),
      body: RefreshIndicator(
        onRefresh: _muat,
        child: _items.isEmpty
            ? ListView(children: [SizedBox(height: MediaQuery.of(context).size.height * 0.4), Ui.empty('Belum ada metode bayar.')])
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 80),
                itemCount: _items.length,
                itemBuilder: (ctx, i) {
                  final m = _items[i];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      title: Text('${m['nama_metode']}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Ui.ink)),
                      subtitle: Text('${m['kode']}',
                          style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.55))),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) => _aksi(v, m),
                        itemBuilder: (ctx) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(value: 'hapus', child: Text('Hapus')),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<void> _aksi(String aksi, Map<String, dynamic> m) async {
    if (aksi == 'edit') {
      _form(m);
    } else {
      if (!await Ui.confirm(context, title: 'Hapus metode?', message: 'Metode bayar akan dihapus.')) return;
      try {
        await GeneralApi.deletePaymentMethod((m['id'] as num).toInt());
        Ui.toast(context, 'Metode bayar dihapus.');
        _muat();
      } catch (e) {
        if (mounted) Ui.toastError(context, e);
      }
    }
  }

  void _form(Map<String, dynamic>? existing) {
    final nama = TextEditingController(text: '${existing?['nama_metode'] ?? ''}');
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(existing == null ? 'Tambah Metode Bayar' : 'Edit Metode Bayar',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            InputField(controller: nama, label: 'Nama metode *'),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  if (nama.text.length < 3) {
                    Ui.toastError(ctx, Exception('Nama metode min. 3 huruf.'));
                    return;
                  }
                  try {
                    if (existing == null) {
                      await GeneralApi.storePaymentMethod(nama.text);
                    } else {
                      await GeneralApi.updatePaymentMethod((existing['id'] as num).toInt(), nama.text);
                    }
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    Ui.toast(context, 'Metode bayar tersimpan.');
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

extension _First<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
