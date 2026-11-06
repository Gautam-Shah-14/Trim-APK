import 'package:get/get.dart';

import '../core/errors.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'base.dart';
import 'session_controller.dart';

class StaffController extends GetxController with Loadable {
  StaffController(this.repo, this.session);
  final TrimRepository repo;
  final SessionController session;

  final staff = <StaffMember>[].obs;
  final roles = <SalonRole>[].obs;
  final services = <SalonService>[].obs;
  final saving = false.obs;

  /// Set when the API says PLAN_LIMIT so the UI can show the upgrade message.
  final planLimitHit = false.obs;

  @override
  bool get hasData => staff.isNotEmpty;

  int get activeCount => staff.where((s) => s.isActive).length;

  Future<void> load() => runLoad(() async {
        final r = await Future.wait([repo.staff(session.salonId), repo.roles(session.salonId)]);
        staff.assignAll(r[0] as List<StaffMember>);
        roles.assignAll(r[1] as List<SalonRole>);
        if (session.access.has('services.view')) {
          try {
            services.assignAll(await repo.services(session.salonId));
          } catch (_) {}
        }
      });

  /// Returns null on success, else the message to show on the form.
  Future<String?> add({
    required String fullName,
    String? phone,
    String? email,
    required String tempPassword,
    required String roleId,
  }) async {
    if ((phone ?? '').trim().isEmpty && (email ?? '').trim().isEmpty) {
      return 'Enter a phone number or an email';
    }
    if (tempPassword.length < 8 ||
        !RegExp(r'[A-Za-z]').hasMatch(tempPassword) ||
        !RegExp(r'\d').hasMatch(tempPassword)) {
      return 'Temporary password needs 8+ characters with a letter and a digit';
    }
    saving.value = true;
    planLimitHit.value = false;
    try {
      final s = await repo.createStaff(session.salonId,
          fullName: fullName.trim(), phone: _e164(phone), email: email?.trim(), tempPassword: tempPassword, roleId: roleId);
      staff.add(s);
      return null;
    } on ApiException catch (e) {
      if (e.isPlanLimit) {
        planLimitHit.value = true;
        return 'Your plan\'s staff limit is reached. Upgrade to Pro on the Trim website to add more staff.';
      }
      if (e.isSubscriptionInactive) session.refreshContext();
      final issues = e.fieldIssues;
      return issues.isNotEmpty ? issues.entries.map((x) => '${x.key}: ${x.value}').join('\n') : e.friendly;
    } catch (e) {
      return errorText(e);
    } finally {
      saving.value = false;
    }
  }

  static String? _e164(String? p) {
    final t = (p ?? '').trim();
    if (t.isEmpty || t.startsWith('+')) return t.isEmpty ? null : t;
    final d = t.replaceAll(RegExp(r'D'), '');
    return d.length == 10 ? '+91$d' : '+$d';
  }

  Future<void> setActive(StaffMember s, bool active) async {
    try {
      await repo.setStaffActive(session.salonId, s.id, active);
      await load();
    } on ApiException catch (e) {
      if (e.isPlanLimit) planLimitHit.value = true;
      session.fail(e);
    } catch (e) {
      session.fail(e);
    }
  }

  Future<void> changeRole(StaffMember s, SalonRole r) async {
    try {
      final u = await repo.updateStaff(session.salonId, s.id, {'roleId': r.id});
      final i = staff.indexWhere((x) => x.id == s.id);
      if (i >= 0) staff[i] = u;
    } catch (e) {
      session.fail(e);
    }
  }

  Future<bool> saveServices(StaffMember s, List<String> ids) async {
    try {
      await repo.setStaffServices(session.salonId, s.id, ids);
      final i = staff.indexWhere((x) => x.id == s.id);
      if (i >= 0) {
        final o = staff[i];
        staff[i] = StaffMember(
            id: o.id, userId: o.userId, displayName: o.displayName, roleId: o.roleId, roleName: o.roleName,
            photoMediaId: o.photoMediaId, isActive: o.isActive, isBookable: o.isBookable, serviceIds: ids);
      }
      return true;
    } catch (e) {
      session.fail(e);
      return false;
    }
  }

  Future<void> setPhoto(StaffMember s, String mediaId) async {
    try {
      final u = await repo.updateStaff(session.salonId, s.id, {'photoMediaId': mediaId});
      final i = staff.indexWhere((x) => x.id == s.id);
      if (i >= 0) staff[i] = u;
    } catch (e) {
      session.fail(e);
    }
  }
}

/// Roles: viewable by `staff.view`; custom role editor only when the plan allows.
class RolesController extends GetxController with Loadable {
  RolesController(this.repo, this.session);
  final TrimRepository repo;
  final SessionController session;

  final roles = <SalonRole>[].obs;
  final allPermissions = <String>[].obs;
  final saving = false.obs;

  @override
  bool get hasData => roles.isNotEmpty;

  /// Entitlement says custom roles are available AND user may manage roles.
  bool get canEdit =>
      session.access.canManageRoles && (session.subscription.value?.limits.customRoles ?? false);

  Future<void> load() => runLoad(() async {
        roles.assignAll(await repo.roles(session.salonId));
        if (allPermissions.isEmpty) allPermissions.assignAll(await repo.permissionKeys());
      });

  Future<bool> save({SalonRole? existing, required String name, required List<String> permissions}) async {
    if (name.trim().isEmpty) {
      UiFeedback.error('Role name is required');
      return false;
    }
    saving.value = true;
    try {
      if (existing == null) {
        roles.add(await repo.createRole(session.salonId, name.trim(), permissions));
      } else {
        final u = await repo.updateRole(session.salonId, existing.id, name: name.trim(), permissions: permissions);
        final i = roles.indexWhere((r) => r.id == existing.id);
        if (i >= 0) roles[i] = u;
      }
      return true;
    } catch (e) {
      session.fail(e);
      return false;
    } finally {
      saving.value = false;
    }
  }

  Future<void> remove(SalonRole r) async {
    try {
      await repo.deleteRole(session.salonId, r.id);
      roles.removeWhere((x) => x.id == r.id);
    } catch (e) {
      session.fail(e);
    }
  }
}
