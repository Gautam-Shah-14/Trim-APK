/// Error surfaced from the API (spec section 6 error envelope) or the network layer.
class ApiException implements Exception {
  final String code;
  final String message;
  final int? status;
  final List<FieldIssue> details;
  final Map<String, dynamic>? extra;

  /// Machine-readable sub-reason on generic CONFLICT/FORBIDDEN (e.g. CANCEL_CUTOFF).
  final String? reason;

  /// Seconds from a 429 Retry-After header, when known.
  final int? retryAfterSec;

  /// Alternative free slots offered with 409 SLOT_TAKEN (additive API field).
  final List<SlotAlternative> alternatives;

  const ApiException(this.code, this.message,
      {this.status,
      this.details = const [],
      this.extra,
      this.reason,
      this.retryAfterSec,
      this.alternatives = const []});

  static const network = 'NETWORK';
  static const unknown = 'UNKNOWN';

  bool get isNetwork => code == network;
  bool get isUnauthenticated => code == 'UNAUTHENTICATED';
  bool get isSlotTaken => code == 'SLOT_TAKEN';
  bool get isHoldExpired => code == 'HOLD_EXPIRED';
  bool get isRateLimited => code == 'RATE_LIMITED' || status == 429;
  bool get isConflict => code == 'CONFLICT' || status == 409;

  /// Message for the given field, if the server reported one.
  String? issueFor(String field) {
    for (final d in details) {
      if (d.field == field) return d.issue;
    }
    return null;
  }

  factory ApiException.fromEnvelope(int? status, Object? body, {int? retryAfterSec}) {
    if (body is Map && body['error'] is Map) {
      final e = body['error'] as Map;
      final det = <FieldIssue>[];
      Map<String, dynamic>? extra;
      final d = e['details'];
      if (d is List) {
        for (final i in d) {
          if (i is Map) {
            det.add(FieldIssue('${i['field'] ?? ''}', '${i['issue'] ?? ''}'));
          }
        }
      } else if (d is Map) {
        extra = d.cast<String, dynamic>();
      }
      final alts = <SlotAlternative>[];
      final rawAlts = extra?['alternatives'];
      if (rawAlts is List) {
        for (final a in rawAlts) {
          if (a is Map) {
            final st = DateTime.tryParse('${a['startsAt']}');
            final en = DateTime.tryParse('${a['endsAt']}');
            if (st != null && en != null) {
              alts.add(SlotAlternative('${a['staffId']}', st, en));
            }
          }
        }
      }
      final code = '${e['code'] ?? unknown}';
      final reason = e['reason'] as String?;
      final message = _friendly(
          code, reason, '${e['message'] ?? 'Something went wrong'}', retryAfterSec);
      return ApiException(code, message,
          status: status,
          details: det,
          extra: extra,
          reason: reason,
          retryAfterSec: retryAfterSec,
          alternatives: alts);
    }
    if (status == 429) {
      return ApiException('RATE_LIMITED',
          _friendly('RATE_LIMITED', null, '', retryAfterSec),
          status: status, retryAfterSec: retryAfterSec);
    }
    return ApiException(unknown, 'Something went wrong (HTTP $status)', status: status);
  }

  /// Clear wording for rate limits and the per-user hold/booking caps.
  static String _friendly(String code, String? reason, String message, int? retryAfter) {
    final r = (reason ?? '').toUpperCase();
    final cap = RegExp(r'CAP|LIMIT|MAX|TOO_MANY').hasMatch(r);
    if (r.contains('HOLD') && cap) {
      return 'You already have the maximum number of slots on hold. Confirm or release one first.';
    }
    if (r.contains('BOOKING') && cap) {
      return 'You have reached the limit of active bookings. Cancel or complete one to book more.';
    }
    if (code == 'RATE_LIMITED') {
      return retryAfter != null && retryAfter > 0
          ? 'Too many requests. Please wait $retryAfter seconds and try again.'
          : 'Too many requests. Please wait a moment and try again.';
    }
    return message;
  }

  @override
  String toString() => 'ApiException($code, $message)';
}

class FieldIssue {
  final String field;
  final String issue;
  const FieldIssue(this.field, this.issue);
}

class SlotAlternative {
  final String staffId;
  final DateTime startsAt;
  final DateTime endsAt;
  const SlotAlternative(this.staffId, this.startsAt, this.endsAt);
}
