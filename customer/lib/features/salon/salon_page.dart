import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import 'salon_controller.dart';

class SalonPage extends StatelessWidget {
  const SalonPage({super.key});

  @override
  Widget build(BuildContext context) {
    final id = Get.arguments as String;
    final c = Get.find<SalonController>(tag: id);
    return Scaffold(
      appBar: AppBar(title: Obx(() => Text(c.salon.value?.summary.name ?? 'Salon'))),
      body: Obx(() {
        switch (c.state.value) {
          case ViewState.loading:
            return const SkeletonList(count: 4);
          case ViewState.error:
            return ErrorState(message: c.error.value ?? '', onRetry: c.load);
          case ViewState.empty:
          case ViewState.ready:
            return _Body(c);
        }
      }),
      bottomNavigationBar: Obx(() {
        final n = c.selected.length;
        if (c.salon.value == null) return const SizedBox.shrink();
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(TrimSpace.s4),
            child: FilledButton(
              onPressed: () => Get.toNamed(Routes.book,
                  arguments: BookArgs(c.salon.value!, c.selected.toList())),
              child: Text(n == 0
                  ? 'Book an appointment'
                  : 'Book $n service${n > 1 ? 's' : ''}  •  ${formatPaise(c.totalPaise)}'),
            ),
          ),
        );
      }),
    );
  }
}

class _Body extends StatelessWidget {
  final SalonController c;
  const _Body(this.c);

  @override
  Widget build(BuildContext context) {
    final s = c.salon.value!;
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    final cats = s.categories;
    return RefreshIndicator(
      onRefresh: c.load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(TrimSpace.s4, 0, TrimSpace.s4, TrimSpace.s5),
        children: [
          if (s.summary.photoMediaIds.isNotEmpty)
            SizedBox(
              height: 160,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: s.summary.photoMediaIds.length,
                separatorBuilder: (_, _) => const SizedBox(width: TrimSpace.s2),
                itemBuilder: (_, i) => MediaImage(
                    mediaId: s.summary.photoMediaIds[i],
                    size: 160,
                    radius: 16,
                    semanticLabel: 'Salon photo ${i + 1}'),
              ),
            ),
          const SizedBox(height: TrimSpace.s3),
          Row(children: [
            MediaImage(mediaId: s.summary.logoMediaId, size: 56, semanticLabel: 'Salon logo'),
            const SizedBox(width: TrimSpace.s3),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.summary.name, style: t.headlineSmall),
                RatingChip(rating: s.summary.rating, count: s.summary.reviewCount),
              ]),
            ),
          ]),
          if (s.summary.addressLine != null || s.summary.city != null) ...[
            const SizedBox(height: TrimSpace.s3),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.place_outlined, size: 18, color: p.inkMuted),
              const SizedBox(width: 6),
              Expanded(
                  child: Text(
                      [s.summary.addressLine, s.summary.city].whereType<String>().join(', '),
                      style: t.bodyMedium)),
            ]),
          ],
          if (s.description != null) ...[
            const SizedBox(height: TrimSpace.s3),
            Text(s.description!, style: t.bodyMedium),
          ],
          if (s.hours.isNotEmpty) _Hours(s.hours),
          Obx(() {
            final ls = c.liveStatus.value;
            if (ls == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: TrimSpace.s3),
              child: Card(
                color: p.amberSoft,
                child: Padding(
                  padding: const EdgeInsets.all(TrimSpace.s4),
                  child: Row(children: [
                    Icon(Icons.people_outline, color: p.onAmber),
                    const SizedBox(width: TrimSpace.s3),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${ls.queueCount} booking${ls.queueCount == 1 ? '' : 's'} today',
                            style: t.titleSmall),
                        if (ls.nextFreeSlot != null)
                          Text('Next free slot: ${ls.nextFreeSlot}', style: t.bodySmall),
                      ],
                    )),
                    Icon(Icons.circle, size: 8, color: p.success),
                    const SizedBox(width: 4),
                    Text('Live', style: t.labelSmall?.copyWith(color: p.success)),
                  ]),
                ),
              ),
            );
          }),
          const SectionHeader('Services'),
          if (s.bookableServices.isEmpty)
            const Padding(
                padding: EdgeInsets.all(TrimSpace.s4), child: Text('No services available right now.')),
          for (final cat in cats) ...[
            Padding(
              padding: const EdgeInsets.only(top: TrimSpace.s2, bottom: TrimSpace.s1),
              child: Text(cat.toUpperCase(), style: t.labelMedium),
            ),
            for (final sv in s.bookableServices.where((e) => e.category == cat))
              Obx(() => _ServiceTile(
                    sv,
                    selected: c.selected.contains(sv.id),
                    onTap: () => c.toggle(sv.id),
                  )),
          ],
          if (s.staff.isNotEmpty) ...[
            const SectionHeader('Our team'),
            SizedBox(
              height: 104,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: s.staff.length,
                separatorBuilder: (_, _) => const SizedBox(width: TrimSpace.s4),
                itemBuilder: (_, i) => Column(children: [
                  MediaImage(
                      mediaId: s.staff[i].photoMediaId,
                      size: 64,
                      radius: 32,
                      fallbackIcon: Icons.person,
                      semanticLabel: s.staff[i].displayName),
                  const SizedBox(height: 4),
                  Text(s.staff[i].displayName, style: t.bodyMedium),
                ]),
              ),
            ),
          ],
          SectionHeader('Reviews', trailing: RatingChip(rating: s.summary.rating, count: s.summary.reviewCount)),
          Obx(() {
            switch (c.reviewsState.value) {
              case ViewState.loading:
                return const Column(children: [
                  Skeleton(height: 60), SizedBox(height: 8), Skeleton(height: 60)]);
              case ViewState.error:
                return Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                        onPressed: c.loadReviews, child: const Text('Could not load reviews. Retry')));
              case ViewState.empty:
                return Text('No reviews yet. Be the first after your visit.', style: t.bodyMedium);
              case ViewState.ready:
                return Column(children: [
                  for (final r in c.reviews) _ReviewTile(r),
                  if (c.hasMoreReviews)
                    TextButton(onPressed: c.moreReviews, child: const Text('Show more reviews')),
                ]);
            }
          }),
        ],
      ),
    );
  }
}

