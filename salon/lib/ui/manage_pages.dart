import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/base.dart';
import '../controllers/services_controller.dart';
import '../controllers/session_controller.dart';
import '../controllers/settings_controllers.dart';
import '../controllers/staff_controller.dart';
import '../core/config.dart';
import '../core/format.dart';
import '../core/permissions.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../services/image_service.dart';
import '../theme/tokens.dart';
import 'scope.dart';
import 'widgets.dart';

/// "More" menu: every entry is shown only if the permission list allows it.
class MoreTab extends StatelessWidget {
  const MoreTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Get.find<SessionController>();
    return Obx(() {
      final a = s.access;
      Widget item(IconData i, String t, String sub, Widget Function() page, {bool show = true}) => show
          ? ListTile(
              minVerticalPadding: 14,
              leading: Icon(i),
              title: Text(t, style: TrimText.title),
              subtitle: Text(sub),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Get.to(page),
            )
          : const SizedBox.shrink();
      return ListView(children: [
        ListTile(
          leading: MediaAvatar(name: s.user.value?.fullName ?? '?'),
          title: Text(s.user.value?.fullName ?? '', style: TrimText.title),
          subtitle: Text('${s.active.value?.roleName ?? ''} · ${s.active.value?.salonName ?? ''}'),
        ),
        const Divider(),
        item(Icons.content_cut, 'Services & prices', 'Duration, price, buffer', () => const ServicesPage(), show: a.canViewServices),
        item(Icons.groups_outlined, 'Staff', 'Team, roles, services each does', () => const StaffPage(), show: a.canViewStaff),
        item(Icons.admin_panel_settings_outlined, 'Roles & permissions', 'What each role can do', () => const RolesPage(), show: a.canViewStaff),
        item(Icons.payments_outlined, 'Payment methods', 'Accepted methods, UPI id', () => const PaymentMethodsPage(), show: a.has(Perm.paymentsConfigure)),
        item(Icons.storefront_outlined, 'Salon profile', 'Name, logo, hours, closures', () => const ProfilePage()),
        item(Icons.star_outline, 'Reviews', 'Ratings and replies', () => const ReviewsPage(), show: a.has(Perm.reviewsReply)),
        item(Icons.people_outline, 'Customers', 'Visit history and spending', () => const CustomersPage(), show: a.canViewCustomers),
        item(Icons.bar_chart, 'Analytics', 'Bookings and revenue summary', () => const AnalyticsPage(), show: a.canViewAnalytics),
        item(Icons.workspace_premium_outlined, 'Subscription', 'Plan status and limits', () => const SubscriptionPage()),
        item(Icons.settings_outlined, 'Account & settings', 'Password, sign out', () => const SettingsPage()),
      ]);
    });
  }
}

/// Wraps a screen body: shows a note + disables nothing itself; pages use [Access].
Widget _scaffold(String title, Widget body, {Widget? fab, List<Widget>? actions}) =>
    Scaffold(appBar: AppBar(title: Text(title), actions: actions), body: body, floatingActionButton: fab);

// ---------------- Services ----------------
class ServicesPage extends StatefulWidget {
  const ServicesPage({super.key});
  @override
  State<ServicesPage> createState() => _ServicesPageState();
}

