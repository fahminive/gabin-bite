<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Mitra;
use App\Models\Pelanggan;
use App\Models\Penjualan;
use App\Models\Produk;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Penjualan (PO) utk mobile - logic identik dgn PenjualanController:
 * no_faktur PO-#####, kas morph sinkron status_pembayaran, stok produk
 * hanya dipotong saat sudah_diberikan (dengan revert saat balik).
 */
class PenjualanApiController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $rows = Penjualan::with(['pelanggan', 'detailPenjualans.produk', 'preOrder'])
            ->when($request->filled('pre_order_id'), fn ($q) => $q->where('pre_order_id', $request->input('pre_order_id')))
            ->orderByDesc('created_at')
            ->get();

        return response()->json(['sales' => $rows]);
    }

    public function createData(): JsonResponse
    {
        return response()->json([
            'customers' => Pelanggan::orderBy('kode')->get(),
            'products' => Produk::orderBy('kode')->get(['id', 'kode', 'nama_produk', 'satuan', 'stok', 'hpp', 'harga_jual']),
            'payment_methods' => DB::table('metode_pembayarans')->orderBy('nama_metode')->get(),
            'batches' => \App\Models\PreOrder::where('status', 'buka')->orderByDesc('tanggal_mulai')->get(['id', 'kode', 'keterangan', 'status']),
        ]);
    }

    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'pelanggan_id' => 'nullable|exists:pelanggans,id',
            'nama_lengkap' => 'nullable|string|max:255',
            'alamat' => 'nullable|string|max:1000',
            'no_telepon' => 'nullable|string|max:30',
            'latitude' => 'nullable|numeric|between:-90,90',
            'longitude' => 'nullable|numeric|between:-180,180',
            'metode_pembayaran_id' => 'required|exists:metode_pembayarans,id',
            'pre_order_id' => 'nullable|exists:pre_orders,id',
            'no_faktur' => 'nullable|string|max:255',
            'items' => 'required|array|min:1',
            'items.*.produk_id' => 'required|exists:produks,id',
            'items.*.qty' => 'required|numeric|min:1',
            'items.*.harga_satuan' => 'required|numeric|min:0',
            'status_pembayaran' => 'nullable|in:belum_bayar,sudah_bayar',
            'status_penyerahan' => 'nullable|in:belum_diberikan,sudah_diberikan',
        ]);

        if (! empty($validated['pre_order_id'])) {
            $batch = \App\Models\PreOrder::find($validated['pre_order_id']);
            if (! $batch || $batch->status !== 'buka') {
                return response()->json([
                    'message' => 'Batch pre-order sudah ditutup. Pilih batch yang masih aktif.',
                ], 422);
            }
        }

        $id = DB::transaction(function () use ($validated) {
            $totalSales = collect($validated['items'])->sum(fn ($item) => $item['qty'] * $item['harga_satuan']);

            $noFaktur = $validated['no_faktur'] ?? null;
            if (empty($noFaktur)) {
                $last = Penjualan::orderBy('id', 'desc')->first();
                $nextId = $last ? $last->id + 1 : 1;
                $noFaktur = 'PO-'.str_pad((string) $nextId, 5, '0', STR_PAD_LEFT);
            }

            $statusPembayaran = $validated['status_pembayaran'] ?? 'belum_bayar';
            $statusPenyerahan = $validated['status_penyerahan'] ?? 'belum_diberikan';

            $now = now();
            $penjualanId = DB::table('penjualans')->insertGetId([
                'pelanggan_id' => $validated['pelanggan_id'] ?? null,
                'nama_lengkap' => $validated['nama_lengkap'] ?? null,
                'alamat' => $validated['alamat'] ?? null,
                'no_telepon' => $validated['no_telepon'] ?? null,
                'latitude' => $validated['latitude'] ?? null,
                'longitude' => $validated['longitude'] ?? null,
                'metode_pembayaran_id' => $validated['metode_pembayaran_id'],
                'pre_order_id' => $validated['pre_order_id'] ?? null,
                'no_faktur' => $noFaktur,
                'total' => $totalSales,
                'status' => $statusPenyerahan === 'sudah_diberikan' ? 'selesai' : 'pre_order',
                'status_pembayaran' => $statusPembayaran,
                'status_penyerahan' => $statusPenyerahan,
                'tanggal_bayar' => $statusPembayaran === 'sudah_bayar' ? $now : null,
                'tanggal_diberikan' => $statusPenyerahan === 'sudah_diberikan' ? $now : null,
                'created_at' => $now,
                'updated_at' => $now,
            ]);

            foreach ($validated['items'] as $item) {
                DB::table('detail_penjualans')->insert([
                    'penjualan_id' => $penjualanId,
                    'produk_id' => $item['produk_id'],
                    'qty' => $item['qty'],
                    'harga_satuan' => $item['harga_satuan'],
                    'subtotal' => $item['qty'] * $item['harga_satuan'],
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
            }

            if ($statusPembayaran === 'sudah_bayar') {
                DB::table('kash')->insert([
                    'tanggal' => $now->toDateString(),
                    'keterangan' => 'Pembayaran pre-order: '.$noFaktur,
                    'masuk' => $totalSales,
                    'keluar' => 0,
                    'sumber' => 'penjualan',
                    'kasable_type' => \App\Models\Penjualan::class,
                    'kasable_id' => $penjualanId,
                    'created_at' => $now,
                    'updated_at' => $now,
                ]);
            }

            if ($statusPenyerahan === 'sudah_diberikan') {
                foreach ($validated['items'] as $item) {
                    DB::table('produks')->where('id', $item['produk_id'])->decrement('stok', $item['qty']);
                }
            }

            return $penjualanId;
        });

        return response()->json(['ok' => true, 'id' => $id, 'no_faktur' => $noFaktur ?? null], 201);
    }

    public function fulfill(Penjualan $sale): JsonResponse
    {
        if ($sale->status === 'selesai' && $sale->status_penyerahan === 'sudah_diberikan') {
            return response()->json(['message' => 'Pre-order ini sudah diselesaikan.'], 422);
        }

        $sale->load('detailPenjualans.produk');

        $errors = [];
        foreach ($sale->detailPenjualans as $detail) {
            $produk = $detail->produk;
            if ($produk && $detail->qty > $produk->stok && $sale->status !== 'selesai') {
                $errors[] = "Stok \"{$produk->nama_produk}\" belum cukup. Dibutuhkan {$detail->qty}, stok jadi {$produk->stok}.";
            }
        }
        if ($errors !== []) {
            return response()->json(['message' => $errors[0], 'errors' => ['items' => $errors]], 422);
        }

        DB::transaction(function () use ($sale) {
            foreach ($sale->detailPenjualans as $detail) {
                if ($detail->produk && $sale->status !== 'selesai') {
                    $detail->produk->decrement('stok', $detail->qty);
                }
            }
            $sale->update([
                'status' => 'selesai',
                'status_penyerahan' => 'sudah_diberikan',
                'tanggal_diberikan' => now(),
            ]);
        });

        return response()->json(['ok' => true]);
    }

    public function updateStatus(Request $request, Penjualan $sale): JsonResponse
    {
        $validated = $request->validate([
            'status_pembayaran' => 'required|in:belum_bayar,sudah_bayar',
            'status_penyerahan' => 'required|in:belum_diberikan,sudah_diberikan',
        ]);

        DB::transaction(function () use ($validated, $sale) {
            $data = $validated;

            if ($validated['status_pembayaran'] === 'sudah_bayar' && ! $sale->tanggal_bayar) {
                $data['tanggal_bayar'] = now();
            } elseif ($validated['status_pembayaran'] === 'belum_bayar') {
                $data['tanggal_bayar'] = null;
            }

            if ($validated['status_penyerahan'] === 'sudah_diberikan' && ! $sale->tanggal_diberikan) {
                $data['tanggal_diberikan'] = now();
                if ($sale->status !== 'selesai') {
                    $sale->load('detailPenjualans.produk');
                    foreach ($sale->detailPenjualans as $detail) {
                        if ($detail->produk) {
                            $detail->produk->decrement('stok', $detail->qty);
                        }
                    }
                    $data['status'] = 'selesai';
                }
            } elseif ($validated['status_penyerahan'] === 'belum_diberikan' && $sale->tanggal_diberikan) {
                $data['tanggal_diberikan'] = null;
                $sale->load('detailPenjualans.produk');
                foreach ($sale->detailPenjualans as $detail) {
                    if ($detail->produk) {
                        $detail->produk->increment('stok', $detail->qty);
                    }
                }
                if ($sale->status === 'selesai') {
                    $data['status'] = 'pre_order';
                }
            } elseif ($validated['status_penyerahan'] === 'belum_diberikan') {
                $data['tanggal_diberikan'] = null;
                if ($sale->status === 'selesai') {
                    $data['status'] = 'pre_order';
                }
            }

            $sale->update($data);

            if ($validated['status_pembayaran'] === 'sudah_bayar') {
                \App\Models\Kas::updateOrCreate(
                    ['kasable_type' => Penjualan::class, 'kasable_id' => $sale->id],
                    [
                        'tanggal' => now()->toDateString(),
                        'keterangan' => 'Pembayaran pre-order: '.$sale->no_faktur,
                        'masuk' => $sale->total,
                        'keluar' => 0,
                        'sumber' => 'penjualan',
                    ]
                );
            } else {
                \App\Models\Kas::where('kasable_type', Penjualan::class)->where('kasable_id', $sale->id)->delete();
            }
        });

        return response()->json(['ok' => true]);
    }

    public function destroy(Penjualan $sale): JsonResponse
    {
        DB::transaction(function () use ($sale) {
            if ($sale->status === 'selesai') {
                $sale->load('detailPenjualans.produk');
                foreach ($sale->detailPenjualans as $detail) {
                    if ($detail->produk) {
                        $detail->produk->increment('stok', $detail->qty);
                    }
                }
            }
            \App\Models\Kas::where('kasable_type', Penjualan::class)->where('kasable_id', $sale->id)->delete();
            $sale->delete();
        });

        return response()->json(['ok' => true]);
    }
}
