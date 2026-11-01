import 'package:get/get.dart';

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'base.dart';
import 'session_controller.dart';

/// Validation shared by the service form and tests (spec §7.9).
class ServiceValidation {
  static Map<String, String> validate({
    required String name,
    required String durationText,
    required String bufferText,
    required String priceText,
  }) {
    final e = <String, String>{};
    if (name.trim().isEmpty) e['name'] = 'Name is required';
    final d = int.tryParse(durationText.trim());
    if (d == null || d < 5 || d > 480) e['duration'] = 'Duration must be 5–480 minutes';
    final b = bufferText.trim().isEmpty ? 0 : int.tryParse(bufferText.trim());
    if (b == null || b < 0 || b > 120) e['buffer'] = 'Buffer must be 0–120 minutes';
    final p = parseRupeesToPaise(priceText);
    if (p == null) {
      e['price'] = 'Enter a valid price';
    } else if (p > 10000000) {
      e['price'] = 'Price cannot exceed ₹1,00,000';
    }
    return e;
  }
}

class ServicesController extends GetxController with Loadable {
  ServicesController(this.repo, this.session);
  final TrimRepository repo;
  final SessionController session;

  final services = <SalonService>[].obs;
  final templates = <ServiceTemplate>[].obs;
  final saving = false.obs;

  @override
  bool get hasData => services.isNotEmpty;

  Future<void> load() => runLoad(() async {
        services.assignAll(await repo.services(session.salonId));
      });

  Future<void> loadTemplates() async {
    if (templates.isNotEmpty) return;
    try {
      templates.assignAll(await repo.serviceTemplates());
    } catch (e) {
      session.fail(e);
    }
  }

  Map<String, List<SalonService>> get byCategory {
    final m = <String, List<SalonService>>{};
    for (final s in services) {
      m.putIfAbsent(s.category, () => []).add(s);
    }
    return m;
  }

  Future<bool> save({
    SalonService? existing,
    ServiceTemplate? template,
    required String category,
    required String name,
    required int durationMin,
    required int bufferMin,
    required int pricePaise,
  }) async {
    saving.value = true;
    try {
      final body = {
        'category': category.trim().isEmpty ? 'General' : category.trim(),
        'name': name.trim(),
        'durationMin': durationMin,
        'bufferMin': bufferMin,
        'pricePaise': pricePaise,
        if (existing == null && template != null) 'templateId': template.id,
        if (existing == null && template != null) 'audience': template.audience,
      };
      if (existing == null) {
        services.add(await repo.createService(session.salonId, body));
      } else {
        final u = await repo.updateService(session.salonId, existing.id, body);
        final i = services.indexWhere((s) => s.id == existing.id);
        if (i >= 0) services[i] = u;
      }
      return true;
    } catch (e) {
      session.fail(e);
      return false;
    } finally {
      saving.value = false;
    }
  }

  Future<void> setActive(SalonService s, bool active) async {
    try {
      final u = await repo.updateService(session.salonId, s.id, {'isActive': active});
      final i = services.indexWhere((x) => x.id == s.id);
      if (i >= 0) services[i] = u;
    } catch (e) {
      session.fail(e);
    }
  }

  Future<void> remove(SalonService s) async {
    try {
      await repo.deleteService(session.salonId, s.id);
      services.removeWhere((x) => x.id == s.id);
    } catch (e) {
      session.fail(e);
    }
  }
}