class _ServicesPageState extends State<ServicesPage> {
  late final ServicesController c = Scope.services();
  final s = Get.find<SessionController>();
  @override
  void initState() {
    super.initState();
    c.load();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final edit = s.access.canEditServices;
      return _scaffold(
        'Services & prices',
        Column(children: [
          if (!edit) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: DisabledReason(s.access.has(Perm.servicesEdit) ? readOnlyHint(s) : 'View only. Your role cannot edit services.')),
          Expanded(
            child: LoadView(
              c: c,
              onRetry: c.load,
              builder: () => Obx(() {
                final g = c.byCategory;
                if (g.isEmpty) return ListView(children: const [SizedBox(height: 80), EmptyState(icon: Icons.content_cut, title: 'No services yet', subtitle: 'Add services from templates or create your own.')]);
                return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 96), children: [
                  for (final e in g.entries) ...[
                    SectionHeader(e.key),
                    for (final sv in e.value)
                      ListTile(
                        minVerticalPadding: 10,
                        title: Text(sv.name, style: TrimText.title.copyWith(color: sv.isActive ? null : pal(context).inkMuted)),
                        subtitle: Text('${fmtDuration(sv.durationMin)}${sv.bufferMin > 0 ? ' + ${sv.bufferMin}m buffer' : ''}${sv.isActive ? '' : ' · hidden'}'),
                        trailing: Text(formatPaise(sv.pricePaise), style: TrimText.title),
                        onTap: edit ? () => _form(context, existing: sv) : null,
                        onLongPress: edit ? () => c.setActive(sv, !sv.isActive) : null,
                      ),
                  ],
                ]);
              }),
            ),
          ),
        ]),
        fab: edit
            ? FloatingActionButton.extended(
                backgroundColor: pal(context).amber,
                foregroundColor: pal(context).onAmber,
                onPressed: () => _addChooser(context),
                icon: const Icon(Icons.add),
                label: const Text('Add service'))
            : null,
      );
    });
  }

  Future<void> _addChooser(BuildContext context) async {
    c.loadTemplates();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(TrimRadius.lg))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        builder: (_, scroll) => Obx(() => ListView(controller: scroll, children: [
              ListTile(
                leading: const Icon(Icons.edit_note),
                title: Text('Custom service', style: TrimText.title),
                onTap: () {
                  Navigator.pop(ctx);
                  _form(context);
                },
              ),
              const SectionHeader('Or start from a template'),
              if (c.templates.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Skeleton(height: 120)),
              for (final t in c.templates)
                ListTile(
                  title: Text(t.name),
                  subtitle: Text('${t.category} · ${fmtDuration(t.defaultDurationMin)} · suggested ${formatPaise(t.suggestedPricePaise)}'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _form(context, template: t);
                  },
                ),
            ])),
      ),
    );
  }

  Future<void> _form(BuildContext context, {SalonService? existing, ServiceTemplate? template}) async {
    final name = TextEditingController(text: existing?.name ?? template?.name ?? '');
    final cat = TextEditingController(text: existing?.category ?? template?.category ?? '');
    final dur = TextEditingController(text: '${existing?.durationMin ?? template?.defaultDurationMin ?? 30}');
    final buf = TextEditingController(text: '${existing?.bufferMin ?? 0}');
    final price = TextEditingController(text: paiseToInput(existing?.pricePaise ?? template?.suggestedPricePaise ?? 0));
    var errs = <String, String>{};
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(TrimRadius.lg))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(existing == null ? 'New service' : 'Edit service', style: Theme.of(ctx).textTheme.headlineSmall),
              const SizedBox(height: 12),
              TextField(controller: name, decoration: InputDecoration(labelText: 'Name', errorText: errs['name'])),
              const SizedBox(height: 12),
              TextField(controller: cat, decoration: const InputDecoration(labelText: 'Category (e.g. Hair)')),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: TextField(controller: dur, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Duration (min)', errorText: errs['duration']))),
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: buf, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Buffer (min)', errorText: errs['buffer']))),
              ]),
              const SizedBox(height: 12),
              TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Price', prefixText: '₹ ', errorText: errs['price'])),
              const SizedBox(height: 16),
              Obx(() => BigButton(
                    label: 'Save',
                    busy: c.saving.value,
                    onPressed: () async {
                      final e = ServiceValidation.validate(name: name.text, durationText: dur.text, bufferText: buf.text, priceText: price.text);
                      if (e.isNotEmpty) {
                        set(() => errs = e);
                        return;
                      }
                      final ok = await c.save(
                          existing: existing,
                          template: template,
                          category: cat.text,
                          name: name.text,
                          durationMin: int.parse(dur.text.trim()),
                          bufferMin: buf.text.trim().isEmpty ? 0 : int.parse(buf.text.trim()),
                          pricePaise: parseRupeesToPaise(price.text)!);
                      if (ok && ctx.mounted) Navigator.pop(ctx);
                    },
                  )),
              if (existing != null) ...[
                const SizedBox(height: 8),
                TextButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await c.setActive(existing, !existing.isActive);
                    },
                    child: Text(existing.isActive ? 'Hide from booking' : 'Show in booking')),
                TextButton(
                    style: TextButton.styleFrom(foregroundColor: pal(ctx).danger),
                    onPressed: () async {
                      if (await confirm(ctx, 'Delete ${existing.name}?', 'Past bookings keep their saved copy.', yes: 'Delete', danger: true)) {
                        await c.remove(existing);
                        if (ctx.mounted) Navigator.pop(ctx);
                      }
                    },
                    child: const Text('Delete service')),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

// ---------------- Staff ----------------
class StaffPage extends StatefulWidget {
  const StaffPage({super.key});
  @override
  State<StaffPage> createState() => _StaffPageState();
}

