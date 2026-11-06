import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../controllers/base.dart';
import '../controllers/session_controller.dart';
import '../core/config.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../theme/tokens.dart';

TrimPalette pal(BuildContext c) =>
    Theme.of(c).brightness == Brightness.dark ? TrimPalette.dark : TrimPalette.light;

/// Minimum touch target for counter use (bigger than the 48dp guideline).
const double kTouch = 56;

Future<void> openWebsite([String path = '/portal']) => openExternal('${AppConfig.websiteUrl}$path');

/// Opens a URL in the external browser.
Future<void> openExternal(String url) async {
  final uri = Uri.parse(url);
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    UiFeedback.error('Could not open the link. Open $url in your browser.');
  }
}

/// Booking/bill status -> (label, fg, bg).
({String label, Color fg, Color bg}) statusStyle(BuildContext c, String status) {
  final p = pal(c);
  switch (status) {
    case 'confirmed':
      return (label: 'Confirmed', fg: p.info, bg: p.infoSoft);
    case 'checked_in':
      return (label: 'Checked in', fg: p.onAmber, bg: p.amber);
    case 'completed':
    case 'paid':
      return (label: status == 'paid' ? 'Paid' : 'Completed', fg: p.success, bg: p.successSoft);
    case 'cancelled':
      return (label: 'Cancelled', fg: p.inkMuted, bg: p.surfaceWarm);
    case 'no_show':
      return (label: 'No-show', fg: p.danger, bg: p.dangerSoft);
    case 'void':
      return (label: 'Void', fg: p.danger, bg: p.dangerSoft);
    case 'held':
      return (label: 'Held', fg: p.inkMuted, bg: p.surfaceWarm);
    default:
      return (label: status, fg: p.inkMuted, bg: p.surfaceWarm);
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;
  @override
  Widget build(BuildContext context) {
    final s = statusStyle(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: s.bg, borderRadius: TrimRadius.pillAll, border: Border.all(color: s.fg.withValues(alpha: 0.5))),
      child: Text(s.label, style: TrimText.caption.copyWith(color: s.fg, fontWeight: FontWeight.w700)),
    );
  }
}

class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.height = 72, this.radius = 16});
  final double height, radius;
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Container(
        height: widget.height,
        decoration: BoxDecoration(
          color: Color.lerp(p.line, p.surfaceWarm, _c.value),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 5, this.height = 72});
  final int count;
  final double height;
  @override
  Widget build(BuildContext context) => ListView.separated(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: count,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, __) => Skeleton(height: height),
      );
}

class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off, size: 48, color: pal(context).inkMuted),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(160, kTouch)),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ]),
        ),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.subtitle});
  final IconData icon;
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 48, color: pal(context).inkMuted),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
            ],
          ]),
        ),
      );
}

/// Skeleton -> content / error+retry, with a "showing saved data" strip when a
/// refresh failed but old data is on screen. Pull-to-refresh built in.
class LoadView extends StatelessWidget {
  const LoadView({super.key, required this.c, required this.onRetry, required this.builder, this.skeletonHeight = 72});
  final Loadable c;
  final Future<void> Function() onRetry;
  final Widget Function() builder;
  final double skeletonHeight;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      switch (c.status.value) {
        case LoadStatus.loading:
          return SkeletonList(height: skeletonHeight);
        case LoadStatus.error:
          return ErrorRetry(message: c.loadError.value ?? 'Could not load', onRetry: onRetry);
        case LoadStatus.ready:
          return Column(children: [
            if (c.stale.value)
              Material(
                color: pal(context).dangerSoft,
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.wifi_off, color: pal(context).danger),
                  title: Text('Showing saved data. ${c.loadError.value ?? ''}', style: TrimText.bodySmall),
                  trailing: TextButton(onPressed: onRetry, child: const Text('Retry')),
                ),
              ),
            Expanded(child: RefreshIndicator(onRefresh: onRetry, child: builder())),
          ]);
      }
    });
  }
}

/// Full-width primary button with counter-friendly height.
class BigButton extends StatelessWidget {
  const BigButton({super.key, required this.label, required this.onPressed, this.icon, this.busy = false, this.outlined = false, this.danger = false});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy, outlined, danger;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final child = busy
        ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
        : Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
          ]);
    final size = const Size.fromHeight(kTouch);
    if (outlined) {
      return OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: size, foregroundColor: danger ? p.danger : p.ink, side: BorderSide(color: danger ? p.danger : p.lineStrong)),
        onPressed: busy ? null : onPressed,
        child: child,
      );
    }
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
          minimumSize: size,
          backgroundColor: danger ? p.danger : p.amber,
          foregroundColor: danger ? p.onSolid : p.onAmber),
      onPressed: busy ? null : onPressed,
      child: child,
    );
  }
}

