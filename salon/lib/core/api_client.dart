import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';

import 'errors.dart';
import 'token_store.dart';

/// Decoded success envelope `{data, meta}`.
class Envelope {
  Envelope(this.data, this.meta);
  final dynamic data;
  final Map<String, dynamic> meta;
}

/// Adds the bearer token and, on 401, performs ONE shared refresh then retries.
/// Concurrent 401s await the same in-flight refresh future.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this.tokens,
    required this.refreshDio,
    required this.retryDio,
    this.onSessionExpired,
  });

  final TokenStore tokens;
  final Dio refreshDio; // separate instance: no interceptor loops
  final Dio retryDio;
  final void Function()? onSessionExpired;

  Future<bool>? _refreshing;
  int refreshCalls = 0; // for tests/diagnostics

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (options.extra['skipAuth'] != true) {
      final t = await tokens.readAccess();
      if (t != null) options.headers['Authorization'] = 'Bearer $t';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final req = err.requestOptions;
    final is401 = err.response?.statusCode == 401;
    if (!is401 || req.extra['skipAuth'] == true || req.extra['retried'] == true) {
      return handler.next(err);
    }
    final bool ok;
    try {
      ok = await _refreshOnce();
    } on ApiException {
      return handler.next(err);
    }
    if (!ok) return handler.next(err);
    try {
      final t = await tokens.readAccess();
      final opts = req.copyWith(
        headers: {...req.headers, if (t != null) 'Authorization': 'Bearer $t'},
        extra: {...req.extra, 'retried': true},
      );
      final res = await retryDio.fetch<dynamic>(opts);
      handler.resolve(res);
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  Future<bool> _refreshOnce() {
    return _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh() async {
    refreshCalls++;
    final rt = await tokens.readRefresh();
    if (rt == null) {
      onSessionExpired?.call();
      return false;
    }
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final res = await refreshDio.post<dynamic>(
          '/auth/refresh',
          data: {'refreshToken': rt},
          options: Options(extra: {'skipAuth': true}),
        );
        final body = res.data;
        if (res.statusCode == 200 && body is Map && body['data'] is Map) {
          final d = body['data'] as Map;
          await tokens.save(access: '${d['accessToken']}', refresh: '${d['refreshToken']}');
          return true;
        }
        if (res.statusCode == 401 || res.statusCode == 403) {
          await tokens.clear();
          onSessionExpired?.call();
          return false;
        }
        return false;
      } on DioException catch (e) {
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(seconds: 2));
          continue;
        }
        throw ApiException(
          status: e.response?.statusCode ?? 0,
          code: 'NETWORK',
          message: 'Can\'t reach Trim. Check your connection and try again.',
        );
      }
    }
    return false;
  }
}

/// Retries 429 responses (the server did not process them) with the
/// `Retry-After` delay when present, else exponential backoff, always with
/// jitter, up to [maxRetries] times. Spec section 11.11.
class RateLimitInterceptor extends Interceptor {
  RateLimitInterceptor({
    required this.dio,
    this.maxRetries = 3,
    Future<void> Function(Duration)? sleep,
    double Function()? random,
  })  : _sleep = sleep ?? Future<void>.delayed,
        _random = random ?? Random().nextDouble;

  final Dio dio;
  final int maxRetries;
  final Future<void> Function(Duration) _sleep;
  final double Function() _random;

