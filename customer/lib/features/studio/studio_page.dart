import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../studio/face_shape.dart';
import '../../widgets/common.dart';
import 'style_studio_controller.dart';

const suggestionDisclaimer =
    'These are suggestions, not a guarantee. Hair type, density and personal taste '
    'matter. Talk to your stylist before you decide.';
const privacyCopy =
    'Your photo is processed on this device and is not uploaded. Trim never sends your face photo to a server.';

class StudioPage extends StatelessWidget {
  const StudioPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<StyleStudioController>();
    return SafeArea(
      child: Obx(() {
        switch (c.phase.value) {
          case StudioPhase.intro:
            return _Intro(c);
          case StudioPhase.analyzing:
            return const _Analyzing();
          case StudioPhase.failed:
            return _Failed(c);
          case StudioPhase.result:
            return _Result(c);
        }
      }),
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.all(TrimSpace.s3),
      decoration: BoxDecoration(color: p.infoSoft, borderRadius: TrimRadius.mdAll),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.lock_outline, color: p.info, size: 20),
        const SizedBox(width: TrimSpace.s2),
        const Expanded(child: Text(privacyCopy)),
      ]),
    );
  }
}

class _Intro extends StatelessWidget {
  final StyleStudioController c;
  const _Intro(this.c);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    return ListView(padding: const EdgeInsets.all(TrimSpace.s4), children: [
      Text('Style Studio', style: t.headlineMedium),
      const SizedBox(height: TrimSpace.s1),
      Text('Add a clear, front-facing photo of your face to find your face shape and get hairstyle ideas that suit it.',
          style: t.bodyLarge?.copyWith(color: p.inkMuted)),
      const SizedBox(height: TrimSpace.s4),
      const _PrivacyNote(),
      const SizedBox(height: TrimSpace.s4),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(TrimSpace.s4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('For the best result', style: t.titleSmall),
            const SizedBox(height: TrimSpace.s2),
            for (final tip in const [
              'Look straight at the camera, head level',
              'Use soft, even light on your face',
              'Pull hair back from your forehead and face',
              'Only one person in the photo',
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  Icon(Icons.check_circle_outline, size: 18, color: p.success),
                  const SizedBox(width: 8),
                  Expanded(child: Text(tip)),
                ]),
              ),
          ]),
        ),
      ),
      const SizedBox(height: TrimSpace.s4),
      FilledButton.icon(
        onPressed: () => Get.toNamed(Routes.cameraGuide),
        icon: const Icon(Icons.face_retouching_natural),
        label: const Text('Scan your face'),
      ),
      const SizedBox(height: TrimSpace.s2),
      Text('Real-time guided capture',
          style: t.bodySmall?.copyWith(color: p.inkMuted), textAlign: TextAlign.center),
      const SizedBox(height: TrimSpace.s3),
      OutlinedButton.icon(
        onPressed: () => c.pick(camera: true),
        icon: const Icon(Icons.photo_camera_outlined),
        label: const Text('Take a photo'),
      ),
      const SizedBox(height: TrimSpace.s3),
      OutlinedButton.icon(
        onPressed: () => c.pick(camera: false),
        icon: const Icon(Icons.photo_library_outlined),
        label: const Text('Choose from gallery'),
      ),
      const SizedBox(height: TrimSpace.s2),
      TextButton(
        onPressed: () => _manual(context, c),
        child: const Text('Skip: I know my face shape'),
      ),
      const SizedBox(height: TrimSpace.s2),
      Text(suggestionDisclaimer, style: t.bodySmall, textAlign: TextAlign.center),
    ]);
  }

  void _manual(BuildContext context, StyleStudioController c) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          for (final s in FaceShape.values)
            ListTile(
              title: Text(s.label),
              subtitle: Text(s.blurb),
              onTap: () {
                Navigator.pop(context);
                c.chooseManually(s);
              },
            ),
        ]),
      ),
    );
  }
}

