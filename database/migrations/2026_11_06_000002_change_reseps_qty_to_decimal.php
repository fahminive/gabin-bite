<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('reseps')) {
            return;
        }

        // Qty resep bisa koma (mis. 12.5 gram bahan per bungkus gabin).
        if (DB::connection()->getDriverName() === 'pgsql') {
            DB::statement('ALTER TABLE "reseps" ALTER COLUMN "qty" TYPE numeric(12, 3)');
        } else {
            Schema::table('reseps', function (Blueprint $table) {
                $table->decimal('qty', 12, 3)->change();
            });
        }
    }

    public function down(): void
    {
        if (! Schema::hasTable('reseps')) {
            return;
        }

        if (DB::connection()->getDriverName() === 'pgsql') {
            DB::statement('ALTER TABLE "reseps" ALTER COLUMN "qty" TYPE integer USING round("qty")');
        } else {
            Schema::table('reseps', function (Blueprint $table) {
                $table->integer('qty')->change();
            });
        }
    }
};
