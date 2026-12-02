<?php

use App\Http\Controllers\Api\V1\AuthApiController;
use App\Http\Controllers\Api\V1\DashboardApiController;
use App\Http\Controllers\Api\V1\DeliveryRouteApiController;
use App\Http\Controllers\Api\V1\LaporanApiController;
use App\Http\Controllers\Api\V1\MasterDataApiController;
use App\Http\Controllers\Api\V1\PembelianApiController;
use App\Http\Controllers\Api\V1\PenjualanApiController;
use App\Http\Controllers\Api\V1\ProduksiApiController;
use App\Http\Controllers\Api\V1\SplitBillApiController;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| API Mobile (Flutter gabinbite_mobile)
|--------------------------------------------------------------------------
| Auth: Sanctum token (POST /api/v1/auth/login -> token plaintext).
| Semua endpoint JSON murni - logic & rumus identik dgn controller web.
*/

Route::prefix('v1')->group(function () {
    // Login mobile: validasi kredensial + keluarkan token
    Route::post('auth/login', [AuthApiController::class, 'login']);

    Route::middleware('auth:sanctum')->group(function () {
        Route::get('auth/me', fn (Request $request) => response()->json([
            'user' => [
                'id' => $request->user()->id,
                'name' => $request->user()->name,
                'email' => $request->user()->email,
                'role' => $request->user()->role,
            ],
        ]));

        Route::post('auth/logout', [AuthApiController::class, 'logout']);

        // ===== Dashboard =====
        Route::get('dashboard', [DashboardApiController::class, 'index']);

        // ===== Rute pengantaran (reuse DeliveryRouteController JSON) =====
        Route::get('delivery-route/batches', [DeliveryRouteApiController::class, 'batches']);
        Route::get('delivery-route/batches/{batch}/stops', [DeliveryRouteApiController::class, 'stops']);
        Route::get('delivery-route/dapur', [DeliveryRouteApiController::class, 'dapur']);
        Route::post('delivery-route/stops/point', [DeliveryRouteApiController::class, 'setPoint']);
        Route::post('delivery-route/stops/complete', [DeliveryRouteApiController::class, 'completeStop']);
        Route::post('delivery-route/resolve-gmaps', [DeliveryRouteApiController::class, 'resolveGmaps']);

        // ===== Produksi =====
        Route::get('produksi/needs', [ProduksiApiController::class, 'needs']);
        Route::post('produksi', [ProduksiApiController::class, 'store']);

        // ===== Penjualan (PO) =====
        Route::get('sales', [PenjualanApiController::class, 'index']);
        Route::get('sales/create-data', [PenjualanApiController::class, 'createData']);
        Route::post('sales', [PenjualanApiController::class, 'store']);
        Route::post('sales/{sale}/fulfill', [PenjualanApiController::class, 'fulfill']);
        Route::patch('sales/{sale}/status', [PenjualanApiController::class, 'updateStatus']);
        Route::delete('sales/{sale}', [PenjualanApiController::class, 'destroy']);

        // ===== Pembelian bahan =====
        Route::get('purchases', [PembelianApiController::class, 'index']);
        Route::get('purchases/create-data', [PembelianApiController::class, 'createData']);
        Route::post('purchases', [PembelianApiController::class, 'store']);
        Route::delete('purchases/{purchase}', [PembelianApiController::class, 'destroy']);

        // ===== Master data (bahan, produk, pemasok, pelanggan, metode bayar) =====
        Route::get('materials', [MasterDataApiController::class, 'materials']);
        Route::post('materials', [MasterDataApiController::class, 'materials']);
        Route::patch('materials/{material}', [MasterDataApiController::class, 'updateMaterial']);
        Route::delete('materials/{material}', [MasterDataApiController::class, 'destroyMaterial']);

        Route::get('products', [MasterDataApiController::class, 'products']);
        Route::post('products', [MasterDataApiController::class, 'products']);
        Route::patch('products/{product}', [MasterDataApiController::class, 'updateProduct']);
        Route::delete('products/{product}', [MasterDataApiController::class, 'destroyProduct']);

        Route::get('suppliers', [MasterDataApiController::class, 'suppliers']);
        Route::post('suppliers', [MasterDataApiController::class, 'storeSupplier']);
        Route::patch('suppliers/{supplier}', [MasterDataApiController::class, 'updateSupplier']);
        Route::delete('suppliers/{supplier}', [MasterDataApiController::class, 'destroySupplier']);

        Route::get('customers', [MasterDataApiController::class, 'customers']);
        Route::post('customers', [MasterDataApiController::class, 'storeCustomer']);
        Route::patch('customers/{customer}', [MasterDataApiController::class, 'updateCustomer']);
        Route::delete('customers/{customer}', [MasterDataApiController::class, 'destroyCustomer']);

        Route::get('payment-methods', [MasterDataApiController::class, 'paymentMethods']);
        Route::post('payment-methods', [MasterDataApiController::class, 'storePaymentMethod']);
        Route::patch('payment-methods/{paymentMethod}', [MasterDataApiController::class, 'updatePaymentMethod']);
        Route::delete('payment-methods/{paymentMethod}', [MasterDataApiController::class, 'destroyPaymentMethod']);

        // ===== Batch Pre-Order =====
        Route::get('pre-orders', [MasterDataApiController::class, 'batches']);
        Route::post('pre-orders', [MasterDataApiController::class, 'storeBatch']);
        Route::patch('pre-orders/{batch}', [MasterDataApiController::class, 'updateBatch']);
        Route::delete('pre-orders/{batch}', [MasterDataApiController::class, 'destroyBatch']);

        // ===== Kas & Modal =====
        Route::get('cash', [MasterDataApiController::class, 'kasIndex']);
        Route::post('cash', [MasterDataApiController::class, 'kasStore']);
        Route::delete('cash/{cash}', [MasterDataApiController::class, 'kasDestroy']);

        Route::get('modals', [MasterDataApiController::class, 'modals']);
        Route::post('modals', [MasterDataApiController::class, 'storeModal']);
        Route::patch('modals/{modal}', [MasterDataApiController::class, 'updateModal']);
        Route::delete('modals/{modal}', [MasterDataApiController::class, 'destroyModal']);

        // ===== Koreksi stok =====
        Route::get('stock-corrections', [MasterDataApiController::class, 'corrections']);
        Route::post('stock-corrections', [MasterDataApiController::class, 'storeCorrection']);
        Route::delete('stock-corrections/{correction}', [MasterDataApiController::class, 'destroyCorrection']);

        // ===== Split bill (patungan partner) =====
        Route::get('split-bills', [SplitBillApiController::class, 'index']);
        Route::post('split-bills/{splitTagihan}/settle', [SplitBillApiController::class, 'settle']);
        Route::patch('split-bills/mitras/{mitra}', [SplitBillApiController::class, 'updateMitra']);
        Route::post('split-bills/transfers', [SplitBillApiController::class, 'storeTransfer']);
        Route::put('split-bills/transfers/{transfer}', [SplitBillApiController::class, 'updateTransfer']);
        Route::delete('split-bills/transfers/{transfer}', [SplitBillApiController::class, 'destroyTransfer']);
        Route::post('split-bills/adjustments', [SplitBillApiController::class, 'storeAdjustment']);
        Route::put('split-bills/adjustments/{adjustment}', [SplitBillApiController::class, 'updateAdjustment']);
        Route::delete('split-bills/adjustments/{adjustment}', [SplitBillApiController::class, 'destroyAdjustment']);

        // ===== Piutang & Hutang =====
        Route::get('receivables', [DashboardApiController::class, 'receivables']);
        Route::post('receivables/{piutang}/bayar-cicilan', [DashboardApiController::class, 'bayarPiutang']);
        Route::get('payables', [DashboardApiController::class, 'payables']);
        Route::post('payables/{hutang}/bayar-cicilan', [DashboardApiController::class, 'bayarHutang']);

        // ===== Laporan (reuse 100% rumus web) =====
        Route::get('reports/cash-flow', [LaporanApiController::class, 'cashFlow']);
        Route::get('reports/income-statement', [LaporanApiController::class, 'incomeStatement']);
        Route::get('reports/balance-sheet', [LaporanApiController::class, 'balanceSheet']);
    });
});
