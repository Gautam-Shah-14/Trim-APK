import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/bookings_controller.dart';
import '../controllers/session_controller.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../theme/tokens.dart';
import 'billing_pages.dart';
import 'booking_pages.dart';
import 'manage_pages.dart';
import 'scan_page.dart';
import 'scope.dart';
import 'widgets.dart';

enum _Tab { home, day, scan, bills, more }

/// Bottom-nav shell. Tabs appear only when the permission list allows them.
class ShellPage extends StatefulWidget {
  const ShellPage({super.key});
  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  _Tab _tab = _Tab.home;
  final s = Get.find<SessionController>();

  @override
  void initState() {
    super.initState();
    // Staff created with a temporary password must pick their own (openapi User.mustChangePassword).
    if (s.mustChangePassword.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) => Get.to(() => const ChangePasswordPage()));
    }
  }

  List<_Tab> _tabs() {
    final a = s.access;
    return [
      _Tab.home,
      if (a.canViewBookings) _Tab.day,
      if (a.canScan) _Tab.scan,
      if (a.canViewBills) _Tab.bills,
      _Tab.more,
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final tabs = _tabs();
      final cur = tabs.contains(_tab) ? _tab : _Tab.home;
      final idx = tabs.indexOf(cur);
      return Scaffold(
        appBar: cur == _Tab.scan
            ? null
            : AppBar(
                title: Text(s.active.value?.salonName ?? 'Trim Salon'),
                actions: [
                  if (s.memberships.length > 1)
                    IconButton(
                        tooltip: 'Switch salon',
                        icon: const Icon(Icons.swap_horiz),
                        onPressed: () => Get.offAllNamed(Routes.switcher)),
                ],
              ),
        body: Column(children: [
          const SubscriptionBanner(),
          Expanded(child: _body(cur)),
        ]),
        bottomNavigationBar: NavigationBar(
          height: 72,
          selectedIndex: idx,
          onDestinationSelected: (i) => setState(() => _tab = tabs[i]),
          destinations: [
            for (final t in tabs)
              switch (t) {
                _Tab.home => const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
                _Tab.day => const NavigationDestination(icon: Icon(Icons.calendar_today_outlined), selectedIcon: Icon(Icons.calendar_today), label: 'Bookings'),
                _Tab.scan => const NavigationDestination(icon: Icon(Icons.qr_code_scanner), label: 'Scan'),
                _Tab.bills => const NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Bills'),
                _Tab.more => const NavigationDestination(icon: Icon(Icons.menu), label: 'More'),
              },
          ],
        ),
      );
    });
  }

  Widget _body(_Tab t) {
    switch (t) {
      case _Tab.home:
        return const HomeTab();
      case _Tab.day:
        return const DayTab();
      case _Tab.scan:
        return const ScanPage();
      case _Tab.bills:
        return const BillsTab();
      case _Tab.more:
        return const MoreTab();
    }
  }
}

/// Today's queue grouped by staff + next-up card + quick actions.
class HomeTab extends StatefulWidget {
  const HomeTab({super.key});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  late final BookingsController c = Scope.bookings('home');
  final s = Get.find<SessionController>();

  @override
  void initState() {
    super.initState();
    if (s.access.canViewBookings) c.load();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final a = s.access;
      final quick = Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Row(children: [
          if (a.canScan)
            Expanded(child: _Quick(icon: Icons.qr_code_scanner, label: 'Scan', onTap: () => Get.to(() => const Scaffold(body: SafeArea(child: ScanPage(standalone: true)))))),
          if (a.canViewBookings || a.canWalkIn) ...[
            if (a.canScan) const SizedBox(width: 12),
            Expanded(
                child: _Quick(
              icon: Icons.person_add_alt,
              label: 'Walk-in',
              enabled: a.canWalkIn,
              onTap: () => Get.to(() => const WalkInPage())?.then((_) => c.load()),
              disabledHint: readOnlyHint(s),
            )),
          ],
          if (a.canViewBills) ...[
            const SizedBox(width: 12),
            Expanded(
                child: _Quick(
              icon: Icons.receipt_long,
              label: 'New bill',
              enabled: a.canBill,
              onTap: () => Get.to(() => const QuickBillPage()),
              disabledHint: readOnlyHint(s),
            )),
          ],
        ]),
      );
      if (!a.canViewBookings) {
        return ListView(children: [
          quick,
          const SizedBox(height: 48),
          const EmptyState(icon: Icons.lock_outline, title: 'Bookings are not available for your role', subtitle: 'You can still use the actions above.'),
        ]);
      }
      return Column(children: [
        quick,
        Expanded(
          child: LoadView(
            c: c,
            onRetry: c.load,
            builder: () {
              final next = c.nextUp;
              final groups = c.queueByStaff;
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  _StatsRow(c),
                  if (next != null) _NextUpCard(next, onTap: () => _open(next)),
                  if (groups.isEmpty)
                    const Padding(padding: EdgeInsets.only(top: 32), child: EmptyState(icon: Icons.event_available, title: 'Nothing in the queue', subtitle: 'New bookings and walk-ins will show up here.')),
                  for (final e in groups.entries) ...[
                    SectionHeader(e.key, trailing: Text('${e.value.length}', style: TrimText.caption)),
                    for (final b in e.value) BookingTile(b, onTap: () => _open(b)),
                  ],
                ],
              );
            },
          ),
        ),
      ]);
    });
  }

  void _open(Booking b) => Get.to(() => BookingDetailPage(booking: b))?.then((_) => c.load());
}

