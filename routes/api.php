<?php

use App\Http\Controllers\Api\V1\DeliveryRouteApiController;
use App\Http\Controllers\Api\V1\ProduksiApiController;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| API Mobile (Flutter gabinbite_mobile)
|--------------------------------------------------------------------------
| Auth: Sanctum token (POST /api/v1/auth/login -> token plaintext).
| Semua endpoint JSON murni - tidak ada Inertia/redirect.
*/

Route::prefix('v1')->group(function () {
    // Login mobile: validasi kredensial + keluarkan token
    Route::post('auth/login', [App\Http\Controllers\Api\V1\AuthApiController::class, 'login']);

    Route::middleware('auth:sanctum')->group(function () {
        Route::get('auth/me', fn (Request $request) => response()->json([
            'user' => [
                'id' => $request->user()->id,
                'name' => $request->user()->name,
                'email' => $request->user()->email,
                'role' => $request->user()->role,
            ],
        ]));

        Route::post('auth/logout', [App\Http\Controllers\Api\V1\AuthApiController::class, 'logout']);

        // Rute pengantaran (reuse DeliveryRouteController JSON endpoints)
        Route::get('delivery-route/batches', [DeliveryRouteApiController::class, 'batches']);
        Route::get('delivery-route/batches/{batch}/stops', [DeliveryRouteApiController::class, 'stops']);
        Route::get('delivery-route/dapur', [DeliveryRouteApiController::class, 'dapur']);
        Route::post('delivery-route/stops/point', [DeliveryRouteApiController::class, 'setPoint']);
        Route::post('delivery-route/stops/complete', [DeliveryRouteApiController::class, 'completeStop']);
        Route::post('delivery-route/resolve-gmaps', [DeliveryRouteApiController::class, 'resolveGmaps']);

        // Produksi
        Route::get('produksi/needs', [ProduksiApiController::class, 'needs']);
        Route::post('produksi', [ProduksiApiController::class, 'store']);
    });
});
