import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// API client utk Laravel backend (Sanctum token auth).
/// Base URL disimpan via setBaseUrl (dari LoginScreen - user bisa pilih
/// server dev/prod).
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  Dio? _dio;
  String? _baseUrl;
  final _storage = const FlutterSecureStorage();
  static const _kBaseUrl = 'gabin_base_url';
  static const _kToken = 'gabin_token';
  static const _kUser = 'gabin_user';

  String? get baseUrl => _baseUrl;

  /// Siapkan Dio: muat baseUrl + token dari secure storage.
  Future<bool> init() async {
    _baseUrl = await _storage.read(key: _kBaseUrl);
    final token = await _storage.read(key: _kToken);
    if (_baseUrl == null || _baseUrl!.isEmpty) {
      return false;
    }
    _dio = _build(_baseUrl!, token);
    return true;
  }

  Dio _build(String base, String? token) {
    final d = Dio(BaseOptions(
      baseUrl: base,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 45),
      headers: {'Accept': 'application/json'},
      validateStatus: (s) => s != null && s < 500, // 4xx ditangani manual
    ));
    if (token != null && token.isNotEmpty) {
      d.options.headers['Authorization'] = 'Bearer $token';
    }
    // Log request di debug
    d.interceptors.add(LogInterceptor(requestBody: false, responseBody: false));
    return d;
  }

  /// Login + simpan token & user.
  Future<Map<String, dynamic>> login(
      String base, String email, String password) async {
    final clean = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
    final d = _build(clean, null);
    final res = await d.post('/api/v1/auth/login', data: {
      'email': email,
      'password': password,
      'device_name': 'flutter-${DateTime.now().millisecondsSinceEpoch}',
    });
    if (res.statusCode == 200 || res.statusCode == 201) {
      await _storage.write(key: _kBaseUrl, value: clean);
      await _storage.write(key: _kToken, value: res.data['token'] as String);
      await _storage.write(
          key: _kUser, value: (res.data['user'] as Map).toString());
      _baseUrl = clean;
      _dio = _build(clean, res.data['token'] as String);
      return Map<String, dynamic>.from(res.data['user'] as Map);
    }
    throw Exception('Login gagal (${res.statusCode})');
  }

  Future<void> logout() async {
    try {
      await dio.post('/api/v1/auth/logout');
    } catch (_) {}
    await _storage.delete(key: _kToken);
    _dio = _dio != null ? _build(_baseUrl!, null) : null;
  }

  Dio get dio {
    if (_dio == null) {
      throw Exception('ApiClient belum init. Panggil init() dulu.');
    }
    return _dio!;
  }

  /// Baca error message dari response 422 (validasi Laravel).
  static String errorMessage(Object e) {
    if (e is DioException) {
      final res = e.response;
      if (res != null) {
        final data = res.data;
        if (data is Map && data['message'] is String) {
          return data['message'] as String;
        }
        if (data is Map && data['errors'] is Map) {
          final errors = data['errors'] as Map;
          final first = errors.values.first;
          if (first is List && first.isNotEmpty) return first.first.toString();
        }
      }
      return 'Koneksi gagal: ${e.message}';
    }
    return e.toString();
  }
}

/// Logging sederhana (tanpa dependency developer 林).
class LogInterceptor extends Interceptor {
  final bool requestBody;
  final bool responseBody;
  LogInterceptor({this.requestBody = true, this.responseBody = true});

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    assert(() {
      // ignore: avoid_print
      print('[API] ${options.method} ${options.uri}');
      return true;
    }());
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    assert(() {
      // ignore: avoid_print
      print('[API] ERROR ${err.response?.statusCode} ${err.requestOptions.uri}');
      return true;
    }());
    handler.next(err);
  }
}
