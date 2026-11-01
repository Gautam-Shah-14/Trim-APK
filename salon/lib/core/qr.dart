import 'dart:convert';

/// Decoded (UNVERIFIED) payload of a booking QR token. The server verifies the
/// HMAC; the app only peeks to give faster, clearer feedback.
class QrTokenInfo {
  QrTokenInfo({required this.bookingId, required this.salonId});
  final String? bookingId;
  final String? salonId;
}

/// `base64url(payload).base64url(hmac)`; payload is JSON `{b,s,n,e}`.
/// Returns null if the string is not a well-formed token.
QrTokenInfo? parseQrToken(String raw) {
  final t = raw.trim();
  final parts = t.split('.');
  if (parts.length != 2 || parts.any((p) => p.isEmpty)) return null;
  final b64 = RegExp(r'^[A-Za-z0-9_\-]+={0,2}$');
  if (!parts.every(b64.hasMatch)) return null;
  try {
    final payload = utf8.decode(base64Url.decode(base64Url.normalize(parts[0])));
    final j = jsonDecode(payload);
    if (j is! Map) return null;
    return QrTokenInfo(
      bookingId: j['b'] is String ? j['b'] as String : null,
      salonId: j['s'] is String ? j['s'] as String : null,
    );
  } catch (_) {
    return null;
  }
}
