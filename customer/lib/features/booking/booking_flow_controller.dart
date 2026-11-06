import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:get/get.dart';

import '../../app/config.dart';
import '../../core/api_client.dart' show newIdempotencyKey;
import '../../core/api_exception.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';

enum FlowPhase { selecting, holding, held, confirming, confirmed, expired }

/// Drives: services -> staff -> date/time -> review (5-minute hold) -> confirm.
class BookingFlowController extends GetxController {
  final DiscoverRepository discover;
  final BookingRepository bookings;
  final SalonDetail salon;
  final DateTime Function() clock;
  final bool autoTick;
  final String Function() newKey;

  BookingFlowController({
    required this.discover,
    required this.bookings,
    required this.salon,
    List<String> preselected = const [],
    DateTime Function()? clock,
    this.autoTick = true,
    String Function()? keyGen,
  })  : clock = clock ?? DateTime.now,
        newKey = keyGen ?? newIdempotencyKey {
    selectedServiceIds.addAll(preselected);
  }

  // step: 0 services, 1 staff, 2 date & time, 3 review/confirm
  final step = 0.obs;
  final selectedServiceIds = <String>{}.obs;

  /// null = "Any available".
  final staffId = RxnString();
  final date = Rx<DateTime>(DateTime.now());
  final slots = <Slot>[].obs;
  final slotsState = ViewState.loading.obs;
  final slotsError = RxnString();
  final selectedSlot = Rxn<Slot>();

  final phase = FlowPhase.selecting.obs;
  final booking = Rxn<Booking>();
  final remaining = Rx<Duration>(Duration.zero);

  /// Inline message (e.g. SLOT_TAKEN, HOLD_EXPIRED, network).
  final message = RxnString();

  /// One-tap alternatives offered by the server with 409 SLOT_TAKEN.
  final alternatives = <Slot>[].obs;

  /// Availability is never refetched automatically more often than this.
  static const minRefreshGap = Duration(seconds: 10);
  DateTime? _lastSlotsLoad;
  String? _lastSlotsKey;
  AppLifecycleListener? _life;

  /// serverNow - deviceNow, estimated from the booking's server-side createdAt,
  /// so the countdown follows the server's holdExpiresAt even with a skewed clock.
  Duration _skew = Duration.zero;

  Timer? _timer;
  String? _holdKey;
  String? _holdKeyFor;
  String? _confirmKey;

  // ------------------------------------------------------------ derived

  List<SalonService> get selectedServices =>
      salon.services.where((s) => selectedServiceIds.contains(s.id)).toList();

  int get totalMinutes => selectedServices.fold(0, (a, s) => a + s.durationMin);
  int get totalPaise => selectedServices.fold(0, (a, s) => a + s.pricePaise);

  /// Bookable staff who can perform every selected service.
  List<StaffMember> get eligibleStaff => salon.staff
      .where((st) => selectedServiceIds.every(st.serviceIds.contains))
      .toList();

