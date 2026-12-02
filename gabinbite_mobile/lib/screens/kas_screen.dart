import 'package:flutter/material.dart';

import '../api/general_api.dart';
import '../widgets/ui.dart';

/// Kas (Ruang Utama > Duit & Dompet > Kas): metrics + transaksi + filter
/// batch + penyesuaian manual (masuk/keluar, sumber dana usaha/pribadi).
class KasScreen extends StatefulWidget {
  const KasScreen({super.key});

  @override
  State<KasScreen> createState() => _KasScreenState();
}

class _KasScreenState extends State<KasScreen> {
  Map<String, dynamic>? _data;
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
        GeneralApi.kas(preOrderId: _filterBatch),
        GeneralApi.preOrders(),
      ]);
      if (!mounted) return;
      setState(() {
        _data = futures[0] as Map<String, dynamic>;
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
            Ui.header(context, 'Kas', actions: [
              IconButton(
                icon: const Icon(Icons.add_circle, color: Ui.primary),
                onPressed: _formPenyesuaian,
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
    final txs = ((d['transactions'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    return RefreshIndicator(
      onRefresh: _muat,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: [
          Row(
            children: [
              Ui.metricCard('Total Masuk', Ui.rupiah(metrics['totalMasuk']),
                  valueColor: Ui.green, icon: Icons.arrow_downward),
              const SizedBox(width: 8),
              Ui.metricCard('Total Keluar', Ui.rupiah(metrics['totalKeluar']),
                  valueColor: Ui.red, icon: Icons.arrow_upward),
              const SizedBox(width: 8),
              Ui.metricCard('Saldo', Ui.rupiah(metrics['saldoSaatIni']),
                  valueColor: Ui.primary, icon: Icons.account_balance_wallet_outlined),
            ],
          ),
          const SizedBox(height: 10),
          if (txs.isEmpty)
            Ui.empty('Belum ada transaksi kas.', icon: Icons.account_balance_wallet_outlined)
          else
            ...txs.map(_kartu),
        ],
      ),
    );
  }

  Widget _kartu(Map<String, dynamic> t) {
    final masuk = (t['masuk'] as num?)?.toDouble() ?? 0;
    final keluar = (t['keluar'] as num?)?.toDouble() ?? 0;
    final sumber = '${t['sumber'] ?? 'lainnya'}';
    final bisaHapus = sumber == 'lainnya';
    final warna = masuk > 0 ? Ui.green : Ui.red;

    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        title: Text(
          '${t['keterangan'] ?? '-'}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Ui.ink),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(
              '${Ui.tanggal(t['tanggal'] as String?)} - sumber: $sumber',
              style: TextStyle(fontSize: 11, color: Colors.black.withValues(alpha: 0.5)),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              masuk > 0 ? '+${Ui.rupiah(masuk)}' : '-${Ui.rupiah(keluar)}',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: warna),
            ),
            if (bisaHapus)
              IconButton(
                icon: Icon(Icons.delete_outline, size: 18, color: Ui.red),
                onPressed: () => _hapus(t),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _hapus(Map<String, dynamic> t) async {
    if (!await Ui.confirm(context,
        title: 'Hapus penyesuaian?',
        message: 'Hanya transaksi sumber "lainnya" yang boleh dihapus dari kas.')) {
      return;
    }
    try {
      await GeneralApi.deleteKas((t['id'] as num).toInt());
      Ui.toast(context, 'Penyesuaian kas dihapus.');
      _muat();
    } catch (e) {
      if (mounted) Ui.toastError(context, e);
    }
  }

  void _formPenyesuaian() {
    final tanggal = TextEditingController(text: Ui.iso(DateTime.now()));
    final nominal = TextEditingController();
    final keterangan = TextEditingController();
    String tipe = 'masuk';
    String sumberDana = 'simpanan_usaha';
    int? mitraId;
    final mitras = ((_data?['mitras'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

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
              const Text('Penyesuaian Kas',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              InputField(controller: tanggal, label: 'Tanggal (YYYY-MM-DD)'),
              Row(
                children: [
                  Expanded(
                    child: _pilihan('Masuk', tipe == 'masuk', (v) => setSheet(() => tipe = v ? 'masuk' : 'keluar')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _pilihan('Keluar', tipe == 'keluar', (v) => setSheet(() => tipe = v ? 'keluar' : 'masuk')),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              InputField(
                controller: nominal,
                label: 'Nominal *',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              InputField(controller: keterangan, label: 'Keterangan *', maxLines: 2),
              const Text('Sumber Dana *',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _pilihan('Simpanan Usaha', sumberDana == 'simpanan_usaha',
                        (v) => setSheet(() => sumberDana = v ? 'simpanan_usaha' : 'pribadi')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _pilihan('Pribadi', sumberDana == 'pribadi',
                        (v) => setSheet(() => sumberDana = v ? 'pribadi' : 'simpanan_usaha')),
                  ),
                ],
              ),
              if (sumberDana == 'pribadi') ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  value: mitraId,
                  decoration: const InputDecoration(
                    labelText: 'Mitra *',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: mitras
                      .map((m) => DropdownMenuItem(
                            value: m['id'] as int,
                            child: Text('${m['kode']} - ${m['nama']}'),
                          ))
                      .toList(),
                  onChanged: (v) => setSheet(() => mitraId = v),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final n = double.tryParse(nominal.text.replaceAll(',', '.')) ?? 0;
                    if (n <= 0 || keterangan.text.isEmpty) {
                      Ui.toastError(context, Exception('Nominal & keterangan wajib diisi.'));
                      return;
                    }
                    if (sumberDana == 'pribadi' && mitraId == null) {
                      Ui.toastError(context, Exception('Pilih mitra untuk dana pribadi.'));
                      return;
                    }
                    try {
                      await GeneralApi.storeKas(
                        tanggal: tanggal.text,
                        tipe: tipe,
                        nominal: n,
                        keterangan: keterangan.text,
                        sumberDana: sumberDana,
                        mitraId: mitraId,
                      );
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      Ui.toast(context, 'Penyesuaian kas tersimpan.');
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

  Widget _pilihan(String label, bool aktif, void Function(bool) onPick) {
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