  /// Delay before retry number [attempt] (0-based).
  static Duration backoff(int attempt, int? retryAfterSec, double rnd) {
    final baseMs = retryAfterSec != null
        ? (retryAfterSec.clamp(0, 20)) * 1000
        : 500 * (1 << attempt);
    return Duration(milliseconds: baseMs + (rnd * 400).round());
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final req = err.requestOptions;
    final tries = (req.extra['rl_tries'] as int?) ?? 0;
    if (err.response?.statusCode != 429 || tries >= maxRetries) {
      return handler.next(err);
    }
    final ra = int.tryParse(err.response?.headers.value('retry-after') ?? '');
    await _sleep(backoff(tries, ra, _random()));
    try {
      final res = await dio.fetch<dynamic>(req.copyWith(extra: {...req.extra, 'rl_tries': tries + 1}));
      handler.resolve(res);
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}

class ApiClient {
  ApiClient({
    required String baseUrl,
    required this.tokens,
    this.onSessionExpired,
    HttpClientAdapter? adapter,
    Future<void> Function(Duration)? sleep,
  }) {
    BaseOptions opts({Duration? connectTimeout, Duration? receiveTimeout}) => BaseOptions(
          baseUrl: baseUrl,
          connectTimeout: connectTimeout ?? const Duration(seconds: 15),
          receiveTimeout: receiveTimeout ?? const Duration(seconds: 30),
          headers: {'Accept': 'application/json'},
        );
    dio = Dio(opts());
    final refreshDio = Dio(opts(
      connectTimeout: const Duration(seconds: 45),
      receiveTimeout: const Duration(seconds: 45),
    ));
    final retryDio = Dio(opts());
    if (adapter != null) {
      dio.httpClientAdapter = adapter;
      refreshDio.httpClientAdapter = adapter;
      retryDio.httpClientAdapter = adapter;
    }
    interceptor = AuthInterceptor(
      tokens: tokens,
      refreshDio: refreshDio,
      retryDio: retryDio,
      onSessionExpired: () => onSessionExpired?.call(),
    );
    dio.interceptors.add(RateLimitInterceptor(dio: dio, sleep: sleep));
    dio.interceptors.add(interceptor);
  }

  final TokenStore tokens;
  final void Function()? onSessionExpired;
  late final Dio dio;
  late final AuthInterceptor interceptor;

  Future<Envelope> get(String path, {Map<String, dynamic>? query}) =>
      _send('GET', path, query: query);
  Future<Envelope> post(String path,
          {Object? body, Map<String, String>? headers, bool skipAuth = false}) =>
      _send('POST', path, body: body, headers: headers, skipAuth: skipAuth);
  Future<Envelope> put(String path, {Object? body}) => _send('PUT', path, body: body);
  Future<Envelope> patch(String path, {Object? body}) => _send('PATCH', path, body: body);
  Future<Envelope> delete(String path) => _send('DELETE', path);

  Future<List<int>> getBytes(String path) async {
    try {
      final r = await dio.get<List<int>>(path, options: Options(responseType: ResponseType.bytes));
      return r.data ?? const [];
    } on DioException catch (e) {
      throw toApiException(e);
    }
  }

  Future<Envelope> _send(String method, String path,
      {Map<String, dynamic>? query,
      Object? body,
      Map<String, String>? headers,
      bool skipAuth = false}) async {
    try {
      final r = await dio.request<dynamic>(
        path,
        data: body,
        queryParameters: query,
        options: Options(method: method, headers: headers, extra: {'skipAuth': skipAuth}),
      );
      final d = r.data;
      if (d is Map) {
        return Envelope(d['data'], (d['meta'] as Map?)?.cast<String, dynamic>() ?? {});
      }
      return Envelope(null, {});
    } on DioException catch (e) {
      throw toApiException(e);
    }
  }
}

ApiException toApiException(DioException e) {
  final res = e.response;
  if (res == null) {
    return ApiException(status: 0, code: 'NETWORK', message: e.message ?? 'Network error');
  }
  final body = res.data;
  if (body is Map && body['error'] is Map) {
    final er = body['error'] as Map;
    return ApiException(
      status: res.statusCode ?? 0,
      code: '${er['code'] ?? 'UNKNOWN'}',
      message: '${er['message'] ?? 'Request failed'}',
      details: er['details'],
      retryAfter: int.tryParse(res.headers.value('retry-after') ?? ''),
    );
  }
  return ApiException(
      status: res.statusCode ?? 0, code: 'UNKNOWN', message: 'Request failed (${res.statusCode})');
}
