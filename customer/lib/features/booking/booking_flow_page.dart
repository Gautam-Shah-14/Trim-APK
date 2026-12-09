
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../app/config.dart';
import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import 'booking_flow_controller.dart';
import 'bookings_controller.dart';
import '../../notifications/local_notification_scheduler.dart' show NotificationPermission;
import '../../notifications/notification_settings.dart' show maybeAskForNotifications;
import '../../services/services.dart' show KeyValueStore;

class BookingFlowPage extends StatelessWidget {
  const BookingFlowPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<BookingFlowController>();
    return Obx(() {
      final inHold = c.phase.value == FlowPhase.held || c.phase.value == FlowPhase.confirming;
      return PopScope(
        canPop: !inHold && c.step.value == 0,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          if (inHold) {
            final leave = await showDialog<bool>(
              context: context,
              builder: (_) => AlertDialog(
                title: const Text('Release this slot?'),
                content: const Text('Going back gives up your held time so others can book it.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Stay')),
                  TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Go back')),
                ],
              ),
            );
            if (leave != true) return;
          }
          if (c.phase.value == FlowPhase.confirmed) return;
          await c.back();
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(c.salon.summary.name),
            leading: BackButton(onPressed: () => Navigator.maybePop(context)),
          ),
          body: Column(children: [
            _Progress(step: c.step.value),
            Expanded(
              child: AnimatedSwitcher(
                duration: TrimMotion.base,
                child: KeyedSubtree(
                  key: ValueKey(c.step.value),
                  child: switch (c.step.value) {
                    0 => _ServicesStep(c),
                    1 => _StaffStep(c),
                    2 => _SlotStep(c),
                    _ => _ReviewStep(c),
                  },
                ),
              ),
            ),
          ]),
        ),
      );
    });
  }
}

class _Progress extends StatelessWidget {
  final int step;
  const _Progress({required this.step});
  static const _labels = ['Services', 'Stylist', 'Time', 'Confirm'];

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      label: 'Step ${step + 1} of 4: ${_labels[step]}',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: TrimSpace.s4, vertical: TrimSpace.s2),
        child: Row(children: [
          for (var i = 0; i < 4; i++)
            Expanded(
              child: Column(children: [
                AnimatedContainer(
                  duration: TrimMotion.base,
                  height: 4,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: i <= step ? p.amber : p.line,
                    borderRadius: TrimRadius.pillAll,
                  ),
                ),
                const SizedBox(height: 4),
                Text(_labels[i],
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: i == step ? p.ink : p.inkMuted,
                        fontWeight: i == step ? FontWeight.w700 : FontWeight.w400)),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  final Widget child;
  const _Footer(this.child);
  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(padding: const EdgeInsets.all(TrimSpace.s4), child: child),
      );
}

class _ServicesStep extends StatelessWidget {
  final BookingFlowController c;
  const _ServicesStep(this.c);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.all(TrimSpace.s4), children: [
          Text('Choose services', style: t.headlineSmall),
          const SizedBox(height: TrimSpace.s3),
          for (final s in c.salon.services)
            Obx(() {
              final sel = c.selectedServiceIds.contains(s.id);
              return Semantics(
                selected: sel,
                button: true,
                label: '${s.name}, ${formatDuration(s.durationMin)}, ${formatPaise(s.pricePaise)}',
                child: Card(
                  margin: const EdgeInsets.only(bottom: TrimSpace.s2),
                  color: sel ? p.amberSoft : null,
                  child: CheckboxListTile(
                    value: sel,
                    onChanged: (_) => c.toggleService(s.id),
                    title: Text(s.name),
                    subtitle: Text('${formatDuration(s.durationMin)}  •  ${formatPaise(s.pricePaise)}'),
                    controlAffinity: ListTileControlAffinity.trailing,
                    activeColor: p.amberDeep,
                  ),
                ),
              );
            }),
        ]),
      ),
      _Footer(Obx(() => FilledButton(
            onPressed: c.canContinueServices ? c.next : null,
            child: Text(c.canContinueServices
                ? 'Continue  •  ${formatDuration(c.totalMinutes)}  •  ${formatPaise(c.totalPaise)}'
                : 'Select at least one service'),
          ))),
    ]);
  }
}

