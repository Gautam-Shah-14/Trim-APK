/// Error thrown by repositories. Mirrors the API envelope `{error:{code,message,details}}`.
class ApiException implements Exception {
  ApiException({
    required this.status,
    required this.code,
    required this.message,
    this.details,
    this.retryAfter,
  });

  /// HTTP status, 0 when there was no response (offline / timeout).
  final int status;
  final String code;
  final String message;
  final dynamic details;

  /// Seconds from the `Retry-After` header on a 429, when present.
  final int? retryAfter;

  bool get isNetwork => status == 0;
  bool get isForbidden => status == 403 && code == 'FORBIDDEN';
  bool get isSubscriptionInactive => code == 'SUBSCRIPTION_INACTIVE';
  bool get isPlanLimit => code == 'PLAN_LIMIT';
  bool get isVersionMismatch => code == 'VERSION_MISMATCH';
  bool get isRateLimited => status == 429 || code == 'RATE_LIMITED';
  bool get isSlotTaken => code == 'SLOT_TAKEN';
  bool get isUnauthenticated => status == 401;

  /// Per-field validation issues from `details: [{field, issue}]`.
  Map<String, String> get fieldIssues {
    final out = <String, String>{};
    final d = details;
    if (d is List) {
      for (final e in d) {
        if (e is Map && e['field'] != null) {
          out['${e['field']}'] = '${e['issue'] ?? ''}';
        }
      }
    }
    return out;
  }

  /// Short, user-presentable text for snackbars/banners.
  String get friendly {
    if (isNetwork) return 'No connection. Check your internet and retry.';
    if (isRateLimited) return 'Too many requests. Wait a few seconds and retry.';
    if (isForbidden) return 'Your role does not allow this action.';
    if (isSubscriptionInactive) {
      return 'This salon is in read-only mode. Manage the plan on the Trim website.';
    }
    if (isPlanLimit) return 'Plan limit reached. Upgrade on the Trim website to add more.';
    return message;
  }

  @override
  String toString() => 'ApiException($status $code: $message)';
}

String errorText(Object e) =>
    e is ApiException ? e.friendly : 'Something went wrong. Please retry.';