class _StaffPageState extends State<StaffPage> {
  late final StaffController c = Scope.staff();
  final s = Get.find<SessionController>();
  @override
  void initState() {
    super.initState();
    c.load();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final manage = s.access.canManageStaff;
      final sub = s.subscription.value;
      final p = pal(context);
      return _scaffold(
        'Staff',
        Column(children: [
          if (sub != null && sub.limits.maxStaff != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text('${c.activeCount} of ${sub.limits.maxStaff} staff used on the ${sub.planCode} plan', style: TrimText.bodySmall.copyWith(color: p.inkMuted)),
            ),
          if (c.planLimitHit.value)
            Card(
              color: p.amberSoft,
              margin: const EdgeInsets.all(16),
              child: ListTile(
                leading: Icon(Icons.workspace_premium, color: p.amberDeep),
                title: const Text('Staff limit reached'),
                subtitle: const Text('Upgrade to Pro on the Trim website for unlimited staff.'),
                trailing: TextButton(onPressed: () => openWebsite(), child: const Text('Upgrade')),
              ),
            ),
          if (!manage) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: DisabledReason(s.access.has(Perm.staffManage) ? readOnlyHint(s) : 'View only. Your role cannot manage staff.')),
          Expanded(
            child: LoadView(
              c: c,
              onRetry: c.load,
              builder: () => Obx(() => ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 96, top: 8),
                    itemCount: c.staff.length,
                    itemBuilder: (_, i) {
                      final m = c.staff[i];
                      return Card(
                        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        child: ListTile(
                          minVerticalPadding: 12,
                          leading: MediaAvatar(name: m.displayName, mediaId: m.photoMediaId),
                          title: Text(m.displayName, style: TrimText.title.copyWith(color: m.isActive ? null : p.inkMuted)),
                          subtitle: Text('${m.roleName}${m.isActive ? '' : ' · deactivated'} · ${m.serviceIds.length} services'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _detail(context, m),
                        ),
                      );
                    },
                  )),
            ),
          ),
        ]),
        fab: manage
            ? FloatingActionButton.extended(
                backgroundColor: p.amber,
                foregroundColor: p.onAmber,
                onPressed: () => _add(context),
                icon: const Icon(Icons.person_add),
                label: const Text('Add staff'))
            : null,
      );
    });
  }

  Future<void> _add(BuildContext context) async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final email = TextEditingController();
    final pw = TextEditingController();
    String? roleId = c.roles.where((r) => r.name == 'stylist').firstOrNull?.id ?? c.roles.firstOrNull?.id;
    String? err;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(TrimRadius.lg))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Add staff member', style: Theme.of(ctx).textTheme.headlineSmall),
              const SizedBox(height: 12),
              TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Full name')),
              const SizedBox(height: 12),
              TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone (+91…)')),
              const SizedBox(height: 12),
              TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email (or phone above)')),
              const SizedBox(height: 12),
              TextField(controller: pw, decoration: const InputDecoration(labelText: 'Temporary password', helperText: 'Share it with them; they can change it after signing in.')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: roleId,
                items: [for (final r in c.roles) DropdownMenuItem(value: r.id, child: Text(r.name))],
                onChanged: (v) => roleId = v,
                decoration: const InputDecoration(labelText: 'Role'),
              ),
              if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: TextStyle(color: pal(ctx).danger, fontWeight: FontWeight.w600))),
              const SizedBox(height: 16),
              Obx(() => BigButton(
                    label: 'Add',
                    busy: c.saving.value,
                    onPressed: () async {
                      if (name.text.trim().isEmpty || roleId == null) {
                        set(() => err = 'Name and role are required');
                        return;
                      }
                      final e = await c.add(fullName: name.text, phone: phone.text, email: email.text, tempPassword: pw.text, roleId: roleId!);
                      if (e == null) {
                        if (ctx.mounted) Navigator.pop(ctx);
                      } else {
                        set(() => err = e);
                      }
                    },
                  )),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _detail(BuildContext context, StaffMember m) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(TrimRadius.lg))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Obx(() {
          final cur = c.staff.firstWhereOrNull((x) => x.id == m.id) ?? m;
          final manage = s.access.canManageStaff;
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              MediaAvatar(name: cur.displayName, mediaId: cur.photoMediaId, size: 56),
              const SizedBox(width: 12),
              Expanded(child: Text(cur.displayName, style: Theme.of(ctx).textTheme.headlineSmall)),
            ]),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: c.roles.any((r) => r.id == cur.roleId) ? cur.roleId : null,
              items: [for (final r in c.roles) DropdownMenuItem(value: r.id, child: Text(r.name))],
              onChanged: manage ? (v) => c.changeRole(cur, c.roles.firstWhere((r) => r.id == v)) : null,
              decoration: const InputDecoration(labelText: 'Role'),
            ),
            const SizedBox(height: 12),
            BigButton(label: 'Services they do (${cur.serviceIds.length})', icon: Icons.content_cut, outlined: true, onPressed: manage ? () { Navigator.pop(ctx); _pickServices(context, cur); } : null),
            const SizedBox(height: 8),
            BigButton(
                label: 'Set photo',
                icon: Icons.photo_camera_outlined,
                outlined: true,
                onPressed: manage
                    ? () async {
                        final img = await ImageService.pick(maxSide: 640);
                        if (img == null) return;
                        try {
                          final id = await Get.find<TrimRepository>().uploadImage(kind: 'staff_photo', mime: img.mime, bytes: img.bytes, salonId: s.salonId);
                          await c.setPhoto(cur, id);
                        } catch (e) {
                          s.fail(e);
                        }
                      }
                    : null),
            const SizedBox(height: 8),
            if (manage)
              BigButton(
                label: cur.isActive ? 'Deactivate' : 'Reactivate',
                icon: cur.isActive ? Icons.person_off_outlined : Icons.person_outline,
                outlined: true,
                danger: cur.isActive,
                onPressed: () async {
                  if (!cur.isActive || await confirm(ctx, 'Deactivate ${cur.displayName}?', 'They will no longer be able to sign in or take bookings. You can reactivate later.', yes: 'Deactivate', danger: true)) {
                    await c.setActive(cur, !cur.isActive);
                  }
                },
              )
            else
              const DisabledReason('Your role cannot change staff.'),
          ]);
        }),
      ),
    );
  }

  Future<void> _pickServices(BuildContext context, StaffMember m) async {
    final chosen = <String>{...m.serviceIds};
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(TrimRadius.lg))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.8,
          builder: (_, scroll) => Column(children: [
            Padding(padding: const EdgeInsets.all(16), child: Text('${m.displayName}: services', style: Theme.of(ctx).textTheme.headlineSmall)),
            Expanded(
              child: ListView(controller: scroll, children: [
                if (c.services.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No services to pick. Add services first.')),
                for (final sv in c.services.where((x) => x.isActive))
                  CheckboxListTile(
                    value: chosen.contains(sv.id),
                    title: Text(sv.name),
                    subtitle: Text(sv.category),
                    onChanged: (v) => set(() => v == true ? chosen.add(sv.id) : chosen.remove(sv.id)),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: BigButton(
                  label: 'Save',
                  onPressed: () async {
                    if (await c.saveServices(m, chosen.toList()) && ctx.mounted) Navigator.pop(ctx);
                  }),
            ),
          ]),
        ),
      ),
    );
  }
}

