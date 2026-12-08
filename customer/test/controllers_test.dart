import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:trim/core/validators.dart';
import 'package:trim/data/mock_repositories.dart';
import 'package:trim/data/models.dart';
import 'package:trim/data/remote_repositories.dart';
import 'package:trim/data/repositories.dart';
import 'package:trim/app/config.dart';
import 'package:trim/features/auth/auth_controller.dart';
import 'package:trim/features/booking/booking_flow_controller.dart';
import 'package:trim/features/booking/bookings_controller.dart';
import 'package:trim/features/studio/style_studio_controller.dart';
import 'package:trim/services/services.dart';
import 'package:trim/studio/face_shape.dart';

import 'face_shape_test.dart' show synth, canonical;

int _keySeq = 0;

class Clock {
  DateTime t = DateTime(2026, 11, 2, 8, 0);
  DateTime call() => t;
}

void main() {
  group('Validators', () {
    test('phone normalisation', () {
      expect(Validators.normalizePhone('98765 43210'), '+919876543210');
      expect(Validators.normalizePhone('+919876543210'), '+919876543210');
      expect(Validators.normalizePhone('09876543210'), '+919876543210');
      expect(Validators.normalizePhone('12345'), isNull);
    });
    test('identifier / password / name messages', () {
      expect(Validators.identifier(''), isNotNull);
      expect(Validators.identifier('abc@'), 'Enter a valid email address');
      expect(Validators.identifier('a@b.co'), isNull);
      expect(Validators.identifier('9876543210'), isNull);
      expect(Validators.newPassword('short1'), 'Use at least 8 characters');
      expect(Validators.newPassword('12345678'), 'Include at least one letter');
      expect(Validators.newPassword('abcdefgh'), 'Include at least one number');
      expect(Validators.newPassword('abcdefg1'), isNull);
      expect(Validators.fullName(' '), 'Enter your name');
    });
  });

  test('legal links point at the TokenBurners pages and contain no personal name', () {
    expect(AppConfig.privacyUrl, 'https://tokenburners.co.in/legal/privacy-policy');
    expect(AppConfig.termsUrl, 'https://tokenburners.co.in/legal/terms-of-use');
    expect(AppConfig.cookiesUrl, 'https://tokenburners.co.in/legal/cookies-notice');
    expect(legalLinks.map((l) => l.url), [AppConfig.privacyUrl, AppConfig.termsUrl, AppConfig.cookiesUrl]);
    final all = [...legalLinks, ...productNotices].map((l) => '${l.title} ${l.url}').join(' ').toLowerCase();
    expect(all, isNot(contains('sole')));
    expect(all, isNot(contains('trading as')));
  });

  group('AuthController', () {
    late MockBackend be;
    late AuthController auth;
    setUp(() {
      be = MockBackend(latency: Duration.zero);
      auth = AuthController(MockAuthRepository(be), MemoryStore());
    });

    test('login success sets signed-in state and user', () async {
      expect(await auth.login('9876543210', 'Passw0rd1'), isTrue);
      expect(auth.isSignedIn, isTrue);
      expect(auth.user.value?.fullName, 'Demo Customer');
      expect(auth.busy.value, isFalse);
    });

    test('login failure exposes the server message', () async {
      expect(await auth.login('a@b.co', 'wrong'), isFalse);
      expect(auth.isSignedIn, isFalse);
      expect(auth.error.value, contains('Incorrect'));
    });

    test('register signs in with the entered name', () async {
      expect(await auth.registerWithEmail(fullName: 'Asha Rao', email: 'asha@x.co', password: 'Passw0rd1'), isTrue);
      expect(auth.user.value?.fullName, 'Asha Rao');
    });

    test('bootstrap: onboarding first, then login, then home', () async {
      expect(await auth.bootstrap(), '/onboarding');
      await auth.markOnboarded();
      expect(await auth.bootstrap(), '/login');
      await auth.login('a@b.co', 'Passw0rd1');
      expect(await auth.bootstrap(), '/home');
    });
  });

  group('BookingFlowController', () {
    late Clock clock;
    late MockBackend be;
    late BookingFlowController c;

    BookingFlowController make({List<String> pre = const ['sv1']}) => BookingFlowController(
          discover: MockDiscoverRepository(be),
          bookings: MockBookingRepository(be),
          salon: be.detail('sa1'),
          preselected: pre,
          clock: clock.call,
          autoTick: false,
          keyGen: () => 'key-${++_keySeq}',
        );

    setUp(() {
      clock = Clock();
      be = MockBackend(now: clock.call, latency: Duration.zero);
      c = make();
      c.date.value = DateTime(2026, 11, 2);
    });

    test('services -> staff eligibility and totals', () {
      expect(c.totalPaise, 30000);
      expect(c.totalMinutes, 30);
      c.toggleService('sv5'); // facial: only Meera
      expect(c.eligibleStaff.map((s) => s.id), ['st2']);
      c.chooseStaff('st2');
      c.toggleService('sv3'); // beard trim: Meera cannot -> nobody
      expect(c.eligibleStaff, isEmpty);
      expect(c.staffId.value, isNull);
    });

    test('loads slots in the future only and dedupes "any" times', () async {
      await c.loadSlots();
      expect(c.slotsState.value, ViewState.ready);
      expect(c.slots.every((s) => s.startsAt.isAfter(clock.t.toUtc())), isTrue);
      expect(c.displaySlots.length, lessThan(c.slots.length));
    });

    test('hold starts a 5-minute countdown; tick updates it', () async {
      await c.loadSlots();
      c.selectSlot(c.slots.first);
      expect(await c.hold(), isTrue);
      expect(c.phase.value, FlowPhase.held);
      expect(c.step.value, 3);
      expect(c.remaining.value, const Duration(minutes: 5));
      expect(c.countdownLabel, '05:00');
      clock.t = clock.t.add(const Duration(minutes: 3, seconds: 20));
      c.tick();
      expect(c.remaining.value, const Duration(minutes: 1, seconds: 40));
      expect(c.countdownLabel, '01:40');
      expect(c.phase.value, FlowPhase.held);
    });

    test('hold expiry flips to expired and blocks confirm', () async {
      await c.loadSlots();
      c.selectSlot(c.slots.first);
      await c.hold();
      clock.t = clock.t.add(const Duration(minutes: 5, seconds: 1));
      c.tick();
      expect(c.phase.value, FlowPhase.expired);
      expect(c.remaining.value, Duration.zero);
      expect(c.message.value, contains('expired'));
      expect(await c.confirm(), isFalse);
      expect(c.phase.value, FlowPhase.expired);
    });

    test('confirm success yields a QR token', () async {
      await c.loadSlots();
      c.selectSlot(c.slots.first);
      await c.hold();
      expect(await c.confirm(), isTrue);
      expect(c.phase.value, FlowPhase.confirmed);
      expect(c.booking.value!.status, BookingStatus.confirmed);
      expect(c.booking.value!.qrToken, isNotNull);
    });

    test('server-side HOLD_EXPIRED on confirm is handled', () async {
      final fixed = DateTime(2026, 11, 2, 8, 0);
      final cc = BookingFlowController(
        discover: MockDiscoverRepository(be),
        bookings: MockBookingRepository(be),
        salon: be.detail('sa1'),
        preselected: const ['sv1'],
        clock: () => fixed, // client clock lags behind the server
        autoTick: false,
      );
      cc.date.value = DateTime(2026, 11, 2);
      await cc.loadSlots();
      cc.selectSlot(cc.slots.first);
      await cc.hold();
      clock.t = clock.t.add(const Duration(minutes: 6)); // server time passes
      expect(await cc.confirm(), isFalse);
      expect(cc.phase.value, FlowPhase.expired);
      expect(cc.message.value, contains('expired'));
    });

    test('409 SLOT_TAKEN: message shown, slot cleared, slots reloaded', () async {
      await c.loadSlots();
      final slot = c.slots.firstWhere((s) => s.staffId == 'st1');
      // Another customer takes the same staff/time first.
      final other = make();
      other.date.value = DateTime(2026, 11, 2);
      await other.loadSlots();
      other.selectSlot(other.slots.firstWhere((s) => s.startsAt == slot.startsAt && s.staffId == 'st1'));
      expect(await other.hold(), isTrue);

      c.selectSlot(slot);
      expect(await c.hold(), isFalse);
      expect(c.phase.value, FlowPhase.selecting);
      expect(c.message.value, contains('just booked'));
      expect(c.selectedSlot.value, isNull);
      expect(c.slots.any((s) => s.staffId == 'st1' && s.startsAt == slot.startsAt), isFalse);
      expect(c.step.value, isNot(3));
    });

    test('every hold attempt sends an idempotency key', () async {
      final keys = <String>[];
      final bk = MockBookingRepository(be);
      final spy = _SpyBookings(bk, keys);
      final cc = BookingFlowController(
        discover: MockDiscoverRepository(be),
        bookings: spy,
        salon: be.detail('sa1'),
        preselected: const ['sv1'],
        clock: clock.call,
        autoTick: false,
      );
      cc.date.value = DateTime(2026, 11, 2);
      await cc.loadSlots();
      cc.selectSlot(cc.slots.first);
      await cc.hold();
      await cc.releaseHold();
      cc.selectSlot(cc.slots.first);
      await cc.hold();
      expect(keys.length, 2);
      expect(keys.every((k) => k.isNotEmpty), isTrue);
    });

    test('SLOT_TAKEN with alternatives: chips offered, no refetch, one tap holds one', () async {
      await c.loadSlots();
      final slot = c.slots.firstWhere((s) => s.staffId == 'st1');
      final other = make();
      other.date.value = DateTime(2026, 11, 2);
      await other.loadSlots();
      other.selectSlot(other.slots.firstWhere((s) => s.startsAt == slot.startsAt && s.staffId == 'st1'));
      await other.hold();

      c.selectSlot(slot);
      expect(await c.hold(), isFalse);
      expect(c.alternatives, isNotEmpty);
      expect(c.alternatives.every((a) => !a.startsAt.isBefore(slot.startsAt)), isTrue);
      final alt = c.alternatives.first;
      expect(await c.holdAlternative(alt), isTrue);
      expect(c.phase.value, FlowPhase.held);
      expect(c.booking.value!.startsAt, alt.startsAt);
      expect(c.alternatives, isEmpty);
    });

    test('availability is not refetched more often than every 10 s unless forced', () async {
      var loads = 0;
      final cc = BookingFlowController(
        discover: _CountingDiscover(MockDiscoverRepository(be), () => loads++),
        bookings: MockBookingRepository(be),
        salon: be.detail('sa1'),
        preselected: const ['sv1'],
        clock: clock.call,
        autoTick: false,
      );
      cc.date.value = DateTime(2026, 11, 2);
      await cc.loadSlots();
      await cc.refreshOnFocus();
      expect(loads, 1);
      clock.t = clock.t.add(const Duration(seconds: 11));
      await cc.refreshOnFocus();
      expect(loads, 2);
      await cc.loadSlots(force: true);
      expect(loads, 3);
    });

    test('countdown follows the server hold time even with a skewed device clock', () async {
      final serverClock = Clock();
      final skewedBe = MockBackend(now: serverClock.call, latency: Duration.zero);
      var device = serverClock.t.subtract(const Duration(minutes: 20)); // device is 20 min slow
      final cc = BookingFlowController(
        discover: MockDiscoverRepository(skewedBe),
        bookings: MockBookingRepository(skewedBe),
        salon: skewedBe.detail('sa1'),
        preselected: const ['sv1'],
        clock: () => device,
        autoTick: false,
      );
      cc.date.value = DateTime(2026, 11, 2);
      await cc.loadSlots();
      cc.selectSlot(cc.slots.first);
      await cc.hold();
      expect(cc.remaining.value, const Duration(minutes: 5));
      device = device.add(const Duration(minutes: 5, seconds: 1));
      cc.tick();
      expect(cc.phase.value, FlowPhase.expired);
    });

    test('releaseHold cancels the hold and returns to selection', () async {
      await c.loadSlots();
      c.selectSlot(c.slots.first);
      await c.hold();
      c.step.value = 3;
      await c.back();
      expect(c.phase.value, FlowPhase.selecting);
      expect(c.booking.value, isNull);
      expect(c.step.value, 2);
    });
  });

  group('BookingsController', () {
    test('splits upcoming/past, flags unreviewed visits and cancels', () async {
      final clock = Clock();
      final be = MockBackend(now: clock.call, latency: Duration.zero);
      final c = BookingsController(MockBookingRepository(be), clock: clock.call);
      await c.load();
      expect(c.state.value, ViewState.ready);
      expect(c.upcoming.map((b) => b.id), ['bk-up']);
      expect(c.past.map((b) => b.id), ['bk-done']);
      expect(c.toReview.map((b) => b.id), ['bk-done']);

      expect(await c.submitReview(c.past.first, 5, 'nice'), isNull);
      expect(c.toReview, isEmpty);

      expect(await c.cancel(c.upcoming.first), isNull);
      expect(c.upcoming, isEmpty);
    });

    test('cancel inside the 2h cutoff is rejected', () async {
      final clock = Clock();
      final be = MockBackend(now: clock.call, latency: Duration.zero);
      final c = BookingsController(MockBookingRepository(be), clock: clock.call);
      await c.load();
      clock.t = be.bookings['bk-up']!.startsAt.subtract(const Duration(minutes: 30));
      final err = await c.cancel(c.upcoming.first);
      expect(err, contains('2 hours'));
      expect(c.upcoming, hasLength(1));
    });
  });

  group('StyleStudioController', () {
    final bundled = File('assets/data/hairstyles.json').readAsStringSync();
    StyleStudioController make(FaceAnalysis a) => StyleStudioController(
          photos: _FakePhotos(),
          analyzer: _FakeAnalyzer(a),
          hairstyles: HairstyleRepositoryImpl(
              api: null,
              loadBundled: () async => bundled,
              readCache: (_) async => null,
              writeCache: (_, _) async {}),
          gallery: _FakeGallery(),
        );

    FaceAnalysis face(FaceShape s, {int count = 1, double? brightness = 0.5}) {
      final sp = canonical[s]!;
      return FaceAnalysis(
          faceCount: count,
          landmarks: synth(length: sp.l, forehead: sp.f, jaw: sp.j, jawY: sp.jy),
          imageWidth: 1000,
          imageHeight: 1000,
          brightness: brightness);
    }

    test('good photo -> result + suggestions for that shape', () async {
      final c = make(face(FaceShape.square));
      await c.analyze('p.jpg');
      expect(c.phase.value, StudioPhase.result);
      expect(c.shape.value, FaceShape.square);
      expect(c.stylesState.value, ViewState.ready);
      expect(c.styles.every((h) => h.faceShapes.contains('Square')), isTrue);
    });

    test('quality gate failure blocks analysis', () async {
      final c = make(face(FaceShape.oval, count: 2));
      await c.analyze('p.jpg');
      expect(c.phase.value, StudioPhase.failed);
      expect(c.report.value!.issues, [QualityIssue.multipleFaces]);
      expect(c.result.value, isNull);
    });

    test('override reloads suggestions; audience filter includes unisex', () async {
      final c = make(face(FaceShape.oval));
      await c.analyze('p.jpg');
      await c.overrideShape(FaceShape.heart);
      expect(c.overridden.value, isTrue);
      expect(c.styles.every((h) => h.faceShapes.contains('Heart')), isTrue);
      await c.setAudience('men');
      expect(c.styles.every((h) => h.audience == 'men' || h.audience == 'unisex'), isTrue);
      expect(c.styles.any((h) => h.audience == 'men'), isTrue);
      await c.setAudience('unisex');
      expect(c.styles.every((h) => h.audience == 'unisex'), isTrue);
    });

    test('manual shape selection works without a photo', () async {
      final c = make(face(FaceShape.oval));
      await c.chooseManually(FaceShape.round);
      expect(c.phase.value, StudioPhase.result);
      expect(c.photoPath.value, isNull);
      expect(c.styles, isNotEmpty);
    });

    test('saveLook reports gallery permission errors', () async {
      final c = make(face(FaceShape.oval));
      final g = c.gallery as _FakeGallery;
      expect(await c.saveLook(Uint8List(3), 'Classic Taper'), isNull);
      expect(g.lastName, startsWith('trim_look_classic_taper_'));
      g.fail = true;
      expect(await c.saveLook(Uint8List(3), 'x'), contains('not allowed'));
    });
  });
}

