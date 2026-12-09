import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/bookings_controller.dart';
import '../controllers/session_controller.dart';
import '../controllers/walkin_controller.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../theme/tokens.dart';
import 'billing_pages.dart';
import 'scope.dart';
import 'widgets.dart';

class BookingDetailPage extends StatelessWidget {
  const BookingDetailPage({super.key, required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final s = Get.find<SessionController>();
    return WithController<BookingDetailController>(
      create: () => BookingDetailController(Get.find<TrimRepository>(), s, booking),
      builder: (context, c) => Scaffold(
        appBar: AppBar(title: const Text('Booking')),
        body: Obx(() {
          final b = c.booking.value;
          final a = s.access;
          final p = pal(context);
          final active = b.isActive;
          return ListView(padding: const EdgeInsets.all(16), children: [
            Row(children: [
              Expanded(child: Text(b.customerName, style: Theme.of(context).textTheme.headlineMedium)),
              StatusChip(b.status),
            ]),
            if ((b.customerPhone ?? '').isNotEmpty) Text(b.customerPhone!, style: TrimText.bodySmall.copyWith(color: p.inkMuted)),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _row(Icons.schedule, '${fmtDate(b.startsAt)}, ${fmtTime(b.startsAt)} – ${fmtTime(b.endsAt)}'),
                  _row(Icons.person_outline, b.staffName ?? 'Staff'),
                  _row(Icons.timer_outlined, fmtDuration(b.totalDurationMin)),
                  _row(b.source == 'walk_in' ? Icons.directions_walk : Icons.phone_android, b.source == 'walk_in' ? 'Walk-in' : 'Booked in the Trim app'),
                  const Divider(height: 24),
                  for (final it in b.items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [Expanded(child: Text(it.name)), Text(formatPaise(it.pricePaise))]),
                    ),
                  const Divider(height: 24),
                  Row(children: [
                    Expanded(child: Text('Total', style: TrimText.title)),
                    Text(formatPaise(b.totalPricePaise), style: TrimText.title),
                  ]),
                  if (b.cancelledReason != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Reason: ${b.cancelledReason}')),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            if (c.conflict.value)
              Card(
                color: p.dangerSoft,
                child: ListTile(
                  leading: Icon(Icons.sync_problem, color: p.danger),
                  title: const Text('This booking changed elsewhere'),
                  subtitle: const Text('Reload the latest version before editing.'),
                  trailing: TextButton(onPressed: c.reload, child: const Text('Reload')),
                ),
              ),
            if (b.canComplete && a.canUpdateBooking) ...[
              BigButton(label: 'Mark complete', icon: Icons.done_all, busy: c.busy.value, onPressed: () => c.complete()),
              const SizedBox(height: 12),
            ],
            if (a.canViewBills && (b.status == 'checked_in' || b.status == 'confirmed' || b.status == 'completed')) ...[
              BigButton(
                label: 'Create bill',
                icon: Icons.receipt_long,
                outlined: true,
                onPressed: a.canBill ? () => Get.to(() => QuickBillPage(booking: b)) : () => UiFeedbackText.show(readOnlyHint(s)),
              ),
              const SizedBox(height: 12),
            ],
            if (active && a.canUpdateBooking) ...[
              BigButton(label: 'Reschedule', icon: Icons.edit_calendar, outlined: true, onPressed: () => _reschedule(context, c)),
              const SizedBox(height: 12),
            ],
            if (b.status == 'confirmed' && a.canUpdateBooking && !b.startsAt.isAfter(DateTime.now())) ...[
              BigButton(
                  label: 'Mark no-show',
                  icon: Icons.person_off_outlined,
                  outlined: true,
                  danger: true,
                  onPressed: () async {
                    if (await confirm(context, 'Mark as no-show?', '${b.customerName} did not arrive.', yes: 'No-show', danger: true)) c.noShow();
                  }),
              const SizedBox(height: 12),
            ],
            if (active && a.canCancelBooking)
              BigButton(
                  label: 'Cancel booking',
                  icon: Icons.cancel_outlined,
                  outlined: true,
                  danger: true,
                  onPressed: () async {
                    final r = await promptText(context, 'Cancel this booking?', label: 'Reason (optional)');
                    if (r != null) c.cancel(reason: r);
                  }),
            if (!(a.canUpdateBooking || a.canCancelBooking))
              const DisabledReason('Your role can view this booking but not change it.'),
          ]);
        }),
      ),
    );
  }

  Widget _row(IconData i, String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [Icon(i, size: 20), const SizedBox(width: 12), Expanded(child: Text(t))]),
      );

  Future<void> _reschedule(BuildContext context, BookingDetailController c) async {
    c.pickedDate.value = c.booking.value.startsAt.toLocal();
    c.loadSlots();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(TrimRadius.lg))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (_, scroll) => Obx(() => ListView(controller: scroll, padding: const EdgeInsets.all(16), children: [
              Text('Move booking', style: Theme.of(ctx).textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text('Same services and staff. Pick a new time.', style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(kTouch)),
                icon: const Icon(Icons.calendar_today),
                label: Text(fmtDate(c.pickedDate.value)),
                onPressed: () async {
                  final d = await showDatePicker(context: ctx, initialDate: c.pickedDate.value, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 60)));
                  if (d != null) {
                    c.pickedDate.value = d;
                    c.loadSlots();
                  }
                },
              ),
              const SizedBox(height: 16),
              if (c.slotsLoading.value) const Skeleton(height: 120),
              if (c.slotsError.value != null) Text(c.slotsError.value!),
              if (!c.slotsLoading.value && c.slotsError.value == null && c.slots.isEmpty) const Text('No free slots on this day.'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final sl in c.slots)
                  ActionChip(
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    label: Text(fmtTime(sl.startsAt)),
                    onPressed: c.busy.value
                        ? null
                        : () async {
                            final ok = await c.reschedule(sl);
                            if (ok && ctx.mounted) Navigator.pop(ctx);
                          },
                  ),
              ]),
            ])),
      ),
    );
  }
}