class _StaffStep extends StatelessWidget {
  final BookingFlowController c;
  const _StaffStep(this.c);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final staff = c.eligibleStaff;
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.all(TrimSpace.s4), children: [
          Text('Choose your stylist', style: t.headlineSmall),
          const SizedBox(height: TrimSpace.s3),
          if (staff.isEmpty)
            const InlineBanner(
                'No single stylist offers all of these services. Go back and pick fewer services.'),
          if (staff.isNotEmpty)
            Obx(() => _StaffTile(
                  name: 'Any available',
                  subtitle: 'Earliest time with whoever is free',
                  photo: null,
                  icon: Icons.groups_2_outlined,
                  selected: c.staffId.value == null,
                  onTap: () => c.chooseStaff(null),
                )),
          for (final s in staff)
            Obx(() => _StaffTile(
                  name: s.displayName,
                  subtitle: 'Stylist',
                  photo: s.photoMediaId,
                  icon: Icons.person,
                  selected: c.staffId.value == s.id,
                  onTap: () => c.chooseStaff(s.id),
                )),
        ]),
      ),
      _Footer(Row(children: [
        Expanded(child: OutlinedButton(onPressed: c.back, child: const Text('Back'))),
        const SizedBox(width: TrimSpace.s3),
        Expanded(
            flex: 2,
            child: FilledButton(onPressed: staff.isEmpty ? null : c.next, child: const Text('Choose time'))),
      ])),
    ]);
  }
}

class _StaffTile extends StatelessWidget {
  final String name, subtitle;
  final String? photo;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _StaffTile(
      {required this.name,
      required this.subtitle,
      required this.photo,
      required this.icon,
      required this.selected,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      button: true,
      selected: selected,
      label: '$name. $subtitle',
      child: Card(
        margin: const EdgeInsets.only(bottom: TrimSpace.s2),
        color: selected ? p.amberSoft : null,
        shape: RoundedRectangleBorder(
          borderRadius: TrimRadius.lgAll,
          side: BorderSide(color: selected ? p.amberDeep : p.line, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: TrimRadius.lgAll,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(TrimSpace.s3),
            child: Row(children: [
              MediaImage(mediaId: photo, size: 48, radius: 24, fallbackIcon: icon),
              const SizedBox(width: TrimSpace.s3),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: Theme.of(context).textTheme.titleSmall),
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
              if (selected) Icon(Icons.check_circle, color: p.amberDeep),
            ]),
          ),
        ),
      ),
    );
  }
}

