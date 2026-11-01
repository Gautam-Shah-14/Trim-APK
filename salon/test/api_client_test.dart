import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trim_salon/core/api_client.dart';
import 'package:trim_salon/core/errors.dart';
import 'package:trim_salon/core/token_store.dart';

typedef Handler = Future<ResponseBody> Function(RequestOptions o);

class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);
  final Handler handler;
  final seen = <RequestOptions>[];
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) {
    seen.add(options);
    return handler(options);
  }
}

ResponseBody json(int status, Object body) => ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: ['application/json']
    });

void main() {
  test('401 triggers exactly one shared refresh for concurrent requests, then retries with the new token', () async {
    var refreshCalls = 0;
    final adapter = FakeAdapter((o) async {
      if (o.path == '/auth/refresh') {
        refreshCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return json(200, {'data': {'accessToken': 'new-access', 'refreshToken': 'new-refresh'}});
      }
      final auth = o.headers['Authorization'];
      if (auth == 'Bearer old-access') {
        return json(401, {'error': {'code': 'UNAUTHENTICATED', 'message': 'expired'}});
      }
      return json(200, {'data': {'path': o.path, 'auth': auth}});
    });
    final tokens = MemoryTokenStore(access: 'old-access', refresh: 'old-refresh');
    var expired = 0;
    final api = ApiClient(baseUrl: 'http://x/v1', tokens: tokens, adapter: adapter, onSessionExpired: () => expired++);

    final results = await Future.wait([api.get('/a'), api.get('/b'), api.get('/c')]);
    expect(refreshCalls, 1);
    expect(api.interceptor.refreshCalls, 1);
    expect(results.map((r) => (r.data as Map)['auth']), everyElement('Bearer new-access'));
    expect(await tokens.readRefresh(), 'new-refresh');
    expect(expired, 0);
  });

  test('failed refresh clears tokens, signals session expiry and surfaces 401', () async {
    final adapter = FakeAdapter((o) async {
      if (o.path == '/auth/refresh') {
        return json(401, {'error': {'code': 'UNAUTHENTICATED', 'message': 'revoked'}});
      }
      return json(401, {'error': {'code': 'UNAUTHENTICATED', 'message': 'expired'}});
    });
    final tokens = MemoryTokenStore(access: 'a', refresh: 'r');
    var expired = 0;
    final api = ApiClient(baseUrl: 'http://x/v1', tokens: tokens, adapter: adapter, onSessionExpired: () => expired++);
    await expectLater(api.get('/me'), throwsA(isA<ApiException>().having((e) => e.status, 'status', 401)));
    expect(expired, 1);
    expect(await tokens.readAccess(), isNull);
  });

  test('a retried request that 401s again does not loop', () async {
    var calls = 0;
    final adapter = FakeAdapter((o) async {
      if (o.path == '/auth/refresh') return json(200, {'data': {'accessToken': 'n', 'refreshToken': 'n2'}});
      calls++;
      return json(401, {'error': {'code': 'UNAUTHENTICATED', 'message': 'nope'}});
    });
    final api = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(access: 'a', refresh: 'r'), adapter: adapter);
    await expectLater(api.get('/x'), throwsA(isA<ApiException>()));
    expect(calls, 2); // original + one retry
  });

  test('error envelope maps to ApiException with code and field issues', () async {
    final adapter = FakeAdapter((o) async => json(422, {
          'error': {
            'code': 'VALIDATION_FAILED',
            'message': 'bad',
            'details': [
              {'field': 'price', 'issue': 'too_big'}
            ]
          }
        }));
    final api = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(), adapter: adapter);
    try {
      await api.post('/salons/s/services', body: {});
      fail('should throw');
    } on ApiException catch (e) {
      expect(e.code, 'VALIDATION_FAILED');
      expect(e.status, 422);
      expect(e.fieldIssues, {'price': 'too_big'});
    }
  });

  test('success envelope exposes data and meta; auth header only on authed calls', () async {
    final adapter = FakeAdapter((o) async => json(200, {
          'data': [1, 2],
          'meta': {'nextCursor': 'abc'}
        }));
    final api = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(access: 'tok'), adapter: adapter);
    final r = await api.get('/salons/s/invoices');
    expect(r.data, [1, 2]);
    expect(r.meta['nextCursor'], 'abc');
    expect(adapter.seen.single.headers['Authorization'], 'Bearer tok');
    await api.post('/auth/login', body: {}, skipAuth: true);
    expect(adapter.seen.last.headers.containsKey('Authorization'), isFalse);
  });

  test('network failure becomes status 0 ApiException', () async {
    final adapter = FakeAdapter((o) async => throw DioException(requestOptions: o, type: DioExceptionType.connectionError));
    final api = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(), adapter: adapter);
    await expectLater(api.get('/x'), throwsA(isA<ApiException>().having((e) => e.isNetwork, 'isNetwork', true)));
  });
}