class _Quick extends StatelessWidget {
  const _Quick({required this.icon, required this.label, required this.onTap, this.enabled = true, this.disabledHint});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool enabled;
  final String? disabledHint;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: p.amber,
        borderRadius: TrimRadius.lgAll,
        child: InkWell(
          borderRadius: TrimRadius.lgAll,
          onTap: enabled ? onTap : () => UiFeedback2.show(disabledHint ?? 'Not available'),
          child: SizedBox(
            height: 76,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: p.onAmber, size: 28),
              const SizedBox(height: 4),
              Text(label, style: TrimText.button.copyWith(color: p.onAmber)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Tiny indirection so widgets can show a message without importing base.dart everywhere.
class UiFeedback2 {
  static void show(String m) => Get.snackbar('Not available', m, snackPosition: SnackPosition.BOTTOM, margin: const EdgeInsets.all(16));
}

class _StatsRow extends StatelessWidget {
  const _StatsRow(this.c);
  final BookingsController c;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    Widget cell(String label, int v, Color color) => Expanded(
          child: Column(children: [
            Text('$v', style: TrimText.h2.copyWith(color: color)),
            Text(label, style: TrimText.caption.copyWith(color: p.inkMuted)),
          ]),
        );
    return Obx(() => Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Row(children: [
            cell('Waiting', c.waitingCount, p.info),
            cell('In chair', c.checkedInCount, p.amberDeep),
            cell('Done', c.doneCount, p.success),
          ]),
        ));
  }
}

class _NextUpCard extends StatelessWidget {
  const _NextUpCard(this.b, {required this.onTap});
  final Booking b;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Material(
        color: p.amberSoft,
        shape: RoundedRectangleBorder(borderRadius: TrimRadius.lgAll, side: BorderSide(color: p.amberDeep, width: 1.5)),
        child: InkWell(
          customBorder: RoundedRectangleBorder(borderRadius: TrimRadius.lgAll),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('NEXT UP', style: TrimText.caption.copyWith(color: p.amberDeep, letterSpacing: 1.2, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: Text(b.customerName, style: TrimText.h3.copyWith(color: p.ink))),
                Text(fmtTime(b.startsAt), style: TrimText.h3.copyWith(color: p.ink)),
              ]),
              const SizedBox(height: 4),
              Text('${b.serviceSummary}${b.staffName == null ? '' : ' · with ${b.staffName}'}', style: TrimText.bodySmall.copyWith(color: p.inkMuted)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Day view with date navigation and staff/status filters.
class DayTab extends StatefulWidget {
  const DayTab({super.key});
  @override
  State<DayTab> createState() => _DayTabState();
}

class _DayTabState extends State<DayTab> {
  late final BookingsController c = Scope.bookings('day');

  @override
  void initState() {
    super.initState();
    c.load();
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Column(children: [
      Obx(() => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(children: [
              IconButton(iconSize: 28, onPressed: () => c.shiftDay(-1), icon: const Icon(Icons.chevron_left), tooltip: 'Previous day'),
              Expanded(
                child: TextButton(
                  onPressed: () async {
                    final d = await showDatePicker(context: context, initialDate: c.date.value, firstDate: DateTime.now().subtract(const Duration(days: 365)), lastDate: DateTime.now().add(const Duration(days: 90)));
                    if (d != null) c.setDate(d);
                  },
                  child: Text(c.isToday ? 'Today, ${fmtDate(c.date.value)}' : fmtDate(c.date.value), style: TrimText.h3.copyWith(color: p.ink)),
                ),
              ),
              IconButton(iconSize: 28, onPressed: () => c.shiftDay(1), icon: const Icon(Icons.chevron_right), tooltip: 'Next day'),
            ]),
          )),
      Obx(() {
        final staff = {for (final b in c.bookings) b.staffId: b.staffName ?? b.staffId};
        return SizedBox(
          height: 52,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            _FilterChip('All staff', c.staffFilter.value == null, () => c.staffFilter.value = null),
            for (final e in staff.entries) _FilterChip(e.value, c.staffFilter.value == e.key, () => c.staffFilter.value = e.key),
            const SizedBox(width: 16),
            for (final st in const ['confirmed', 'checked_in', 'completed', 'cancelled', 'no_show'])
              _FilterChip(statusStyle(context, st).label, c.statusFilter.value == st, () => c.statusFilter.value = c.statusFilter.value == st ? null : st),
          ]),
        );
      }),
      Expanded(
        child: LoadView(
          c: c,
          onRetry: c.load,
          builder: () => Obx(() {
            final l = c.filtered;
            if (l.isEmpty) {
              return ListView(children: const [SizedBox(height: 80), EmptyState(icon: Icons.event_busy, title: 'No bookings', subtitle: 'Nothing matches this day and filter.')]);
            }
            return ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: l.length,
              itemBuilder: (_, i) => BookingTile(l[i], onTap: () => Get.to(() => BookingDetailPage(booking: l[i]))?.then((_) => c.load())),
            );
          }),
        ),
      ),
    ]);
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip(this.label, this.selected, this.onTap);
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: ChoiceChip(
          label: Text(label),
          selected: selected,
          showCheckmark: true,
          onSelected: (_) => onTap(),
        ),
      );
}
