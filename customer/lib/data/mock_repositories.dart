import 'dart:convert';
import 'dart:typed_data';

import '../core/api_exception.dart';
import 'models.dart';
import 'remote_repositories.dart' show HairstyleRepositoryImpl;
import 'repositories.dart';

/// In-memory fake backend used when USE_MOCK=true and in tests. It mimics the
/// behaviours the UI relies on: slot computation, hold expiry, SLOT_TAKEN,
/// HOLD_EXPIRED and the 2-hour cancel cutoff.
class MockBackend {
  final DateTime Function() now;
  final Duration latency;
  bool signedIn = false;
  UserProfile user = const UserProfile(
      id: 'u1', fullName: 'Demo Customer', phone: '+919999900000', email: 'demo@trim.app');
  final Map<String, Booking> bookings = {};
  final Map<String, String> idempotency = {};
  final List<Review> postedReviews = [];
  int _seq = 0;

  MockBackend({DateTime Function()? now, this.latency = const Duration(milliseconds: 250)})
      : now = now ?? DateTime.now {
    _seed();
  }

  Future<void> delay() => latency == Duration.zero ? Future.value() : Future.delayed(latency);

  static const _svc = [
    SalonService(id: 'sv1', name: 'Haircut', category: 'Hair', durationMin: 30, pricePaise: 30000, description: 'Wash-free cut and finish'),
    SalonService(id: 'sv2', name: 'Hair wash & blow-dry', category: 'Hair', durationMin: 30, pricePaise: 25000),
    SalonService(id: 'sv3', name: 'Beard trim', category: 'Beard & shave', durationMin: 20, pricePaise: 15000),
    SalonService(id: 'sv4', name: 'Hair colour', category: 'Hair', durationMin: 90, pricePaise: 150000),
    SalonService(id: 'sv5', name: 'Facial', category: 'Skin', durationMin: 60, pricePaise: 80000),
    SalonService(id: 'sv6', name: 'Head massage', category: 'Spa', durationMin: 20, pricePaise: 20000),
    SalonService(id: 'sv7', name: 'Hair spa', category: 'Hair', durationMin: 60, pricePaise: 120000),
  ];
  static const _staff = [
    StaffMember(id: 'st1', displayName: 'Aarav', serviceIds: ['sv1', 'sv2', 'sv3', 'sv4', 'sv7']),
    StaffMember(id: 'st2', displayName: 'Meera', serviceIds: ['sv1', 'sv2', 'sv4', 'sv5', 'sv6', 'sv7']),
    StaffMember(id: 'st3', displayName: 'Imran', serviceIds: ['sv1', 'sv3', 'sv6']),
  ];
  static const salonList = [
    SalonSummary(id: 'sa1', name: 'Golden Scissors', city: 'Mumbai', addressLine: '12 Linking Road, Bandra', distanceKm: 0.8, rating: 4.7, reviewCount: 128, minPricePaise: 15000, serviceNames: ['Haircut', 'Beard trim', 'Hair spa']),
    SalonSummary(id: 'sa2', name: 'The Trim Room', city: 'Mumbai', addressLine: '4 Hill Road, Bandra', distanceKm: 1.6, rating: 4.5, reviewCount: 64, minPricePaise: 20000, serviceNames: ['Haircut', 'Facial']),
    SalonSummary(id: 'sa3', name: 'Mane Attraction', city: 'Mumbai', addressLine: '88 Turner Road', distanceKm: 2.4, rating: 4.2, reviewCount: 31, minPricePaise: 25000, serviceNames: ['Hair colour', 'Hair spa', 'Haircut']),
    SalonSummary(id: 'sa4', name: 'Blade & Co.', city: 'Pune', addressLine: '7 FC Road', distanceKm: 3.1, rating: 4.8, reviewCount: 210, minPricePaise: 15000, serviceNames: ['Beard trim', 'Haircut']),
    SalonSummary(id: 'sa5', name: 'Glow Studio', city: 'Delhi', addressLine: '21 Hauz Khas Village', distanceKm: 4.0, rating: 4.0, reviewCount: 12, minPricePaise: 80000, serviceNames: ['Facial', 'Head massage']),
    SalonSummary(id: 'sa6', name: 'Kool Kutz', city: 'Bengaluru', addressLine: '5 Indiranagar 100ft Rd', distanceKm: 5.2, rating: 3.9, reviewCount: 9, minPricePaise: 12000, serviceNames: ['Haircut']),
  ];

