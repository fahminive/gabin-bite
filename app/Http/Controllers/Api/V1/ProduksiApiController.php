<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\PreOrder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Produksi utk mobile: kebutuhan produksi per batch + simpan produksi.
 * Store dipisah dari ProduksiController (yang redirect/back) - di sini
 * murni JSON: validasi stok + transaksi potong stok yang sama.
 */
class ProduksiApiController extends Controller
{
    public function needs(Request $request): JsonResponse
    {
        $batchId = $request->filled('pre_order_id')
            ? (int) $request->input('pre_order_id')
            : PreOrder::where('status', 'buka')->orderByDesc('tanggal_mulai')->value('id');

        if (! $batchId) {
            return response()->json(['batchId' => null, 'needs' => []]);
        }

        $batch = PreOrder::find($batchId, ['id', 'kode', 'keterangan', 'status']);

        $needs = DB::table('detail_penjualans as dp')
            ->join('penjualans as pj', 'pj.id', '=', 'dp.penjualan_id')
            ->join('produks as pr', 'pr.id', '=', 'dp.produk_id')
            ->where('pj.pre_order_id', $batchId)
            ->where('pj.status_penyerahan', 'belum_diberikan')
            ->groupBy('pr.id', 'pr.kode', 'pr.nama_produk', 'pr.satuan')
            ->orderByDesc(DB::raw('SUM(dp.qty)'))
            ->get([
                'pr.id as produk_id',
                'pr.kode as produk_kode',
                'pr.nama_produk as nama_produk',
                'pr.satuan as satuan',
                'pr.stok as stok_jadi',
                DB::raw('SUM(dp.qty) as total_pcs'),
                DB::raw('COUNT(DISTINCT pj.id) as jumlah_pesanan'),
            ])
            ->map(fn ($row) => [
                'produk_id' => (int) $row->produk_id,
                'produk_kode' => $row->produk_kode,
                'nama_produk' => $row->nama_produk,
                'satuan' => $row->satuan,
                'stok_jadi' => (int) $row->stok_jadi,
                'total_pcs' => (int) $row->total_pcs,
                'perlu_produksi' => max(0, (int) $row->total_pcs - (int) $row->stok_jadi),
                'jumlah_pesanan' => (int) $row->jumlah_pesanan,
            ])
            ->values()
            ->all();

        return response()->json([
            'batch' => $batch ? ['id' => $batch->id, 'kode' => $batch->kode, 'status' => $batch->status] : null,
            'needs' => $needs,
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'tanggal' => 'required|date',
            'produk_id' => 'required|exists:produks,id',
            'qty_hasil' => 'required|integer|min:1',
            'keterangan' => 'nullable|string',
            'items' => 'required|array|min:1',
            'items.*.bahan_baku_id' => 'required|exists:bahan_bakus,id',
            'items.*.qty_bahan_dipakai' => 'required|numeric|min:0.001',
        ]);

        // Validasi stok bahan sebelum transaksi (pesan error JSON, bukan back())
        foreach ($validated['items'] as $item) {
            $bahan = DB::table('bahan_bakus')->find($item['bahan_baku_id']);
            if (! $bahan || $item['qty_bahan_dipakai'] > $bahan->stok) {
                return response()->json([
                    'message' => "Stok bahan baku tidak mencukupi (ID {$item['bahan_baku_id']}).",
                ], 422);
            }
        }

        $id = DB::transaction(function () use ($validated) {
            $now = now();
            $produksiId = DB::table('produksis')->insertGetId([
                'tanggal' => $validated['tanggal'],
                'produk_id' => $validated['produk_id'],
                'qty_hasil' => $validated['qty_hasil'],
                'keterangan' => $validated['keterangan'] ?? '',
                'created_at' => $now,
                'updated_at' => $now,
            ]);

            foreach ($validated['items'] as $item) {
                DB::table('pemakaian_bahans')->insert([
                    'produksi_id' => $produksiId,
                    'bahan_baku_id' => $item['bahan_baku_id'],
                    'qty_bahan_dipakai' => $item['qty_bahan_dipakai'],
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
                DB::table('bahan_bakus')
                    ->where('id', $item['bahan_baku_id'])
                    ->decrement('stok', $item['qty_bahan_dipakai']);
            }

            DB::table('produks')->where('id', $validated['produk_id'])->increment('stok', $validated['qty_hasil']);

            return $produksiId;
        });

        return response()->json(['ok' => true, 'id' => $id], 201);
    }
}
