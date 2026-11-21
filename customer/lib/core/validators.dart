import 'api_exception.dart';

enum ViewState { loading, ready, empty, error }

String friendlyError(Object e) {
  if (e is ApiException) return e.message;
  return 'Something went wrong. Please try again.';
}

/// Form validators return a message or null when valid.
class Validators {
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  /// Normalises to E.164. A bare 10-digit number is assumed to be Indian (+91).
  static String? normalizePhone(String raw) {
    final s = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(s)) return s;
    if (RegExp(r'^[6-9]\d{9}$').hasMatch(s)) return '+91$s';
    if (RegExp(r'^0[6-9]\d{9}$').hasMatch(s)) return '+91${s.substring(1)}';
    if (RegExp(r'^91[6-9]\d{9}$').hasMatch(s)) return '+$s';
    return null;
  }

  static bool looksLikeEmail(String s) => s.contains('@');

  static String? required(String? v, [String field = 'This field']) =>
      (v == null || v.trim().isEmpty) ? '$field is required' : null;

  static String? fullName(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Enter your name';
    if (s.length < 2) return 'Name is too short';
    if (s.length > 80) return 'Name is too long';
    return null;
  }

  static String? email(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Enter your email address';
    return _email.hasMatch(s) ? null : 'Enter a valid email address';
  }

  static String? phone(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Enter your phone number';
    return normalizePhone(s) == null ? 'Enter a valid 10-digit mobile number' : null;
  }

  /// Phone number or email.
  static String? identifier(String? v) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return 'Enter your phone number or email';
    if (looksLikeEmail(s)) {
      return _email.hasMatch(s) ? null : 'Enter a valid email address';
    }
    return normalizePhone(s) == null ? 'Enter a valid 10-digit mobile number' : null;
  }

  /// Backend rule: >= 8 chars, at least 1 letter and 1 digit.
  static String? newPassword(String? v) {
    final s = v ?? '';
    if (s.isEmpty) return 'Enter a password';
    if (s.length < 8) return 'Use at least 8 characters';
    if (!RegExp(r'[A-Za-z]').hasMatch(s)) return 'Include at least one letter';
    if (!RegExp(r'\d').hasMatch(s)) return 'Include at least one number';
    return null;
  }

  static String? password(String? v) =>
      (v == null || v.isEmpty) ? 'Enter your password' : null;

  static String? comment(String? v) =>
      (v != null && v.length > 1000) ? 'Keep it under 1000 characters' : null;
}
