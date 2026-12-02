<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Mitra;
use App\Models\MitraPenyesuaian;
use App\Models\MitraTransfer;
use App\Models\PreOrder;
use App\Models\SplitTagihan;
use App\Services\SplitBillService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Split bill (Patungan Partner) utk mobile - reuse SplitBillService
 * (balances + memberObligations + createForPembelian). Logic settle satu
 * arah; penyesuaian nominal boleh minus.
 */
class SplitBillApiController extends Controller
{
    public function index(Request $request, SplitBillService $splitBill): JsonResponse
    {
        Mitra::ensureTrio();

        $startDate = $request->input('start_date');
        $endDate = $request->input('end_date');
        $preOrderId = $request->filled('pre_order_id') ? (int) $request->input('pre_order_id') : null;

        $transfersQuery = MitraTransfer::with(['dariMitra', 'keMitra', 'preOrder'])
            ->orderByDesc('tanggal')
            ->orderByDesc('id');
        if ($startDate && $endDate) {
            $transfersQuery->whereBetween('tanggal', [$startDate, $endDate]);
        }
        if ($preOrderId) {
            $transfersQuery->where('pre_order_id', $preOrderId);
        }

        return response()->json([
            'mitras' => Mitra::with('user')->orderBy('kode')->get(),
            'balances' => $splitBill->balances($preOrderId),
            'obligations' => $splitBill->memberObligations($preOrderId),
            'adjustments' => MitraPenyesuaian::with(['mitra', 'preOrder'])
                ->when($startDate && $endDate, fn ($q) => $q->whereBetween('tanggal', [$startDate, $endDate]))
                ->when($preOrderId, fn ($q) => $q->where('pre_order_id', $preOrderId))
                ->orderByDesc('tanggal')
                ->orderByDesc('id')
                ->get(),
            'transfers' => $transfersQuery->get(),
            'batches' => PreOrder::orderByDesc('created_at')->get(['id', 'kode', 'keterangan', 'status']),
        ]);
    }

    public function settle(SplitTagihan $splitTagihan): JsonResponse
    {
        $splitTagihan->update(['status' => 'lunas', 'lunas_at' => now()]);

        return response()->json(['ok' => true]);
    }

    public function updateMitra(Request $request, Mitra $mitra): JsonResponse
    {
        $validated = $request->validate(['nama' => 'required|string|max:100']);
        $mitra->update($validated);

        return response()->json(['ok' => true]);
    }

    public function storeTransfer(Request $request): JsonResponse
    {
        $validated = $this->validateTransfer($request);
        $validated['id'] = DB::table('mitra_transfers')->insertGetId([
            ...$validated,
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        return response()->json(['ok' => true, 'id' => $validated['id']], 201);
    }

    public function updateTransfer(Request $request, MitraTransfer $transfer): JsonResponse
    {
        $validated = $this->validateTransfer($request);
        $transfer->update($validated);

        return response()->json(['ok' => true]);
    }

    public function destroyTransfer(MitraTransfer $transfer): JsonResponse
    {
        $transfer->delete();

        return response()->json(['ok' => true]);
    }

    public function storeAdjustment(Request $request): JsonResponse
    {
        $validated = $this->validateAdjustment($request);
        $validated['id'] = DB::table('mitra_penyesuaians')->insertGetId([
            ...$validated,
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        return response()->json(['ok' => true, 'id' => $validated['id']], 201);
    }

    public function updateAdjustment(Request $request, MitraPenyesuaian $adjustment): JsonResponse
    {
        $validated = $this->validateAdjustment($request);
        $adjustment->update($validated);

        return response()->json(['ok' => true]);
    }

    public function destroyAdjustment(MitraPenyesuaian $adjustment): JsonResponse
    {
        $adjustment->delete();

        return response()->json(['ok' => true]);
    }

    private function validateTransfer(Request $request): array
    {
        return $request->validate([
            'dari_mitra_id' => 'required|exists:mitras,id|different:ke_mitra_id',
            'ke_mitra_id' => 'required|exists:mitras,id',
            'nominal' => 'required|numeric|min:0.01',
            'tanggal' => 'required|date',
            'pre_order_id' => 'nullable|exists:pre_orders,id',
            'keterangan' => 'nullable|string|max:1000',
        ]);
    }

    private function validateAdjustment(Request $request): array
    {
        return $request->validate([
            'mitra_id' => 'required|exists:mitras,id',
            'nominal' => 'required|numeric|not_in:0',
            'tanggal' => 'required|date',
            'pre_order_id' => 'nullable|exists:pre_orders,id',
            'keterangan' => 'nullable|string|max:255',
        ]);
    }
}
