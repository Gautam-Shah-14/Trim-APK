import 'dart:typed_data';

import 'models.dart';

/// Repository contracts. Controllers only depend on these; the concrete
/// implementation is either remote (Dio) or mock (fixtures), chosen at startup.

/// Login may return a normal [UserProfile] or an MFA challenge.
class LoginResult {
  final UserProfile? user;
  final bool mfaRequired;
  final String? mfaToken;
  const LoginResult({this.user, this.mfaRequired = false, this.mfaToken});
}

/// Setup data returned by /auth/mfa/setup.
class MfaSetup {
  final String secret;
  final String otpAuthUrl;
  final String qrDataUrl;
  const MfaSetup({required this.secret, required this.otpAuthUrl, required this.qrDataUrl});
}

abstract class AuthRepository {
  /// True when a refresh token is stored.
  Future<bool> hasSession();
  Future<LoginResult> login(String identifier, String password);
  Future<UserProfile> register(
      {required String fullName,
      String? phone,
      String? email,
      required String password,
      String? emailVerificationToken});
  Future<UserProfile> me();
  Future<UserProfile> updateProfile({String? fullName, String? avatarMediaId});
  Future<String> uploadAvatar(Uint8List bytes, String mime);
  Future<void> changePassword(String current, String next);
  Future<void> logout();
  Future<void> deleteAccount();

  // --- Email OTP ---
  Future<void> sendOtp(String email);
  Future<String> verifyOtp(String email, String code);

  // --- MFA challenge (login) ---
  Future<UserProfile> mfaChallenge(String mfaToken, {String? code, String? backupCode});

  // --- MFA setup (profile) ---
  Future<MfaSetup> mfaSetup();
  Future<List<String>> mfaVerifySetup(String code);
  Future<void> mfaDisable(String code);
}

abstract class DiscoverRepository {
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
  });
  Future<SalonDetail> salon(String id);
  Future<Paged<Review>> reviews(String salonId, {String? cursor});
  Future<List<Slot>> availability(
      {required String salonId,
      required List<String> serviceIds,
      String? staffId,
      required DateTime date});
  Future<LiveStatus> liveStatus(String salonId);
}

abstract class BookingRepository {
  Future<Booking> hold({
    required String salonId,
    required String staffId,
    required List<String> serviceIds,
    required DateTime startsAt,
    required String idempotencyKey,
  });
  Future<Booking> confirm(String id, {required String idempotencyKey});
  Future<Booking> cancel(String id);
  Future<Paged<Booking>> list({String? status, String? cursor});
  Future<Booking> get(String id);
  Future<void> review(String bookingId, int rating, String? comment);
}

abstract class HairstyleRepository {
  /// Network first, then last cached response, then bundled JSON.
  Future<List<Hairstyle>> list({required String faceShape, String? audience});
}

abstract class MediaRepository {
  /// Raw bytes for a media id, or null when unavailable.
  Future<Uint8List?> bytes(String mediaId);
}
