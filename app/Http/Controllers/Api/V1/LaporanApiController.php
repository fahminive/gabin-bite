<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Controllers\LaporanController;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Laporan (Arus Kas / Laba Rugi / Neraca) utk mobile.
 * Data array-nya DI-REUSE 100% dari LaporanController (getCashFlowData,
 * getIncomeStatementData, getBalanceSheetData) - logic & rumus identik dgn
 * web. Method private dibungkus refleksi sekali di sini agar tidak ada
 * duplikasi rumus.
 */
class LaporanApiController extends Controller
{
    private ?\ReflectionMethod $cashFlowMethod = null;
    private ?\ReflectionMethod $incomeMethod = null;
    private ?\ReflectionMethod $balanceMethod = null;

    public function __construct()
    {
        $laporan = new LaporanController();
        $this->cashFlowMethod = new \ReflectionMethod($laporan, 'getCashFlowData');
        $this->cashFlowMethod->setAccessible(true);
        $this->incomeMethod = new \ReflectionMethod($laporan, 'getIncomeStatementData');
        $this->incomeMethod->setAccessible(true);
        $this->balanceMethod = new \ReflectionMethod($laporan, 'getBalanceSheetData');
        $this->balanceMethod->setAccessible(true);
    }

    public function cashFlow(Request $request): JsonResponse
    {
        $laporan = new LaporanController();

        return response()->json($this->cashFlowMethod->invoke($laporan, $request));
    }

    public function incomeStatement(Request $request): JsonResponse
    {
        $laporan = new LaporanController();

        return response()->json($this->incomeMethod->invoke($laporan, $request));
    }

    public function balanceSheet(Request $request): JsonResponse
    {
        $laporan = new LaporanController();

        return response()->json($this->balanceMethod->invoke($laporan, $request));
    }
}
