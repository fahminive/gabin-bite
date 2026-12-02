<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Fitur Biaya Operasional & Peralatan dihapus 100%.
     * Tabel, baris kas terkait, dan referensi lainnya dibersihkan.
     */
    public function up(): void
    {
        $this->dropTable('pengeluaran_operasionals');
        $this->dropTable('peralatans');

        // Kolom pengeluaran_operasional_id & peralatan_id yang tersisa
        // di tabel lain: bersihkan berikut referensi kasnya.
        $this->dropColumn('split_tagihans', 'pengeluaran_operasional_id');
        $this->dropColumn('hutangs', 'peralatan_id');

        // Baris kas yang dibuat dari biaya operasional / peralatan ikut dihapus.
        // Morph map menyimpan class name lengkap, cek keduanya.
        if (Schema::hasTable('kash')) {
            DB::table('kash')->whereIn('kasable_type', [
                'pengeluaran_operasionals',
                'peralatans',
                'App\\Models\\PengeluaranOperasional',
                'App\\Models\\Peralatan',
            ])->delete();
        }
    }

    private function dropTable(string $table): void
    {
        if (! Schema::hasTable($table)) {
            return;
        }

        if (DB::connection()->getDriverName() === 'pgsql') {
            // PK pertama supaya baris anaknya tidak menggantung.
            // Drop FK yang masih merujuk tabel ini (Supabase menamai pola
            // {tabel}_{kolom}_fkey), termasuk hapus kolomnya agar tidak error.
            $dependents = DB::select(
                "SELECT DISTINCT t.relname AS table_name, a.attname AS column_name, c.conname
                 FROM pg_constraint c
                 JOIN pg_class t ON t.oid = c.conrelid
                 JOIN pg_class ct ON ct.oid = c.confrelid
                 JOIN unnest(c.conkey) AS ck ON true
                 JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = ck
                 WHERE ct.relname = ? AND c.contype = 'f'",
                [$table]
            );

            foreach ($dependents as $dep) {
                // Baris anak yang masih merujuk dihapus (data fitur sudah tidak dipakai).
                DB::table($dep->table_name)->whereNotNull($dep->column_name)->delete();
                DB::statement("ALTER TABLE \"{$dep->table_name}\" DROP CONSTRAINT IF EXISTS \"{$dep->conname}\"");
                if (Schema::hasColumn($dep->table_name, $dep->column_name)) {
                    Schema::table($dep->table_name, fn ($t) => $t->dropColumn($dep->column_name));
                }
            }
        } else {
            foreach (Schema::getTables() as $tableInfo) {
                $tableName = $tableInfo['name'];
                foreach (Schema::getForeignKeys($tableName) as $fk) {
                    if ($fk['foreign_table'] !== $table) {
                        continue;
                    }
                    foreach ($fk['columns'] as $col) {
                        DB::table($tableName)->whereNotNull($col)->delete();
                    }
                    $this->dropIndexesForColumns($tableName, $fk['columns']);
                    Schema::table($tableName, function ($t) use ($fk) {
                        $t->dropForeign($fk['columns']);
                        $t->dropColumn($fk['columns']);
                    });
                }
            }
        }

        Schema::dropIfExists($table);
    }

    private function dropColumn(string $table, string $column): void
    {
        if (! Schema::hasTable($table) || ! Schema::hasColumn($table, $column)) {
            return;
        }

        DB::table($table)->whereNotNull($column)->delete();

        if (DB::connection()->getDriverName() === 'pgsql') {
            $cnames = DB::select(
                "SELECT t.relname AS table_name, c.conname
                 FROM pg_constraint c
                 JOIN pg_class t ON t.oid = c.conrelid
                 JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = ANY (c.conkey)
                 WHERE t.relname = ? AND a.attname = ? AND c.contype = 'f'",
                [$table, $column]
            );

            foreach ($cnames as $row) {
                DB::statement("ALTER TABLE \"{$row->table_name}\" DROP CONSTRAINT IF EXISTS \"{$row->conname}\"");
            }
        } else {
            $this->dropIndexesForColumns($table, [$column]);
            foreach (Schema::getForeignKeys($table) as $fk) {
                if (in_array($column, $fk['columns'], true)) {
                    Schema::table($table, fn ($t) => $t->dropForeign($fk['columns']));
                }
            }
        }

        Schema::table($table, fn ($t) => $t->dropColumn($column));
    }

    /**
     * SQLite refuses to drop a column that is still referenced by an index.
     *
     * @param  array<int, string>  $columns
     */
    private function dropIndexesForColumns(string $table, array $columns): void
    {
        foreach (Schema::getIndexes($table) as $index) {
            if ($index['primary']) {
                continue;
            }
            if (array_intersect($columns, $index['columns']) !== []) {
                Schema::table($table, fn ($t) => $t->dropIndex($index['name']));
            }
        }
    }

    public function down(): void
    {
        // Tidak dibatalkan: fitur sudah dihapus permanen.
    }
};
