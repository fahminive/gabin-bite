import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Palet & helper UI bersama utk semua screen modul (konsisten dgn tema web).
class Ui {
  static const Color primary = Color(0xFF7C3AED);
  static const Color ink = Color(0xFF23150F);

  static final NumberFormat _rp = NumberFormat.decimalPattern('id_ID');
  static final DateFormat _tgl = DateFormat('dd MMM yyyy', 'id_ID');

  /// Format Rupiah tanpa desimal: 1500000 -> "Rp 1.500.000".
  static String rupiah(num? v) {
    final n = (v ?? 0).toDouble();
    final s = _rp.format(n.round());
    return n < 0 ? '-Rp $s'.replaceFirst('-Rp ', 'Rp -') : 'Rp $s';
  }

  /// Format angka desimal singkat (qty bahan): 12.5 -> "12,5".
  static String qty(num? v) {
    final n = (v ?? 0).toDouble();
    if (n == n.roundToDouble()) return _rp.format(n.round());
    return n.toStringAsFixed(2).replaceAll('.', ',');
  }

  /// Format tanggal dari ISO string / DateTime: 2026-11-13 -> "13 Nov 2026".
  static String tanggal(String? iso) {
    if (iso == null || iso.isEmpty) return '-';
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    return _tgl.format(d);
  }

  static String tanggalJam(String? iso) {
    if (iso == null || iso.isEmpty) return '-';
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    return '${_tgl.format(d)} ${DateFormat('HH:mm').format(d)}';
  }

  /// ISO date utk input API: DateTime -> "2026-11-13".
  static String iso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  static Color green = Colors.green.shade600;
  static Color red = Colors.red.shade600;

  /// Warna status batch: buka=hijau, tutup=oranye, selesai=abu.
  static Color warnaStatusBatch(String status) {
    switch (status) {
      case 'buka':
        return Colors.green;
      case 'tutup':
        return Colors.orange;
      default:
        return Colors.blueGrey;
    }
  }

  /// Label status batch Indonesia.
  static String labelStatusBatch(String status) {
    switch (status) {
      case 'buka':
        return 'Buka';
      case 'tutup':
        return 'Ditutup';
      case 'selesai':
        return 'Selesai';
      default:
        return status;
    }
  }

  /// Snackbar sukses.
  static void toast(BuildContext context, String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ));
  }

  /// Snackbar error merah.
  static void toastError(BuildContext context, Object e) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(e.toString().replaceFirst('Exception: ', '')),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.red.shade700,
        duration: const Duration(seconds: 4),
      ));
  }

  /// Dialog konfirmasi -> true bila user setuju.
  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    required String message,
    String okLabel = 'Ya',
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(okLabel)),
        ],
      ),
    );
    return ok ?? false;
  }

  /// Chip status kecil berwarna.
  static Widget chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }

  /// Kartu metrik besar (angka + label), dipakai header tiap modul.
  static Widget metricCard(
    String label,
    String value, {
    Color? valueColor,
    IconData? icon,
  }) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 13, color: Colors.black.withValues(alpha: 0.4)),
                    const SizedBox(width: 4),
                  ],
                  Expanded(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Colors.black.withValues(alpha: 0.5),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: valueColor ?? ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// State kosong.
  static Widget empty(String message, {IconData icon = Icons.inbox_outlined}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: Colors.black.withValues(alpha: 0.2)),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.black.withValues(alpha: 0.5)),
            ),
          ],
        ),
      ),
    );
  }

  /// State error + tombol coba lagi.
  static Widget errorState(String message, Future<void> Function() retry) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 40, color: Colors.redAccent),
            const SizedBox(height: 10),
            Text(
              message.replaceFirst('Exception: ', ''),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: retry, child: const Text('Coba lagi')),
          ],
        ),
      ),
    );
  }

  /// Header screen modul: judul + aksi opsional (tombol tambah dsb).
  static Widget header(
    BuildContext context,
    String title, {
    List<Widget> actions = const [],
    bool showBack = true,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        children: [
          if (showBack && Navigator.of(context).canPop())
            BackButton(
              onPressed: () => Navigator.of(context).maybePop(),
              color: ink,
            ),
          Expanded(
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ink),
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// Field input helper (TextField dgn label & dekor konsisten).
class InputField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextInputType? keyboardType;
  final bool obscure;
  final int maxLines;
  final String? prefixText;
  final bool enabled;
  final String? Function(String?)? validator;
  final Widget? suffix;

  const InputField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.keyboardType,
    this.obscure = false,
    this.maxLines = 1,
    this.prefixText,
    this.enabled = true,
    this.validator,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        obscureText: obscure,
        maxLines: maxLines,
        enabled: enabled,
        validator: validator,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixText: prefixText,
          suffixIcon: suffix,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
    );
  }
}
