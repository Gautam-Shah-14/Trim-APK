import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../core/errors.dart';
import '../core/qr.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'session_controller.dart';

/// Every distinct state the scan result screen must present unmistakably.
enum ScanOutcome {
  success,
  alreadyCheckedIn,
  wrongSalon,
  outOfWindow,
  invalidQr,
  noPermission,
  readOnlyPlan, // subscription inactive blocked the call
  offline,
  error,
}

class ScanResult {
  ScanResult(this.outcome, {this.booking, this.message});
  final ScanOutcome outcome;
  final Booking? booking;
  final String? message;
  bool get isSuccess => outcome == ScanOutcome.success;
}

/// Maps a check-in API failure to a scan outcome (spec §6 check-in rules).
ScanOutcome mapCheckinError(ApiException e) {
  if (e.isNetwork) return ScanOutcome.offline;
  switch (e.code) {
    case 'ALREADY_CHECKED_IN':
      return ScanOutcome.alreadyCheckedIn;
    case 'OUT_OF_WINDOW':
      return ScanOutcome.outOfWindow;
    case 'SUBSCRIPTION_INACTIVE':
      return ScanOutcome.readOnlyPlan;
    case 'FORBIDDEN':
      // Plain 403 on check-in = wrong salon (spec) unless the caller lacks the
      // permission; the permission case is caught by the client-side gate first.
      return ScanOutcome.wrongSalon;
    case 'NOT_FOUND':
    case 'VALIDATION_FAILED':
    case 'UNAUTHENTICATED':
    case 'INVALID_QR':
      return e.status == 401 ? ScanOutcome.error : ScanOutcome.invalidQr;
    default:
      if (e.status == 404 || e.status == 422 || e.status == 400) return ScanOutcome.invalidQr;
      return ScanOutcome.error;
  }
}

class ScanController extends GetxController {
  ScanController(this.repo, this.session, {Future<void> Function(ScanOutcome)? haptic})
      : _haptic = haptic ?? _defaultHaptic;

  final TrimRepository repo;
  final SessionController session;
  final Future<void> Function(ScanOutcome) _haptic;

  final result = Rxn<ScanResult>();
  final processing = false.obs;
  final manualMode = false.obs;
  String? _lastRaw;

  static Future<void> _defaultHaptic(ScanOutcome o) async {
    switch (o) {
      case ScanOutcome.success:
        await HapticFeedback.mediumImpact();
      case ScanOutcome.alreadyCheckedIn:
      case ScanOutcome.outOfWindow:
        await HapticFeedback.heavyImpact();
      default:
        await HapticFeedback.vibrate();
    }
  }

  /// Process a scanned/typed token. Ignores repeat frames of the same code while busy.
  Future<ScanResult?> submit(String raw) async {
    final token = raw.trim();
    if (processing.value || token.isEmpty) return null;
    if (token == _lastRaw && result.value != null) return null;
    processing.value = true;
    _lastRaw = token;
    ScanResult r;
    try {
      r = await _evaluate(token);
    } finally {
      processing.value = false;
    }
    result.value = r;
    await _haptic(r.outcome);
    return r;
  }

  Future<ScanResult> _evaluate(String token) async {
    if (!session.access.canScan) {
      return ScanResult(ScanOutcome.noPermission, message: 'Your role cannot check customers in.');
    }
    final info = parseQrToken(token);
    if (info == null) {
      return ScanResult(ScanOutcome.invalidQr, message: 'This is not a Trim booking QR.');
    }
    if (info.salonId != null && info.salonId != session.salonId) {
      return ScanResult(ScanOutcome.wrongSalon, message: 'This booking is for a different salon.');
    }
    try {
      final b = await repo.checkin(session.salonId, token);
      return ScanResult(ScanOutcome.success, booking: b);
    } on ApiException catch (e) {
      final o = mapCheckinError(e);
      if (o == ScanOutcome.readOnlyPlan) session.refreshContext();
      return ScanResult(o, message: e.friendly);
    } catch (_) {
      return ScanResult(ScanOutcome.error, message: 'Unexpected error. Try again.');
    }
  }

  void reset() {
    result.value = null;
    _lastRaw = null;
  }
}
