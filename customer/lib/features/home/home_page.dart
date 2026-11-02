import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../services/services.dart';
import '../../widgets/common.dart';
import 'home_controller.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<HomeController>();
    final p = context.pal;
    return SafeArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(TrimSpace.s4, TrimSpace.s4, TrimSpace.s4, 0),
          child: Row(children: [
            const PinLogo(size: 36),
            const SizedBox(width: TrimSpace.s2),
            Expanded(
              child: Obx(() => Semantics(
                    button: true,
                    label: 'Change location',
                    child: InkWell(
                      borderRadius: TrimRadius.mdAll,
                      onTap: () => _pickCity(context, c),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(children: [
                          Icon(Icons.location_on_outlined, size: 20, color: p.amberDeep),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              c.city.value?.name ??
                                  (c.hasLocation ? 'Near you' : 'Choose your city'),
                              style: Theme.of(context).textTheme.titleMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const Icon(Icons.keyboard_arrow_down),
                        ]),
                      ),
                    ),
                  )),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(TrimSpace.s4),
          child: TextField(
            onChanged: c.onQueryChanged,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              hintText: 'Search salons or services',
              prefixIcon: Icon(Icons.search),
            ),
          ),
        ),
        SizedBox(
          height: 48,
          child: Obx(() => ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: TrimSpace.s4),
                children: [
                  for (final cat in salonCategories)
                    Padding(
                      padding: const EdgeInsets.only(right: TrimSpace.s2),
                      child: FilterChip(
                        label: Text(cat),
                        selected: c.category.value == cat,
                        onSelected: (_) => c.setCategory(cat),
                      ),
                    ),
                ],
              )),
        ),
        Obx(() => c.styleTitle.value == null
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.fromLTRB(TrimSpace.s4, TrimSpace.s3, TrimSpace.s4, 0),
                child: Container(
                  padding: const EdgeInsets.all(TrimSpace.s3),
                  decoration: BoxDecoration(color: p.amberSoft, borderRadius: TrimRadius.mdAll),
                  child: Row(children: [
                    Icon(Icons.content_cut, color: p.amberDeep, size: 20),
                    const SizedBox(width: TrimSpace.s2),
                    Expanded(
                      child: Text(
                          'Salons for "${c.styleTitle.value}": ${c.serviceNames.join(', ')}',
                          style: Theme.of(context).textTheme.bodyMedium),
                    ),
                    IconButton(
                      tooltip: 'Clear style filter',
                      icon: const Icon(Icons.close),
                      onPressed: c.clearStyleFilter,
                    ),
                  ]),
                ),
              )),
        Obx(() => c.locationAsked.value && !c.hasLocation
            ? Padding(
                padding: const EdgeInsets.fromLTRB(TrimSpace.s4, TrimSpace.s3, TrimSpace.s4, 0),
                child: InlineBanner(
                    c.locationStatus.value == LocationStatus.deniedForever
                        ? 'Location is off for Trim. Choose your city to see nearby salons.'
                        : 'Pick your city to see salons near you.',
                    error: false),
              )
            : const SizedBox.shrink()),
        Expanded(
          child: Obx(() {
            switch (c.state.value) {
              case ViewState.loading:
                return const SkeletonList();
              case ViewState.error:
                return ErrorState(message: c.error.value ?? '', onRetry: c.load);
              case ViewState.empty:
                return RefreshIndicator(
                  onRefresh: c.load,
                  child: LayoutBuilder(
                    builder: (_, cons) => SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      child: SizedBox(
                        height: cons.maxHeight,
                        child: EmptyState(
                          title: 'No salons found',
                          message: 'Try another search, category or city.',
                          actionLabel: 'Choose city',
                          onAction: () => _pickCity(context, c),
                        ),
                      ),
                    ),
                  ),
                );
              case ViewState.ready:
                return RefreshIndicator(
                  onRefresh: c.load,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n.metrics.pixels > n.metrics.maxScrollExtent - 200) c.loadMore();
                      return false;
                    },
                    child: ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(TrimSpace.s4),
                      itemCount: c.salons.length + (c.hasMore ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: TrimSpace.s3),
                      itemBuilder: (_, i) => i >= c.salons.length
                          ? const Center(child: CircularProgressIndicator())
                          : SalonCard(c.salons[i]),
                    ),
                  ),
                );
            }
          }),
        ),
      ]),
    );
  }

  void _pickCity(BuildContext context, HomeController c) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          ListTile(
            leading: const Icon(Icons.my_location),
            title: const Text('Use my current location'),
            onTap: () {
              Navigator.pop(context);
              c.detectLocation();
            },
          ),
          const Divider(),
          for (final city in cityCenters)
            ListTile(
              title: Text(city.name),
              trailing: c.city.value?.name == city.name ? const Icon(Icons.check) : null,
              onTap: () {
                Navigator.pop(context);
                c.chooseCity(city);
              },
            ),
        ]),
      ),
    );
  }
}

class SalonCard extends StatelessWidget {
  final SalonSummary s;
  const SalonCard(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    return Semantics(
      button: true,
      label: '${s.name}, ${s.city ?? ''}. Opens salon details',
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Get.toNamed(Routes.salon, arguments: s.id),
          child: Padding(
            padding: const EdgeInsets.all(TrimSpace.s4),
            child: Row(children: [
              MediaImage(mediaId: s.logoMediaId ?? (s.photoMediaIds.isEmpty ? null : s.photoMediaIds.first), size: 72),
              const SizedBox(width: TrimSpace.s4),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name, style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(s.addressLine ?? s.city ?? '',
                      style: t.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: TrimSpace.s2),
                  Row(children: [
                    RatingChip(rating: s.rating, count: s.reviewCount),
                    if (s.distanceKm != null) ...[
                      const SizedBox(width: TrimSpace.s3),
                      Icon(Icons.near_me_outlined, size: 14, color: p.inkMuted),
                      const SizedBox(width: 2),
                      Text('${s.distanceKm!.toStringAsFixed(1)} km', style: t.bodySmall),
                    ],
                  ]),
                  if (s.minPricePaise != null) ...[
                    const SizedBox(height: 2),
                    Text('From ${formatPaise(s.minPricePaise!)}', style: t.bodySmall),
                  ],
                ]),
              ),
              const Icon(Icons.chevron_right),
            ]),
          ),
        ),
      ),
    );
  }
}