  void _seed() {
    final n = now();
    String tok(String id) => 'mock.${base64Url.encode(utf8.encode(id))}';
    bookings['bk-up'] = Booking(
      id: 'bk-up', salonId: 'sa1', salonName: 'Golden Scissors', staffId: 'st1', staffName: 'Aarav',
      status: BookingStatus.confirmed,
      startsAt: n.add(const Duration(days: 1)).copyWith(hour: 11, minute: 0, second: 0, millisecond: 0, microsecond: 0),
      endsAt: n.add(const Duration(days: 1)).copyWith(hour: 11, minute: 50, second: 0, millisecond: 0, microsecond: 0),
      totalDurationMin: 50, totalPricePaise: 45000, qrToken: tok('bk-up'),
      items: const [BookingItem('Haircut', 30, 30000), BookingItem('Beard trim', 20, 15000)],
    );
    bookings['bk-done'] = Booking(
      id: 'bk-done', salonId: 'sa2', salonName: 'The Trim Room', staffId: 'st2', staffName: 'Meera',
      status: BookingStatus.completed,
      startsAt: n.subtract(const Duration(days: 6)), endsAt: n.subtract(const Duration(days: 6, minutes: -30)),
      totalDurationMin: 30, totalPricePaise: 30000,
      items: const [BookingItem('Haircut', 30, 30000)],
    );
  }

  SalonDetail detail(String id) {
    final s = salonList.firstWhere((e) => e.id == id,
        orElse: () => throw const ApiException('NOT_FOUND', 'Salon not found', status: 404));
    return SalonDetail(s,
        description: 'A friendly neighbourhood salon with experienced stylists and clean, calm interiors.',
        phone: '+919999911111',
        hours: List.generate(7, (i) => OpeningHours(i, '10:00', '20:00', i == 0 && false)),
        services: _svc,
        staff: _staff);
  }

  bool _overlaps(String staffId, DateTime a, DateTime b, {String? except}) {
    for (final bk in bookings.values) {
      if (bk.id == except || bk.staffId != staffId) continue;
      final active = bk.status == BookingStatus.confirmed ||
          bk.status == BookingStatus.checkedIn ||
          (bk.status == BookingStatus.held && bk.holdExpiresAt!.isAfter(now()));
      if (active && a.isBefore(bk.endsAt) && b.isAfter(bk.startsAt)) return true;
    }
    return false;
  }

  List<Slot> slots(List<String> serviceIds, String? staffId, DateTime date) {
    final chosen = _svc.where((s) => serviceIds.contains(s.id));
    final dur = chosen.fold<int>(0, (a, s) => a + s.durationMin);
    final out = <Slot>[];
    for (final st in _staff) {
      if (staffId != null && st.id != staffId) continue;
      if (!serviceIds.every(st.serviceIds.contains)) continue;
      var t = DateTime(date.year, date.month, date.day, 10);
      final close = DateTime(date.year, date.month, date.day, 20);
      while (!t.add(Duration(minutes: dur)).isAfter(close)) {
        final e = t.add(Duration(minutes: dur));
        if (t.isAfter(now().add(const Duration(minutes: 30))) && !_overlaps(st.id, t, e)) {
          out.add(Slot(st.id, t.toUtc(), e.toUtc()));
        }
        t = t.add(const Duration(minutes: 30));
      }
    }
    out.sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return out;
  }

  Booking hold(String salonId, String staffId, List<String> serviceIds, DateTime start, String key) {
    final prior = idempotency[key];
    if (prior != null) return bookings[prior]!;
    final chosen = _svc.where((s) => serviceIds.contains(s.id)).toList();
    final dur = chosen.fold<int>(0, (a, s) => a + s.durationMin);
    final end = start.add(Duration(minutes: dur));
    if (_overlaps(staffId, start, end)) {
      final local = start.toLocal();
      final alts = slots(serviceIds, null, DateTime(local.year, local.month, local.day))
          .where((x) => !x.startsAt.isBefore(start.toUtc()))
          .take(3)
          .map((x) => SlotAlternative(x.staffId, x.startsAt, x.endsAt))
          .toList();
      throw ApiException('SLOT_TAKEN', 'That time was just taken. Please pick another slot.',
          status: 409, alternatives: alts);
    }
    final id = 'bk-${++_seq}';
    final b = Booking(
      id: id, salonId: salonId, salonName: salonList.firstWhere((s) => s.id == salonId).name,
      staffId: staffId, staffName: _staff.firstWhere((s) => s.id == staffId).displayName,
      status: BookingStatus.held, startsAt: start, endsAt: end, totalDurationMin: dur,
      totalPricePaise: chosen.fold<int>(0, (a, s) => a + s.pricePaise),
      holdExpiresAt: now().add(const Duration(minutes: 5)),
      createdAt: now(),
      items: chosen.map((s) => BookingItem(s.name, s.durationMin, s.pricePaise)).toList(),
    );
    bookings[id] = b;
    idempotency[key] = id;
    return b;
  }

