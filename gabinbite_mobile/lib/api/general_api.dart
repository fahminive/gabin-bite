import 'package:dio/dio.dart';

import '../models/models.dart';
import 'api_client.dart';

/// Dynamic model utk response modul umum (list + metrics).
class ApiList {
  final List<Map<String, dynamic>> items;
  final Map<String, dynamic>? meta;
  const ApiList({required this.items, this.meta});
}

Map<String, dynamic> _j(Object? o) => Map<String, dynamic>.from(o as Map);

/// Service umum: setiap endpoint API v1 (semua modul).
class GeneralApi {
  static Dio get _dio => ApiClient.instance.dio;

  // ===== Dashboard =====
  static Future<Map<String, dynamic>> dashboard() async {
    final res = await _dio.get('/api/v1/dashboard');
    return _j(res.data);
  }

  // ===== Sales (PO Penjualan) =====
  static Future<List<Map<String, dynamic>>> sales({int? preOrderId}) async {
    final res = await _dio.get('/api/v1/sales',
        queryParameters: {if (preOrderId != null) 'pre_order_id': preOrderId});
    return ((_j(res.data)['sales'] as List?) ?? []).map(_j).toList();
  }

  static Future<Map<String, dynamic>> salesCreateData() async {
    final res = await _dio.get('/api/v1/sales/create-data');
    return _j(res.data);
  }

  static Future<Map<String, dynamic>> storeSale(Map<String, dynamic> body) async {
    final res = await _dio.post('/api/v1/sales', data: body);
    return _j(res.data);
  }

  static Future<void> fulfillSale(int id) async {
    await _dio.post('/api/v1/sales/$id/fulfill');
  }

  static Future<void> updateSaleStatus(int id, {
    required String statusPembayaran,
    required String statusPenyerahan,
  }) async {
    await _dio.patch('/api/v1/sales/$id/status', data: {
      'status_pembayaran': statusPembayaran,
      'status_penyerahan': statusPenyerahan,
    });
  }

  static Future<void> deleteSale(int id) async {
    await _dio.delete('/api/v1/sales/$id');
  }

  // ===== Purchases (Belanja) =====
  static Future<List<Map<String, dynamic>>> purchases({int? preOrderId}) async {
    final res = await _dio.get('/api/v1/purchases',
        queryParameters: {if (preOrderId != null) 'pre_order_id': preOrderId});
    return ((_j(res.data)['purchases'] as List?) ?? []).map(_j).toList();
  }

  static Future<Map<String, dynamic>> purchasesCreateData() async {
    final res = await _dio.get('/api/v1/purchases/create-data');
    return _j(res.data);
  }

  static Future<Map<String, dynamic>> storePurchase(Map<String, dynamic> body) async {
    final res = await _dio.post('/api/v1/purchases', data: body);
    return _j(res.data);
  }

  static Future<void> deletePurchase(int id) async {
    await _dio.delete('/api/v1/purchases/$id');
  }

  // ===== Batches (pre-orders) =====
  static Future<List<Map<String, dynamic>>> preOrders() async {
    final res = await _dio.get('/api/v1/pre-orders');
    return ((_j(res.data)['batches'] as List?) ?? []).map(_j).toList();
  }

  static Future<Map<String, dynamic>> storeBatch(Map<String, dynamic> body) async {
    final res = await _dio.post('/api/v1/pre-orders', data: body);
    return _j(res.data);
  }

  static Future<void> updateBatch(int id, Map<String, dynamic> body) async {
    await _dio.patch('/api/v1/pre-orders/$id', data: body);
  }

  static Future<void> deleteBatch(int id) async {
    await _dio.delete('/api/v1/pre-orders/$id');
  }

  // ===== Kas =====
  static Future<Map<String, dynamic>> kas({int? preOrderId}) async {
    final res = await _dio.get('/api/v1/cash',
        queryParameters: {if (preOrderId != null) 'pre_order_id': preOrderId});
    return _j(res.data);
  }

  static Future<void> storeKas({
    required String tanggal,
    required String tipe,
    required double nominal,
    required String keterangan,
    required String sumberDana,
    int? mitraId,
  }) async {
    await _dio.post('/api/v1/cash', data: {
      'tanggal': tanggal,
      'tipe_penyesuaian': tipe,
      'nominal': nominal,
      'keterangan': keterangan,
      'sumber_dana': sumberDana,
      if (mitraId != null) 'mitra_id': mitraId,
    });
  }

  static Future<void> deleteKas(int id) async {
    await _dio.delete('/api/v1/cash/$id');
  }