// ---------------- Roles ----------------
class RolesPage extends StatefulWidget {
  const RolesPage({super.key});
  @override
  State<RolesPage> createState() => _RolesPageState();
}

class _RolesPageState extends State<RolesPage> {
  late final RolesController c = Scope.roles();
  final s = Get.find<SessionController>();
  @override
  void initState() {
    super.initState();
    c.load();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final p = pal(context);
      final entitled = s.subscription.value?.limits.customRoles ?? false;
      return _scaffold(
        'Roles & permissions',
        Column(children: [
          if (!entitled)
            Card(
              color: p.infoSoft,
              margin: const EdgeInsets.all(16),
              child: const ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('Custom roles are a Pro feature'),
                subtitle: Text('Your plan uses the four standard roles. Their permissions are fixed.'),
              ),
            ),
          Expanded(
            child: LoadView(
              c: c,
              onRetry: c.load,
              builder: () => Obx(() => ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 96), children: [
                    for (final r in c.roles)
                      ExpansionTile(
                        title: Text(r.name, style: TrimText.title),
                        subtitle: Text('${r.isSystem ? 'Standard' : 'Custom'} · ${r.permissions.length} permissions'),
                        trailing: c.canEdit && !r.isSystem ? IconButton(icon: const Icon(Icons.edit), onPressed: () => _edit(context, r)) : null,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: Wrap(spacing: 6, runSpacing: 6, children: [for (final k in r.permissions) Chip(label: Text(Perm.label(k), style: TrimText.caption))]),
                          ),
                        ],
                      ),
                  ])),
            ),
          ),
        ]),
        fab: c.canEdit
            ? FloatingActionButton.extended(
                backgroundColor: p.amber, foregroundColor: p.onAmber, onPressed: () => _edit(context, null), icon: const Icon(Icons.add), label: const Text('Custom role'))
            : null,
      );
    });
  }

  Future<void> _edit(BuildContext context, SalonRole? r) async {
    final name = TextEditingController(text: r?.name ?? '');
    final chosen = <String>{...(r?.permissions ?? [])};
    final keys = c.allPermissions.isEmpty ? Perm.all : c.allPermissions.toList();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(TrimRadius.lg))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.9,
          builder: (_, scroll) => Column(children: [
            Padding(padding: const EdgeInsets.all(16), child: TextField(controller: name, decoration: const InputDecoration(labelText: 'Role name'))),
            Expanded(
              child: ListView(controller: scroll, children: [
                for (final k in keys)
                  SwitchListTile(title: Text(Perm.label(k)), subtitle: Text(k), value: chosen.contains(k), onChanged: (v) => set(() => v ? chosen.add(k) : chosen.remove(k))),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Obx(() => BigButton(
                    label: 'Save role',
                    busy: c.saving.value,
                    onPressed: () async {
                      if (await c.save(existing: r, name: name.text, permissions: chosen.toList()) && ctx.mounted) Navigator.pop(ctx);
                    })),
                if (r != null)
                  TextButton(
                      style: TextButton.styleFrom(foregroundColor: pal(ctx).danger),
                      onPressed: () async {
                        if (await confirm(ctx, 'Delete ${r.name}?', 'Staff must be moved to another role first.', yes: 'Delete', danger: true)) {
                          await c.remove(r);
                          if (ctx.mounted) Navigator.pop(ctx);
                        }
                      },
                      child: const Text('Delete role')),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// ---------------- Payment methods ----------------
class PaymentMethodsPage extends StatefulWidget {
  const PaymentMethodsPage({super.key});
  @override
  State<PaymentMethodsPage> createState() => _PaymentMethodsPageState();
}

class _PaymentMethodsPageState extends State<PaymentMethodsPage> {
  late final PaymentMethodsController c = Scope.payments();
  final s = Get.find<SessionController>();
  final _upi = TextEditingController();
  bool _upiInit = false;
  @override
  void initState() {
    super.initState();
    c.load();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final edit = s.access.canConfigurePayments;
      if (!_upiInit && c.methods.isNotEmpty) {
        _upi.text = c.methods.firstWhereOrNull((m) => m.code == 'upi')?.upiId ?? '';
        _upiInit = true;
      }
      return _scaffold(
        'Payment methods',
        LoadView(
          c: c,
          onRetry: c.load,
          builder: () => Obx(() => ListView(padding: const EdgeInsets.all(16), children: [
                const Text('Customers pay you directly. Trim only records the method on each bill.'),
                if (!edit) DisabledReason(readOnlyHint(s)),
                const SizedBox(height: 8),
                for (var i = 0; i < c.methods.length; i++) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(c.methods[i].label, style: TrimText.title),
                    value: c.methods[i].isEnabled,
                    onChanged: edit ? (v) => c.toggle(i, v) : null,
                  ),
                  if (c.methods[i].code == 'upi' && c.methods[i].isEnabled)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextField(
                        controller: _upi,
                        enabled: edit,
                        autocorrect: false,
                        decoration: const InputDecoration(labelText: 'UPI id', hintText: 'salon@bank'),
                        onChanged: c.setUpi,
                      ),
                    ),
                ],
                const SizedBox(height: 16),
                BigButton(label: 'Save', busy: c.saving.value, onPressed: edit ? c.save : null),
              ])),
        ),
      );
    });
  }
}