class _SlotStep extends StatelessWidget {
  final BookingFlowController c;
  const _SlotStep(this.c);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    final today = DateTime.now();
    final days = List.generate(14, (i) => DateTime(today.year, today.month, today.day + i));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(TrimSpace.s4, TrimSpace.s4, TrimSpace.s4, TrimSpace.s2),
        child: Align(alignment: Alignment.centerLeft, child: Text('Pick a date and time', style: t.headlineSmall)),
      ),
      SizedBox(
        height: 80,
        child: Obx(() {
          final selDate = c.date.value;
          return ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: TrimSpace.s4),
            itemCount: days.length,
            itemBuilder: (_, i) {
              final d = days[i];
              final sel = DateUtils.isSameDay(d, selDate);
              return Padding(
                padding: const EdgeInsets.only(right: TrimSpace.s2),
                child: GestureDetector(
                  onTap: () => c.setDate(d),
                  child: AnimatedContainer(
                    duration: TrimMotion.base,
                    width: 62,
                    decoration: BoxDecoration(
                      color: sel ? p.amber : p.surface,
                      borderRadius: TrimRadius.mdAll,
                      border: Border.all(color: sel ? p.amber : p.lineStrong, width: sel ? 2 : 1),
                      boxShadow: sel
                          ? [BoxShadow(color: p.amber.withValues(alpha: 0.3), blurRadius: 8, offset: const Offset(0, 2))]
                          : null,
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(DateFormat('EEE').format(d),
                          style: t.bodySmall?.copyWith(
                              color: sel ? p.onAmber : p.inkMuted,
                              fontWeight: sel ? FontWeight.w600 : FontWeight.normal)),
                      const SizedBox(height: 2),
                      Text('${d.day}',
                          style: t.titleMedium?.copyWith(
                              color: sel ? p.onAmber : p.ink,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 2),
                      Text(DateFormat('MMM').format(d),
                          style: t.bodySmall?.copyWith(
                              color: sel ? p.onAmber : p.inkMuted,
                              fontSize: 11)),
                    ]),
                  ),
                ),
              );
            },
          );
        }),
      ),
      Obx(() => c.message.value == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.all(TrimSpace.s4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                InlineBanner(c.message.value!),
                if (c.alternatives.isNotEmpty) ...[
                  const SizedBox(height: TrimSpace.s2),
                  Text('Free right now:', style: t.bodySmall),
                  const SizedBox(height: TrimSpace.s1),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final a in c.alternatives)
                      ActionChip(
                        key: ValueKey('alt-${a.startsAt.toIso8601String()}-${a.staffId}'),
                        avatar: const Icon(Icons.bolt, size: 18),
                        label: Text(
                            '${DateFormat.jm().format(a.startsAt.toLocal())}${c.staffById(a.staffId) == null ? '' : ' \u2022 ${c.staffById(a.staffId)!.displayName}'}'),
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onPressed: () => c.holdAlternative(a),
                      ),
                  ]),
                ],
              ]),
            )),
      Expanded(
        child: Obx(() {
          switch (c.slotsState.value) {
            case ViewState.loading:
              return Padding(
                padding: const EdgeInsets.all(TrimSpace.s4),
                child: Wrap(spacing: 8, runSpacing: 8, children: List.generate(
                    12, (_) => const Skeleton(width: 84, height: 44, radius: 22))),
              );
            case ViewState.error:
              return ErrorState(message: c.slotsError.value ?? '', onRetry: () => c.loadSlots(force: true));
            case ViewState.empty:
              return EmptyState(
                  title: 'No times available',
                  message: 'Try another day or choose "Any available" stylist.');
            case ViewState.ready:
              return RefreshIndicator(
                onRefresh: () => c.loadSlots(force: true),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(TrimSpace.s4),
                  children: [
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final s in c.displaySlots)
                        Obx(() {
                          final sel = c.selectedSlot.value?.startsAt == s.startsAt;
                          final label = DateFormat.jm().format(s.startsAt.toLocal());
                          return Semantics(
                            button: true,
                            selected: sel,
                            label: 'Book at $label',
                            child: ChoiceChip(
                              label: Text(label),
                              selected: sel,
                              materialTapTargetSize: MaterialTapTargetSize.padded,
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                              onSelected: (_) => c.selectSlot(s),
                            ),
                          );
                        }),
                    ]),
                  ],
                ),
              );
          }
        }),
      ),
      _Footer(Row(children: [
        Expanded(child: OutlinedButton(onPressed: c.back, child: const Text('Back'))),
        const SizedBox(width: TrimSpace.s3),
        Expanded(
          flex: 2,
          child: Obx(() => BusyButton(
                label: 'Hold this slot',
                busy: c.phase.value == FlowPhase.holding,
                onPressed: c.selectedSlot.value == null ? null : c.hold,
              )),
        ),
      ])),
    ]);
  }
}

