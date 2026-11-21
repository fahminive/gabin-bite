import 'package:flutter/material.dart';

import '../api/api_client.dart';
import '../api/produksi_api.dart';
import '../models/models.dart';

/// Kebutuhan produksi per batch + kartu qty besar ala web (Production/Create).
class ProduksiScreen extends StatefulWidget {
  const ProduksiScreen({super.key});

  @override
  State<ProduksiScreen> createState() => _ProduksiScreenState();
}

class _ProduksiScreenState extends State<ProduksiScreen> {
  List<Batch> _batches = [];
  Batch? _batchPilih;
  List<ProductionNeed> _needs = [];
  bool _loading = true;
  String? _error;
  // Produsksi berjalan: produkId -> qty input
  final Map<int, int> _qtyInput = {};

  @override
  void initState() {
    super.initState();
    _muat();
  }

  Future<void> _muat() async {
    setState(() => _loading = true);
    try {
      final result = await ProduksiApi.needs(
        batchId: _batchPilih?.id,
      );
      if (!mounted) return;
      setState(() {
        _batchPilih = result.batch;
        _needs = result.needs;
        _qtyInput.clear();
        for (final n in result.needs) {
          _qtyInput[n.produkId] = n.perluProduksi;
        }
        _loading = false;
      });
      // Muat daftar batch utk dropdown (sekali)
      if (_batches.isEmpty) {
        final batches = await DeliveryBatchesHelper.muatBatches();
        if (mounted) setState(() => _batches = batches);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiClient.errorMessage(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                const Text(
                  'Kebutuhan Produksi',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF23150F),
                  ),
                ),
                const Spacer(),
                if (_batches.isNotEmpty)
                  DropdownButton<int>(
                    value: _batchPilih?.id,
                    underline: const SizedBox.shrink(),
                    items: _batches
                        .map((b) => DropdownMenuItem(
                              value: b.id,
                              child: Text(b.kode, style: const TextStyle(fontSize: 13)),
                            ))
                        .toList(),
                    onChanged: (id) {
                      final b = _batches.where((x) => x.id == id).firstOrNull;
                      if (b != null) {
                        setState(() => _batchPilih = b);
                        _muat();
                      }
                    },
                  ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 8),
                            FilledButton(onPressed: _muat, child: const Text('Coba lagi')),
                          ],
                        ),
                      )
                    : _needs.isEmpty
                        ? const Center(child: Text('Tidak ada kebutuhan produksi.'))
                        : RefreshIndicator(
                            onRefresh: _muat,
                            child: ListView.builder(
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                              itemCount: _needs.length,
                              itemBuilder: (ctx, i) {
                                final n = _needs[i];
                                final cukup = n.perluProduksi == 0;
                                final qty = _qtyInput[n.produkId] ?? n.perluProduksi;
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
                                                n.namaProduk,
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF23150F),
                                                ),
                                              ),
                                            ),
                                            // Badge stok cukup
                                            if (cukup)
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                    horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: Colors.green.shade50,
                                                  borderRadius: BorderRadius.circular(20),
                                                ),
                                                child: Text(
                                                  'stok cukup',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w700,
                                                    color: Colors.green.shade700,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${n.jumlahPesanan} pesanan - dipesan ${n.totalPcs} ${n.satuan} - stok ${n.stokJadi}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.black.withValues(alpha: 0.55),
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            // Qty besar ala web
                                            Text(
                                              '$qty',
                                              style: TextStyle(
                                                fontSize: 34,
                                                fontWeight: FontWeight.w900,
                                                color: cukup
                                                    ? Colors.green.shade600
                                                    : const Color(0xFF7C3AED),
                                                height: 1,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Padding(
                                              padding: const EdgeInsets.only(top: 12),
                                              child: Text(
                                                '/ ${n.perluProduksi} ${n.satuan}',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.black.withValues(alpha: 0.5),
                                                ),
                                              ),
                                            ),
                                            const Spacer(),
                                            if (!cukup) ...[
                                              _qtyBtn(n.produkId, -1, qty),
                                              const SizedBox(width: 6),
                                              _qtyBtn(n.produkId, 1, qty),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _qtyBtn(int produkId, int delta, int qty) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        setState(() {
          final baru = (qty + delta).clamp(0, 9999);
          _qtyInput[produkId] = baru;
        });
      },
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFF7C3AED).withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(delta > 0 ? Icons.add : Icons.remove,
            size: 18, color: const Color(0xFF7C3AED)),
      ),
    );
  }
}

/// Helper: muat daftar batch via delivery endpoint (dipakai dropdown).
class DeliveryBatchesHelper {
  static Future<List<Batch>> muatBatches() async {
    final res = await ApiClient.instance.dio.get('/api/v1/delivery-route/batches');
    final list = (res.data['batches'] as List?) ?? [];
    return list.map((j) => Batch.fromJson(Map<String, dynamic>.from(j as Map))).toList();
  }
}

extension _First<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