// ---------------- Profile ----------------
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final ProfileController c = Scope.profile();
  final s = Get.find<SessionController>();
  final name = TextEditingController(), desc = TextEditingController(), phone = TextEditingController(), addr = TextEditingController(), city = TextEditingController(), pin = TextEditingController(), footer = TextEditingController();
  bool _filled = false;

  @override
  void initState() {
    super.initState();
    c.load();
  }

  void _fill(SalonProfile p) {
    if (_filled) return;
    _filled = true;
    name.text = p.name;
    desc.text = p.description ?? '';
    phone.text = p.phone ?? '';
    addr.text = p.addressLine ?? '';
    city.text = p.city ?? '';
    pin.text = p.pincode ?? '';
    footer.text = p.billFooter ?? '';
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final edit = s.access.canEditSettings;
      return _scaffold(
        'Salon profile',
        LoadView(
          c: c,
          onRetry: c.load,
          builder: () {
            final sal = c.salon.value;
            if (sal == null) return const SizedBox.shrink();
            _fill(sal);
            return ListView(padding: const EdgeInsets.all(16), children: [
              if (!edit) DisabledReason(s.access.has(Perm.settingsEdit) ? readOnlyHint(s) : 'View only. Your role cannot edit the salon profile.'),
              Center(child: MediaAvatar(name: sal.name, mediaId: sal.logoMediaId, size: 96)),
              const SizedBox(height: 8),
              if (edit)
                Center(
                  child: TextButton.icon(
                    icon: const Icon(Icons.image_outlined),
                    label: const Text('Change logo'),
                    onPressed: () async {
                      final img = await ImageService.pick(maxSide: 512);
                      if (img == null) {
                        UiFeedback.info('No image chosen (or it could not be shrunk under 200 KB).');
                        return;
                      }
                      await c.setLogo(img.mime, img.bytes);
                    },
                  ),
                ),
              const SizedBox(height: 8),
              TextField(controller: name, enabled: edit, decoration: const InputDecoration(labelText: 'Salon name')),
              const SizedBox(height: 12),
              TextField(controller: desc, enabled: edit, maxLines: 3, decoration: const InputDecoration(labelText: 'About')),
              const SizedBox(height: 12),
              TextField(controller: phone, enabled: edit, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone')),
              const SizedBox(height: 12),
              TextField(controller: addr, enabled: edit, decoration: const InputDecoration(labelText: 'Address')),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: TextField(controller: city, enabled: edit, decoration: const InputDecoration(labelText: 'City'))),
                const SizedBox(width: 12),
                Expanded(child: TextField(controller: pin, enabled: edit, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Pincode'))),
              ]),
              const SizedBox(height: 12),
              TextField(controller: footer, enabled: edit, maxLines: 2, decoration: const InputDecoration(labelText: 'Bill footer', helperText: 'Printed at the bottom of every bill PDF')),
              const SizedBox(height: 16),
              BigButton(
                  label: 'Save profile',
                  busy: c.saving.value,
                  onPressed: edit
                      ? () => c.saveProfile({
                            'name': name.text.trim(),
                            'description': _nz(desc.text),
                            'phone': _nz(phone.text),
                            'addressLine': _nz(addr.text),
                            'city': _nz(city.text),
                            'pincode': _nz(pin.text),
                            // billFooter needs the Pro bill_templates entitlement: only send when changed.
                            if (footer.text.trim() != (sal.billFooter ?? '')) 'billFooter': _nz(footer.text),
                          })
                      : null),
              const SectionHeader('Opening hours'),
              for (var i = 0; i < c.hours.length; i++) _HoursRowTile(c, i, edit),
              const SizedBox(height: 8),
              BigButton(label: 'Save hours', outlined: true, busy: c.saving.value, onPressed: edit ? c.saveHours : null),
              SectionHeader('Closures', trailing: edit ? TextButton.icon(onPressed: () => _addClosure(context), icon: const Icon(Icons.add), label: const Text('Add')) : null),
              if (c.closures.isEmpty) const DisabledReason('No closures scheduled.'),
              for (final cl in c.closures)
                ListTile(
                  leading: const Icon(Icons.event_busy),
                  title: Text(cl.date),
                  subtitle: Text(cl.reason ?? ''),
                  trailing: edit ? IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => c.removeClosure(cl)) : null,
                ),
              const SizedBox(height: 24),
            ]);
          },
        ),
      );
    });
  }

  static String? _nz(String s) => s.trim().isEmpty ? null : s.trim();

  Future<void> _addClosure(BuildContext context) async {
    final d = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
    if (d == null || !context.mounted) return;
    final reason = await promptText(context, 'Reason (optional)', label: 'e.g. Diwali');
    await c.addClosure(isoDate(d), reason);
  }
}