class _SpyBookings implements BookingRepository {
  final BookingRepository inner;
  final List<String> keys;
  _SpyBookings(this.inner, this.keys);
  @override
  Future<Booking> hold({required String salonId, required String staffId, required List<String> serviceIds, required DateTime startsAt, required String idempotencyKey}) {
    keys.add(idempotencyKey);
    return inner.hold(salonId: salonId, staffId: staffId, serviceIds: serviceIds, startsAt: startsAt, idempotencyKey: idempotencyKey);
  }
  @override
  Future<Booking> confirm(String id, {required String idempotencyKey}) => inner.confirm(id, idempotencyKey: idempotencyKey);
  @override
  Future<Booking> cancel(String id) => inner.cancel(id);
  @override
  Future<Paged<Booking>> list({String? status, String? cursor}) => inner.list(status: status, cursor: cursor);
  @override
  Future<Booking> get(String id) => inner.get(id);
  @override
  Future<void> review(String bookingId, int rating, String? comment) => inner.review(bookingId, rating, comment);
}

class _CountingDiscover implements DiscoverRepository {
  final DiscoverRepository inner;
  final void Function() onAvailability;
  _CountingDiscover(this.inner, this.onAvailability);
  @override
  Future<List<Slot>> availability({required String salonId, required List<String> serviceIds, String? staffId, required DateTime date}) {
    onAvailability();
    return inner.availability(salonId: salonId, serviceIds: serviceIds, staffId: staffId, date: date);
  }
  @override
  Future<Paged<SalonSummary>> salons({double? lat, double? lng, double? radiusKm, String? q, String? category, double? minRating, String? templateId, String sort = 'distance', String? cursor}) =>
      inner.salons(lat: lat, lng: lng, radiusKm: radiusKm, q: q, category: category, minRating: minRating, templateId: templateId, sort: sort, cursor: cursor);
  @override
  Future<SalonDetail> salon(String id) => inner.salon(id);
  @override
  Future<Paged<Review>> reviews(String salonId, {String? cursor}) => inner.reviews(salonId, cursor: cursor);
  @override
  Future<LiveStatus> liveStatus(String salonId) => inner.liveStatus(salonId);
}

class _FakePhotos implements PhotoSource {
  @override
  Future<String?> pick({required bool camera}) async => 'p.jpg';
  @override
  Future<Uint8List?> pickAvatar({int maxBytes = 0}) async => null;
}

class _FakeAnalyzer implements FaceAnalysisService {
  final FaceAnalysis a;
  _FakeAnalyzer(this.a);
  @override
  Future<FaceAnalysis> analyze(String imagePath) async => a;
  @override
  Future<FaceAnalysis> analyzeBytes(Uint8List jpegBytes, double imageWidth, double imageHeight) async => a;
  @override
  void dispose() {}
}

class _FakeGallery implements GallerySaver {
  bool fail = false;
  String? lastName;
  @override
  Future<void> savePng(Uint8List bytes, String name) async {
    if (fail) throw GallerySaveException('Photo access was not allowed.');
    lastName = name;
  }
}
