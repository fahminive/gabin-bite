<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Controllers\DeliveryRouteController;
use App\Models\PreOrder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Wrapper JSON murni di atas DeliveryRouteController utk mobile.
 * getDapur(), completeStop logic, dll. di-reuse via method publik/protected
 * yang sudah ada; yang Inertia-specific tidak dibawa.
 */
class DeliveryRouteApiController extends Controller
{
    public function batches(): JsonResponse
    {
        $batches = PreOrder::orderByDesc('created_at')
            ->get(['id', 'kode', 'keterangan', 'status']);

        return response()->json(['batches' => $batches]);
    }

    public function stops(Request $request, PreOrder $batch): JsonResponse
    {
        // Reuse persis logic JSON endpoint web (sudah murni JSON)
        return app(DeliveryRouteController::class)->batchStops($request, $batch);
    }

    public function dapur(): JsonResponse
    {
        $dapur = app(DeliveryRouteController::class)->getDapurPublic();

        return response()->json(['dapur' => $dapur]);
    }

    public function setPoint(Request $request): JsonResponse
    {
        return app(DeliveryRouteController::class)->setStopPoint($request);
    }

    public function completeStop(Request $request): JsonResponse
    {
        return app(DeliveryRouteController::class)->completeStop($request);
    }

    public function resolveGmaps(Request $request): JsonResponse
    {
        return app(DeliveryRouteController::class)->resolveGmaps($request);
    }
}