  Booking confirm(String id) {
    final b = bookings[id];
    if (b == null) throw const ApiException('NOT_FOUND', 'Booking not found', status: 404);
    if (b.status == BookingStatus.confirmed) return b;
    if (b.status != BookingStatus.held || !b.holdExpiresAt!.isAfter(now())) {
      bookings[id] = b.copyWith(status: BookingStatus.expired);
      throw const ApiException('HOLD_EXPIRED', 'Your hold expired. Please choose a slot again.', status: 409);
    }
    final c = b.copyWith(status: BookingStatus.confirmed, qrToken: 'mock.${base64Url.encode(utf8.encode(id))}');
    bookings[id] = c;
    return c;
  }
}

class MockAuthRepository implements AuthRepository {
  final MockBackend be;
  bool mfaEnabled = false;
  MockAuthRepository(this.be);

  @override
  Future<bool> hasSession() async => be.signedIn;
  @override
  Future<LoginResult> login(String identifier, String password) async {
    await be.delay();
    if (password == 'wrong') {
      throw const ApiException('UNAUTHENTICATED', 'Incorrect phone/email or password.', status: 401);
    }
    if (mfaEnabled) {
      return const LoginResult(mfaRequired: true, mfaToken: 'mock.mfa-token');
    }
    be.signedIn = true;
    return LoginResult(user: be.user);
  }

  @override
  Future<UserProfile> register(
      {required String fullName,
      String? phone,
      String? email,
      required String password,
      String? emailVerificationToken}) async {
    await be.delay();
    be.user = UserProfile(id: 'u1', fullName: fullName, phone: phone, email: email);
    be.signedIn = true;
    return be.user;
  }

  @override
  Future<UserProfile> me() async => be.user;
  @override
  Future<UserProfile> updateProfile({String? fullName, String? avatarMediaId}) async {
    await be.delay();
    return be.user = be.user.copyWith(fullName: fullName, avatarMediaId: avatarMediaId);
  }

  @override
  Future<String> uploadAvatar(Uint8List bytes, String mime) async => 'mock-avatar';
  @override
  Future<void> changePassword(String current, String next) async {
    await be.delay();
    if (current == 'wrong') {
      throw const ApiException('VALIDATION_FAILED', 'Current password is incorrect', status: 422,
          details: [FieldIssue('currentPassword', 'Current password is incorrect')]);
    }
  }

  @override
  Future<void> logout() async => be.signedIn = false;
  @override
  Future<void> deleteAccount() async => be.signedIn = false;

  // --- Email OTP ---
  @override
  Future<void> sendOtp(String email) async {
    await be.delay();
  }

  @override
  Future<String> verifyOtp(String email, String code) async {
    await be.delay();
    if (code != '123456') {
      throw const ApiException('VALIDATION_FAILED', 'Invalid verification code.', status: 422);
    }
    return 'mock.email-verification-token';
  }

  // --- MFA challenge (login) ---
  @override
  Future<UserProfile> mfaChallenge(String mfaToken, {String? code, String? backupCode}) async {
    await be.delay();
    if (mfaToken.startsWith('mock.')) {
      if (code == '123456' || backupCode == 'ABCD1234') {
        be.signedIn = true;
        return be.user;
      }
    }
    throw const ApiException('UNAUTHENTICATED', 'Invalid code.', status: 401);
  }

  // --- MFA setup (profile) ---
  @override
  Future<MfaSetup> mfaSetup() async {
    await be.delay();
    return const MfaSetup(
      secret: 'JBSWY3DPEHPK3PXP',
      otpAuthUrl: 'otpauth://totp/Trim:demo@trim.app?secret=JBSWY3DPEHPK3PXP&issuer=Trim',
      qrDataUrl: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
    );
  }

  @override
  Future<List<String>> mfaVerifySetup(String code) async {
    await be.delay();
    if (code != '123456') {
      throw const ApiException('VALIDATION_FAILED', 'Invalid code.', status: 422);
    }
    mfaEnabled = true;
    return const ['ABCD1234', 'EFGH5678', 'IJKL9012', 'MNOP3456', 'QRST7890'];
  }

