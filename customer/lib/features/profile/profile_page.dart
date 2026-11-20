import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/validators.dart';
import '../../widgets/common.dart';
import '../auth/auth_controller.dart';
import 'mfa_setup_page.dart';
import 'profile_controller.dart';
import '../../notifications/local_notification_scheduler.dart';
import '../../notifications/notification_service.dart';
import '../../notifications/notification_settings.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<ProfileController>();
    final auth = AuthController.to;
    final theme = Get.find<ThemeController>();
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: ListView(padding: const EdgeInsets.all(TrimSpace.s4), children: [
        Obx(() {
          final u = auth.user.value;
          return Column(children: [
            Semantics(
              button: true,
              label: 'Change profile photo',
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: c.busy.value
                    ? null
                    : () async {
                        final err = await c.changeAvatar();
                        if (err != null) toast(err, error: true);
                      },
                child: Stack(alignment: Alignment.bottomRight, children: [
                  MediaImage(
                      mediaId: u?.avatarMediaId,
                      size: 96,
                      radius: 48,
                      fallbackIcon: Icons.person,
                      semanticLabel: 'Profile photo'),
                  CircleAvatar(
                      radius: 16,
                      backgroundColor: context.pal.amber,
                      child: Icon(Icons.edit, size: 16, color: context.pal.onAmber)),
                ]),
              ),
            ),
            const SizedBox(height: TrimSpace.s3),
            Text(u?.fullName ?? '', style: t.headlineSmall),
            Text(u?.email ?? u?.phone ?? '', style: t.bodyMedium),
          ]);
        }),
        const SizedBox(height: TrimSpace.s4),
        _Tile(Icons.badge_outlined, 'Edit name', () => _editName(context, c, auth)),
        _Tile(Icons.lock_outline, 'Change password', () => _changePassword(context, c)),
        const SectionHeader('Security'),
        _Tile(Icons.security_outlined, 'Two-factor authentication', () => _mfa(context)),
        _Tile(Icons.notifications_outlined, 'Notifications', () {
          final sch = Get.find<LocalNotificationScheduler>();
          Get.to(() => NotificationSettingsPage(
              c: Get.put(NotificationSettingsController(
                  Get.find<NotificationService>(), sch,
                  sendTest: sch.showTest))))?.then((_) => Get.delete<NotificationSettingsController>());
        }),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: TrimSpace.s2),
          child: Obx(() => SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(value: ThemeMode.system, label: Text('Auto'), icon: Icon(Icons.brightness_auto)),
                  ButtonSegment(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_outlined)),
                  ButtonSegment(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined)),
                ],
                selected: {theme.mode.value},
                onSelectionChanged: (s) => theme.set(s.first),
              )),
        ),
        const SectionHeader('About and legal'),
        _Tile(Icons.gavel_outlined, 'Legal and policies', () => Get.toNamed(Routes.legal)),
        _Tile(Icons.info_outline, 'About Trim', () => Get.toNamed(Routes.about)),
        const SizedBox(height: TrimSpace.s4),
        OutlinedButton.icon(
            onPressed: auth.logout, icon: const Icon(Icons.logout), label: const Text('Sign out')),
        const SizedBox(height: TrimSpace.s2),
        TextButton(
          onPressed: () => _delete(context, auth),
          style: TextButton.styleFrom(foregroundColor: context.pal.danger),
          child: const Text('Delete my account'),
        ),
      ]),
    );
  }

  Future<void> _editName(BuildContext context, ProfileController c, AuthController auth) async {
    final ctrl = TextEditingController(text: auth.user.value?.fullName);
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Edit name'),
        content: Form(
          key: key,
          child: TextFormField(
              controller: ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Full name'),
              validator: Validators.fullName),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
              onPressed: () {
                if (key.currentState!.validate()) Navigator.pop(context, true);
              },
              child: const Text('Save')),
        ],
      ),
    );
    if (ok == true) {
      final err = await c.saveName(ctrl.text);
      toast(err ?? 'Name updated', error: err != null);
    }
    ctrl.dispose();
  }

  Future<void> _changePassword(BuildContext context, ProfileController c) async {
    final cur = TextEditingController();
    final nw = TextEditingController();
    final key = GlobalKey<FormState>();
    c.fieldErrors.clear();
    c.passwordError.value = null;
    await showDialog<void>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: const Text('Change password'),
        content: Form(
          key: key,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Obx(() => c.passwordError.value == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(bottom: 8), child: InlineBanner(c.passwordError.value!))),
            TextFormField(
              controller: cur,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Current password'),
              validator: Validators.password,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: nw,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'New password', helperText: '8+ characters, a letter and a number'),
              validator: Validators.newPassword,
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dctx), child: const Text('Cancel')),
          Obx(() => TextButton(
                onPressed: c.busy.value
                    ? null
                    : () async {
                        if (!key.currentState!.validate()) return;
                        if (await c.changePassword(cur.text, nw.text)) {
                          if (dctx.mounted) Navigator.pop(dctx);
                          toast('Password changed');
                        }
                      },
                child: const Text('Update'),
              )),
        ],
      ),
    );
    cur.dispose();
    nw.dispose();
  }

  Future<void> _mfa(BuildContext context) async {
    // Check if MFA is currently enabled by trying setup (which works regardless).
    // For simplicity, show a bottom sheet with enable/disable options.
    final result = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(TrimSpace.s4),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Two-factor authentication',
                style: Theme.of(ctx).textTheme.titleMedium),
            const SizedBox(height: TrimSpace.s3),
            Text('Add extra security to your account with an authenticator app.',
                style: Theme.of(ctx).textTheme.bodyMedium),
            const SizedBox(height: TrimSpace.s4),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'enable'),
              child: const Text('Set up two-factor auth'),
            ),
            const SizedBox(height: TrimSpace.s2),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'disable'),
              child: const Text('Disable two-factor auth'),
            ),
          ]),
        ),
      ),
    );
    if (!context.mounted || result == null) return;
    if (result == 'enable') {
      final done = await Get.to<bool>(() => const MfaSetupPage());
      if (done == true) toast('Two-factor authentication enabled');
    } else if (result == 'disable') {
      final done = await showDialog<bool>(
          context: context, builder: (_) => const MfaDisableDialog());
      if (done == true) toast('Two-factor authentication disabled');
    }
  }

  Future<void> _delete(BuildContext context, AuthController auth) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
            'Your profile is anonymised and you will be signed out. Past bookings stay with salons as anonymous records. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep account')),
          TextButton(
              style: TextButton.styleFrom(foregroundColor: context.pal.danger),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      final done = await auth.deleteAccount();
      if (!done) toast(auth.error.value ?? 'Could not delete account', error: true);
    }
  }
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  const _Tile(this.icon, this.title, this.onTap);
  @override
  Widget build(BuildContext context) => ListTile(
        minTileHeight: 56,
        leading: Icon(icon),
        title: Text(title),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );
}
