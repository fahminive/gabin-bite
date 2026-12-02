<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\BahanBaku;
use App\Models\KoreksiStok;
use App\Models\MetodePembayaran;
use App\Models\Mitra;
use App\Models\Modal;
use App\Models\Pelanggan;
use App\Models\Pemasok;
use App\Models\PreOrder;
use App\Models\Produk;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Master data + transaksi ringkas utk mobile (logic = controller web):
 * - BahanBaku/Produk: kode auto BB-/PRD-####, stok tidak diedit via form
 *   (hanya via pembelian/koreksi/produksi), HPP produk selalu dihitung
 *   ulang dari resep (Σ harga_satuan_bahan × qty).
 * - PreOrder: kode PO-B{id}, status buka/tutup/selesai, hapus ditolak
 *   bila masih ada transaksi.
 * - Kas: saldo = masuk - keluar (boleh minus); penyesuaian sumber
 *   'lainnya' saja yang boleh dihapus.
 * - Modal: total/tunai/non-tunai.
 * - KoreksiStok: masuk/keluar stok produk, revert saat hapus.
 */
class MasterDataApiController extends Controller
{
    // ===== Bahan Baku =====

    public function materials(Request $request): JsonResponse
    {
        if ($request->isMethod('post')) {
            return $this->storeMaterial($request);
        }

        return response()->json(['materials' => BahanBaku::orderBy('kode')->get()]);
    }