class _Hours extends StatelessWidget {
  final List<OpeningHours> hours;
  const _Hours(this.hours);
  static const _d = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('Opening hours', style: Theme.of(context).textTheme.titleSmall),
        children: [
          for (final h in hours)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                SizedBox(width: 56, child: Text(_d[h.weekday % 7])),
                Text(h.isClosed ? 'Closed' : '${h.opens} - ${h.closes}'),
              ]),
            ),
        ],
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  final SalonService s;
  final bool selected;
  final VoidCallback onTap;
  const _ServiceTile(this.s, {required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: false,
      label: '${s.name}, ${formatDuration(s.durationMin)}, ${formatPaise(s.pricePaise)}',
      child: Card(
        margin: const EdgeInsets.only(bottom: TrimSpace.s2),
        color: selected ? p.amberSoft : null,
        child: InkWell(
          borderRadius: TrimRadius.lgAll,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: TrimSpace.s4, vertical: TrimSpace.s3),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name, style: t.titleSmall),
                  Text(formatDuration(s.durationMin), style: t.bodySmall),
                ]),
              ),
              Text(formatPaise(s.pricePaise), style: t.titleSmall),
              const SizedBox(width: TrimSpace.s3),
              Icon(selected ? Icons.check_circle : Icons.add_circle_outline,
                  color: selected ? p.amberDeep : p.inkMuted),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ReviewTile extends StatelessWidget {
  final Review r;
  const _ReviewTile(this.r);
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: TrimSpace.s2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Semantics(
            label: '${r.rating} out of 5 stars',
            child: Row(children: [
              for (var i = 1; i <= 5; i++)
                Icon(i <= r.rating ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: 18, color: p.amberDeep)
            ]),
          ),
          const SizedBox(width: TrimSpace.s2),
          Expanded(child: Text(r.customerName, style: t.titleSmall)),
          Text(DateFormat.yMMMd().format(r.createdAt.toLocal()), style: t.bodySmall),
        ]),
        if (r.comment != null && r.comment!.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(r.comment!)),
        if (r.replyText != null)
          Container(
            margin: const EdgeInsets.only(top: TrimSpace.s2),
            padding: const EdgeInsets.all(TrimSpace.s3),
            decoration: BoxDecoration(color: p.surfaceWarm, borderRadius: TrimRadius.mdAll),
            child: Text('Salon replied: ${r.replyText}', style: t.bodyMedium),
          ),
        const Divider(height: TrimSpace.s4),
      ]),
    );
  }
}