  // ===== Modal =====
  static Future<Map<String, dynamic>> modals() async {
    final res = await _dio.get('/api/v1/modals');
    return _j(res.data);
  }

  static Future<void> storeModal({
    required double nominal,
    required String tipe,
    String? keterangan,
  }) async {
    await _dio.post('/api/v1/modals', data: {
      'nominal': nominal,
      'tipe': tipe,
      if (keterangan != null) 'keterangan': keterangan,
    });
  }

  static Future<void> updateModal(int id, {
    required double nominal,
    required String tipe,
    String? keterangan,
  }) async {
    await _dio.patch('/api/v1/modals/$id', data: {
      'nominal': nominal,
      'tipe': tipe,
      if (keterangan != null) 'keterangan': keterangan,
    });
  }

  static Future<void> deleteModal(int id) async {
    await _dio.delete('/api/v1/modals/$id');
  }

  // ===== Master: materials / products / suppliers / customers / payment methods =====
  static Future<List<Map<String, dynamic>>> materials() async {
    final res = await _dio.get('/api/v1/materials');
    return ((_j(res.data)['materials'] as List?) ?? []).map(_j).toList();
  }

  static Future<Map<String, dynamic>> storeMaterial(Map<String, dynamic> body) async {
    final res = await _dio.post('/api/v1/materials', data: body);
    return _j(res.data);
  }

  static Future<void> updateMaterial(int id, Map<String, dynamic> body) async {
    await _dio.patch('/api/v1/materials/$id', data: body);
  }

  static Future<void> deleteMaterial(int id) async {
    await _dio.delete('/api/v1/materials/$id');
  }

  static Future<List<Map<String, dynamic>>> products() async {
    final res = await _dio.get('/api/v1/products');
    return ((_j(res.data)['products'] as List?) ?? []).map(_j).toList();
  }

  static Future<Map<String, dynamic>> storeProduct(Map<String, dynamic> body) async {
    final res = await _dio.post('/api/v1/products', data: body);
    return _j(res.data);
  }

  static Future<void> updateProduct(int id, Map<String, dynamic> body) async {
    await _dio.patch('/api/v1/products/$id', data: body);
  }

  static Future<void> deleteProduct(int id) async {
    await _dio.delete('/api/v1/products/$id');
  }

  static Future<List<Map<String, dynamic>>> suppliers() async {
    final res = await _dio.get('/api/v1/suppliers');
    return ((_j(res.data)['suppliers'] as List?) ?? []).map(_j).toList();
  }

  static Future<void> storeSupplier(Map<String, dynamic> body) async {
    await _dio.post('/api/v1/suppliers', data: body);
  }

  static Future<void> updateSupplier(int id, Map<String, dynamic> body) async {
    await _dio.patch('/api/v1/suppliers/$id', data: body);
  }

  static Future<void> deleteSupplier(int id) async {
    await _dio.delete('/api/v1/suppliers/$id');
  }

  static Future<List<Map<String, dynamic>>> customers() async {
    final res = await _dio.get('/api/v1/customers');
    return ((_j(res.data)['customers'] as List?) ?? []).map(_j).toList();
  }

  static Future<void> storeCustomer(String nama) async {
    await _dio.post('/api/v1/customers', data: {'nama_pelanggan': nama});
  }

  static Future<void> updateCustomer(int id, String nama) async {
    await _dio.patch('/api/v1/customers/$id', data: {'nama_pelanggan': nama});
  }

  static Future<void> deleteCustomer(int id) async {
    await _dio.delete('/api/v1/customers/$id');
  }

  static Future<List<Map<String, dynamic>>> paymentMethods() async {
    final res = await _dio.get('/api/v1/payment-methods');
    return ((_j(res.data)['payment_methods'] as List?) ?? []).map(_j).toList();
  }

  static Future<void> storePaymentMethod(String nama) async {
    await _dio.post('/api/v1/payment-methods', data: {'nama_metode': nama});
  }

  static Future<void> updatePaymentMethod(int id, String nama) async {
    await _dio.patch('/api/v1/payment-methods/$id', data: {'nama_metode': nama});
  }

  static Future<void> deletePaymentMethod(int id) async {
    await _dio.delete('/api/v1/payment-methods/$id');
  }

  // ===== Koreksi stok =====
  static Future<Map<String, dynamic>> corrections() async {
    final res = await _dio.get('/api/v1/stock-corrections');
    return _j(res.data);
  }

