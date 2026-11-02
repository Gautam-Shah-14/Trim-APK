/// Error surfaced from the API (spec section 6 error envelope) or the network layer.
class ApiException implements Exception {
  final String code;
  final String message;
  final int? status;
  final List<FieldIssue> details;
  final Map<String, dynamic>? extra;

  const ApiException(this.code, this.message,
      {this.status, this.details = const [], this.extra});

  static const network = 'NETWORK';
  static const unknown = 'UNKNOWN';

  bool get isNetwork => code == network;
  bool get isUnauthenticated => code == 'UNAUTHENTICATED';
  bool get isSlotTaken => code == 'SLOT_TAKEN';
  bool get isHoldExpired => code == 'HOLD_EXPIRED';
  bool get isConflict => code == 'CONFLICT' || status == 409;

  /// Message for the given field, if the server reported one.
  String? issueFor(String field) {
    for (final d in details) {
      if (d.field == field) return d.issue;
    }
    return null;
  }

  factory ApiException.fromEnvelope(int? status, Object? body) {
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
      return ApiException('${e['code'] ?? unknown}',
          '${e['message'] ?? 'Something went wrong'}',
          status: status, details: det, extra: extra);
    }
    return ApiException(unknown, 'Something went wrong (HTTP $status)',
        status: status);
  }

  @override
  String toString() => 'ApiException($code, $message)';
}

class FieldIssue {
  final String field;
  final String issue;
  const FieldIssue(this.field, this.issue);
}
