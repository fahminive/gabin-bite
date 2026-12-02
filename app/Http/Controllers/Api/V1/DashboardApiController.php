<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\BahanBaku;
use App\Models\Hutang;
use App\Models\Kas;
use App\Models\Piutang;
use App\Models\Produk;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Dashboard + Piutang/Hutang utk mobile.
 * Dashboard queries identik dgn DashboardController (basis serah terima).
 * Cicilan hutang wajib cek saldo kas; piutang tidak (sesuai web).
 */
class DashboardApiController extends Controller
{
    private string $delivered = "(pj.status_penyerahan = 'sudah_diberikan' OR pj.tanggal_diberikan IS NOT NULL)";

    public function index(): JsonResponse
    {
        $batchTrend = DB::table('pre_orders as po')
            ->leftJoin('penjualans as pj', 'pj.pre_order_id', '=', 'po.id')
            ->leftJoin('detail_penjualans as dp', function ($join) {
                $join->on('dp.penjualan_id', '=', 'pj.id')
                    ->where(function ($q) {
                        $q->where('pj.status_penyerahan', 'sudah_diberikan')
                            ->orWhereNotNull('pj.tanggal_diberikan');
                    });
            })
            ->leftJoin('produks as pr', 'pr.id', '=', 'dp.produk_id')
            ->groupBy('po.id', 'po.kode', 'po.status')
            ->orderByDesc('po.id')
            ->limit(6)
            ->get([
                'po.id',
                'po.kode',
                'po.status',
                DB::raw('COUNT(pj.id) as trx'),
                DB::raw('COALESCE(SUM(pj.total), 0) as omzet'),
                DB::raw('COALESCE(SUM(pj.total), 0) as pendapatan'),
                DB::raw('COALESCE(SUM(dp.qty * pr.hpp), 0) as hpp'),
            ]);

        // batchTrend: pendapatan harus berbasis delivered - query di atas
        // menghitung SUM(pj.total) utk semua; perbaiki dgn delivered filter:
        $batchTrend = DB::table('pre_orders as po')
            ->leftJoin('penjualans as pj', 'pj.pre_order_id', '=', 'po.id')
            ->leftJoin('detail_penjualans as dp', function ($join) {
                $join->on('dp.penjualan_id', '=', 'pj.id')
                    ->whereRaw($this->delivered);
            })
            ->leftJoin('produks as pr', 'pr.id', '=', 'dp.produk_id')
            ->groupBy('po.id', 'po.kode', 'po.status')
            ->orderByDesc('po.id')
            ->limit(6)
            ->get([
                'po.id',
                'po.kode',
                'po.status',
                DB::raw('COUNT(pj.id) as trx'),
                DB::raw("COALESCE(SUM(pj.total), 0) as omzet"),
                DB::raw("COALESCE(SUM(CASE WHEN {$this->delivered} THEN pj.total ELSE 0 END), 0) as pendapatan"),
                DB::raw('COALESCE(SUM(dp.qty * pr.hpp), 0) as hpp'),
            ])
            ->map(fn ($row) => [
                'id' => (int) $row->id,
                'kode' => $row->kode,
                'status' => $row->status,
                'trx' => (int) $row->trx,
                'omzet' => (float) $row->omzet,
                'pendapatan' => (float) $row->pendapatan,
                'hpp' => (float) $row->hpp,
                'laba' => round((float) $row->pendapatan - (float) $row->hpp, 2),
            ])
            ->all();

        $totalPendapatan = (float) DB::table('penjualans as pj')
            ->whereRaw($this->delivered)
            ->sum('total');
        $totalHpp = (float) DB::table('detail_penjualans as dp')
            ->join('penjualans as pj', 'pj.id', '=', 'dp.penjualan_id')
            ->join('produks as pr', 'pr.id', '=', 'dp.produk_id')
            ->whereRaw($this->delivered)
            ->sum(DB::raw('dp.qty * pr.hpp'));
        $laba = round($totalPendapatan - $totalHpp, 2);

        $lowStockBahan = BahanBaku::query()
            ->orderBy('stok')
            ->limit(5)
            ->get(['id', 'kode', 'nama_bahan', 'stok', 'satuan'])
            ->map(fn ($b) => [
                'id' => $b->id,
                'kode' => $b->kode,
                'nama' => $b->nama_bahan,
                'stok' => (float) $b->stok,
                'satuan' => $b->satuan,
            ])
            ->all();

        $lowStockProduk = Produk::query()
            ->orderBy('stok')
            ->limit(5)
            ->get(['id', 'kode', 'nama_produk', 'stok', 'satuan'])
            ->map(fn ($p) => [
                'id' => $p->id,
                'kode' => $p->kode,
                'nama' => $p->nama_produk,
                'stok' => (float) $p->stok,
                'satuan' => $p->satuan,
            ])
            ->all();

        $topProduk = DB::table('detail_penjualans as dp')
            ->join('penjualans as pj', 'pj.id', '=', 'dp.penjualan_id')
            ->join('produks as pr', 'pr.id', '=', 'dp.produk_id')
            ->whereRaw($this->delivered)
            ->groupBy('pr.id', 'pr.nama_produk')
            ->orderByDesc(DB::raw('SUM(dp.qty)'))
            ->limit(5)
            ->get([
                'pr.id',
                'pr.nama_produk',
                DB::raw('SUM(dp.qty) as qty'),
                DB::raw('SUM(dp.subtotal) as omzet'),
            ])
            ->map(fn ($row) => [
                'nama' => $row->nama_produk,
                'qty' => (int) $row->qty,
                'omzet' => (float) $row->omzet,
            ])
            ->all();

        return response()->json([
            'batchTrend' => $batchTrend,
            'summary' => [
                'pendapatan' => $totalPendapatan,
                'hpp' => $totalHpp,
                'laba' => $laba,
                'margin' => $totalPendapatan > 0
                    ? round(($laba / $totalPendapatan) * 100, 1)
                    : 0.0,
            ],
            'lowStockBahan' => $lowStockBahan,
            'lowStockProduk' => $lowStockProduk,
            'topProduk' => $topProduk,
        ]);
    }

