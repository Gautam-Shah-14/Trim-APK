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
  final Future<void> Function(Duration) _sleep;
  final Random _rnd;

  /// GETs are retried this many times on 429 (writes never are).
  static const maxGetRetries = 2;
  static const maxRetryWait = Duration(seconds: 8);

  /// Retry-After if sent, else exponential backoff; always plus jitter, capped.
  Duration retryDelay(int attempt, int? retryAfterSec) {
    final base = retryAfterSec != null && retryAfterSec > 0
        ? Duration(seconds: retryAfterSec)
        : Duration(milliseconds: 500 * (1 << attempt));
    final jitter = Duration(milliseconds: _rnd.nextInt(400));
    final d = base + jitter;
    return d > maxRetryWait ? maxRetryWait : d;
  }

  static int? _retryAfter(Response<dynamic> r) {
    final v = r.headers.value('retry-after');
    if (v == null) return null;
    final n = int.tryParse(v.trim());
    if (n != null) return n;
    final t = DateTime.tryParse(v.trim());
    if (t != null) {
      final d = t.difference(DateTime.now()).inSeconds;
      return d > 0 ? d : 1;
    }
    return null;
  }

  ApiClient({
    required String baseUrl,
    required this.tokens,
    HttpClientAdapter? adapter,
    this.onSessionExpired,
    Future<void> Function(Duration)? sleep,
    Random? random,
  })  : _sleep = sleep ?? Future<void>.delayed,
        _rnd = random ?? Random(),
        dio = Dio(BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 45),
          receiveTimeout: const Duration(seconds: 45),
          headers: {'Accept': 'application/json'},
          validateStatus: (_) => true,
        )),
        _refreshDio = Dio(BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: const Duration(seconds: 90),
          receiveTimeout: const Duration(seconds: 90),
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
        try {
          final ok = await _refreshOnce();
          if (ok) {
            req.extra['retried'] = true;
            final t = await tokens.readAccess();
            req.headers['Authorization'] = 'Bearer $t';
            final retry = await dio.fetch<dynamic>(req);
            return h.resolve(retry);
          }
        } on ApiException {
          // Refresh failed due to network/timeout — let the caller see a
          // network error instead of the stale 401 response.
          rethrow;
        } on DioException catch (e) {
          return h.reject(e);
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
    for (var attempt = 0; attempt < 2; attempt++) {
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
          return false;
        }
        return false;
      } on DioException catch (e) {
        if (attempt == 0) {
          await _sleep(const Duration(seconds: 2));
          continue;
        }
        // Network/timeout failure — throw as network error so callers
        // (especially bootstrap) don't treat it as an expired session.
        throw ApiException(ApiException.network,
            'Can\'t reach Trim. Check your connection and try again.',
            status: e.response?.statusCode);
      }
    }
    return false;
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
    var attempt = 0;
    while (true) {
      try {
        res = await dio.request<dynamic>(path,
            queryParameters: query?..removeWhere((k, v) => v == null), data: body, options: opts);
      } on DioException catch (e) {
        throw ApiException(ApiException.network,
            'Can\'t reach Trim. Check your connection and try again.',
            status: e.response?.statusCode);
      }
      if (res.statusCode == 429 && method.toUpperCase() == 'GET' && attempt < maxGetRetries) {
        await _sleep(retryDelay(attempt, _retryAfter(res)));
        attempt++;
        continue;
      }
      break;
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
    throw ApiException.fromEnvelope(code, res.data, retryAfterSec: _retryAfter(res));
  }

  Future<dynamic> get(String p, {Map<String, dynamic>? query, bool auth = true, Map<String, dynamic>? meta}) =>
      request('GET', p, query: query, auth: auth, meta: meta);
  Future<dynamic> post(String p, {Object? body, String? idempotencyKey, bool auth = true}) =>
      request('POST', p, body: body, idempotencyKey: idempotencyKey, auth: auth);
  Future<dynamic> patch(String p, {Object? body}) =>
      request('PATCH', p, body: body);
  Future<dynamic> delete(String p) => request('DELETE', p);
}