/// Minimal helper to show a message from widget callbacks.
class UiFeedbackText {
  static void show(String m) => Get.snackbar('Not available', m, snackPosition: SnackPosition.BOTTOM, margin: const EdgeInsets.all(16));
}

class WalkInPage extends StatelessWidget {
  const WalkInPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Get.find<SessionController>();
    return WithController<WalkInController>(
      create: () => WalkInController(Get.find<TrimRepository>(), s)..load(),
      builder: (context, c) => Scaffold(
        appBar: AppBar(title: const Text('Walk-in booking')),
        body: Obx(() {
          if (!s.access.canWalkIn) {
            return EmptyState(icon: Icons.lock_outline, title: 'Walk-ins are unavailable', subtitle: readOnlyHint(s));
          }
          if (c.loading.value) return const SkeletonList();
          if (c.loadError.value != null) return ErrorRetry(message: c.loadError.value!, onRetry: c.load);
          if (c.created.value != null) return _Done(c.created.value!);
          final p = pal(context);
          return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
            TextField(
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Customer name', prefixIcon: Icon(Icons.person_outline)),
              onChanged: (v) => c.name.value = v,
            ),
            const SizedBox(height: 12),
            TextField(
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone (optional)', prefixIcon: Icon(Icons.phone_outlined)),
              onChanged: (v) => c.phone.value = v,
            ),
            const SectionHeader('Services'),
            if (c.services.isEmpty) const DisabledReason('No active services. Add services first.'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final sv in c.services)
                FilterChip(
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  label: Text('${sv.name} · ${formatPaise(sv.pricePaise)}'),
                  selected: c.selectedServiceIds.contains(sv.id),
                  onSelected: (_) => c.toggleService(sv.id),
                ),
            ]),
            if (c.selectedServiceIds.isNotEmpty) ...[
              const SectionHeader('Staff'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ChoiceChip(label: const Text('Anyone'), selected: c.staffId.value == null, onSelected: (_) => c.setStaff(null)),
                for (final st in c.eligibleStaff)
                  ChoiceChip(label: Text(st.displayName), selected: c.staffId.value == st.id, onSelected: (_) => c.setStaff(st.id)),
              ]),
              if (c.eligibleStaff.isEmpty) const DisabledReason('No staff member offers all of these services together.'),
              if (c.eligibleStaff.isNotEmpty) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(kTouch)),
                  icon: const Icon(Icons.flash_on),
                  label: const Text('Next free slot today'),
                  onPressed: c.slotsLoading.value ? null : c.pickNextFreeToday,
                ),
              ],
              const SectionHeader('Time'),
              if (c.alternatives.isNotEmpty) ...[
                Card(
                  color: p.amberSoft,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('That time was just taken. Try one of these:', style: TrimText.title),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final a in c.alternatives)
                          ActionChip(
                            materialTapTargetSize: MaterialTapTargetSize.padded,
                            label: Text(fmtTime(a.startsAt)),
                            onPressed: () => c.useAlternative(a),
                          ),
                      ]),
                    ]),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(kTouch)),
                icon: const Icon(Icons.calendar_today),
                label: Text(fmtDate(c.date.value)),
                onPressed: () async {
                  final d = await showDatePicker(context: context, initialDate: c.date.value, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 60)));
                  if (d != null) {
                    c.setDate(d);
                    c.loadSlots();
                  }
                },
              ),
              const SizedBox(height: 8),
              BigButton(label: 'Show free times', icon: Icons.search, outlined: true, busy: c.slotsLoading.value, onPressed: c.eligibleStaff.isEmpty ? null : c.loadSlots),
              if (c.slotsError.value != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(c.slotsError.value!, style: TextStyle(color: p.danger))),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final sl in c.slots)
                  ChoiceChip(
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    label: Text(fmtTime(sl.startsAt)),
                    selected: c.picked.value == sl,
                    onSelected: (_) => c.picked.value = sl,
                  ),
              ]),
            ],
            const SizedBox(height: 24),
            if (c.selectedServiceIds.isNotEmpty)
              Card(
                child: ListTile(
                  title: Text('${fmtDuration(c.totalDuration)} · ${formatPaise(c.totalPrice)}', style: TrimText.title),
                  subtitle: Text(c.picked.value == null ? 'Pick a time' : '${fmtDate(c.picked.value!.startsAt)}, ${fmtTime(c.picked.value!.startsAt)}'),
                ),
              ),
            const SizedBox(height: 12),
            BigButton(label: 'Confirm booking', icon: Icons.check, busy: c.submitting.value, onPressed: c.submit),
          ]);
        }),
      ),
    );
  }
}

class _Done extends StatelessWidget {
  const _Done(this.b);
  final Booking b;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.check_circle, size: 96, color: p.success),
        const SizedBox(height: 12),
        Text('Booked', style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: 8),
        Text('${b.customerName}\n${fmtDate(b.startsAt)}, ${fmtTime(b.startsAt)} with ${b.staffName ?? 'staff'}', textAlign: TextAlign.center),
        const SizedBox(height: 32),
        BigButton(label: 'Done', onPressed: Get.back),
      ]),
    );
  }
}
