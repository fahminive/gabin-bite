<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('pemakaian_bahans')) {
            return;
        }

        // Pemakaian bahan dihitung dari qty resep (boleh koma) × qty_hasil,
        // jadi juga harus mendukung desimal.
        if (DB::connection()->getDriverName() === 'pgsql') {
            DB::statement('ALTER TABLE "pemakaian_bahans" ALTER COLUMN "qty_bahan_dipakai" TYPE numeric(12, 3)');
        } else {
            Schema::table('pemakaian_bahans', function (Blueprint $table) {
                $table->decimal('qty_bahan_dipakai', 12, 3)->change();
            });
        }
    }

    public function down(): void
    {
        if (! Schema::hasTable('pemakaian_bahans')) {
            return;
        }

        if (DB::connection()->getDriverName() === 'pgsql') {
            DB::statement('ALTER TABLE "pemakaian_bahans" ALTER COLUMN "qty_bahan_dipakai" TYPE integer USING round("qty_bahan_dipakai")');
        } else {
            Schema::table('pemakaian_bahans', function (Blueprint $table) {
                $table->integer('qty_bahan_dipakai')->change();
            });
        }
    }
};