  @override
  Future<void> mfaDisable(String code) async {
    await be.delay();
    if (code != '123456') {
      throw const ApiException('VALIDATION_FAILED', 'Invalid code.', status: 422);
    }
    mfaEnabled = false;
  }
}

class MockDiscoverRepository implements DiscoverRepository {
  final MockBackend be;
  MockDiscoverRepository(this.be);

  @override
  Future<Paged<SalonSummary>> salons({double? lat, double? lng, double? radiusKm, String? q, String? category, double? minRating, String? templateId, String sort = 'distance', String? cursor}) async {
    await be.delay();
    var l = MockBackend.salonList.toList();
    if (q != null && q.trim().isNotEmpty) {
      final s = q.toLowerCase();
      l = l.where((e) => e.name.toLowerCase().contains(s) || (e.city ?? '').toLowerCase().contains(s) || e.serviceNames.any((n) => n.toLowerCase().contains(s))).toList();
    }
    if (minRating != null) l = l.where((e) => e.rating >= minRating).toList();
    if (sort == 'rating') l.sort((a, b) => b.rating.compareTo(a.rating));
    return Paged(l, null);
  }

  @override
  Future<SalonDetail> salon(String id) async {
    await be.delay();
    return be.detail(id);
  }

  @override
  Future<Paged<Review>> reviews(String salonId, {String? cursor}) async {
    await be.delay();
    final now = be.now();
    return Paged([
      Review(id: 'r1', rating: 5, comment: 'Quick, clean and exactly what I asked for.', customerName: 'Rohan', createdAt: now.subtract(const Duration(days: 3)), replyText: 'Thanks Rohan, see you soon!'),
      Review(id: 'r2', rating: 4, comment: 'Good haircut, slight wait.', customerName: 'Priya', createdAt: now.subtract(const Duration(days: 12))),
      Review(id: 'r3', rating: 5, customerName: 'Sam', createdAt: now.subtract(const Duration(days: 30))),
    ], null);
  }

  @override
  Future<List<Slot>> availability({required String salonId, required List<String> serviceIds, String? staffId, required DateTime date}) async {
    await be.delay();
    return be.slots(serviceIds, staffId, date);
  }

  @override
  Future<LiveStatus> liveStatus(String salonId) async {
    await be.delay();
    return LiveStatus(queueCount: 3, nextFreeSlot: '14:30', updatedAt: DateTime.now());
  }
}

class MockBookingRepository implements BookingRepository {
  final MockBackend be;
  MockBookingRepository(this.be);

  @override
  Future<Booking> hold({required String salonId, required String staffId, required List<String> serviceIds, required DateTime startsAt, required String idempotencyKey}) async {
    await be.delay();
    return be.hold(salonId, staffId, serviceIds, startsAt, idempotencyKey);
  }

  @override
  Future<Booking> confirm(String id, {required String idempotencyKey}) async {
    await be.delay();
    return be.confirm(id);
  }

  @override
  Future<Booking> cancel(String id) async {
    await be.delay();
    final b = be.bookings[id]!;
    if (!b.canCancel(be.now())) {
      throw const ApiException('CONFLICT', 'Bookings can be cancelled up to 2 hours before the start time.', status: 409);
    }
    return be.bookings[id] = b.copyWith(status: BookingStatus.cancelled);
  }

  @override
  Future<Paged<Booking>> list({String? status, String? cursor}) async {
    await be.delay();
    final l = be.bookings.values.where((b) => b.status != BookingStatus.held && b.status != BookingStatus.expired).toList()
      ..sort((a, b) => b.startsAt.compareTo(a.startsAt));
    return Paged(l, null);
  }

  @override
  Future<Booking> get(String id) async => be.bookings[id]!;

  @override
  Future<void> review(String bookingId, int rating, String? comment) async {
    await be.delay();
    final b = be.bookings[bookingId]!;
    if (b.reviewed) throw const ApiException('CONFLICT', 'You already reviewed this visit.', status: 409);
    be.bookings[bookingId] = b.copyWith(reviewed: true);
  }
}

class MockMediaRepository implements MediaRepository {
  @override
  Future<Uint8List?> bytes(String mediaId) async => null;
}

/// Hairstyles in mock mode: bundled JSON only (no API).
HairstyleRepository mockHairstyles(Future<String> Function() loadBundled) =>
    HairstyleRepositoryImpl(
        api: null, loadBundled: loadBundled, readCache: (_) async => null, writeCache: (_, _) async {});

