<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\BahanBaku;
use App\Models\Pembelian;
use App\Models\Pemasok;
use App\Models\PreOrder;
use App\Services\SplitBillService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Pembelian bahan baku utk mobile - logic identik dgn PembelianController:
 * tambah stok bahan per item, sumber_dana pribadi wajib mitra + trigger
 * split bill (bagi rata presisi sen, sisa ke pembayar).
 */
class PembelianApiController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $rows = Pembelian::with(['pemasok', 'mitra', 'preOrder', 'detailPembelians.bahanBaku', 'splitTagihans.mitra'])
            ->when($request->filled('pre_order_id'), fn ($q) => $q->where('pre_order_id', $request->input('pre_order_id')))
            ->orderByDesc('created_at')
            ->get();

        return response()->json(['purchases' => $rows]);
    }

    public function createData(): JsonResponse
    {
        Mitra::ensureTrio();

        return response()->json([
            'suppliers' => Pemasok::orderBy('kode')->get(),
            'materials' => BahanBaku::orderBy('kode')->get(['id', 'kode', 'nama_bahan', 'satuan', 'stok', 'harga_satuan']),
            'payment_methods' => DB::table('metode_pembayarans')->orderBy('nama_metode')->get(),
            'mitras' => Mitra::orderBy('kode')->get(),
            'batches' => PreOrder::where('status', 'buka')->orderByDesc('tanggal_mulai')->get(['id', 'kode', 'keterangan', 'status']),
        ]);
    }

    public function store(Request $request, SplitBillService $splitBill): JsonResponse
    {
        $validated = $request->validate([
            'pemasok_id' => 'required|exists:pemasoks,id',
            'metode_pembayaran_id' => 'required|exists:metode_pembayarans,id',
            'sumber_dana' => ['required', 'string', 'in:pribadi,simpanan_usaha'],
            'mitra_id' => ['required_if:sumber_dana,pribadi', 'nullable', 'exists:mitras,id'],
            'nama_pembelian' => 'required|string|max:255',
            'pre_order_id' => 'nullable|exists:pre_orders,id',
            'items' => 'required|array|min:1',
            'items.*.bahan_baku_id' => 'required|exists:bahan_bakus,id',
            'items.*.qty_masuk_stok' => 'required|numeric|min:1',
            'items.*.harga_satuan' => 'required|numeric|min:0',
        ]);

        if (! empty($validated['pre_order_id'])) {
            $batch = PreOrder::find($validated['pre_order_id']);
            if (! $batch || $batch->status !== 'buka') {
                return response()->json([
                    'message' => 'Batch pre-order sudah ditutup. Pilih batch yang masih aktif.',
                ], 422);
            }
        }

        $totalPembelian = collect($validated['items'])->sum(fn ($item) => (float) $item['qty_masuk_stok'] * (float) $item['harga_satuan']);

        $id = DB::transaction(function () use ($validated, $totalPembelian, $splitBill) {
            $now = now();
            $pembelianId = DB::table('pembelians')->insertGetId([
                'pemasok_id' => $validated['pemasok_id'],
                'metode_pembayaran_id' => $validated['metode_pembayaran_id'],
                'mitra_id' => $validated['sumber_dana'] === 'pribadi' ? ($validated['mitra_id'] ?? null) : null,
                'pre_order_id' => $validated['pre_order_id'] ?? null,
                'nama_pembelian' => $validated['nama_pembelian'],
                'total' => $totalPembelian,
                'sumber_dana' => $validated['sumber_dana'],
                'created_at' => $now,
                'updated_at' => $now,
            ]);

            foreach ($validated['items'] as $item) {
                $bahanBaku = BahanBaku::findOrFail($item['bahan_baku_id']);
                $qtyMasukStok = (float) $item['qty_masuk_stok'];

                DB::table('detail_pembelians')->insert([
                    'pembelian_id' => $pembelianId,
                    'bahan_baku_id' => $item['bahan_baku_id'],
                    'qty' => $qtyMasukStok,
                    'satuan' => $bahanBaku->satuan,
                    'harga_satuan' => $item['harga_satuan'],
                    'subtotal' => $qtyMasukStok * $item['harga_satuan'],
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);

                $bahanBaku->increment('stok', $qtyMasukStok);
            }

            // Catatan: pembelian TIDAK membuat entri kas (identik dgn web).
            // Kas keluar terjadi lewat hutang/pembayaran cicilan, bukan di sini.

            $pembelian = Pembelian::find($pembelianId);
            if ($validated['sumber_dana'] === 'pribadi') {
                $splitBill->createForPembelian($pembelian);
            }

            return $pembelianId;
        });

        return response()->json(['ok' => true, 'id' => $id], 201);
    }

    public function destroy(Pembelian $purchase): JsonResponse
    {
        DB::transaction(function () use ($purchase) {
            $purchase->load('detailPembelians.bahanBaku');
            foreach ($purchase->detailPembelians as $detail) {
                if ($detail->bahanBaku) {
                    $detail->bahanBaku->decrement('stok', $detail->qty);
                }
            }
            // Hapus split bill milik pembelian ini (utang partner hilang)
            DB::table('split_tagihans')->where('pembelian_id', $purchase->id)->delete();
            $purchase->delete();
        });

        return response()->json(['ok' => true]);
    }
}
