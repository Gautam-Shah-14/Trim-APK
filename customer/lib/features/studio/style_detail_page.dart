import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../data/models.dart';
import '../../studio/face_shape.dart';
import '../../widgets/common.dart';
import '../home/home_controller.dart';
import '../home/shell_page.dart';
import 'studio_page.dart' show suggestionDisclaimer;
import 'style_studio_controller.dart';

class StyleDetailPage extends StatefulWidget {
  const StyleDetailPage({super.key});
  @override
  State<StyleDetailPage> createState() => _StyleDetailPageState();
}

class _StyleDetailPageState extends State<StyleDetailPage> {
  final _boundary = GlobalKey();
  final Hairstyle style = Get.arguments as Hairstyle;
  final c = Get.find<StyleStudioController>();

  /// Renders the look card widget to a PNG (1080x1350 at pixelRatio 3).
  Future<Uint8List?> _render() async {
    final ro = _boundary.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary) return null;
    final img = await ro.toImage(pixelRatio: 3);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  Future<void> _save() async {
    final png = await _render();
    if (png == null) {
      toast('Could not create the image', error: true);
      return;
    }
    final err = await c.saveLook(png, style.name);
    toast(err ?? 'Saved to your gallery (Trim album)', error: err != null);
  }

  void _book() {
    final home = Get.find<HomeController>();
    home.filterByStyle(style.name, style.serviceNames, templates: style.serviceTemplateIds);
    Get.until((r) => r.settings.name == Routes.home);
    ShellPage.tab.value = 0;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(style.name)),
      body: ListView(padding: const EdgeInsets.all(TrimSpace.s4), children: [
        Center(
          child: FittedBox(
            child: RepaintBoundary(
              key: _boundary,
              child: LookCard(
                style: style,
                shape: c.shape.value,
                photoPath: c.photoPath.value,
              ),
            ),
          ),
        ),
        const SizedBox(height: TrimSpace.s4),
        Text('About this style', style: t.titleMedium),
        const SizedBox(height: 4),
        Text(style.description),
        const SizedBox(height: TrimSpace.s3),
        if (style.serviceNames.isNotEmpty) ...[
          Text('Salon services to ask for', style: t.titleSmall),
          const SizedBox(height: 4),
          Wrap(spacing: 8, children: [for (final s in style.serviceNames) Chip(label: Text(s))]),
        ],
        const SizedBox(height: TrimSpace.s3),
        Text(suggestionDisclaimer, style: t.bodySmall),
        const SizedBox(height: TrimSpace.s4),
        Obx(() => BusyButton(
              label: 'Save look to gallery',
              icon: Icons.download_rounded,
              busy: c.saving.value,
              onPressed: _save,
            )),
        const SizedBox(height: TrimSpace.s3),
        OutlinedButton.icon(
            onPressed: _book, icon: const Icon(Icons.event_available), label: const Text('Book this style')),
      ]),
    );
  }
}

/// Shareable image card (fixed light palette so the saved image looks the same
/// in light and dark mode). 360x450 logical px.
class LookCard extends StatelessWidget {
  final Hairstyle style;
  final FaceShape? shape;
  final String? photoPath;
  const LookCard({super.key, required this.style, this.shape, this.photoPath});

  @override
  Widget build(BuildContext context) {
    const p = TrimPalette.light;
    final base = Theme.of(context).textTheme;
    TextStyle s(TextStyle? b, {Color? color, FontWeight? w, double? size}) =>
        (b ?? const TextStyle()).copyWith(color: color ?? p.ink, fontWeight: w, fontSize: size);
    return SizedBox(
      width: 360,
      height: 450,
      child: DecoratedBox(
        decoration: BoxDecoration(color: p.surfaceWarm),
        child: Column(children: [
          Container(
            color: p.amber,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(children: [
              Image.asset('assets/images/pin-mono-ink-512.png', height: 36),
              const SizedBox(width: 10),
              Text('trim', style: s(base.headlineSmall, size: 26, w: FontWeight.w800)),
              const Spacer(),
              Text('My look', style: s(base.titleSmall)),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
              child: Column(children: [
                if (photoPath != null)
                  ClipOval(
                      child: Image.file(File(photoPath!), width: 112, height: 112, fit: BoxFit.cover))
                else
                  Container(
                    width: 112,
                    height: 112,
                    decoration: BoxDecoration(color: p.amberSoft, shape: BoxShape.circle),
                    child: Icon(Icons.content_cut, size: 48, color: p.amberDeep),
                  ),
                const SizedBox(height: 14),
                if (shape != null)
                  Text('${shape!.label} face', style: s(base.bodyMedium, color: p.inkMuted)),
                const SizedBox(height: 2),
                Text(style.name,
                    textAlign: TextAlign.center,
                    style: s(base.headlineSmall, size: 24, w: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(style.description,
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: s(base.bodyMedium)),
                const SizedBox(height: 10),
                Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
                  for (final tag in [style.audience, style.length, '${style.maintenance} upkeep'])
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.line)),
                      child: Text(tag, style: s(base.bodySmall, color: p.inkMuted)),
                    ),
                ]),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(children: [
              Text('A suggestion, not a guarantee.',
                  style: s(base.bodySmall, color: p.inkMuted)),
              Text('A TokenBurners product', style: s(base.bodySmall, color: p.inkMuted)),
            ]),
          ),
        ]),
      ),
    );
  }
}
