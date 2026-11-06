import 'package:get/get.dart';

import '../core/errors.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'availability_gate.dart';
import 'walkin_controller.dart';
import 'base.dart';
import 'session_controller.dart';

/// Loads bookings for one day (today for Home, selectable for the Day tab).
class BookingsController extends GetxController with Loadable {
  BookingsController(this.repo, this.session, {DateTime? initialDate, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now {
    date.value = initialDate ?? _clock();
  }

  final TrimRepository repo;
  final SessionController session;
  final DateTime Function() _clock;

  final date = DateTime.now().obs;
  final bookings = <Booking>[].obs;
  final staffFilter = RxnString();
  final statusFilter = RxnString();

  @override
  bool get hasData => bookings.isNotEmpty;

  bool get isToday {
    final n = _clock(), d = date.value;
    return n.year == d.year && n.month == d.month && n.day == d.day;
  }

  Future<void> load() => runLoad(() async {
        bookings.assignAll(await repo.bookings(session.salonId, date: isoDate(date.value)));
      });

  @override
  void onLoadError(Object e) {
    if (e is ApiException && e.isForbidden) {
      UiFeedback.error(e.friendly);
    }
  }

  void setDate(DateTime d) {
    date.value = d;
    load();
  }

  void shiftDay(int delta) => setDate(date.value.add(Duration(days: delta)));

  List<Booking> get filtered => bookings
      .where((b) =>
          (staffFilter.value == null || b.staffId == staffFilter.value) &&
          (statusFilter.value == null || b.status == statusFilter.value))
      .toList()
    ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  /// Active (not finished) bookings grouped by staff, each group time-sorted.
  Map<String, List<Booking>> get queueByStaff {
    final out = <String, List<Booking>>{};
    for (final b in filtered.where((b) => b.isActive)) {
      out.putIfAbsent(b.staffName ?? b.staffId, () => []).add(b);
    }
    return out;
  }

  /// Soonest not-yet-started confirmed booking, else the first confirmed one.
  Booking? get nextUp {
    final upcoming = bookings.where((b) => b.status == 'confirmed').toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    if (upcoming.isEmpty) return null;
    final now = _clock().toUtc();
    return upcoming.firstWhereOrNull((b) => b.endsAt.isAfter(now)) ?? upcoming.first;
  }

  int get checkedInCount => bookings.where((b) => b.status == 'checked_in').length;
  int get doneCount => bookings.where((b) => b.status == 'completed').length;
  int get waitingCount => bookings.where((b) => b.status == 'confirmed').length;

  /// Replace one booking in place after an action.
  void replace(Booking b) {
    final i = bookings.indexWhere((x) => x.id == b.id);
    if (i >= 0) bookings[i] = b;
  }
}

/// Actions on a single booking: reschedule (optimistic lock), cancel, no-show, complete.
class BookingDetailController extends GetxController {
  BookingDetailController(this.repo, this.session, Booking initial, {AvailabilityGate? gate})
      : booking = initial.obs,
        _gate = gate ?? AvailabilityGate();
  final AvailabilityGate _gate;

  final TrimRepository repo;
  final SessionController session;
  final Rx<Booking> booking;
  final busy = false.obs;

  /// Set when the server rejected a reschedule with VERSION_MISMATCH: the
  /// booking was changed elsewhere; UI shows reload prompt.
  final conflict = false.obs;

  final slots = <Slot>[].obs;
  final slotsLoading = false.obs;
  final slotsError = RxnString();
  final pickedDate = DateTime.now().obs;

  Future<bool> _act(Future<void> Function() f, {required String ok, String? status}) async {
    if (busy.value) return false;
    busy.value = true;
    try {
      await f();
      if (status != null) {
        final o = booking.value;
        booking.value = Booking(
            id: o.id, customerName: o.customerName, customerPhone: o.customerPhone, staffId: o.staffId,
            staffName: o.staffName, source: o.source, status: status, startsAt: o.startsAt, endsAt: o.endsAt,
            totalDurationMin: o.totalDurationMin, totalPricePaise: o.totalPricePaise, version: o.version + 1, items: o.items);
      }
      UiFeedback.info(ok);
      return true;
    } catch (e) {
      session.fail(e);
      return false;
    } finally {
      busy.value = false;
    }
  }

  Future<bool> cancel({String? reason}) => _act(
      () => repo.cancelBooking(session.salonId, booking.value.id, reason: reason),
      ok: 'Booking cancelled', status: 'cancelled');

  Future<bool> noShow() =>
      _act(() => repo.markNoShow(session.salonId, booking.value.id), ok: 'Marked as no-show', status: 'no_show');

  Future<bool> complete() =>
      _act(() => repo.completeBooking(session.salonId, booking.value.id), ok: 'Marked complete', status: 'completed');

  /// Slots for the booking's own services on [pickedDate] with the same staff.
  Future<void> loadSlots({bool force = false}) async {
    slotsLoading.value = true;
    slotsError.value = null;
    try {
      final ids = booking.value.items.map((e) => e.serviceId).whereType<String>().toList();
      if (ids.isEmpty) {
        slots.clear();
        slotsError.value = 'This booking has no linked services, so open slots cannot be computed.';
        return;
      }
      final all = await _gate.fetch(
          '${ids.join(",")}|${booking.value.staffId}|${isoDate(pickedDate.value)}',
          () => repo.availability(session.salonId,
              serviceIds: ids, staffId: booking.value.staffId, date: isoDate(pickedDate.value)),
          force: force);
      slots.assignAll(all);
    } catch (e) {
      slotsError.value = errorText(e);
    } finally {
      slotsLoading.value = false;
    }
  }

  /// Reschedule with the booking's `version`. On 409 VERSION_MISMATCH the
  /// caller is told to reload (we flag [conflict]).
  Future<bool> reschedule(Slot slot) async {
    if (busy.value) return false;
    busy.value = true;
    conflict.value = false;
    try {
      final nb = await repo.reschedule(session.salonId, booking.value.id,
          startsAt: slot.startsAt, staffId: slot.staffId, version: booking.value.version);
      booking.value = nb;
      UiFeedback.info('Moved to ${fmtDateTime(nb.startsAt)}');
      return true;
    } on ApiException catch (e) {
      if (e.isSlotTaken) {
        UiFeedback.error('That time was just taken. Pick another slot.');
        final alts = WalkInController.parseAlternatives(e.details);
        if (alts.isNotEmpty) {
          slots.assignAll(alts);
        } else {
          await loadSlots(force: true);
        }
      } else if (e.isVersionMismatch) {
        conflict.value = true;
        UiFeedback.error('This booking was changed by someone else. Reload and try again.');
      } else {
        session.fail(e);
      }
      return false;
    } catch (e) {
      session.fail(e);
      return false;
    } finally {
      busy.value = false;
    }
  }

  /// Reload the latest copy of this booking from the day list (after a conflict).
  Future<void> reload() async {
    try {
      final d = booking.value.startsAt;
      final list = await repo.bookings(session.salonId, date: isoDate(d.toLocal()));
      final fresh = list.firstWhereOrNull((b) => b.id == booking.value.id);
      if (fresh != null) booking.value = fresh;
      conflict.value = false;
    } catch (e) {
      session.fail(e);
    }
  }
}
