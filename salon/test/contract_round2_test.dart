import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trim_salon/controllers/availability_gate.dart';
import 'package:trim_salon/controllers/walkin_controller.dart';
import 'package:trim_salon/core/api_client.dart';
import 'package:trim_salon/core/config.dart';
import 'package:trim_salon/core/errors.dart';
import 'package:trim_salon/core/token_store.dart';
import 'package:get/get.dart';
import 'package:trim_salon/data/models.dart';

import 'helpers/fixtures.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);
  final ResponseBody Function(RequestOptions o, int call) handler;
  int calls = 0;
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async => handler(o, ++calls);
}

ResponseBody _json(int status, Object body, {Map<String, List<String>>? headers}) => ResponseBody.fromString(jsonEncode(body), status,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
      ...?headers
    });

void main() {
  group('429 handling', () {
    test('retries honouring Retry-After (plus jitter) and then succeeds', () async {
      final waits = <Duration>[];
      final a = _Adapter((o, n) => n < 3
          ? _json(429, {'error': {'code': 'RATE_LIMITED', 'message': 'slow'}}, headers: {'retry-after': ['2']})
          : _json(200, {'data': 'ok'}));
      final api = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(), adapter: a, sleep: (d) async => waits.add(d));
      expect((await api.get('/x')).data, 'ok');
      expect(a.calls, 3);
      expect(waits.length, 2);
      for (final w in waits) {
        expect(w.inMilliseconds, inInclusiveRange(2000, 2400));
      }
    });

    test('without Retry-After uses growing backoff, gives up after 3 retries and surfaces RATE_LIMITED', () async {
      final waits = <Duration>[];
      final a = _Adapter((o, n) => _json(429, {'error': {'code': 'RATE_LIMITED', 'message': 'slow'}}));
      final api = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(), adapter: a, sleep: (d) async => waits.add(d));
      await expectLater(api.get('/x'), throwsA(isA<ApiException>().having((e) => e.isRateLimited, 'rate limited', true)));
      expect(a.calls, 4); // original + 3 retries
      expect(waits[1] > waits[0] && waits[2] > waits[1], isTrue);
    });

    test('backoff is capped for huge Retry-After values', () {
      expect(RateLimitInterceptor.backoff(0, 3600, 0).inSeconds, 20);
    });
  });

  group('availability polling', () {
    test('same query within 10 s is served from memory; force and later calls hit the API', () async {
      var now = DateTime(2026, 11, 6, 9);
      var calls = 0;
      final g = AvailabilityGate(clock: () => now);
      Future<List<Slot>> load() async {
        calls++;
        return [];
      }

      await g.fetch('k', load);
      now = now.add(const Duration(seconds: 5));
      await g.fetch('k', load);
      expect(calls, 1);
      await g.fetch('k', load, force: true);
      expect(calls, 2);
      now = now.add(AppConfig.availabilityMinGap);
      await g.fetch('k', load);
      expect(calls, 3);
    });
  });

  group('SLOT_TAKEN alternatives', () {
    test('walk-in offers server alternatives and lets the user switch to one', () async {
      final h = await signedIn('owner');
      Future<WalkInController> make() async {
        final c = WalkInController(h.repo, h.session);
        await c.load();
        c.name.value = 'Sam';
        c.toggleService('sv-4');
        c.setDate(fixedNow());
        return c;
      }

      final first = await make();
      await first.loadSlots();
      first.picked.value = first.slots.first;
      expect(await first.submit(), isTrue);

      final second = await make();
      second.slots.assignAll([first.picked.value!]);
      second.picked.value = second.slots.first;
      expect(await second.submit(), isFalse);
      expect(second.alternatives, isNotEmpty);
      expect(second.picked.value, isNull);
      final alt = second.alternatives.first;
      second.useAlternative(alt);
      expect(second.picked.value!.startsAt, alt.startsAt);
      expect(second.alternatives, isEmpty);
      expect(await second.submit(), isTrue);
    });

    test('absent details.alternatives is tolerated', () {
      expect(WalkInController.parseAlternatives(null), isEmpty);
      expect(WalkInController.parseAlternatives({'x': 1}), isEmpty);
      expect(WalkInController.parseAlternatives({'alternatives': [{'staffId': 's', 'startsAt': '2026-11-06T04:30:00Z', 'endsAt': '2026-11-06T05:00:00Z'}]}).length, 1);
    });
  });

  group('openapi shapes', () {
    test('membership carries readOnly/subscriptionStatus and falls back for non-owners', () {
      final m = Membership.fromJson({
        'salonId': 's', 'salonName': 'S', 'roleName': 'manager', 'permissions': ['booking.view'],
        'staffId': 'st', 'planCode': 'pro', 'subscriptionStatus': 'halted', 'readOnly': true,
      });
      final sub = Subscription.fromMembership(m);
      expect(sub.isReadOnly, isTrue);
      expect(sub.planCode, 'pro');
      expect(Subscription.fromMembership(Membership.fromJson({'salonId': 's', 'salonName': 'S', 'roleName': 'r', 'permissions': [], 'subscriptionStatus': 'active'})).isReadOnly, isFalse);
    });

    test('user.mustChangePassword and phone are parsed', () {
      final u = AppUser.fromJson({'id': 'u', 'fullName': 'A', 'phone': '+919800000001', 'mustChangePassword': true});
      expect(u.mustChangePassword, isTrue);
      expect(u.phone, '+919800000001');
    });

    test('legal links point at the TokenBurners legal pages', () {
      expect(AppConfig.legalPrivacyUrl, 'https://tokenburners.co.in/legal/privacy-policy');
      expect(AppConfig.legalTermsUrl, 'https://tokenburners.co.in/legal/terms-of-use');
      expect(AppConfig.legalCookiesUrl, 'https://tokenburners.co.in/legal/cookies-notice');
    });
  });
}
