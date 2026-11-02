import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';

import 'api_exception.dart';
import 'token_store.dart';

/// Generates a random UUID v4 for Idempotency-Key headers.
String newIdempotencyKey([Random? r]) {
  final rnd = r ?? Random.secure();
  final b = List<int>.generate(16, (_) => rnd.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
  final s = List.generate(16, h).join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-'
      '${s.substring(16, 20)}-${s.substring(20)}';
}

/// Thin Dio wrapper: bearer auth, refresh-on-401 (single in-flight refresh),
/// error envelope mapping. All HTTP in the app goes through here.
class ApiClient {
  final Dio dio;
  final Dio _refreshDio;
  final TokenStore tokens;

  /// Called when the refresh token is rejected; UI should return to login.
  void Function()? onSessionExpired;

  Future<bool>? _refreshing;

  ApiClient({
    required String baseUrl,
    required this.tokens,
    HttpClientAdapter? adapter,
    this.onSessionExpired,
  })  : dio = Dio(BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 20),
          headers: {'Accept': 'application/json'},
          validateStatus: (_) => true,
        )),
        _refreshDio = Dio(BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 20),
          validateStatus: (_) => true,
        )) {
    if (adapter != null) {
      dio.httpClientAdapter = adapter;
      _refreshDio.httpClientAdapter = adapter;
    }
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) async {
      if (o.extra['noAuth'] != true) {
        final t = await tokens.readAccess();
        if (t != null) o.headers['Authorization'] = 'Bearer $t';
      }
      h.next(o);
    }, onResponse: (res, h) async {
      final req = res.requestOptions;
      if (res.statusCode == 401 &&
          req.extra['noAuth'] != true &&
          req.extra['retried'] != true) {
        final ok = await _refreshOnce();
        if (ok) {
          try {
            req.extra['retried'] = true;
            final t = await tokens.readAccess();
            req.headers['Authorization'] = 'Bearer $t';
            final retry = await dio.fetch<dynamic>(req);
            return h.resolve(retry);
          } on DioException catch (e) {
            return h.reject(e);
          }
        }
      }
      h.next(res);
    }));
  }

  /// All concurrent 401s await the same refresh future.
  Future<bool> _refreshOnce() {
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh() async {
    final refresh = await tokens.readRefresh();
    if (refresh == null) {
      await _expire();
      return false;
    }
    try {
      final res = await _refreshDio
          .post<dynamic>('/auth/refresh', data: {'refreshToken': refresh});
      final body = res.data;
      if (res.statusCode == 200 && body is Map && body['data'] is Map) {
        final d = body['data'] as Map;
        await tokens.save('${d['accessToken']}', '${d['refreshToken']}');
        return true;
      }
      if (res.statusCode == 401 || res.statusCode == 403) {
        await _expire();
      }
      return false;
    } on DioException {
      // Network trouble: keep the session, let the caller see the 401/failure.
      return false;
    }
  }

  Future<void> _expire() async {
    await tokens.clear();
    onSessionExpired?.call();
  }

  Future<dynamic> request(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? body,
    String? idempotencyKey,
    bool auth = true,
    bool unwrap = true,
    Map<String, dynamic>? meta,
  }) async {
    final opts = Options(
      method: method,
      extra: {'noAuth': !auth},
      headers: {'Idempotency-Key': ?idempotencyKey},
    );
    Response<dynamic> res;
    try {
      res = await dio.request<dynamic>(path,
          queryParameters: query?..removeWhere((k, v) => v == null), data: body, options: opts);
    } on DioException catch (e) {
      throw ApiException(ApiException.network,
          'Can\'t reach Trim. Check your connection and try again.',
          status: e.response?.statusCode);
    }
    final code = res.statusCode ?? 0;
    if (code >= 200 && code < 300) {
      final b = res.data;
      if (b is Map && b.containsKey('data')) {
        if (meta != null && b['meta'] is Map) {
          meta.addAll((b['meta'] as Map).cast<String, dynamic>());
        }
        return b['data'];
      }
      return b;
    }
    throw ApiException.fromEnvelope(code, res.data);
  }

  Future<dynamic> get(String p, {Map<String, dynamic>? query, bool auth = true, Map<String, dynamic>? meta}) =>
      request('GET', p, query: query, auth: auth, meta: meta);
  Future<dynamic> post(String p, {Object? body, String? idempotencyKey, bool auth = true}) =>
      request('POST', p, body: body, idempotencyKey: idempotencyKey, auth: auth);
  Future<dynamic> patch(String p, {Object? body}) =>
      request('PATCH', p, body: body);
  Future<dynamic> delete(String p) => request('DELETE', p);
}
