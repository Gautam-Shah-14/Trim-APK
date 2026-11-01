import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../core/errors.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'base.dart';
import 'session_controller.dart';

/// Walk-in booking: services -> staff -> time (from the availability endpoint) -> confirm.
class WalkInController extends GetxController {
  WalkInController(this.repo, this.session);
  final TrimRepository repo;
  final SessionController session;

  final services = <SalonService>[].obs;
  final staff = <StaffMember>[].obs;
  final selectedServiceIds = <String>{}.obs;
  final staffId = RxnString(); // null = any
  final date = DateTime.now().obs;
  final slots = <Slot>[].obs;
  final picked = Rxn<Slot>();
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
  }

  Future<void> loadSlots() async {
    if (selectedServiceIds.isEmpty) return;
    slotsLoading.value = true;
    slotsError.value = null;
    picked.value = null;
    try {
      final all = await repo.availability(session.salonId,
          serviceIds: selectedServiceIds.toList(), staffId: staffId.value, date: isoDate(date.value));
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
        await loadSlots();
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