class _Analyzing extends StatelessWidget {
  const _Analyzing();
  @override
  Widget build(BuildContext context) => Center(
        child: Semantics(
          liveRegion: true,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(),
            const SizedBox(height: TrimSpace.s4),
            Text('Analysing on your device...', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: TrimSpace.s1),
            Text('Nothing is uploaded', style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      );
}

class _Failed extends StatelessWidget {
  final StyleStudioController c;
  const _Failed(this.c);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    final issues = c.report.value?.issues ?? const <QualityIssue>[];
    return ListView(padding: const EdgeInsets.all(TrimSpace.s4), children: [
      Text("Let's try another photo", style: t.headlineMedium),
      const SizedBox(height: TrimSpace.s3),
      if (c.photoPath.value != null)
        Center(child: _PhotoCircle(c.photoPath.value!, 120)),
      const SizedBox(height: TrimSpace.s3),
      if (c.failure.value != null) InlineBanner(c.failure.value!),
      for (final i in issues)
        Padding(
          padding: const EdgeInsets.only(bottom: TrimSpace.s2),
          child: InlineBanner(i.message, error: i.blocking),
        ),
      const SizedBox(height: TrimSpace.s3),
      FilledButton.icon(
        onPressed: () => c.pick(camera: true),
        icon: const Icon(Icons.photo_camera_outlined),
        label: const Text('Retake photo'),
      ),
      const SizedBox(height: TrimSpace.s3),
      OutlinedButton.icon(
        onPressed: () => c.pick(camera: false),
        icon: const Icon(Icons.photo_library_outlined),
        label: const Text('Choose another'),
      ),
      TextButton(onPressed: c.reset, child: const Text('Back')),
      Text(privacyCopy, style: t.bodySmall?.copyWith(color: p.inkMuted), textAlign: TextAlign.center),
    ]);
  }
}

class _PhotoCircle extends StatelessWidget {
  final String path;
  final double size;
  const _PhotoCircle(this.path, this.size);
  @override
  Widget build(BuildContext context) => ClipOval(
        child: Image.file(File(path),
            width: size,
            height: size,
            fit: BoxFit.cover,
            semanticLabel: 'Your photo',
            errorBuilder: (_, _, _) => Container(
                width: size, height: size, color: context.pal.amberSoft, child: const Icon(Icons.face))),
      );
}

class _Result extends StatelessWidget {
  final StyleStudioController c;
  const _Result(this.c);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    return RefreshIndicator(
      onRefresh: c.loadStyles,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(TrimSpace.s4),
        children: [
          Obx(() {
            final s = c.shape.value!;
            final r = c.result.value;
            final conf = r == null ? null : (r.confidence * 100).round();
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(TrimSpace.s4),
                child: Column(children: [
                  Row(children: [
                    if (c.photoPath.value != null) ...[
                      _PhotoCircle(c.photoPath.value!, 72),
                      const SizedBox(width: TrimSpace.s3),
                    ],
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.overridden.value && r == null ? 'Your face shape' : 'Looks like',
                            style: t.bodySmall),
                        Text('${s.label} face', style: t.headlineSmall),
                        if (conf != null && !c.overridden.value)
                          Text(
                              r!.isUncertain
                                  ? '$conf% match. Not sure: double-check below'
                                  : '$conf% match',
                              style: t.bodySmall),
                        if (c.overridden.value && r != null)
                          Text('Chosen by you (we detected ${r.shape.label})', style: t.bodySmall),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: TrimSpace.s2),
                  Text(s.blurb, style: t.bodyMedium),
                  const SizedBox(height: TrimSpace.s3),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Not quite right? Choose your shape:', style: t.bodySmall)),
                  const SizedBox(height: TrimSpace.s1),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    for (final f in FaceShape.values)
                      ChoiceChip(
                        label: Text(f.label),
                        selected: s == f,
                        onSelected: (_) => c.overrideShape(f),
                      ),
                  ]),
                  if (r != null && c.report.value?.hasWarnings == true) ...[
                    const SizedBox(height: TrimSpace.s2),
                    for (final i in c.report.value!.issues)
                      InlineBanner('${i.message} Results may be less accurate.', error: false),
                  ],
                ]),
              ),
            );
          }),
          const SizedBox(height: TrimSpace.s3),
          Container(
            padding: const EdgeInsets.all(TrimSpace.s3),
            decoration: BoxDecoration(color: p.amberSoft, borderRadius: TrimRadius.mdAll),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline, color: p.amberDeep, size: 20),
              const SizedBox(width: 8),
              const Expanded(child: Text(suggestionDisclaimer)),
            ]),
          ),
          SectionHeader('Hairstyle ideas'),
          Obx(() => Wrap(spacing: 8, children: [
                for (final a in const ['all', 'men', 'women', 'unisex'])
                  ChoiceChip(
                    label: Text(a == 'all' ? 'All' : a[0].toUpperCase() + a.substring(1)),
                    selected: c.audience.value == a,
                    onSelected: (_) => c.setAudience(a),
                  ),
              ])),
          const SizedBox(height: TrimSpace.s3),
          Obx(() {
            switch (c.stylesState.value) {
              case ViewState.loading:
                return Column(children: List.generate(
                    4, (_) => const Padding(padding: EdgeInsets.only(bottom: 8), child: SkeletonCardTile())));
              case ViewState.error:
                return ErrorState(message: c.stylesError.value ?? '', onRetry: c.loadStyles);
              case ViewState.empty:
                return const EmptyState(
                    title: 'No styles for this filter',
                    message: 'Try All, or a different face shape.');
              case ViewState.ready:
                return Column(children: [
                  for (final h in c.styles) _StyleTile(h),
                ]);
            }
          }),
          const SizedBox(height: TrimSpace.s2),
          OutlinedButton.icon(
              onPressed: c.reset, icon: const Icon(Icons.refresh), label: const Text('Start over')),
        ],
      ),
    );
  }
}

class _StyleTile extends StatelessWidget {
  final Hairstyle h;
  const _StyleTile(this.h);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: TrimSpace.s2),
      child: Card(
        child: InkWell(
          borderRadius: TrimRadius.lgAll,
          onTap: () => Get.toNamed(Routes.styleDetail, arguments: h),
          child: Padding(
            padding: const EdgeInsets.all(TrimSpace.s3),
            child: Row(children: [
              MediaImage(mediaId: h.imageMediaId, size: 64, fallbackIcon: Icons.content_cut),
              const SizedBox(width: TrimSpace.s3),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(h.name, style: t.titleSmall),
                  Text(h.description, style: t.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, children: [
                    _Tag(h.audience),
                    _Tag(h.length),
                    _Tag('${h.maintenance} upkeep'),
                  ]),
                ]),
              ),
              Icon(Icons.chevron_right, color: p.inkMuted),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  const _Tag(this.text);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
            color: context.pal.surfaceWarm,
            borderRadius: TrimRadius.pillAll,
            border: Border.all(color: context.pal.line)),
        child: Text(text, style: Theme.of(context).textTheme.bodySmall),
      );
}