  StaffMember? staffById(String id) {
    for (final s in salon.staff) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Times shown to the user: one entry per start time when "Any" is chosen.
  List<Slot> get displaySlots {
    final seen = <DateTime>{};
    final out = <Slot>[];
    for (final s in slots) {
      if (seen.add(s.startsAt)) out.add(s);
    }
    return out;
  }

  bool get canContinueServices => selectedServiceIds.isNotEmpty;

  // ------------------------------------------------------------ steps

  void toggleService(String id) {
    if (!selectedServiceIds.remove(id)) selectedServiceIds.add(id);
    // Staff choice may no longer be valid.
    if (staffId.value != null && !eligibleStaff.any((s) => s.id == staffId.value)) {
      staffId.value = null;
    }
    selectedSlot.value = null;
  }

  void chooseStaff(String? id) {
    staffId.value = id;
    selectedSlot.value = null;
  }

  void next() {
    if (step.value == 0 && !canContinueServices) return;
    if (step.value < 3) step.value++;
    if (step.value == 2) loadSlots();
  }

  Future<void> back() async {
    if (phase.value == FlowPhase.held || phase.value == FlowPhase.expired) {
      await releaseHold();
    }
    if (step.value > 0) step.value--;
  }

  void setDate(DateTime d) {
    date.value = d;
    selectedSlot.value = null;
    alternatives.clear();
    loadSlots(force: true);
  }

  @override
  void onInit() {
    super.onInit();
    if (autoTick) {
      _life = AppLifecycleListener(onResume: () {
        if (step.value == 2) refreshOnFocus();
      });
    }
  }

  /// Refresh-on-focus: only refetches when the data is older than [minRefreshGap].
  Future<void> refreshOnFocus() => loadSlots();

  /// [force] is for explicit user gestures (retry, pull-to-refresh, date change).
  Future<void> loadSlots({bool force = false}) async {
    final key = '${salon.summary.id}|${staffId.value}|${selectedServiceIds.toList()..sort()}|${date.value.toIso8601String().substring(0, 10)}';
    final last = _lastSlotsLoad;
    if (!force &&
        last != null &&
        key == _lastSlotsKey &&
        clock().difference(last) < minRefreshGap &&
        slotsState.value != ViewState.error) {
      return; // fresh enough: do not poll
    }
    _lastSlotsKey = key;
    _lastSlotsLoad = clock();
    slotsState.value = ViewState.loading;
    slotsError.value = null;
    try {
      final l = await discover.availability(
        salonId: salon.summary.id,
        serviceIds: selectedServiceIds.toList(),
        staffId: staffId.value,
        date: date.value,
      );
      slots.assignAll(l);
      slotsState.value = l.isEmpty ? ViewState.empty : ViewState.ready;
    } on ApiException catch (e) {
      slotsError.value = e.message;
      slotsState.value = ViewState.error;
    }
  }

  void selectSlot(Slot s) => selectedSlot.value = s;

  // ------------------------------------------------------------ hold

  /// Slot -> `held` booking with a countdown. Handles 409 SLOT_TAKEN.
  Future<bool> hold() async {
    final slot = selectedSlot.value;
    if (slot == null || phase.value == FlowPhase.holding) return false;
    message.value = null;
    phase.value = FlowPhase.holding;
    // Same key when retrying the same slot (idempotent), new key for a new slot.
    alternatives.clear();
    final sig = '${slot.staffId}|${slot.startsAt.toIso8601String()}|${selectedServiceIds.toList()..sort()}';
    if (_holdKeyFor != sig) {
      _holdKey = newKey();
      _holdKeyFor = sig;
    }
    try {
      final b = await bookings.hold(
        salonId: salon.summary.id,
        staffId: slot.staffId,
        serviceIds: selectedServiceIds.toList(),
        startsAt: slot.startsAt,
        idempotencyKey: _holdKey!,
      );
      booking.value = b;
      final created = b.createdAt;
      _skew = created == null ? Duration.zero : created.difference(clock());
      _confirmKey = newKey();
      phase.value = FlowPhase.held;
      step.value = 3;
      _startCountdown();
      return true;
    } on ApiException catch (e) {
      phase.value = FlowPhase.selecting;
      if (e.isSlotTaken) {
        message.value = 'Someone just booked that time. Please pick another slot.';
        selectedSlot.value = null;
        _holdKeyFor = null;
        if (e.alternatives.isNotEmpty) {
          // Server suggested free slots: show them as chips, drop the taken one locally.
          alternatives.assignAll(
              e.alternatives.map((a) => Slot(a.staffId, a.startsAt, a.endsAt)));
          slots.removeWhere(
              (s) => s.staffId == slot.staffId && s.startsAt == slot.startsAt);
          slotsState.value = slots.isEmpty ? ViewState.empty : ViewState.ready;
        } else {
          await loadSlots(force: true);
        }
      } else {
        message.value = e.message;
      }
      return false;
    }
  }

  void _startCountdown() {
    _timer?.cancel();
    tick();
    if (autoTick && phase.value == FlowPhase.held) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    }
  }

  /// Recomputes the countdown; flips to `expired` at zero. Public for tests.
  void tick() {
    final exp = booking.value?.holdExpiresAt;
    if (exp == null || phase.value != FlowPhase.held) return;
    final left = exp.difference(clock().add(_skew));
    if (left <= Duration.zero) {
      remaining.value = Duration.zero;
      _timer?.cancel();
      phase.value = FlowPhase.expired;
      message.value = 'Your ${AppConfig.holdMinutes}-minute hold expired. Choose a time again.';
    } else {
      remaining.value = left;
    }
  }

  String get countdownLabel {
    final r = remaining.value;
    final m = r.inMinutes.toString().padLeft(2, '0');
    final s = (r.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  /// One tap on an alternative chip: select it and hold it straight away.
  Future<bool> holdAlternative(Slot s) async {
    selectedSlot.value = s;
    return hold();
  }

  // ------------------------------------------------------------ confirm

  Future<bool> confirm() async {
    final b = booking.value;
    if (b == null || phase.value != FlowPhase.held) return false;
    tick();
    if (phase.value == FlowPhase.expired) return false;
    phase.value = FlowPhase.confirming;
    message.value = null;
    try {
      final c = await bookings.confirm(b.id, idempotencyKey: _confirmKey!);
      booking.value = c;
      _timer?.cancel();
      phase.value = FlowPhase.confirmed;
      return true;
    } on ApiException catch (e) {
      if (e.isHoldExpired) {
        _timer?.cancel();
        phase.value = FlowPhase.expired;
        message.value = 'Your hold expired before confirming. Choose a time again.';
      } else {
        phase.value = FlowPhase.held;
        message.value = e.message;
      }
      return false;
    }
  }

  /// Gives up the held slot (best effort) so others can book it.
  Future<void> releaseHold() async {
    _timer?.cancel();
    final b = booking.value;
    final wasHeld = phase.value == FlowPhase.held;
    booking.value = null;
    phase.value = FlowPhase.selecting;
    selectedSlot.value = null;
    _holdKeyFor = null;
    message.value = null;
    if (b != null && wasHeld) {
      try {
        await bookings.cancel(b.id);
      } catch (_) {
        // The hold expires on its own after 5 minutes.
      }
    }
    alternatives.clear();
    if (step.value >= 2) await loadSlots();
  }

  /// After expiry: go back to slot selection.
  Future<void> restartFromSlots() async {
    step.value = 2;
    await releaseHold();
  }

  @override
  void onClose() {
    _timer?.cancel();
    _life?.dispose();
    super.onClose();
  }
}