const _days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

class _HoursRowTile extends StatelessWidget {
  const _HoursRowTile(this.c, this.i, this.edit);
  final ProfileController c;
  final int i;
  final bool edit;

  Future<void> _pick(BuildContext context, bool opens) async {
    final h = c.hours[i];
    final cur = (opens ? h.opens : h.closes).split(':');
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.tryParse(cur[0]) ?? 10, minute: int.tryParse(cur[1]) ?? 0));
    if (t == null) return;
    final v = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    c.setHours(i, opens ? h.copyWith(opens: v) : h.copyWith(closes: v));
  }

  @override
  Widget build(BuildContext context) => Obx(() {
        final h = c.hours[i];
        return Row(children: [
          SizedBox(width: 48, child: Text(_days[h.weekday % 7], style: TrimText.title)),
          Switch(value: !h.isClosed, onChanged: edit ? (v) => c.setHours(i, h.copyWith(isClosed: !v)) : null),
          const Spacer(),
          if (h.isClosed)
            const Padding(padding: EdgeInsets.only(right: 16), child: Text('Closed'))
          else ...[
            TextButton(onPressed: edit ? () => _pick(context, true) : null, child: Text(h.opens)),
            const Text('–'),
            TextButton(onPressed: edit ? () => _pick(context, false) : null, child: Text(h.closes)),
          ],
        ]);
      });
}

// ---------------- Reviews ----------------
class ReviewsPage extends StatefulWidget {
  const ReviewsPage({super.key});
  @override
  State<ReviewsPage> createState() => _ReviewsPageState();
}

class _ReviewsPageState extends State<ReviewsPage> {
  late final ReviewsController c = Scope.reviews();
  final s = Get.find<SessionController>();
  @override
  void initState() {
    super.initState();
    c.load();
  }

  @override
  Widget build(BuildContext context) {
    return _scaffold(
      'Reviews',
      LoadView(
        c: c,
        onRetry: c.load,
        builder: () => Obx(() {
          final p = pal(context);
          if (c.items.isEmpty) return ListView(children: const [SizedBox(height: 80), EmptyState(icon: Icons.star_border, title: 'No reviews yet')]);
          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(8),
            itemCount: c.items.length + 1,
            itemBuilder: (_, i) {
              if (i == c.items.length) {
                return c.nextCursor.value == null ? const SizedBox(height: 16) : Padding(padding: const EdgeInsets.all(16), child: BigButton(label: 'Load more', outlined: true, onPressed: c.loadMore));
              }
              final r = c.items[i];
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      for (var k = 1; k <= 5; k++) Icon(k <= r.rating ? Icons.star : Icons.star_border, color: p.amberDeep, size: 22),
                      const Spacer(),
                      Text(r.customerName ?? 'Customer', style: TrimText.caption),
                    ]),
                    if ((r.comment ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(r.comment!)),
                    if (r.replyText != null)
                      Container(
                        margin: const EdgeInsets.only(top: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: p.surfaceWarm, borderRadius: TrimRadius.mdAll),
                        child: Text('Your reply: ${r.replyText}', style: TrimText.bodySmall),
                      ),
                    if (s.access.has(Perm.reviewsReply))
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: s.access.canReply
                              ? () async {
                                  final t = await promptText(context, 'Reply publicly', label: 'Your reply', initial: r.replyText, maxLines: 4, maxLength: 1000);
                                  if (t != null) c.reply(r, t);
                                }
                              : () => UiFeedback.error(readOnlyHint(s)),
                          child: Text(r.replyText == null ? 'Reply' : 'Edit reply'),
                        ),
                      ),
                  ]),
                ),
              );
            },
          );
        }),
      ),
    );
  }
}

// ---------------- Customers ----------------
class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key});
  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  late final CustomersController c = Scope.customers()..load();
  final _search = ''.obs;

  List<Customer> get _filtered {
    final q = _search.value.toLowerCase();
    if (q.isEmpty) return c.items;
    return c.items.where((e) => e.name.toLowerCase().contains(q) || (e.phone ?? '').contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) => _scaffold(
        'Customers',
        LoadView(
          c: c,
          onRetry: c.load,
          builder: () => Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                decoration: const InputDecoration(hintText: 'Search by name or phone', prefixIcon: Icon(Icons.search), isDense: true),
                onChanged: (v) => _search.value = v,
              ),
            ),
            Expanded(
              child: Obx(() {
                final list = _filtered;
                if (list.isEmpty) return const EmptyState(icon: Icons.people_outline, title: 'No customers yet');
                return NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.metrics.pixels > n.metrics.maxScrollExtent - 200) c.loadMore();
                    return false;
                  },
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
                    itemBuilder: (_, i) => _CustomerTile(list[i]),
                  ),
                );
              }),
            ),
          ]),
        ),
      );
}