class _ReviewStep extends StatelessWidget {
  final BookingFlowController c;
  const _ReviewStep(this.c);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    return Obx(() {
      final b = c.booking.value;
      final phase = c.phase.value;
      if (phase == FlowPhase.confirmed && b != null) return _Done(c, b);
      final slot = c.selectedSlot.value;
      final start = (b?.startsAt ?? slot?.startsAt)?.toLocal();
      return Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.all(TrimSpace.s4), children: [
            Text('Review and confirm', style: t.headlineSmall),
            const SizedBox(height: TrimSpace.s3),
            if (phase == FlowPhase.expired)
              InlineBanner(c.message.value ?? 'Your hold expired.')
            else if (b != null)
              _HoldTimer(c),
            if (phase != FlowPhase.expired && c.message.value != null)
              Padding(
                  padding: const EdgeInsets.only(top: TrimSpace.s3),
                  child: InlineBanner(c.message.value!)),
            const SizedBox(height: TrimSpace.s4),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(TrimSpace.s4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.salon.summary.name, style: t.titleMedium),
                  const SizedBox(height: TrimSpace.s2),
                  if (start != null)
                    Row(children: [
                      Icon(Icons.event, size: 18, color: p.inkMuted),
                      const SizedBox(width: 8),
                      Text(DateFormat('EEE, d MMM • h:mm a').format(start)),
                    ]),
                  const SizedBox(height: 4),
                  Row(children: [
                    Icon(Icons.person_outline, size: 18, color: p.inkMuted),
                    const SizedBox(width: 8),
                    Text(c.staffById(b?.staffId ?? slot?.staffId ?? '')?.displayName ?? 'Stylist'),
                  ]),
                  const Divider(height: TrimSpace.s5),
                  for (final s in c.selectedServices)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(children: [
                        Expanded(child: Text(s.name)),
                        Text(formatPaise(s.pricePaise)),
                      ]),
                    ),
                  const Divider(height: TrimSpace.s5),
                  Row(children: [
                    Expanded(child: Text('Total (${formatDuration(c.totalMinutes)})', style: t.titleSmall)),
                    Text(formatPaise(c.totalPaise), style: t.titleMedium),
                  ]),
                ]),
              ),
            ),
            const SizedBox(height: TrimSpace.s3),
            Text(
                'You pay the salon directly (cash, card or UPI) after your visit. '
                'Free cancellation until ${AppConfig.cancelCutoffHours} hours before your slot.',
                style: t.bodySmall),
          ]),
        ),
        _Footer(phase == FlowPhase.expired
            ? FilledButton(onPressed: c.restartFromSlots, child: const Text('Choose another time'))
            : Row(children: [
                Expanded(
                    child: OutlinedButton(
                        onPressed: phase == FlowPhase.confirming ? null : c.back,
                        child: const Text('Back'))),
                const SizedBox(width: TrimSpace.s3),
                Expanded(
                  flex: 2,
                  child: BusyButton(
                    label: 'Confirm booking',
                    busy: phase == FlowPhase.confirming,
                    onPressed: phase == FlowPhase.held
                        ? () async {
                            final ok = await c.confirm();
                            if (ok && Get.isRegistered<BookingsController>()) {
                              Get.find<BookingsController>().upsert(c.booking.value!);
                            }
                            if (ok &&
                                context.mounted &&
                                Get.isRegistered<NotificationPermission>()) {
                              await maybeAskForNotifications(context,
                                  Get.find<KeyValueStore>(), Get.find<NotificationPermission>());
                            }
                          }
                        : null,
                  ),
                ),
              ])),
      ]);
    });
  }
}

class _HoldTimer extends StatelessWidget {
  final BookingFlowController c;
  const _HoldTimer(this.c);
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Obx(() {
      final low = c.remaining.value.inSeconds <= 60;
      return Semantics(
        liveRegion: true,
        label: 'Slot held for ${c.remaining.value.inMinutes} minutes '
            '${c.remaining.value.inSeconds % 60} seconds',
        child: Container(
          padding: const EdgeInsets.all(TrimSpace.s3),
          decoration: BoxDecoration(
              color: low ? p.dangerSoft : p.amberSoft, borderRadius: TrimRadius.mdAll),
          child: Row(children: [
            Icon(Icons.timer_outlined, color: low ? p.danger : p.amberDeep),
            const SizedBox(width: TrimSpace.s2),
            Expanded(child: Text('We are holding this time for you', style: Theme.of(context).textTheme.bodyMedium)),
            ExcludeSemantics(
              child: Text(c.countdownLabel,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(color: low ? p.danger : p.ink, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ]),
        ),
      );
    });
  }
}

class _Done extends StatelessWidget {
  final BookingFlowController c;
  final Booking b;
  const _Done(this.c, this.b);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(TrimSpace.s5),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.check_circle_rounded, size: 88, color: p.success),
        const SizedBox(height: TrimSpace.s4),
        Text("You're booked!", style: t.headlineMedium),
        const SizedBox(height: TrimSpace.s2),
        Text(
            '${DateFormat('EEE, d MMM • h:mm a').format(b.startsAt.toLocal())}\nat ${c.salon.summary.name}',
            textAlign: TextAlign.center,
            style: t.bodyLarge),
        const SizedBox(height: TrimSpace.s5),
        FilledButton.icon(
          icon: const Icon(Icons.qr_code_2),
          label: const Text('Show my QR'),
          onPressed: () => Get.offNamed(Routes.ticket, arguments: b),
        ),
        const SizedBox(height: TrimSpace.s3),
        OutlinedButton(onPressed: () => Get.until((r) => r.settings.name == Routes.home), child: const Text('Done')),
      ]),
    );
  }
}
