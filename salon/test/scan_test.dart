import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:trim_salon/controllers/scan_controller.dart';
import 'package:trim_salon/core/errors.dart';
import 'package:trim_salon/core/qr.dart';
import 'package:trim_salon/data/mock_repository.dart';
import 'package:trim_salon/data/models.dart';

import 'helpers/fixtures.dart';

ApiException ex(int status, String code) => ApiException(status: status, code: code, message: code);

String token(String salonId) {
  final p = base64Url.encode(utf8.encode('{"b":"x","s":"$salonId"}')).replaceAll('=', '');
  return '$p.c2ln';
}

void main() {
  group('mapCheckinError', () {
    test('maps every server outcome', () {
      expect(mapCheckinError(ex(409, 'ALREADY_CHECKED_IN')), ScanOutcome.alreadyCheckedIn);
      expect(mapCheckinError(ex(409, 'OUT_OF_WINDOW')), ScanOutcome.outOfWindow);
      expect(mapCheckinError(ex(403, 'FORBIDDEN')), ScanOutcome.wrongSalon);
      expect(mapCheckinError(ex(403, 'SUBSCRIPTION_INACTIVE')), ScanOutcome.readOnlyPlan);
      expect(mapCheckinError(ex(404, 'NOT_FOUND')), ScanOutcome.invalidQr);
      expect(mapCheckinError(ex(422, 'VALIDATION_FAILED')), ScanOutcome.invalidQr);
      expect(mapCheckinError(ex(0, 'NETWORK')), ScanOutcome.offline);
      expect(mapCheckinError(ex(500, 'INTERNAL')), ScanOutcome.error);
    });
  });

  group('parseQrToken', () {
    test('accepts well-formed token', () {
      final i = parseQrToken(token('salon-1'))!;
      expect(i.salonId, 'salon-1');
      expect(i.bookingId, 'x');
    });
    test('rejects junk', () {
      expect(parseQrToken('hello'), isNull);
      expect(parseQrToken('a.b.c'), isNull);
      expect(parseQrToken('not base64!.sig'), isNull);
      expect(parseQrToken(''), isNull);
    });
  });

  group('ScanController with mock repo', () {
    test('success -> booking checked in + haptic', () async {
      final h = await signedIn('owner');
      final fired = <ScanOutcome>[];
      final c = ScanController(h.repo, h.session, haptic: (o) async => fired.add(o));
      final r = await c.submit(MockRepository.demoQr);
      expect(r!.outcome, ScanOutcome.success);
      expect(r.booking!.status, 'checked_in');
      expect(fired, [ScanOutcome.success]);
    });

    test('scan of a booking already checked in', () async {
      final h = await signedIn('owner');
      final c = ScanController(h.repo, h.session, haptic: (_) async {});
      expect((await c.submit(MockRepository.alreadyQr))!.outcome, ScanOutcome.alreadyCheckedIn);
    });

    test('outside window', () async {
      final h = await signedIn('owner');
      final c = ScanController(h.repo, h.session, haptic: (_) async {});
      expect((await c.submit(MockRepository.outOfWindowQr))!.outcome, ScanOutcome.outOfWindow);
    });

    test('token for another salon is caught locally as wrong salon', () async {
      final h = await signedIn('owner');
      final c = ScanController(h.repo, h.session, haptic: (_) async {});
      expect((await c.submit(token('salon-OTHER')))!.outcome, ScanOutcome.wrongSalon);
    });

    test('garbage QR -> invalid; well-formed but unknown -> invalid', () async {
      final h = await signedIn('owner');
      final c = ScanController(h.repo, h.session, haptic: (_) async {});
      expect((await c.submit('https://example.com'))!.outcome, ScanOutcome.invalidQr);
      c.reset();
      expect((await c.submit(token('salon-1')))!.outcome, ScanOutcome.invalidQr);
    });

    test('role without checkin.scan is blocked client-side', () async {
      final h = await signedIn('owner');
      final m = h.session.memberships.first;
      h.session.active.value = Membership(
          salonId: m.salonId,
          salonName: m.salonName,
          roleName: 'x',
          permissions: m.permissions.where((p) => p != 'checkin.scan').toList());
      final c = ScanController(h.repo, h.session, haptic: (_) async {});
      expect((await c.submit(MockRepository.demoQr))!.outcome, ScanOutcome.noPermission);
    });

    test('repeat frames of the same code are ignored while its result is showing', () async {
      final h = await signedIn('owner');
      final c = ScanController(h.repo, h.session, haptic: (_) async {});
      await c.submit(MockRepository.demoQr);
      expect(await c.submit(MockRepository.demoQr), isNull);
    });
  });
}
