import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../core/api_client.dart';
import '../core/api_exception.dart';
import 'models.dart';
import 'repositories.dart';

Map<String, dynamic> _map(Object? o) => (o as Map).cast<String, dynamic>();

Paged<T> _page<T>(Object? data, Map<String, dynamic> meta, T Function(Map<String, dynamic>) f) {
  final list = (data as List).map((e) => f(_map(e))).toList();
  final c = meta['nextCursor'] ?? meta['cursor'];
  return Paged(list, c == null ? null : '$c');
}

class RemoteAuthRepository implements AuthRepository {
  final ApiClient api;
  RemoteAuthRepository(this.api);

  @override
  Future<bool> hasSession() async => (await api.tokens.readRefresh()) != null;

  Future<UserProfile> _storeAuth(dynamic data) async {
    final r = AuthResult.fromJson(_map(data));
    await api.tokens.save(r.accessToken, r.refreshToken);
    return r.user;
  }

  @override
  Future<LoginResult> login(String identifier, String password) async {
    final data = _map(await api.post('/auth/login', auth: false, body: {
      'identifier': identifier,
      'password': password,
      'deviceLabel': 'Trim customer app',
      'client': 'customer_app',
    }));
    if (data['mfaRequired'] == true) {
      return LoginResult(mfaRequired: true, mfaToken: '${data['mfaToken']}');
    }
    final user = await _storeAuth(data);
    return LoginResult(user: user);
  }

  @override
  Future<UserProfile> register(
      {required String fullName,
      String? phone,
      String? email,
      required String password,
      String? emailVerificationToken}) async {
    // 201 returns the same AuthResult as login (tokens + user).
    return _storeAuth(await api.post('/auth/register', auth: false, body: {
      'fullName': fullName,
      'phone': ?((phone?.isNotEmpty ?? false) ? phone : null),
      'email': ?((email?.isNotEmpty ?? false) ? email : null),
      'password': password,
      'emailVerificationToken': ?emailVerificationToken,
      'deviceLabel': 'Trim customer app',
      'client': 'customer_app',
    }));
  }

  @override
  Future<UserProfile> me() async {
    final d = _map(await api.get('/me'));
    // GET /me returns {user, memberships}; tolerate a bare user object.
    return UserProfile.fromJson(d['user'] is Map ? _map(d['user']) : d);
  }

  @override
  Future<UserProfile> updateProfile({String? fullName, String? avatarMediaId}) async =>
      UserProfile.fromJson(_map(await api.patch('/me', body: {
        'fullName': ?fullName,
        'avatarMediaId': ?avatarMediaId,
      })));

  @override
  Future<String> uploadAvatar(Uint8List bytes, String mime) async {
    final d = await api.post('/media',
        body: {'kind': 'avatar', 'mime': mime, 'dataBase64': base64Encode(bytes)});
    return '${_map(d)['id']}';
  }

  @override
  Future<void> changePassword(String current, String next) async {
    await api.post('/auth/change-password',
        body: {'currentPassword': current, 'newPassword': next});
  }

  @override
  Future<void> logout() async {
    try {
      final r = await api.tokens.readRefresh();
      await api.post('/auth/logout', body: {'refreshToken': r});
    } on ApiException {
      // Best effort: local sign-out must always succeed.
    } finally {
      await api.tokens.clear();
    }
  }

  @override
  Future<void> deleteAccount() async {
    await api.delete('/me');
    await api.tokens.clear();
  }

  // --- Email OTP ---
  @override
  Future<void> sendOtp(String email) async {
    await api.post('/auth/send-otp', auth: false, body: {'email': email});
  }

  @override
  Future<String> verifyOtp(String email, String code) async {
    final data = _map(await api.post('/auth/verify-otp', auth: false, body: {
      'email': email,
      'code': code,
    }));
    return '${data['emailVerificationToken']}';
  }

  // --- MFA challenge (login) ---
  @override
  Future<UserProfile> mfaChallenge(String mfaToken, {String? code, String? backupCode}) async {
    return _storeAuth(await api.post('/auth/mfa/challenge', auth: false, body: {
      'mfaToken': mfaToken,
      'code': ?code,
      'backupCode': ?backupCode,
    }));
  }

  // --- MFA setup (profile) ---
  @override
  Future<MfaSetup> mfaSetup() async {
    final data = _map(await api.post('/auth/mfa/setup'));
    return MfaSetup(
      secret: '${data['secret']}',
      otpAuthUrl: '${data['otpAuthUrl']}',
      qrDataUrl: '${data['qrDataUrl']}',
    );
  }

  @override
  Future<List<String>> mfaVerifySetup(String code) async {
    final data = _map(await api.post('/auth/mfa/verify-setup', body: {'code': code}));
    return (data['backupCodes'] as List).map((e) => '$e').toList();
  }

  @override
  Future<void> mfaDisable(String code) async {
    await api.post('/auth/mfa/disable', body: {'code': code});
  }
}

class RemoteDiscoverRepository implements DiscoverRepository {
  final ApiClient api;
  RemoteDiscoverRepository(this.api);

  @override
  Future<Paged<SalonSummary>> salons({
    double? lat,
    double? lng,
    double? radiusKm,
    String? q,
    String? category,
    double? minRating,
    String? templateId,
    String sort = 'distance',
    String? cursor,
  }) async {
    final meta = <String, dynamic>{};
    final d = await api.get('/discover/salons', meta: meta, query: {
      'templateId': templateId,
      'lat': lat,
      'lng': lng,
      'radiusKm': radiusKm,
      'q': (q?.isEmpty ?? true) ? null : q,
      'category': category,
      'minRating': minRating,
      'sort': sort,
      'limit': 20,
      'cursor': cursor,
    });
    return _page(d, meta, SalonSummary.fromJson);
  }