class _CustomerTile extends StatelessWidget {
  const _CustomerTile(this.c);
  final Customer c;
  @override
  Widget build(BuildContext context) {
    final spent = formatPaise(c.totalSpentPaise);
    final visits = '${c.bookingCount} visit${c.bookingCount == 1 ? '' : 's'}';
    final lastStr = c.lastVisit != null ? fmtDate(c.lastVisit!) : null;
    return ListTile(
      leading: MediaAvatar(name: c.name),
      title: Text(c.name, style: TrimText.title),
      subtitle: Text([visits, 'spent $spent', if (lastStr != null) 'last $lastStr'].join(' · ')),
      trailing: c.phone != null ? const Icon(Icons.phone_outlined, size: 20) : null,
    );
  }
}

// ---------------- Analytics ----------------
class AnalyticsPage extends StatefulWidget {
  const AnalyticsPage({super.key});
  @override
  State<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends State<AnalyticsPage> {
  late final AnalyticsController c = Scope.analytics();
  @override
  void initState() {
    super.initState();
    c.load();
  }

  @override
  Widget build(BuildContext context) {
    return _scaffold(
      'Analytics',
      LoadView(
        c: c,
        onRetry: c.load,
        builder: () => Obx(() {
          final a = c.summary.value;
          final p = pal(context);
          if (a == null) return const SizedBox.shrink();
          Widget stat(String l, String v, Color col) => Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(v, style: TrimText.h2.copyWith(color: col)),
                      Text(l, style: TrimText.caption.copyWith(color: p.inkMuted)),
                    ]),
                  ),
                ),
              );
          return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
            Wrap(spacing: 8, children: [
              for (final d in const [7, 30, 90]) ChoiceChip(label: Text('Last $d days'), selected: c.rangeDays.value == d, onSelected: (_) => c.setRange(d)),
            ]),
            const SizedBox(height: 12),
            Row(children: [stat('Bookings', '${a.bookings}', p.ink), stat('Completed', '${a.completed}', p.success)]),
            Row(children: [stat('No-shows', '${a.noShows}', p.danger), stat('Revenue', formatPaise(a.revenuePaise), p.amberDeep)]),
            if (a.daily.isNotEmpty) ...[
              const SectionHeader('Bookings per day'),
              SizedBox(
                height: 180,
                child: BarChart(BarChartData(
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  titlesData: const FlTitlesData(show: false),
                  barGroups: [
                    for (var i = 0; i < a.daily.length; i++)
                      BarChartGroupData(x: i, barRods: [BarChartRodData(toY: a.daily[i].bookings.toDouble(), color: p.amber, width: 14, borderRadius: BorderRadius.circular(4))]),
                  ],
                )),
              ),
            ],
            const SizedBox(height: 16),
            Text('Detailed per-service and per-staff analytics are on the Windows desktop app (Pro).', style: TrimText.bodySmall.copyWith(color: p.inkMuted)),
          ]);
        }),
      ),
    );
  }
}

// ---------------- Subscription ----------------
class SubscriptionPage extends StatelessWidget {
  const SubscriptionPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Get.find<SessionController>();
    return _scaffold(
      'Subscription',
      Obx(() {
        final sub = s.subscription.value;
        final p = pal(context);
        if (sub == null) return ErrorRetry(message: 'Subscription details are not loaded.', onRetry: s.refreshContext);
        final days = sub.trialDaysLeft();
        return ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(sub.planCode.toUpperCase(), style: TrimText.h2),
                const SizedBox(height: 4),
                Text('Status: ${sub.status.replaceAll('_', ' ')}', style: TrimText.title.copyWith(color: sub.isReadOnly ? p.danger : p.success)),
                if (days != null) Text('Free trial: $days day${days == 1 ? '' : 's'} left'),
                if (sub.currentPeriodEnd != null) Text('Current period ends ${fmtDate(sub.currentPeriodEnd!)}'),
                const Divider(height: 24),
                Text('Staff: ${sub.staffUsed}${sub.limits.maxStaff == null ? ' (unlimited)' : ' of ${sub.limits.maxStaff}'}'),
                Text('Custom roles: ${sub.limits.customRoles ? 'yes' : 'no'}'),
                Text('Analytics: ${sub.limits.analyticsLevel}'),
              ]),
            ),
          ),
          if (sub.isReadOnly)
            Card(color: p.dangerSoft, child: const ListTile(leading: Icon(Icons.lock_outline), title: Text('Read-only mode'), subtitle: Text('You can view data and check customers in. New bookings, bills and edits are paused until the plan is active.'))),
          const SizedBox(height: 16),
          BigButton(label: 'Manage plan on the website', icon: Icons.open_in_new, onPressed: () => openWebsite()),
          const SizedBox(height: 8),
          Text('Plans are changed and paid on ${AppConfig.websiteUrl}. The app never takes subscription payments.', style: TrimText.bodySmall.copyWith(color: p.inkMuted)),
          const SizedBox(height: 16),
          BigButton(label: 'Refresh status', outlined: true, onPressed: s.refreshContext),
        ]);
      }),
    );
  }
}

