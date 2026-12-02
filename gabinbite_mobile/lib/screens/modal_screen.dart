import 'package:flutter/material.dart';

import '../api/general_api.dart';
import '../widgets/ui.dart';

/// Modal (inject modal usaha): metrics + CRUD sederhana.
class ModalScreen extends StatefulWidget {
  const ModalScreen({super.key});

  @override
  State<ModalScreen> createState() => _ModalScreenState();
}

class _ModalScreenState extends State<ModalScreen> {
  Map<String, dynamic>? _data;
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
      final d = await GeneralApi.modals();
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
            Ui.header(context, 'Modal', actions: [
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
                      : _buildList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList() {
    final d = _data!;
    final metrics = Map<String, dynamic>.from(d['metrics'] as Map);
    final modals = ((d['modals'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    return RefreshIndicator(
      onRefresh: _muat,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          Row(
            children: [
              Ui.metricCard('Total Modal', Ui.rupiah(metrics['totalModalMasuk']),
                  valueColor: Ui.primary),
              const SizedBox(width: 8),
              Ui.metricCard('Tunai', Ui.rupiah(metrics['modalTunai']), valueColor: Ui.green),
              const SizedBox(width: 8),
              Ui.metricCard('Non-Tunai', Ui.rupiah(metrics['modalNonTunai'])),
            ],
          ),
          const SizedBox(height: 10),
          if (modals.isEmpty)
            Ui.empty('Belum ada modal.', icon: Icons.savings_outlined)
          else
            ...modals.map((m) {
              final tipe = '${m['tipe'] ?? 'Uang Tunai'}';
              return Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  title: Text(
                    Ui.rupiah((m['nominal'] as num?)?.toDouble() ?? 0),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Ui.primary),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if ((m['keterangan'] as String?)?.isNotEmpty == true)
                        Text('${m['keterangan']}', style: const TextStyle(fontSize: 12)),
                      const SizedBox(height: 2),
                      Ui.chip(tipe, tipe == 'Uang Tunai' ? Ui.green : Colors.blue),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () => _form(m),
                      ),
                      IconButton(
                        icon: Icon(Icons.delete_outline, size: 18, color: Ui.red),
                        onPressed: () => _hapus(m),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  void _form(Map<String, dynamic>? existing) {
    final nominal = TextEditingController(
      text: existing == null ? '' : '${(existing['nominal'] as num?)?.toDouble() ?? 0}',
    );
    final keterangan = TextEditingController(text: '${existing?['keterangan'] ?? ''}');
    String tipe = '${existing?['tipe'] ?? 'Uang Tunai'}';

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
              Text(existing == null ? 'Tambah Modal' : 'Edit Modal',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              InputField(
                controller: nominal,
                label: 'Nominal *',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const Text('Tipe *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _pilihan(ctx, 'Uang Tunai', tipe == 'Uang Tunai',
                        (v) => setSheet(() => tipe = v ? 'Uang Tunai' : 'Lainnya')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _pilihan(ctx, 'Lainnya', tipe == 'Lainnya',
                        (v) => setSheet(() => tipe = v ? 'Lainnya' : 'Uang Tunai')),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              InputField(controller: keterangan, label: 'Keterangan', maxLines: 2),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final n = double.tryParse(nominal.text.replaceAll(',', '.')) ?? -1;
                    if (n < 0) {
                      Ui.toastError(ctx, Exception('Nominal tidak valid.'));
                      return;
                    }
                    try {
                      if (existing == null) {
                        await GeneralApi.storeModal(
                            nominal: n, tipe: tipe, keterangan: keterangan.text.isEmpty ? null : keterangan.text);
                      } else {
                        await GeneralApi.updateModal(
                          (existing['id'] as num).toInt(),
                          nominal: n,
                          tipe: tipe,
                          keterangan: keterangan.text.isEmpty ? null : keterangan.text,
                        );
                      }
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      Ui.toast(context, 'Modal tersimpan.');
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

  Future<void> _hapus(Map<String, dynamic> m) async {
    if (!await Ui.confirm(context, title: 'Hapus modal?', message: 'Data modal akan dihapus permanen.')) {
      return;
    }
    try {
      await GeneralApi.deleteModal((m['id'] as num).toInt());
      Ui.toast(context, 'Modal dihapus.');
      _muat();
    } catch (e) {
      if (mounted) Ui.toastError(context, e);
    }
  }

  Widget _pilihan(BuildContext ctx, String label, bool aktif, void Function(bool) onPick) {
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
}