  static Future<void> storeCorrection({
    required String tanggal,
    required int produkId,
    required String jenis,
    required int qty,
    String? keterangan,
  }) async {
    await _dio.post('/api/v1/stock-corrections', data: {
      'tanggal': tanggal,
      'produk_id': produkId,
      'jenis_koreksi': jenis,
      'qty': qty,
      if (keterangan != null && keterangan.isNotEmpty) 'keterangan': keterangan,
    });
  }

  static Future<void> deleteCorrection(int id) async {
    await _dio.delete('/api/v1/stock-corrections/$id');
  }

  // ===== Split bill =====
  static Future<Map<String, dynamic>> splitBills({
    String? startDate,
    String? endDate,
    int? preOrderId,
  }) async {
    final res = await _dio.get('/api/v1/split-bills', queryParameters: {
      if (startDate != null) 'start_date': startDate,
      if (endDate != null) 'end_date': endDate,
      if (preOrderId != null) 'pre_order_id': preOrderId,
    });
    return _j(res.data);
  }

  static Future<void> settleSplit(int id) async {
    await _dio.post('/api/v1/split-bills/$id/settle');
  }

  static Future<void> storeTransfer(Map<String, dynamic> body) async {
    await _dio.post('/api/v1/split-bills/transfers', data: body);
  }

  static Future<void> updateTransfer(int id, Map<String, dynamic> body) async {
    await _dio.put('/api/v1/split-bills/transfers/$id', data: body);
  }

  static Future<void> deleteTransfer(int id) async {
    await _dio.delete('/api/v1/split-bills/transfers/$id');
  }

  static Future<void> storeAdjustment(Map<String, dynamic> body) async {
    await _dio.post('/api/v1/split-bills/adjustments', data: body);
  }

  static Future<void> updateAdjustment(int id, Map<String, dynamic> body) async {
    await _dio.put('/api/v1/split-bills/adjustments/$id', data: body);
  }

  static Future<void> deleteAdjustment(int id) async {
    await _dio.delete('/api/v1/split-bills/adjustments/$id');
  }

  // ===== Piutang / Hutang =====
  static Future<List<Map<String, dynamic>>> receivables() async {
    final res = await _dio.get('/api/v1/receivables');
    return ((_j(res.data)['receivables'] as List?) ?? []).map(_j).toList();
  }

  static Future<void> bayarPiutang(int id, {
    required String tanggal,
    required double nominal,
  }) async {
    await _dio.post('/api/v1/receivables/$id/bayar-cicilan', data: {
      'tanggal': tanggal,
      'nominal_bayar': nominal,
    });
  }

  static Future<List<Map<String, dynamic>>> payables() async {
    final res = await _dio.get('/api/v1/payables');
    return ((_j(res.data)['payables'] as List?) ?? []).map(_j).toList();
  }

  static Future<void> bayarHutang(int id, {
    required String tanggal,
    required double nominal,
  }) async {
    await _dio.post('/api/v1/payables/$id/bayar-cicilan', data: {
      'tanggal': tanggal,
      'nominal_bayar': nominal,
    });
  }

  // ===== Laporan =====
  static Future<Map<String, dynamic>> cashFlow({
    String? startDate,
    String? endDate,
    int? preOrderId,
  }) async {
    final res = await _dio.get('/api/v1/reports/cash-flow', queryParameters: {
      if (startDate != null) 'start_date': startDate,
      if (endDate != null) 'end_date': endDate,
      if (preOrderId != null) 'pre_order_id': preOrderId,
    });
    return _j(res.data);
  }

  static Future<Map<String, dynamic>> incomeStatement({
    String? startDate,
    String? endDate,
    int? preOrderId,
  }) async {
    final res = await _dio.get('/api/v1/reports/income-statement', queryParameters: {
      if (startDate != null) 'start_date': startDate,
      if (endDate != null) 'end_date': endDate,
      if (preOrderId != null) 'pre_order_id': preOrderId,
    });
    return _j(res.data);
  }

  static Future<Map<String, dynamic>> balanceSheet({
    String? date,
    int? preOrderId,
  }) async {
    final res = await _dio.get('/api/v1/reports/balance-sheet', queryParameters: {
      if (date != null) 'date': date,
      if (preOrderId != null) 'pre_order_id': preOrderId,
    });
    return _j(res.data);
  }

  // ===== Produksi =====
  static Future<Map<String, dynamic>> produksiNeeds({int? batchId}) async {
    final res = await _dio.get('/api/v1/produksi/needs',
        queryParameters: {if (batchId != null) 'pre_order_id': batchId});
    return _j(res.data);
  }
}
