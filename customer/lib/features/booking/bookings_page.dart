import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import '../home/shell_page.dart';
import 'bookings_controller.dart';
import 'ticket_page.dart' show statusLabel;

class BookingsPage extends StatelessWidget {
  const BookingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<BookingsController>();
    return DefaultTabController(
      length: 2,
      child: SafeArea(
        child: Column(children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(TrimSpace.s4, TrimSpace.s4, TrimSpace.s4, 0),
              child: Text('My bookings', style: Theme.of(context).textTheme.headlineMedium),
            ),
          ),
          const TabBar(tabs: [Tab(text: 'Upcoming'), Tab(text: 'Past')]),
          Expanded(
            child: Obx(() {
              switch (c.state.value) {
                case ViewState.loading:
                  return const SkeletonList(count: 3);
                case ViewState.error:
                  return ErrorState(message: c.error.value ?? '', onRetry: c.load);
                case ViewState.empty:
                  return EmptyState(
                    title: 'No bookings yet',
                    message: 'Find a salon and book your first trim.',
                    actionLabel: 'Explore salons',
                    onAction: () => ShellPage.tab.value = 0,
                  );
                case ViewState.ready:
                  return TabBarView(children: [
                    _List(c, c.upcoming, emptyText: 'Nothing coming up. Book a slot!'),
                    _List(c, c.past, emptyText: 'No past visits yet.'),
                  ]);
              }
            }),
          ),
        ]),
      ),
    );
  }
}

class _List extends StatelessWidget {
  final BookingsController c;
  final List<Booking> items;
  final String emptyText;
  const _List(this.c, this.items, {required this.emptyText});

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => c.load(silent: true),
      child: items.isEmpty
          ? LayoutBuilder(
              builder: (_, cons) => SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(
                    height: cons.maxHeight,
                    child: Center(child: Text(emptyText, textAlign: TextAlign.center))),
              ),
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(TrimSpace.s4),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: TrimSpace.s3),
              itemBuilder: (_, i) => _BookingCard(c, items[i]),
            ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  final BookingsController c;
  final Booking b;
  const _BookingCard(this.c, this.b);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    final needsReview = b.status == BookingStatus.completed && !b.reviewed;
    final color = switch (b.status) {
      BookingStatus.confirmed || BookingStatus.checkedIn => p.success,
      BookingStatus.cancelled || BookingStatus.noShow => p.danger,
      _ => p.inkMuted,
    };
    return Card(
      child: InkWell(
        borderRadius: TrimRadius.lgAll,
        onTap: () => Get.toNamed(Routes.ticket, arguments: b),
        child: Padding(
          padding: const EdgeInsets.all(TrimSpace.s4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(b.salonName ?? 'Salon', style: t.titleMedium)),
              Text(statusLabel(b.status), style: t.labelLarge?.copyWith(color: color)),
            ]),
            const SizedBox(height: 4),
            Text(DateFormat('EEE, d MMM • h:mm a').format(b.startsAt.toLocal()), style: t.bodyMedium),
            Text(b.items.map((e) => e.name).join(', '), style: t.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: TrimSpace.s2),
            Row(children: [
              Text(formatPaise(b.totalPricePaise), style: t.titleSmall),
              const Spacer(),
              if (b.isUpcoming)
                TextButton.icon(
                    onPressed: () => Get.toNamed(Routes.ticket, arguments: b),
                    icon: const Icon(Icons.qr_code_2),
                    label: const Text('Show QR')),
              if (needsReview)
                Obx(() => TextButton.icon(
                    onPressed: c.busyId.value == b.id ? null : () => _review(context),
                    icon: const Icon(Icons.rate_review_outlined),
                    label: const Text('Leave a review'))),
            ]),
          ]),
        ),
      ),
    );
  }

  Future<void> _review(BuildContext context) async {
    final res = await showModalBottomSheet<(int, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ReviewSheet(salonName: b.salonName ?? 'the salon'),
    );
    if (res == null) return;
    final err = await c.submitReview(b, res.$1, res.$2);
    toast(err ?? 'Thanks for your review!', error: err != null);
  }
}

/// Rating + comment bottom sheet. Pops `(rating, comment)`.
class ReviewSheet extends StatefulWidget {
  final String salonName;
  const ReviewSheet({super.key, required this.salonName});
  @override
  State<ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<ReviewSheet> {
  int rating = 0;
  final _ctrl = TextEditingController();
  String? err;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          TrimSpace.s4, 0, TrimSpace.s4, MediaQuery.of(context).viewInsets.bottom + TrimSpace.s4),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('How was ${widget.salonName}?',
            style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: TrimSpace.s3),
        StarInput(value: rating, onChanged: (v) => setState(() => rating = v)),
        if (err != null) Text(err!, style: TextStyle(color: context.pal.danger), textAlign: TextAlign.center),
        const SizedBox(height: TrimSpace.s3),
        TextField(
          controller: _ctrl,
          maxLength: 1000,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Comment (optional)'),
        ),
        const SizedBox(height: TrimSpace.s3),
        FilledButton(
          onPressed: () {
            if (rating == 0) {
              setState(() => err = 'Choose a star rating');
              return;
            }
            Navigator.pop(context, (rating, _ctrl.text));
          },
          child: const Text('Submit review'),
        ),
      ]),
    );
  }
}