// ---------------- Settings ----------------
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Get.find<SessionController>();
    return _scaffold(
      'Account & settings',
      ListView(children: [
        ListTile(leading: const Icon(Icons.person_outline), title: Text(s.user.value?.fullName ?? ''), subtitle: Text(s.user.value?.phone ?? s.user.value?.email ?? '')),
        ListTile(leading: const Icon(Icons.storefront), title: Text(s.active.value?.salonName ?? ''), subtitle: Text('Role: ${s.active.value?.roleName ?? ''}')),
        ExpansionTile(
          leading: const Icon(Icons.verified_user_outlined),
          title: const Text('My permissions'),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Wrap(spacing: 6, runSpacing: 6, children: [for (final k in s.active.value?.permissions ?? <String>[]) Chip(label: Text(Perm.label(k), style: TrimText.caption))]),
            ),
          ],
        ),
        ListTile(leading: const Icon(Icons.lock_reset), title: const Text('Change password'), trailing: const Icon(Icons.chevron_right), onTap: () => Get.to(() => const ChangePasswordPage())),
        if (s.memberships.length > 1)
          ListTile(leading: const Icon(Icons.swap_horiz), title: const Text('Switch salon'), onTap: () => Get.offAllNamed(Routes.switcher)),
        ListTile(leading: const Icon(Icons.public), title: const Text('Trim website'), subtitle: Text(AppConfig.websiteUrl), onTap: () => openWebsite('')),
        ListTile(leading: const Icon(Icons.info_outline), title: const Text('About & legal'), trailing: const Icon(Icons.chevron_right), onTap: () => Get.to(() => const AboutPage())),
        const Divider(),
        ListTile(
          leading: Icon(Icons.delete_forever, color: pal(context).danger),
          title: Text('Delete my account', style: TextStyle(color: pal(context).danger)),
          subtitle: const Text('Permanently remove your data'),
          onTap: () async {
            final yes = await confirm(
              context,
              'Delete your account?',
              'Your profile, staff memberships and login will be permanently removed. '
              'Bookings and invoices you created will remain anonymised in salon records. '
              'This cannot be undone.',
              yes: 'Delete account',
              danger: true,
            );
            if (!yes) return;
            try {
              await s.repo.deleteAccount();
              s.logout();
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(errorText(e))),
                );
              }
            }
          },
        ),
        ListTile(
          leading: Icon(Icons.logout, color: pal(context).danger),
          title: Text('Sign out', style: TextStyle(color: pal(context).danger, fontWeight: FontWeight.w700)),
          onTap: () async {
            if (await confirm(context, 'Sign out?', 'You will need to sign in again.', yes: 'Sign out', danger: true)) s.logout();
          },
        ),
        const Padding(padding: EdgeInsets.all(16), child: Text('Trim Salon 0.1.0 · A TokenBurners product')),
      ]),
    );
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});
  @override
  Widget build(BuildContext context) => _scaffold(
        'About & legal',
        ListView(children: [
          const ListTile(title: Text('Trim Salon'), subtitle: Text('Version 0.1.0 · A TokenBurners product')),
          const Divider(),
          ListTile(leading: const Icon(Icons.privacy_tip_outlined), title: const Text('Privacy Policy'), trailing: const Icon(Icons.open_in_new), onTap: () => openExternal(AppConfig.legalPrivacyUrl)),
          ListTile(leading: const Icon(Icons.gavel_outlined), title: const Text('Terms of Use'), trailing: const Icon(Icons.open_in_new), onTap: () => openExternal(AppConfig.legalTermsUrl)),
          ListTile(leading: const Icon(Icons.cookie_outlined), title: const Text('Cookies Notice'), trailing: const Icon(Icons.open_in_new), onTap: () => openExternal(AppConfig.legalCookiesUrl)),
        ]),
      );
}

class ChangePasswordPage extends StatelessWidget {
  const ChangePasswordPage({super.key});
  @override
  Widget build(BuildContext context) {
    final cur = TextEditingController(), nw = TextEditingController(), conf = TextEditingController();
    String? err;
    return WithController<AccountController>(
      create: () => AccountController(Get.find<TrimRepository>(), Get.find<SessionController>()),
      builder: (context, c) => StatefulBuilder(
        builder: (context, set) => _scaffold(
          'Change password',
          ListView(padding: const EdgeInsets.all(16), children: [
            TextField(controller: cur, obscureText: true, decoration: const InputDecoration(labelText: 'Current password')),
            const SizedBox(height: 12),
            TextField(controller: nw, obscureText: true, decoration: const InputDecoration(labelText: 'New password', helperText: '8+ characters, a letter and a digit')),
            const SizedBox(height: 12),
            TextField(controller: conf, obscureText: true, decoration: const InputDecoration(labelText: 'Confirm new password')),
            if (err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(err!, style: TextStyle(color: pal(context).danger, fontWeight: FontWeight.w600))),
            const SizedBox(height: 20),
            Obx(() => BigButton(
                label: 'Update password',
                busy: c.busy.value,
                onPressed: () async {
                  final e = await c.changePassword(cur.text, nw.text, conf.text);
                  if (e == null) {
                    UiFeedback.info('Password changed');
                    Get.back();
                  } else {
                    set(() => err = e);
                  }
                })),
          ]),
        ),
      ),
    );
  }
}
