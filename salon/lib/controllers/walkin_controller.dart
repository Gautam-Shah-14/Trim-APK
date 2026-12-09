import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../core/errors.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'availability_gate.dart';
import 'base.dart';
import 'session_controller.dart';

/// Walk-in booking: services -> staff -> time (from the availability endpoint) -> confirm.
class WalkInController extends GetxController {
  WalkInController(this.repo, this.session, {AvailabilityGate? gate}) : _gate = gate ?? AvailabilityGate();
  final AvailabilityGate _gate;
  final TrimRepository repo;
  final SessionController session;

  final services = <SalonService>[].obs;
  final staff = <StaffMember>[].obs;
  final selectedServiceIds = <String>{}.obs;
  final staffId = RxnString(); // null = any
  final date = DateTime.now().obs;
  final slots = <Slot>[].obs;
  final picked = Rxn<Slot>();

  /// Server-suggested alternatives after SLOT_TAKEN (details.alternatives).
  final alternatives = <Slot>[].obs;
  final name = ''.obs;
  final phone = ''.obs;

  final loading = true.obs;
  final loadError = RxnString();
  final slotsLoading = false.obs;
  final slotsError = RxnString();
  final submitting = false.obs;
  final created = Rxn<Booking>();

  String _key = const Uuid().v4();

  Future<void> load() async {
    loading.value = true;
    loadError.value = null;
    try {
      final r = await Future.wait([repo.services(session.salonId), repo.staff(session.salonId)]);
      services.assignAll((r[0] as List<SalonService>).where((s) => s.isActive));
      staff.assignAll((r[1] as List<StaffMember>).where((s) => s.isActive && s.isBookable));
    } catch (e) {
      loadError.value = errorText(e);
    } finally {
      loading.value = false;
    }
  }

  List<SalonService> get chosen => services.where((s) => selectedServiceIds.contains(s.id)).toList();
  int get totalDuration => chosen.fold(0, (a, s) => a + s.durationMin);
  int get totalPrice => chosen.fold(0, (a, s) => a + s.pricePaise);

  /// Staff able to do every chosen service.
  List<StaffMember> get eligibleStaff =>
      staff.where((s) => selectedServiceIds.every(s.serviceIds.contains)).toList();

  void toggleService(String id) {
    if (!selectedServiceIds.remove(id)) selectedServiceIds.add(id);
    if (staffId.value != null && !eligibleStaff.any((s) => s.id == staffId.value)) {
      staffId.value = null;
    }
    _clearSlots();
  }

  void setStaff(String? id) {
    staffId.value = id;
    _clearSlots();
  }

  void setDate(DateTime d) {
    date.value = d;
    _clearSlots();
  }

  void _clearSlots() {
    slots.clear();
    picked.value = null;
    slotsError.value = null;
    alternatives.clear();
  }

  Future<void> pickNextFreeToday() async {
    if (selectedServiceIds.isEmpty) return;
    date.value = DateTime.now();
    await loadSlots(force: true);
    final now = DateTime.now();
    final next = slots.cast<Slot?>().firstWhere(
      (s) => s!.startsAt.isAfter(now),
      orElse: () => null,
    );
    if (next != null) {
      picked.value = next;
    } else if (slots.isNotEmpty) {
      picked.value = slots.last;
    } else {
      UiFeedback.error('No free slots left today.');
    }
  }

  Future<void> loadSlots({bool force = false}) async {
    if (selectedServiceIds.isEmpty) return;
    slotsLoading.value = true;
    slotsError.value = null;
    picked.value = null;
    try {
      final ids = selectedServiceIds.toList()..sort();
      final all = await _gate.fetch(
          '${ids.join(",")}|${staffId.value}|${isoDate(date.value)}',
          () => repo.availability(session.salonId, serviceIds: ids, staffId: staffId.value, date: isoDate(date.value)),
          force: force);
      // "Any staff": one slot per start time (first available staff).
      if (staffId.value == null) {
        final seen = <int>{};
        slots.assignAll(all.where((s) => seen.add(s.startsAt.millisecondsSinceEpoch)));
      } else {
        slots.assignAll(all);
      }
    } catch (e) {
      slotsError.value = session.handle(e);
    } finally {
      slotsLoading.value = false;
    }
  }

  String? get validationError {
    if (name.value.trim().isEmpty) return 'Enter the customer name';
    if (phone.value.trim().isNotEmpty && !RegExp(r'^\+?[0-9]{10,13}$').hasMatch(phone.value.trim())) {
      return 'Phone must be 10 digits (or +91…)';
    }
    if (selectedServiceIds.isEmpty) return 'Pick at least one service';
    if (picked.value == null) return 'Pick a time slot';
    return null;
  }

  /// +91 normalisation for 10-digit Indian numbers.
  String? get e164Phone {
    final p = phone.value.trim();
    if (p.isEmpty) return null;
    if (p.startsWith('+')) return p;
    final d = p.replaceAll(RegExp(r'\D'), '');
    return d.length == 10 ? '+91$d' : '+$d';
  }

  /// `details.alternatives[{staffId, startsAt, endsAt}]` from a 409 SLOT_TAKEN; tolerates absence.
  static List<Slot> parseAlternatives(dynamic details) {
    if (details is Map && details['alternatives'] is List) {
      return (details['alternatives'] as List).whereType<Map>().map(Slot.fromJson).toList();
    }
    return [];
  }

  void useAlternative(Slot s) {
    if (!slots.any((x) => x.staffId == s.staffId && x.startsAt == s.startsAt)) slots.add(s);
    picked.value = slots.firstWhere((x) => x.staffId == s.staffId && x.startsAt == s.startsAt);
    alternatives.clear();
  }

  Future<bool> submit() async {
    final err = validationError;
    if (err != null) {
      UiFeedback.error(err);
      return false;
    }
    if (submitting.value) return false;
    submitting.value = true;
    try {
      final s = picked.value!;
      created.value = await repo.createWalkIn(session.salonId,
          customerName: name.value.trim(),
          customerPhone: e164Phone,
          staffId: s.staffId,
          serviceIds: selectedServiceIds.toList(),
          startsAt: s.startsAt,
          idempotencyKey: _key);
      return true;
    } on ApiException catch (e) {
      if (e.code == 'SLOT_TAKEN') {
        UiFeedback.error('That slot was just taken. Pick another time.');
        _key = const Uuid().v4();
        picked.value = null;
        alternatives.assignAll(parseAlternatives(e.details));
        if (alternatives.isEmpty) await loadSlots(force: true);
      } else {
        session.fail(e);
      }
      return false;
    } catch (e) {
      session.fail(e);
      return false;
    } finally {
      submitting.value = false;
    }
  }
}
