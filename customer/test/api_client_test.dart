import 'package:flutter_test/flutter_test.dart';
import 'package:trim/core/api_client.dart';
import 'package:trim/core/api_exception.dart';
import 'package:trim/core/token_store.dart';

import 'helpers/fake_adapter.dart';

void main() {
  test('success envelope is unwrapped and bearer token attached', () async {
    final tokens = MemoryTokenStore(access: 'A1', refresh: 'R1');
    final ad = FakeAdapter((o) => const FakeReply(200, {'data': {'hello': 'world'}}));
    final api = ApiClient(baseUrl: 'http://x/v1', tokens: tokens, adapter: ad);
    final d = await api.get('/me');
    expect(d, {'hello': 'world'});
    expect(ad.requests.single.headers['Authorization'], 'Bearer A1');
    expect(ad.requests.single.uri.toString(), 'http://x/v1/me');
  });

  test('error envelope maps to ApiException with details', () async {
    final ad = FakeAdapter((o) => const FakeReply(422, {
          'error': {
            'code': 'VALIDATION_FAILED',
            'message': 'Bad input',
            'details': [
              {'field': 'phone', 'issue': 'Invalid phone'}
            ]
          }
        }));
    final api = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(), adapter: ad);
    try {
      await api.post('/auth/register', auth: false, body: {});
      fail('should throw');
    } on ApiException catch (e) {
      expect(e.code, 'VALIDATION_FAILED');
      expect(e.status, 422);
      expect(e.issueFor('phone'), 'Invalid phone');
    }
  });

  test('409 SLOT_TAKEN is exposed', () async {
    final ad = FakeAdapter((o) =>
        const FakeReply(409, {'error': {'code': 'SLOT_TAKEN', 'message': 'taken'}}));
    final api = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(), adapter: ad);
    ApiException? e;
    try {
      await api.post('/bookings/hold', body: {});
    } on ApiException catch (x) {
      e = x;
    }
    expect(e!.isSlotTaken, isTrue);
    expect(e.isConflict, isTrue);
  });

  test('network failure becomes NETWORK exception', () async {
    final api = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(), adapter: OfflineAdapter());
    expect(() => api.get('/me'), throwsA(isA<ApiException>().having((e) => e.isNetwork, 'isNetwork', true)));
  });

  test('Idempotency-Key header is sent', () async {
    final ad = FakeAdapter((o) => const FakeReply(200, {'data': {}}));
    final api = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(), adapter: ad);
    await api.post('/bookings/hold', idempotencyKey: 'k-1', body: {'a': 1});
    expect(ad.requests.single.headers['Idempotency-Key'], 'k-1');
  });

  group('refresh on 401', () {
    test('refreshes once then retries the original request', () async {
      final tokens = MemoryTokenStore(access: 'old', refresh: 'R1');
      var meCalls = 0;
      final ad = FakeAdapter((o) {
        if (o.path == '/auth/refresh') {
          return const FakeReply(200, {'data': {'accessToken': 'new', 'refreshToken': 'R2'}});
        }
        meCalls++;
        if (o.headers['Authorization'] == 'Bearer old') {
          return const FakeReply(401, {'error': {'code': 'UNAUTHENTICATED', 'message': 'expired'}});
        }
        return const FakeReply(200, {'data': {'ok': true}});
      });
      final api = ApiClient(baseUrl: 'http://x/v1', tokens: tokens, adapter: ad);
      final d = await api.get('/me');
      expect(d, {'ok': true});
      expect(meCalls, 2);
      expect(tokens.access, 'new');
      expect(tokens.refresh, 'R2');
    });

    test('concurrent 401s share a single in-flight refresh', () async {
      final tokens = MemoryTokenStore(access: 'old', refresh: 'R1');
      var refreshCalls = 0;
      final ad = FakeAdapter((o) async {
        if (o.path == '/auth/refresh') {
          refreshCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 50));
          return const FakeReply(200, {'data': {'accessToken': 'new', 'refreshToken': 'R2'}});
        }
        if (o.headers['Authorization'] == 'Bearer old') {
          return const FakeReply(401, {'error': {'code': 'UNAUTHENTICATED', 'message': 'expired'}});
        }
        return FakeReply(200, {'data': {'path': o.path}});
      });
      final api = ApiClient(baseUrl: 'http://x/v1', tokens: tokens, adapter: ad);
      final results = await Future.wait([api.get('/a'), api.get('/b'), api.get('/c'), api.get('/d')]);
      expect(refreshCalls, 1);
      expect(results.map((r) => (r as Map)['path']), ['/a', '/b', '/c', '/d']);
    });

    test('rejected refresh clears tokens and signals session expiry', () async {
      final tokens = MemoryTokenStore(access: 'old', refresh: 'R1');
      var expired = 0;
      final ad = FakeAdapter((o) {
        if (o.path == '/auth/refresh') {
          return const FakeReply(401, {'error': {'code': 'UNAUTHENTICATED', 'message': 'revoked'}});
        }
        return const FakeReply(401, {'error': {'code': 'UNAUTHENTICATED', 'message': 'expired'}});
      });
      final api = ApiClient(
          baseUrl: 'http://x/v1', tokens: tokens, adapter: ad, onSessionExpired: () => expired++);
      await expectLater(api.get('/me'), throwsA(isA<ApiException>().having((e) => e.isUnauthenticated, 'unauth', true)));
      expect(tokens.access, isNull);
      expect(tokens.refresh, isNull);
      expect(expired, 1);
    });

    test('auth:false requests never trigger a refresh', () async {
      final tokens = MemoryTokenStore(access: 'old', refresh: 'R1');
      final ad = FakeAdapter((o) =>
          const FakeReply(401, {'error': {'code': 'UNAUTHENTICATED', 'message': 'bad credentials'}}));
      final api = ApiClient(baseUrl: 'http://x/v1', tokens: tokens, adapter: ad);
      await expectLater(api.post('/auth/login', auth: false, body: {}), throwsA(isA<ApiException>()));
      expect(ad.requests.where((r) => r.path == '/auth/refresh'), isEmpty);
      expect(tokens.refresh, 'R1');
    });

    test('a retried request that 401s again does not loop', () async {
      final tokens = MemoryTokenStore(access: 'old', refresh: 'R1');
      var calls = 0;
      final ad = FakeAdapter((o) {
        if (o.path == '/auth/refresh') {
          return const FakeReply(200, {'data': {'accessToken': 'new', 'refreshToken': 'R2'}});
        }
        calls++;
        return const FakeReply(401, {'error': {'code': 'UNAUTHENTICATED', 'message': 'nope'}});
      });
      final api = ApiClient(baseUrl: 'http://x/v1', tokens: tokens, adapter: ad);
      await expectLater(api.get('/me'), throwsA(isA<ApiException>()));
      expect(calls, 2);
    });
  });

  group('429 handling', () {
    test('GET honours Retry-After, retries with jitter, then succeeds', () async {
      var calls = 0;
      final waits = <Duration>[];
      final ad = FakeAdapter((o) {
        calls++;
        if (calls < 3) {
          return const FakeReply(429, {'error': {'code': 'RATE_LIMITED', 'message': 'slow down'}}, {'retry-after': '2'});
        }
        return const FakeReply(200, {'data': {'ok': true}});
      });
      final api = ApiClient(
          baseUrl: 'http://x/v1', tokens: MemoryTokenStore(), adapter: ad,
          sleep: (d) async => waits.add(d));
      expect(await api.get('/discover/salons'), {'ok': true});
      expect(calls, 3);
      expect(waits, hasLength(2));
      for (final w in waits) {
        expect(w, greaterThanOrEqualTo(const Duration(seconds: 2)));
        expect(w, lessThan(const Duration(milliseconds: 2400)));
      }
    });

    test('GET gives up after bounded retries with a friendly message', () async {
      var calls = 0;
      final ad = FakeAdapter((o) {
        calls++;
        return const FakeReply(429, {'error': {'code': 'RATE_LIMITED', 'message': 'x'}}, {'retry-after': '30'});
      });
      final api = ApiClient(
          baseUrl: 'http://x/v1', tokens: MemoryTokenStore(), adapter: ad, sleep: (d) async {});
      try {
        await api.get('/x');
        fail('should throw');
      } on ApiException catch (e) {
        expect(e.isRateLimited, isTrue);
        expect(e.retryAfterSec, 30);
        expect(e.message, contains('30 seconds'));
      }
      expect(calls, 1 + ApiClient.maxGetRetries);
    });

    test('exponential backoff without Retry-After is capped', () {
      final api = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(), adapter: FakeAdapter((o) => const FakeReply(200)));
      expect(api.retryDelay(0, null), lessThan(const Duration(milliseconds: 1000)));
      expect(api.retryDelay(1, null), greaterThanOrEqualTo(const Duration(seconds: 1)));
      expect(api.retryDelay(0, 600), ApiClient.maxRetryWait);
    });

    test('writes are never retried on 429', () async {
      var calls = 0;
      final ad = FakeAdapter((o) {
        calls++;
        return const FakeReply(429, {'error': {'code': 'RATE_LIMITED', 'message': 'x'}}, {'retry-after': '3'});
      });
      final api = ApiClient(
          baseUrl: 'http://x/v1', tokens: MemoryTokenStore(), adapter: ad, sleep: (d) async {});
      await expectLater(api.post('/bookings/hold', body: {}),
          throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('3 seconds'))));
      expect(calls, 1);
    });
  });

  test('newIdempotencyKey is a v4 uuid and unique', () {
    final a = newIdempotencyKey(), b = newIdempotencyKey();
    expect(a, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(a, isNot(b));
  });

}