    // ===== Piutang (receivables) =====

    public function receivables(): JsonResponse
    {
        return response()->json([
            'receivables' => Piutang::with(['penjualan.pelanggan', 'pembayaranPiutangs'])
                ->orderByDesc('created_at')
                ->get(),
        ]);
    }

    public function bayarPiutang(Request $request, Piutang $piutang): JsonResponse
    {
        $sisa = (float) $piutang->nominal - (float) $piutang->pembayaranPiutangs()->sum('nominal_bayar');

        $validated = $request->validate([
            'tanggal' => 'required|date',
            'nominal_bayar' => 'required|numeric|min:1',
        ]);
        if ((float) $validated['nominal_bayar'] > $sisa) {
            return response()->json([
                'message' => 'Nominal bayar tidak boleh melebihi sisa piutang. Maksimal: Rp '.number_format($sisa, 0, ',', '.').'.',
            ], 422);
        }

        DB::transaction(function () use ($validated, $piutang) {
            $now = now();
            DB::table('pembayaran_piutangs')->insert([
                'piutang_id' => $piutang->id,
                'nominal_bayar' => $validated['nominal_bayar'],
                'tanggal' => $validated['tanggal'],
                'created_at' => $now,
                'updated_at' => $now,
            ]);
            // Kas morph ke pembayaran piutang: uang masuk (tanpa cek saldo,
            // sesuai web)
            DB::table('kash')->insert([
                'tanggal' => $validated['tanggal'],
                'keterangan' => 'Penerimaan Cicilan Piutang dari Penjualan: '.($piutang->penjualan?->no_faktur ?? '-'),
                'masuk' => $validated['nominal_bayar'],
                'keluar' => 0,
                'sumber' => 'piutang',
                'kasable_type' => \App\Models\PembayaranPiutang::class,
                'kasable_id' => DB::table('pembayaran_piutangs')->max('id'),
                'created_at' => $now,
                'updated_at' => $now,
            ]);
            $totalBayar = (float) $piutang->pembayaranPiutangs()->sum('nominal_bayar');
            if ($totalBayar >= (float) $piutang->nominal) {
                $piutang->update(['status' => 'lunas']);
            }
        });

        return response()->json(['ok' => true]);
    }

    // ===== Hutang (payables) =====

    public function payables(): JsonResponse
    {
        return response()->json([
            'payables' => Hutang::with(['pembelian.pemasok', 'pembayaranHutangs'])
                ->orderByDesc('created_at')
                ->get(),
        ]);
    }

    public function bayarHutang(Request $request, Hutang $hutang): JsonResponse
    {
        $sisa = (float) $hutang->nominal - (float) $hutang->pembayaranHutangs()->sum('nominal_bayar');

        $validated = $request->validate([
            'tanggal' => 'required|date',
            'nominal_bayar' => 'required|numeric|min:1',
        ]);
        if ((float) $validated['nominal_bayar'] > $sisa) {
            return response()->json([
                'message' => 'Nominal bayar tidak boleh melebihi sisa hutang. Maksimal: Rp '.number_format($sisa, 0, ',', '.').'.',
            ], 422);
        }

        // Wajib cek saldo kas cukup (sesuai web)
        $saldo = (float) Kas::sum('masuk') - (float) Kas::sum('keluar');
        if ((float) $validated['nominal_bayar'] > $saldo) {
            return response()->json([
                'message' => 'Saldo kas tidak mencukupi. Saldo saat ini: Rp '.number_format($saldo, 0, ',', '.').'.',
            ], 422);
        }

        DB::transaction(function () use ($validated, $hutang) {
            $now = now();
            DB::table('pembayaran_hutangs')->insert([
                'hutang_id' => $hutang->id,
                'nominal_bayar' => $validated['nominal_bayar'],
                'tanggal' => $validated['tanggal'],
                'created_at' => $now,
                'updated_at' => $now,
            ]);
            DB::table('kash')->insert([
                'tanggal' => $validated['tanggal'],
                'keterangan' => 'Pembayaran Cicilan Hutang'.($hutang->pembelian?->nama_pembelian ? ': '.$hutang->pembelian->nama_pembelian : ''),
                'masuk' => 0,
                'keluar' => $validated['nominal_bayar'],
                'sumber' => 'hutang',
                'kasable_type' => \App\Models\PembayaranHutang::class,
                'kasable_id' => DB::table('pembayaran_hutangs')->max('id'),
                'created_at' => $now,
                'updated_at' => $now,
            ]);
            $totalBayar = (float) $hutang->pembayaranHutangs()->sum('nominal_bayar');
            if ($totalBayar >= (float) $hutang->nominal) {
                $hutang->update(['status' => 'lunas']);
            }
        });

        return response()->json(['ok' => true]);
    }
}