/// Small avatar for staff/logos: network image from the media endpoint with initials fallback.
class MediaAvatar extends StatelessWidget {
  const MediaAvatar({super.key, required this.name, this.mediaId, this.size = 44});
  final String name;
  final String? mediaId;
  final double size;
  @override
  Widget build(BuildContext context) {
    final url = Get.find<TrimRepository>().mediaUrl(mediaId);
    final p = pal(context);
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: p.amberSoft, shape: BoxShape.circle, border: Border.all(color: p.line)),
      child: Text(initials(name), style: TrimText.title.copyWith(color: p.amberDeep, fontSize: size * 0.36)),
    );
    if (url == null) return fallback;
    return ClipOval(
      child: Image.network(url, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback),
    );
  }
}

/// Top-of-screen strip: trial days left / past due / read-only.
class SubscriptionBanner extends StatelessWidget {
  const SubscriptionBanner({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Get.find<SessionController>();
    return Obx(() {
      final sub = s.subscription.value;
      if (sub == null) return const SizedBox.shrink();
      final p = pal(context);
      String? text;
      Color bg = p.infoSoft, fg = p.info;
      IconData icon = Icons.info_outline;
      if (sub.isReadOnly) {
        text = 'Read-only mode: your plan is ${sub.status}. New bookings, bills and edits are paused. Check-ins and viewing still work.';
        bg = p.dangerSoft;
        fg = p.danger;
        icon = Icons.lock_outline;
      } else if (sub.isPastDue) {
        text = 'Payment is overdue. You have a short grace period before the salon goes read-only.';
        bg = p.amberSoft;
        fg = p.amberDeep;
        icon = Icons.warning_amber_rounded;
      } else if (sub.isTrial) {
        final d = sub.trialDaysLeft();
        if (d != null) {
          text = d <= 0 ? 'Your free trial ends today.' : 'Free trial: $d day${d == 1 ? '' : 's'} left.';
        }
      }
      if (text == null) return const SizedBox.shrink();
      return Material(
        color: bg,
        child: InkWell(
          onTap: () => openWebsite(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(children: [
              Icon(icon, color: fg),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: TrimText.bodySmall.copyWith(color: fg, fontWeight: FontWeight.w600))),
              Text('Manage', style: TrimText.caption.copyWith(color: fg, decoration: TextDecoration.underline)),
            ]),
          ),
        ),
      );
    });
  }
}

/// Small inline notice used where a write action is disabled.
class DisabledReason extends StatelessWidget {
  const DisabledReason(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Icon(Icons.lock_outline, size: 16, color: pal(context).inkMuted),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
        ]),
      );
}

String readOnlyHint(SessionController s) =>
    s.readOnly ? 'Read-only plan: changes are paused. Manage your plan on the Trim website.' : 'Your role does not allow this.';

Future<bool> confirm(BuildContext context, String title, String body, {String yes = 'Confirm', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Back')),
        TextButton(
            style: danger ? TextButton.styleFrom(foregroundColor: pal(c).danger) : null,
            onPressed: () => Navigator.pop(c, true),
            child: Text(yes)),
      ],
    ),
  );
  return r ?? false;
}

Future<String?> promptText(BuildContext context, String title, {String label = 'Reason', String? initial, int maxLines = 2, int maxLength = 500}) {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctl, autofocus: true, maxLines: maxLines, maxLength: maxLength, decoration: InputDecoration(labelText: label)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Back')),
        TextButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('OK')),
      ],
    ),
  );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Row(children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
          if (trailing != null) trailing!,
        ]),
      );
}

/// Booking tile used on Home and Day view.
class BookingTile extends StatelessWidget {
  const BookingTile(this.b, {super.key, required this.onTap});
  final Booking b;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: InkWell(
        borderRadius: TrimRadius.lgAll,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            SizedBox(
              width: 64,
              child: Column(children: [
                Text(fmtTime(b.startsAt).replaceAll(' ', '\n'), textAlign: TextAlign.center, style: TrimText.title.copyWith(color: p.ink, height: 1.15)),
              ]),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(b.customerName, style: TrimText.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text('${b.serviceSummary.isEmpty ? fmtDuration(b.totalDurationMin) : b.serviceSummary}${b.staffName == null ? '' : ' · ${b.staffName}'}',
                    style: TrimText.bodySmall.copyWith(color: p.inkMuted), maxLines: 2, overflow: TextOverflow.ellipsis),
                if (b.source == 'walk_in')
                  Padding(padding: const EdgeInsets.only(top: 2), child: Text('Walk-in', style: TrimText.caption.copyWith(color: p.amberDeep))),
              ]),
            ),
            const SizedBox(width: 8),
            StatusChip(b.status),
          ]),
        ),
      ),
    );
  }
}