  @override
  Future<SalonDetail> salon(String id) async =>
      SalonDetail.fromJson(_map(await api.get('/discover/salons/$id')));

  @override
  Future<Paged<Review>> reviews(String salonId, {String? cursor}) async {
    final meta = <String, dynamic>{};
    final d = await api.get('/discover/salons/$salonId/reviews',
        meta: meta, query: {'limit': 20, 'cursor': cursor});
    return _page(d, meta, Review.fromJson);
  }

  @override
  Future<List<Slot>> availability(
      {required String salonId,
      required List<String> serviceIds,
      String? staffId,
      required DateTime date}) async {
    final d = await api.get('/salons/$salonId/availability', query: {
      'serviceIds': serviceIds.join(','),
      'staffId': staffId,
      'date': '${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
    });
    final slots = (_map(d)['slots'] as List?) ?? const [];
    return slots.map((e) => Slot.fromJson(_map(e))).toList();
  }

  @override
  Future<LiveStatus> liveStatus(String salonId) async {
    final d = await api.get('/discover/salons/$salonId/live-status');
    return LiveStatus.fromJson(_map(d));
  }
}

class RemoteBookingRepository implements BookingRepository {
  final ApiClient api;
  RemoteBookingRepository(this.api);

  @override
  Future<Booking> hold({
    required String salonId,
    required String staffId,
    required List<String> serviceIds,
    required DateTime startsAt,
    required String idempotencyKey,
  }) async =>
      Booking.fromJson(_map(await api.post('/bookings/hold',
          idempotencyKey: idempotencyKey,
          body: {
            'salonId': salonId,
            'staffId': staffId,
            'serviceIds': serviceIds,
            'startsAt': startsAt.toUtc().toIso8601String(),
          })));

  @override
  Future<Booking> confirm(String id, {required String idempotencyKey}) async =>
      Booking.fromJson(_map(
          await api.post('/bookings/$id/confirm', idempotencyKey: idempotencyKey)));

  @override
  Future<Booking> cancel(String id) async =>
      Booking.fromJson(_map(await api.post('/bookings/$id/cancel', body: <String, dynamic>{})));

  @override
  Future<Paged<Booking>> list({String? status, String? cursor}) async {
    final meta = <String, dynamic>{};
    final d = await api.get('/bookings',
        meta: meta, query: {'status': status, 'limit': 50, 'cursor': cursor});
    return _page(d, meta, Booking.fromJson);
  }

  @override
  Future<Booking> get(String id) async =>
      Booking.fromJson(_map(await api.get('/bookings/$id')));

  @override
  Future<void> review(String bookingId, int rating, String? comment) async {
    await api.post('/bookings/$bookingId/review', body: {
      'rating': rating,
      if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
    });
  }
}

/// Hairstyles: network -> cached last response -> bundled JSON.
class HairstyleRepositoryImpl implements HairstyleRepository {
  final ApiClient? api;
  final Future<String> Function() loadBundled;
  final Future<String?> Function(String key) readCache;
  final Future<void> Function(String key, String value) writeCache;

  HairstyleRepositoryImpl({
    required this.api,
    required this.loadBundled,
    required this.readCache,
    required this.writeCache,
  });

  @override
  Future<List<Hairstyle>> list({required String faceShape, String? audience}) async {
    final key = 'hairstyles.$faceShape.${audience ?? 'all'}';
    if (api != null) {
      try {
        final d = await api!.get('/hairstyles',
            query: {'faceShape': faceShape, 'audience': audience}, auth: false);
        final list = (d as List).map((e) => Hairstyle.fromJson(_map(e))).toList();
        await writeCache(key, jsonEncode(list.map((e) => e.toJson()).toList()));
        return list;
      } on ApiException catch (e) {
        if (!(e.isNetwork || (e.status ?? 0) >= 500)) rethrow;
      }
      final cached = await readCache(key);
      if (cached != null) {
        return (jsonDecode(cached) as List).map((e) => Hairstyle.fromJson(_map(e))).toList();
      }
    }
    return filterBundled(await loadBundled(), faceShape: faceShape, audience: audience);
  }

  static List<Hairstyle> filterBundled(String json,
      {required String faceShape, String? audience}) {
    final all = (jsonDecode(json) as List).map((e) => Hairstyle.fromJson(_map(e)));
    return all.where((h) {
      if (!h.faceShapes.contains(faceShape)) return false;
      if (audience == null || audience == 'all') return true;
      // "unisex" styles suit everyone; a men/women filter includes unisex.
      return h.audience == audience || h.audience == 'unisex';
    }).toList();
  }
}

/// Fetches media bytes with an in-memory cache.
class RemoteMediaRepository implements MediaRepository {
  final ApiClient api;
  final Map<String, Uint8List> _cache = {};
  RemoteMediaRepository(this.api);

  @override
  Future<Uint8List?> bytes(String mediaId) async {
    final hit = _cache[mediaId];
    if (hit != null) return hit;
    try {
      final res = await api.dio.get<List<int>>('/media/$mediaId',
          options: Options(responseType: ResponseType.bytes));
      if (res.statusCode == 200 && res.data != null) {
        final b = Uint8List.fromList(res.data!);
        if (_cache.length > 60) _cache.remove(_cache.keys.first);
        return _cache[mediaId] = b;
      }
    } on DioException {
      return null;
    }
    return null;
  }
}
