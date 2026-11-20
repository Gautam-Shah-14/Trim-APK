import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:trim/core/api_client.dart';
import 'package:trim/core/api_exception.dart';
import 'package:trim/core/token_store.dart';
import 'package:trim/data/models.dart';
import 'package:trim/data/remote_repositories.dart';
import 'package:trim/studio/face_shape.dart';

import 'helpers/fake_adapter.dart';

ApiClient clientWith(FakeAdapter ad, {MemoryTokenStore? tokens}) => ApiClient(
    baseUrl: 'http://x/v1', tokens: tokens ?? MemoryTokenStore(access: 'A', refresh: 'R'), adapter: ad);

final bundled = File('assets/data/hairstyles.json').readAsStringSync();

void main() {
  group('RemoteAuthRepository', () {
    test('login posts customer_app client and stores tokens', () async {
      final tokens = MemoryTokenStore();
      final ad = FakeAdapter((o) => const FakeReply(200, {
            'data': {
              'accessToken': 'acc',
              'refreshToken': 'ref',
              'user': {'id': 'u1', 'fullName': 'Asha'},
              'memberships': []
            }
          }));
      final repo = RemoteAuthRepository(clientWith(ad, tokens: tokens));
      final result = await repo.login('+919999900000', 'Passw0rd1');
      expect(result.user!.fullName, 'Asha');
      expect(tokens.access, 'acc');
      expect(tokens.refresh, 'ref');
      final req = ad.requests.single;
      expect(req.path, '/auth/login');
      expect(req.data, containsPair('client', 'customer_app'));
      expect(req.data, containsPair('identifier', '+919999900000'));
      expect(req.headers.containsKey('Authorization'), isFalse);
    });

    test('register returns tokens (AuthResult); omits empty email; sends client', () async {
      final tokens = MemoryTokenStore();
      final ad = FakeAdapter((o) => const FakeReply(201, {
            'data': {
              'accessToken': 'a', 'refreshToken': 'r', 'expiresIn': 900,
              'user': {'id': 'u1', 'fullName': 'Asha', 'role': 'customer'}, 'memberships': []
            }
          }));
      final repo = RemoteAuthRepository(clientWith(ad, tokens: tokens));
      final u = await repo.register(fullName: 'Asha', phone: '+919999900000', password: 'Passw0rd1');
      expect(ad.requests, hasLength(1));
      expect(ad.requests.single.path, '/auth/register');
      expect(ad.requests.single.data, isNot(contains('email')));
      expect(ad.requests.single.data, containsPair('phone', '+919999900000'));
      expect(ad.requests.single.data, containsPair('client', 'customer_app'));
      expect(u.fullName, 'Asha');
      expect(tokens.access, 'a');
      expect(tokens.refresh, 'r');
    });

    test('me() reads {user, memberships} and tolerates a bare user', () async {
      var shape = 0;
      final ad = FakeAdapter((o) => shape == 0
          ? const FakeReply(200, {'data': {'user': {'id': 'u1', 'fullName': 'A', 'avatarMediaId': 'm9'}, 'memberships': []}})
          : const FakeReply(200, {'data': {'id': 'u1', 'fullName': 'B'}}));
      final repo = RemoteAuthRepository(clientWith(ad));
      final a = await repo.me();
      expect(a.fullName, 'A');
      expect(a.avatarMediaId, 'm9');
      shape = 1;
      expect((await repo.me()).fullName, 'B');
    });

    test('logout clears tokens even if the API fails', () async {
      final tokens = MemoryTokenStore(access: 'a', refresh: 'r');
      final repo = RemoteAuthRepository(clientWith(FakeAdapter((o) => const FakeReply(500)), tokens: tokens));
      await repo.logout();
      expect(tokens.refresh, isNull);
    });
  });

  group('RemoteDiscoverRepository', () {
    test('salons: query params, cursor and parsing', () async {
      final ad = FakeAdapter((o) => const FakeReply(200, {
            'data': [
              {'id': 's1', 'name': 'Golden', 'city': 'Pune', 'distanceKm': 1.2, 'ratingAvg': '4.50', 'ratingCount': 10, 'logoMediaId': 'm1', 'startingPricePaise': 15000, 'categories': ['Hair']}
            ],
            'meta': {'nextCursor': 'abc'}
          }));
      final repo = RemoteDiscoverRepository(clientWith(ad));
      final p = await repo.salons(lat: 18.5, lng: 73.8, radiusKm: 10, q: 'hair', sort: 'rating');
      expect(p.items.single.name, 'Golden');
      expect(p.items.single.logoMediaId, 'm1');
      expect(p.items.single.rating, 4.5);
      expect(p.items.single.reviewCount, 10);
      expect(p.items.single.minPricePaise, 15000);
      expect(p.items.single.categories, ['Hair']);
      expect(p.nextCursor, 'abc');
      final q = ad.requests.single.queryParameters;
      expect(q['lat'], 18.5);
      expect(q['q'], 'hair');
      expect(q['sort'], 'rating');
      expect(q['limit'], 20);
      expect(q.containsKey('category'), isFalse);
    });

    test('salons: templateId is forwarded', () async {
      final ad = FakeAdapter((o) => const FakeReply(200, {'data': [], 'meta': {'nextCursor': null}}));
      await RemoteDiscoverRepository(clientWith(ad)).salons(templateId: 'tpl-1');
      expect(ad.requests.single.queryParameters['templateId'], 'tpl-1');
    });

    test('availability: serviceIds joined, date formatted, slots parsed', () async {
      final ad = FakeAdapter((o) => const FakeReply(200, {
            'data': {
              'slots': [
                {'staffId': 'st1', 'startsAt': '2026-11-02T04:30:00.000Z', 'endsAt': '2026-11-02T05:00:00.000Z'}
              ]
            }
          }));
      final repo = RemoteDiscoverRepository(clientWith(ad));
      final slots = await repo.availability(
          salonId: 's1', serviceIds: ['a', 'b'], date: DateTime(2026, 11, 2));
      expect(slots.single.staffId, 'st1');
      expect(slots.single.startsAt.isUtc, isTrue);
      final r = ad.requests.single;
      expect(r.path, '/salons/s1/availability');
      expect(r.queryParameters['serviceIds'], 'a,b');
      expect(r.queryParameters['date'], '2026-11-02');
    });

    test('salon detail parses services and staff', () async {
      final ad = FakeAdapter((o) => const FakeReply(200, {
            'data': {
              'id': 's1', 'name': 'Golden', 'rating': 4.0, 'reviewCount': 2,
              'services': [
                {'id': 'v1', 'name': 'Haircut', 'category': 'Hair', 'durationMin': 30, 'pricePaise': 30000}
              ],
              'staff': [
                {'id': 'st1', 'displayName': 'Aarav', 'serviceIds': ['v1']}
              ],
              'hours': [
                {'weekday': 1, 'opens': '10:00', 'closes': '20:00', 'isClosed': false}
              ]
            }
          }));
      final d = await RemoteDiscoverRepository(clientWith(ad)).salon('s1');
      expect(d.services.single.pricePaise, 30000);
      expect(d.staff.single.serviceIds, ['v1']);
      expect(d.hours.single.opens, '10:00');
      expect(d.categories, ['Hair']);
    });

    test('404 surfaces as NOT_FOUND', () async {
      final ad = FakeAdapter((o) =>
          const FakeReply(404, {'error': {'code': 'NOT_FOUND', 'message': 'Salon not found'}}));
      await expectLater(RemoteDiscoverRepository(clientWith(ad)).salon('zz'),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', 'NOT_FOUND')));
    });
  });

  group('RemoteBookingRepository', () {
    final bookingJson = {
      'id': 'b1', 'salonId': 's1', 'staffId': 'st1', 'status': 'held',
      'startsAt': '2026-11-02T04:30:00.000Z', 'endsAt': '2026-11-02T05:00:00.000Z',
      'totalDurationMin': 30, 'totalPricePaise': 30000, 'holdExpiresAt': '2026-11-02T04:05:00.000Z',
    };

    test('hold sends body, UTC time and idempotency key', () async {
      final ad = FakeAdapter((o) => FakeReply(201, {'data': bookingJson}));
      final repo = RemoteBookingRepository(clientWith(ad));
      final b = await repo.hold(
        salonId: 's1', staffId: 'st1', serviceIds: ['v1'],
        startsAt: DateTime.utc(2026, 11, 2, 4, 30), idempotencyKey: 'key-1');
      expect(b.status, BookingStatus.held);
      expect(b.holdExpiresAt, isNotNull);
      final r = ad.requests.single;
      expect(r.headers['Idempotency-Key'], 'key-1');
      expect(r.data, {'salonId': 's1', 'staffId': 'st1', 'serviceIds': ['v1'], 'startsAt': '2026-11-02T04:30:00.000Z'});
    });

    test('hold 409 SLOT_TAKEN is thrown as ApiException', () async {
      final ad = FakeAdapter((o) =>
          const FakeReply(409, {'error': {'code': 'SLOT_TAKEN', 'message': 'taken'}}));
      await expectLater(
          RemoteBookingRepository(clientWith(ad)).hold(
              salonId: 's', staffId: 'x', serviceIds: ['v'], startsAt: DateTime.now(), idempotencyKey: 'k'),
          throwsA(isA<ApiException>().having((e) => e.isSlotTaken, 'slotTaken', true)));
    });

    test('confirm 409 HOLD_EXPIRED', () async {
      final ad = FakeAdapter((o) =>
          const FakeReply(409, {'error': {'code': 'HOLD_EXPIRED', 'message': 'expired'}}));
      await expectLater(RemoteBookingRepository(clientWith(ad)).confirm('b1', idempotencyKey: 'k'),
          throwsA(isA<ApiException>().having((e) => e.isHoldExpired, 'expired', true)));
    });

    test('cancel sends an (empty) JSON body as the API requires', () async {
      final ad = FakeAdapter((o) => FakeReply(200, {'data': {...bookingJson, 'status': 'cancelled'}}));
      final b = await RemoteBookingRepository(clientWith(ad)).cancel('b1');
      expect(b.status, BookingStatus.cancelled);
      expect(ad.requests.single.data, <String, dynamic>{});
    });

    test('hasReview and createdAt are parsed', () async {
      final ad = FakeAdapter((o) => FakeReply(200, {
            'data': {...bookingJson, 'status': 'completed', 'hasReview': true, 'createdAt': '2026-11-02T04:00:00.000Z',
              'items': [{'serviceId': 'v1', 'name': 'Haircut', 'durationMin': 30, 'pricePaise': 30000}]}
          }));
      final b = await RemoteBookingRepository(clientWith(ad)).get('b1');
      expect(b.reviewed, isTrue);
      expect(b.createdAt, isNotNull);
      expect(b.items.single.name, 'Haircut');
    });

    test('409 SLOT_TAKEN carries alternatives; absence is tolerated', () async {
      var withAlts = true;
      final ad = FakeAdapter((o) => FakeReply(409, {
            'error': {
              'code': 'SLOT_TAKEN',
              'message': 'taken',
              if (withAlts)
                'details': {
                  'alternatives': [
                    {'staffId': 'st2', 'startsAt': '2026-11-02T05:00:00.000Z', 'endsAt': '2026-11-02T05:30:00.000Z'}
                  ]
                }
            }
          }));
      final repo = RemoteBookingRepository(clientWith(ad));
      Future<ApiException> run() async {
        try {
          await repo.hold(salonId: 's', staffId: 'x', serviceIds: ['v'], startsAt: DateTime.now(), idempotencyKey: 'k');
        } on ApiException catch (e) {
          return e;
        }
        throw StateError('no throw');
      }
      final a = await run();
      expect(a.alternatives.single.staffId, 'st2');
      withAlts = false;
      expect((await run()).alternatives, isEmpty);
    });

    test('reason CANCEL_CUTOFF is exposed; hold cap reasons get clear wording', () async {
      var reason = 'CANCEL_CUTOFF';
      final ad = FakeAdapter((o) => FakeReply(409, {'error': {'code': 'CONFLICT', 'message': 'raw', 'reason': reason}}));
      final repo = RemoteBookingRepository(clientWith(ad));
      Future<ApiException> run() async {
        try {
          await repo.cancel('b1');
        } on ApiException catch (e) {
          return e;
        }
        throw StateError('no throw');
      }
      expect((await run()).reason, 'CANCEL_CUTOFF');
      reason = 'ACTIVE_HOLDS_LIMIT';
      expect((await run()).message, contains('maximum number of slots on hold'));
      reason = 'ACTIVE_BOOKINGS_LIMIT';
      expect((await run()).message, contains('limit of active bookings'));
    });

    test('confirm returns qrToken; list passes status', () async {
      final ad = FakeAdapter((o) {
        if (o.path == '/bookings') return FakeReply(200, {'data': [{...bookingJson, 'status': 'confirmed'}], 'meta': {}});
        return FakeReply(200, {'data': {...bookingJson, 'status': 'confirmed', 'qrToken': 'tok.sig'}});
      });
      final repo = RemoteBookingRepository(clientWith(ad));
      final c = await repo.confirm('b1', idempotencyKey: 'k2');
      expect(c.qrToken, 'tok.sig');
      expect(c.status, BookingStatus.confirmed);
      final l = await repo.list(status: 'confirmed');
      expect(l.items.single.status, BookingStatus.confirmed);
      expect(ad.requests.last.queryParameters['status'], 'confirmed');
    });

    test('review posts rating and trimmed comment', () async {
      final ad = FakeAdapter((o) => const FakeReply(201, {'data': {}}));
      await RemoteBookingRepository(clientWith(ad)).review('b1', 5, '  great  ');
      expect(ad.requests.single.data, {'rating': 5, 'comment': 'great'});
    });
  });

  group('HairstyleRepositoryImpl', () {
    HairstyleRepositoryImpl repoWith(ApiClient? api, Map<String, String> cache) => HairstyleRepositoryImpl(
          api: api,
          loadBundled: () async => bundled,
          readCache: (k) async => cache[k],
          writeCache: (k, v) async => cache[k] = v,
        );

    test('uses network, sends faceShape + audience and caches', () async {
      final cache = <String, String>{};
      final ad = FakeAdapter((o) => const FakeReply(200, {
            'data': [
              {'id': 'x1', 'name': 'Net Style', 'audience': 'men', 'faceShapes': ['Oval'], 'length': 'short', 'description': 'd', 'serviceTemplateIds': ['t1', 't2']}
            ]
          }));
      final r = await repoWith(clientWith(ad), cache).list(faceShape: 'Oval', audience: 'men');
      expect(r.single.name, 'Net Style');
      expect(r.single.serviceTemplateIds, ['t1', 't2']);
      expect(ad.requests.single.queryParameters, {'faceShape': 'Oval', 'audience': 'men'});
      expect(cache.keys, contains('hairstyles.Oval.men'));
    });

    test('offline: falls back to cached response', () async {
      final cache = {
        'hairstyles.Round.all': jsonEncode([
          {'id': 'c1', 'name': 'Cached', 'audience': 'women', 'faceShapes': ['Round'], 'length': 'long', 'description': ''}
        ])
      };
      final api = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(), adapter: OfflineAdapter());
      final r = await repoWith(api, cache).list(faceShape: 'Round');
      expect(r.single.name, 'Cached');
    });

    test('offline with no cache: bundled JSON filtered by shape and audience', () async {
      final api = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(), adapter: OfflineAdapter());
      final r = await repoWith(api, {}).list(faceShape: 'Heart', audience: 'women');
      expect(r, isNotEmpty);
      expect(r.every((h) => h.faceShapes.contains('Heart')), isTrue);
      expect(r.every((h) => h.audience == 'women' || h.audience == 'unisex'), isTrue);
    });

    test('server 5xx also falls back; 4xx is surfaced', () async {
      final bad = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(),
          adapter: FakeAdapter((o) => const FakeReply(503, {'error': {'code': 'UNKNOWN', 'message': 'down'}})));
      expect(await repoWith(bad, {}).list(faceShape: 'Oval'), isNotEmpty);
      final bad2 = ApiClient(baseUrl: 'http://x/v1', tokens: MemoryTokenStore(),
          adapter: FakeAdapter((o) => const FakeReply(422, {'error': {'code': 'VALIDATION_FAILED', 'message': 'faceShape'}})));
      await expectLater(repoWith(bad2, {}).list(faceShape: 'Nope'), throwsA(isA<ApiException>()));
    });

    test('no API (mock mode) uses bundled only', () async {
      expect(await repoWith(null, {}).list(faceShape: 'Square'), isNotEmpty);
    });
  });

  group('bundled hairstyles.json', () {
    final list = (jsonDecode(bundled) as List).map((e) => Hairstyle.fromJson(e as Map<String, dynamic>)).toList();

    test('has at least 40 styles with unique ids', () {
      expect(list.length, greaterThanOrEqualTo(40));
      expect(list.map((h) => h.id).toSet().length, list.length);
    });
    test('covers men, women and unisex', () {
      for (final a in ['men', 'women', 'unisex']) {
        expect(list.where((h) => h.audience == a), isNotEmpty, reason: a);
      }
    });
    test('every face shape has styles for each audience', () {
      for (final s in FaceShape.values) {
        for (final a in ['men', 'women', 'unisex']) {
          expect(list.where((h) => h.faceShapes.contains(s.label) && h.audience == a), isNotEmpty,
              reason: '${s.label}/$a');
        }
      }
    });
    test('fields are well-formed', () {
      for (final h in list) {
        expect(h.name, isNotEmpty);
        expect(h.description, isNotEmpty);
        expect(h.serviceNames, isNotEmpty, reason: h.name);
        expect(['short', 'medium', 'long'], contains(h.length));
        expect(['low', 'medium', 'high'], contains(h.maintenance));
        expect(h.faceShapes.every((f) => FaceShapeLabel.fromLabel(f) != null), isTrue);
      }
    });
  });

  group('formatting', () {
    test('formatPaise and duration', () {
      expect(formatPaise(30000), '₹300');
      expect(formatPaise(129950), '₹1,299.50');
      expect(formatDuration(45), '45 min');
      expect(formatDuration(90), '1 hr 30 min');
      expect(formatDuration(120), '2 hr');
    });
  });
}