    private function storeMaterial(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'kode' => 'nullable|string|max:20|unique:bahan_bakus,kode',
            'nama_bahan' => 'required|string|min:3|max:100',
            'stok' => 'nullable|numeric|min:0',
            'satuan' => 'required|string|max:20',
            'netto_pcs' => 'nullable|numeric|min:0',
            'harga_satuan' => 'required|numeric|min:1',
        ]);

        if (empty($validated['kode'])) {
            $last = BahanBaku::orderBy('id', 'desc')->first();
            $nextId = $last ? $last->id + 1 : 1;
            $validated['kode'] = 'BB-'.str_pad((string) $nextId, 4, '0', STR_PAD_LEFT);
        }
        $validated['stok'] = $validated['stok'] ?? 0;

        $id = DB::table('bahan_bakus')->insertGetId([
            ...$validated,
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        return response()->json(['ok' => true, 'id' => $id, 'kode' => $validated['kode']], 201);
    }

    public function updateMaterial(Request $request, BahanBaku $material): JsonResponse
    {
        $validated = $request->validate([
            'nama_bahan' => 'required|string|min:3|max:100',
            'satuan' => 'required|string|max:20',
            'netto_pcs' => 'nullable|numeric|min:0',
            'harga_satuan' => 'required|numeric|min:1',
        ]);
        // stok TIDAK boleh diubah dari edit (hanya via pembelian/koreksi)
        $material->update($validated);

        return response()->json(['ok' => true]);
    }

    public function destroyMaterial(BahanBaku $material): JsonResponse
    {
        $material->delete();

        return response()->json(['ok' => true]);
    }

    // ===== Produk =====

    public function products(Request $request): JsonResponse
    {
        if ($request->isMethod('post')) {
            return $this->storeProduct($request);
        }

        $produks = Produk::with('reseps.bahanBaku')->orderBy('kode')->get();

        // Terjual seumur hidup & belum diserahan (basis serah terima utk terjual)
        $terjual = DB::table('detail_penjualans as dp')
            ->join('penjualans as pj', 'pj.id', '=', 'dp.penjualan_id')
            ->whereRaw("(pj.tanggal_diberikan IS NOT NULL OR pj.status_penyerahan = 'sudah_diberikan')")
            ->groupBy('dp.produk_id')
            ->selectRaw('dp.produk_id, SUM(dp.qty) as terjual')
            ->pluck('terjual', 'produk_id');
        $belum = DB::table('detail_penjualans as dp')
            ->join('penjualans as pj', 'pj.id', '=', 'dp.penjualan_id')
            ->where('pj.status_penyerahan', 'belum_diberikan')
            ->groupBy('dp.produk_id')
            ->selectRaw('dp.produk_id, SUM(dp.qty) as belum')
            ->pluck('belum', 'produk_id');

        $data = $produks->map(fn ($p) => [
            'id' => $p->id,
            'kode' => $p->kode,
            'nama_produk' => $p->nama_produk,
            'satuan' => $p->satuan,
            'stok' => (int) $p->stok,
            'hpp' => (float) $p->hpp,
            'harga_jual' => (float) $p->harga_jual,
            'terjual_seumur_hidup' => (int) ($terjual[$p->id] ?? 0),
            'belum_diserahkan' => (int) ($belum[$p->id] ?? 0),
            'recipe' => $p->reseps->map(fn ($r) => [
                'bahan_baku_id' => $r->bahan_baku_id,
                'nama_bahan' => $r->bahanBaku?->nama_bahan,
                'satuan' => $r->bahanBaku?->satuan,
                'qty' => (float) $r->qty,
            ]),
        ]);

        return response()->json(['products' => $data]);
    }

    private function storeProduct(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'kode' => 'nullable|string|max:20|unique:produks,kode',
            'nama_produk' => 'required|string|min:3|max:100',
            'stok' => 'nullable|numeric|min:0',
            'satuan' => 'nullable|string|max:20',
            'harga_jual' => 'required|numeric|min:0',
            'recipe' => 'required|array|min:1',
            'recipe.*.bahan_baku_id' => 'required|exists:bahan_bakus,id',
            'recipe.*.qty' => 'required|numeric|min:0.001',
        ]);

        if (empty($validated['kode'])) {
            $last = Produk::orderBy('id', 'desc')->first();
            $nextId = $last ? $last->id + 1 : 1;
            $validated['kode'] = 'PRD-'.str_pad((string) $nextId, 4, '0', STR_PAD_LEFT);
        }
        $validated['stok'] = $validated['stok'] ?? 0;

        $id = DB::transaction(function () use ($validated) {
            // HPP selalu dihitung ulang dari resep (input user diabaikan)
            $hpp = 0.0;
            foreach ($validated['recipe'] as $r) {
                $bahan = DB::table('bahan_bakus')->find($r['bahan_baku_id']);
                $hpp += (float) ($bahan?->harga_satuan ?? 0) * (float) $r['qty'];
            }

            $now = now();
            $id = DB::table('produks')->insertGetId([
                'kode' => $validated['kode'],
                'nama_produk' => $validated['nama_produk'],
                'stok' => $validated['stok'],
                'satuan' => $validated['satuan'] ?? null,
                'hpp' => round($hpp, 2),
                'harga_jual' => $validated['harga_jual'],
                'created_at' => $now,
                'updated_at' => $now,
            ]);

            foreach ($validated['recipe'] as $r) {
                DB::table('reseps')->insert([
                    'produk_id' => $id,
                    'bahan_baku_id' => $r['bahan_baku_id'],
                    'qty' => $r['qty'],
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
            }

            return $id;
        });

        return response()->json(['ok' => true, 'id' => $id, 'kode' => $validated['kode']], 201);
    }

    public function updateProduct(Request $request, Produk $product): JsonResponse
    {
        $validated = $request->validate([
            'nama_produk' => 'required|string|min:3|max:100',
            'satuan' => 'nullable|string|max:20',
            'harga_jual' => 'required|numeric|min:0',
            'recipe' => 'required|array|min:1',
            'recipe.*.bahan_baku_id' => 'required|exists:bahan_bakus,id',
            'recipe.*.qty' => 'required|numeric|min:0.001',
        ]);

        DB::transaction(function () use ($validated, $product) {
            $hpp = 0.0;
            foreach ($validated['recipe'] as $r) {
                $bahan = DB::table('bahan_bakus')->find($r['bahan_baku_id']);
                $hpp += (float) ($bahan?->harga_satuan ?? 0) * (float) $r['qty'];
            }

            $product->update([
                'nama_produk' => $validated['nama_produk'],
                'satuan' => $validated['satuan'] ?? $product->satuan,
                'hpp' => round($hpp, 2),
                'harga_jual' => $validated['harga_jual'],
            ]);

            // Full sync resep
            DB::table('reseps')->where('produk_id', $product->id)->delete();
            foreach ($validated['recipe'] as $r) {
                DB::table('reseps')->insert([
                    'produk_id' => $product->id,
                    'bahan_baku_id' => $r['bahan_baku_id'],
                    'qty' => $r['qty'],
                    'created_at' => now(),
                    'updated_at' => now(),
                ]);
            }
        });

        return response()->json(['ok' => true]);
    }

    public function destroyProduct(Produk $product): JsonResponse
    {
        DB::table('reseps')->where('produk_id', $product->id)->delete();
        $product->delete();

        return response()->json(['ok' => true]);
    }

    // ===== Pemasok / Pelanggan / Metode Pembayaran (CRUD polos) =====

    public function suppliers(): JsonResponse
    {
        return response()->json(['suppliers' => Pemasok::orderBy('kode')->get()]);
    }

    public function storeSupplier(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'nama_pemasok' => 'required|string|min:3|max:100',
            'no_telepon' => 'nullable|string|max:20',
            'alamat' => 'nullable|string|max:500',
            'keterangan' => 'nullable|string|max:500',
        ]);
        $last = Pemasok::orderBy('id', 'desc')->first();
        $nextId = $last ? $last->id + 1 : 1;
        $validated['kode'] = 'SPL-'.str_pad((string) $nextId, 4, '0', STR_PAD_LEFT);
        $id = DB::table('pemasoks')->insertGetId([...$validated, 'created_at' => now(), 'updated_at' => now()]);

        return response()->json(['ok' => true, 'id' => $id], 201);
    }

    public function updateSupplier(Request $request, Pemasok $supplier): JsonResponse
    {
        $validated = $request->validate([
            'nama_pemasok' => 'required|string|min:3|max:100',
            'no_telepon' => 'nullable|string|max:20',
            'alamat' => 'nullable|string|max:500',
            'keterangan' => 'nullable|string|max:500',
        ]);
        $supplier->update($validated);

        return response()->json(['ok' => true]);
    }

    public function destroySupplier(Pemasok $supplier): JsonResponse
    {
        $supplier->delete();

        return response()->json(['ok' => true]);
    }

    public function customers(): JsonResponse
    {
        return response()->json(['customers' => Pelanggan::with('penjualans')->orderBy('kode')->get()]);
    }

    public function storeCustomer(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'nama_pelanggan' => 'required|string|min:1|max:100',
        ]);
        $last = Pelanggan::orderBy('id', 'desc')->first();
        $nextId = $last ? $last->id + 1 : 1;
        $validated['kode'] = 'PLG-'.str_pad((string) $nextId, 4, '0', STR_PAD_LEFT);
        $id = DB::table('pelanggans')->insertGetId([...$validated, 'created_at' => now(), 'updated_at' => now()]);

        return response()->json(['ok' => true, 'id' => $id], 201);
    }

    public function updateCustomer(Request $request, Pelanggan $customer): JsonResponse
    {
        $validated = $request->validate(['nama_pelanggan' => 'required|string|min:1|max:100']);
        $customer->update($validated);

        return response()->json(['ok' => true]);
    }

    public function destroyCustomer(Pelanggan $customer): JsonResponse
    {
        $customer->delete();

        return response()->json(['ok' => true]);
    }

    public function paymentMethods(): JsonResponse
    {
        return response()->json(['payment_methods' => MetodePembayaran::orderBy('nama_metode')->get()]);
    }

    public function storePaymentMethod(Request $request): JsonResponse
    {
        $validated = $request->validate(['nama_metode' => 'required|string|min:3|max:100']);
        $last = MetodePembayaran::orderBy('id', 'desc')->first();
        $nextId = $last ? $last->id + 1 : 1;
        $validated['kode'] = 'MP-'.str_pad((string) $nextId, 4, '0', STR_PAD_LEFT);
        $id = DB::table('metode_pembayarans')->insertGetId([...$validated, 'created_at' => now(), 'updated_at' => now()]);

        return response()->json(['ok' => true, 'id' => $id], 201);
    }

    public function updatePaymentMethod(Request $request, MetodePembayaran $paymentMethod): JsonResponse
    {
        $validated = $request->validate(['nama_metode' => 'required|string|min:3|max:100']);
        $paymentMethod->update($validated);

        return response()->json(['ok' => true]);
    }

    public function destroyPaymentMethod(MetodePembayaran $paymentMethod): JsonResponse
    {
        $paymentMethod->delete();

        return response()->json(['ok' => true]);
    }

    // ===== Batch Pre-Order =====

    public function batches(): JsonResponse
    {
        $batches = PreOrder::query()
            ->withCount(['pembelians', 'penjualans'])
            ->withSum('penjualans', 'total')
            ->withSum('pembelians', 'total')
            ->orderByDesc('id')
            ->get()
            ->map(fn ($b) => [
                'id' => $b->id,
                'kode' => $b->kode,
                'keterangan' => $b->keterangan,
                'tanggal_mulai' => $b->tanggal_mulai?->toDateString(),
                'tanggal_selesai' => $b->tanggal_selesai?->toDateString(),
                'status' => $b->status,
                'jumlah_pembelian' => $b->pembelians_count,
                'jumlah_penjualan' => $b->penjualans_count,
                'total_penjualan' => (float) ($b->penjualans_sum_total ?? 0),
                'total_pembelian' => (float) ($b->pembelians_sum_total ?? 0),
            ]);

        return response()->json(['batches' => $batches]);
    }

    public function storeBatch(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'kode' => 'nullable|string|max:20|unique:pre_orders,kode',
            'keterangan' => 'required|string|max:255',
            'tanggal_mulai' => 'nullable|date',
            'tanggal_selesai' => 'nullable|date|after_or_equal:tanggal_mulai',
            'status' => 'nullable|in:buka,tutup,selesai',
        ]);

        if (empty($validated['kode'])) {
            $last = PreOrder::orderBy('id', 'desc')->first();
            $nextId = $last ? $last->id + 1 : 1;
            $validated['kode'] = 'PO-B'.$nextId;
        }

        $id = DB::table('pre_orders')->insertGetId([
            'kode' => $validated['kode'],
            'keterangan' => $validated['keterangan'],
            'tanggal_mulai' => $validated['tanggal_mulai'] ?? now()->toDateString(),
            'tanggal_selesai' => $validated['tanggal_selesai'] ?? now()->toDateString(),
            'status' => $validated['status'] ?? 'buka',
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        return response()->json(['ok' => true, 'id' => $id, 'kode' => $validated['kode']], 201);
    }

    public function updateBatch(Request $request, PreOrder $batch): JsonResponse
    {
        $validated = $request->validate([
            'keterangan' => 'required|string|max:255',
            'tanggal_mulai' => 'nullable|date',
            'tanggal_selesai' => 'nullable|date|after_or_equal:tanggal_mulai',
            'status' => 'required|in:buka,tutup,selesai',
        ]);
        $batch->update($validated);

        return response()->json(['ok' => true]);
    }

    public function destroyBatch(PreOrder $batch): JsonResponse
    {
        $adaPembelian = DB::table('pembelians')->where('pre_order_id', $batch->id)->exists();
        $adaPenjualan = DB::table('penjualans')->where('pre_order_id', $batch->id)->exists();
        if ($adaPembelian || $adaPenjualan) {
            return response()->json([
                'message' => 'Batch tidak dapat dihapus karena masih memiliki transaksi.',
            ], 422);
        }
        $batch->delete();

        return response()->json(['ok' => true]);
    }

    // ===== Kas =====

    public function kasIndex(Request $request): JsonResponse
    {
        $preOrderId = $request->input('pre_order_id');

        $query = DB::table('kash')->orderByDesc('tanggal')->orderByDesc('created_at');
        if ($preOrderId) {
            // Kas terkait batch: via kasable penjualan di batch, atau penyesuaian manual
            // dengan pre_order_id? Tabel kash tidak punya pre_order_id; ikuti web:
            // scope forPreOrder memfilter via morph penjualan->pre_order_id.
            $penjualanIds = DB::table('penjualans')->where('pre_order_id', $preOrderId)->pluck('id');
            $query->where(function ($q) use ($penjualanIds) {
                $q->where(function ($q2) use ($penjualanIds) {
                    $q2->where('kasable_type', \App\Models\Penjualan::class)
                        ->whereIn('kasable_id', $penjualanIds);
                })->orWhereNull('kasable_id');
            });
        }
        $transactions = $query->get();

        $totalMasuk = (float) $transactions->sum('masuk');
        $totalKeluar = (float) $transactions->sum('keluar');

        return response()->json([
            'transactions' => $transactions,
            'mitras' => Mitra::orderBy('kode')->get(),
            'metrics' => [
                'totalMasuk' => $totalMasuk,
                'totalKeluar' => $totalKeluar,
                'saldoSaatIni' => $totalMasuk - $totalKeluar,
            ],
        ]);
    }

    public function kasStore(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'tanggal' => 'required|date',
            'tipe_penyesuaian' => 'required|in:masuk,keluar',
            'nominal' => 'required|numeric|min:0',
            'keterangan' => 'required|string|max:1000',
            'sumber_dana' => 'required|in:simpanan_usaha,pribadi',
            'mitra_id' => 'required_if:sumber_dana,pribadi|nullable|exists:mitras,id',
        ]);

        $isMasuk = $validated['tipe_penyesuaian'] === 'masuk';
        $id = DB::table('kash')->insertGetId([
            'tanggal' => $validated['tanggal'],
            'keterangan' => $validated['keterangan'],
            'masuk' => $isMasuk ? $validated['nominal'] : 0,
            'keluar' => $isMasuk ? 0 : $validated['nominal'],
            'sumber' => 'lainnya',
            'sumber_dana' => $validated['sumber_dana'],
            'mitra_id' => $validated['sumber_dana'] === 'pribadi' ? ($validated['mitra_id'] ?? null) : null,
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        return response()->json(['ok' => true, 'id' => $id], 201);
    }

    public function kasDestroy(int $cash): JsonResponse
    {
        $row = DB::table('kash')->find($cash);
        if (! $row) {
            return response()->json(['message' => 'Transaksi tidak ditemukan.'], 404);
        }
        if ($row->sumber !== 'lainnya') {
            return response()->json([
                'message' => 'Transaksi otomatis hanya bisa dihapus dari sumbernya (penjualan/piutang/hutang).',
            ], 422);
        }
        DB::table('kash')->where('id', $cash)->delete();

        return response()->json(['ok' => true]);
    }

    // ===== Modal =====

    public function modals(): JsonResponse
    {
        $modals = Modal::orderByDesc('created_at')->get();

        return response()->json([
            'modals' => $modals,
            'metrics' => [
                'totalModalMasuk' => (float) Modal::sum('nominal'),
                'modalTunai' => (float) Modal::where('tipe', 'Uang Tunai')->sum('nominal'),
                'modalNonTunai' => (float) Modal::where('tipe', '!=', 'Uang Tunai')->sum('nominal'),
            ],
        ]);
    }

    public function storeModal(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'nominal' => 'required|numeric|min:0',
            'tipe' => 'required|in:Uang Tunai,Lainnya',
            'keterangan' => 'nullable|string|max:1000',
        ]);
        $id = DB::table('modals')->insertGetId([...$validated, 'created_at' => now(), 'updated_at' => now()]);

        return response()->json(['ok' => true, 'id' => $id], 201);
    }

    public function updateModal(Request $request, Modal $modal): JsonResponse
    {
        $validated = $request->validate([
            'nominal' => 'required|numeric|min:0',
            'tipe' => 'required|in:Uang Tunai,Lainnya',
            'keterangan' => 'nullable|string|max:1000',
        ]);
        $modal->update($validated);

        return response()->json(['ok' => true]);
    }

    public function destroyModal(Modal $modal): JsonResponse
    {
        $modal->delete();

        return response()->json(['ok' => true]);
    }

    // ===== Koreksi Stok =====

    public function corrections(): JsonResponse
    {
        $rows = KoreksiStok::with('produk')->orderByDesc('tanggal')->orderByDesc('id')->get();

        $startOfMonth = now()->startOfMonth()->toDateString();
        $endOfMonth = now()->endOfMonth()->toDateString();
        $bulanIni = KoreksiStok::whereBetween('tanggal', [$startOfMonth, $endOfMonth]);

        return response()->json([
            'corrections' => $rows,
            'metrics' => [
                'totalMasukBulanIni' => (clone $bulanIni)->where('jenis_koreksi', 'masuk')->sum('qty'),
                'totalKeluarBulanIni' => (clone $bulanIni)->where('jenis_koreksi', 'keluar')->sum('qty'),
                'totalTransaksiBulanIni' => (clone $bulanIni)->count(),
            ],
        ]);
    }

    public function storeCorrection(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'tanggal' => 'required|date',
            'produk_id' => 'required|exists:produks,id',
            'jenis_koreksi' => 'required|in:masuk,keluar',
            'qty' => 'required|integer|min:1',
            'keterangan' => 'nullable|string|max:1000',
        ]);

        DB::transaction(function () use ($validated) {
            $now = now();
            DB::table('koreksi_stoks')->insert([
                ...$validated,
                'keterangan' => $validated['keterangan'] ?? '',
                'created_at' => $now,
                'updated_at' => $now,
            ]);
            $produk = Produk::findOrFail($validated['produk_id']);
            if ($validated['jenis_koreksi'] === 'masuk') {
                $produk->increment('stok', $validated['qty']);
            } else {
                $produk->decrement('stok', $validated['qty']);
            }
        });

        return response()->json(['ok' => true], 201);
    }

    public function destroyCorrection(KoreksiStok $correction): JsonResponse
    {
        DB::transaction(function () use ($correction) {
            $produk = $correction->produk;
            if ($produk) {
                if ($correction->jenis_koreksi === 'masuk') {
                    $produk->decrement('stok', $correction->qty);
                } else {
                    $produk->increment('stok', $correction->qty);
                }
            }
            $correction->delete();
        });

        return response()->json(['ok' => true]);
    }
}
