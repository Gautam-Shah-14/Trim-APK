import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';

import '../app/theme.dart';
import '../data/repositories.dart';
import '../services/services.dart';

void toast(String message, {bool error = false}) {
  final ctx = Get.context;
  if (ctx == null) return;
  final p = ctx.pal;
  ScaffoldMessenger.of(ctx)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message,
          style: TextStyle(color: error ? p.onSolid : p.onSolid)),
      backgroundColor: error ? p.danger : p.ink,
    ));
}

Future<void> openUrl(String url) async {
  final ok = await Get.find<UrlOpener>().open(url);
  if (!ok) toast('Could not open the link', error: true);
}

/// Pulsing placeholder block for loading states.
class Skeleton extends StatefulWidget {
  final double? width;
  final double height;
  final double radius;
  const Skeleton({super.key, this.width, this.height = 16, this.radius = 8});

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final reduce = MediaQuery.of(context).disableAnimations;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: Color.lerp(p.line, p.surfaceWarm, reduce ? 0.5 : _c.value),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        ),
      ),
    );
  }
}

class SkeletonCardTile extends StatelessWidget {
  const SkeletonCardTile({super.key});
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(TrimSpace.s4),
          child: Row(children: [
            const Skeleton(width: 64, height: 64, radius: 12),
            const SizedBox(width: TrimSpace.s4),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
                Skeleton(width: 160, height: 18),
                SizedBox(height: TrimSpace.s2),
                Skeleton(width: 110, height: 14),
                SizedBox(height: TrimSpace.s2),
                Skeleton(width: 80, height: 14),
              ]),
            ),
          ]),
        ),
      );
}

class SkeletonList extends StatelessWidget {
  final int count;
  final Widget Function(BuildContext) itemBuilder;
  const SkeletonList({super.key, this.count = 5, this.itemBuilder = _defaultItem});
  static Widget _defaultItem(BuildContext c) => const SkeletonCardTile();

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(TrimSpace.s4),
          itemCount: count,
          separatorBuilder: (_, _) => const SizedBox(height: TrimSpace.s3),
          itemBuilder: (c, _) => itemBuilder(c),
        ),
      );
}

const _emptySvg = '''
<svg viewBox="0 0 120 120" xmlns="http://www.w3.org/2000/svg">
  <circle cx="60" cy="60" r="56" fill="#FFF1C7"/>
  <path d="M60 24c-14 0-24 10-24 23 0 17 24 41 24 41s24-24 24-41c0-13-10-23-24-23z" fill="#FFB808"/>
  <circle cx="60" cy="47" r="9" fill="#1A1608"/>
</svg>''';

class EmptyState extends StatelessWidget {
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  const EmptyState(
      {super.key, required this.title, required this.message, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(TrimSpace.s5),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SvgPicture.string(_emptySvg, width: 96, height: 96, excludeFromSemantics: true),
            const SizedBox(height: TrimSpace.s4),
            Text(title,
                style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: TrimSpace.s2),
            Text(message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.pal.inkMuted),
                textAlign: TextAlign.center),
            if (actionLabel != null) ...[
              const SizedBox(height: TrimSpace.s5),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ]),
        ),
      );
}

class ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const ErrorState({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(TrimSpace.s5),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off_rounded, size: 48, color: context.pal.inkMuted),
            const SizedBox(height: TrimSpace.s4),
            Text('Something went wrong', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: TrimSpace.s2),
            Text(message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.pal.inkMuted)),
            const SizedBox(height: TrimSpace.s5),
            FilledButton.icon(
                onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Try again')),
          ]),
        ),
      );
}

/// Inline banner for form / flow errors.
class InlineBanner extends StatelessWidget {
  final String message;
  final bool error;
  const InlineBanner(this.message, {super.key, this.error = true});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final bg = error ? p.dangerSoft : p.infoSoft;
    final fg = error ? p.danger : p.info;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(TrimSpace.s3),
        decoration: BoxDecoration(color: bg, borderRadius: TrimRadius.mdAll),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(error ? Icons.error_outline : Icons.info_outline, color: fg, size: 20),
          const SizedBox(width: TrimSpace.s2),
          Expanded(child: Text(message, style: TextStyle(color: p.ink))),
        ]),
      ),
    );
  }
}

/// Loads `GET /media/:id` through the media repository (cached in memory).
class MediaImage extends StatefulWidget {
  final String? mediaId;
  final double size;
  final IconData fallbackIcon;
  final double radius;
  final String? semanticLabel;
  const MediaImage({
    super.key,
    required this.mediaId,
    this.size = 64,
    this.fallbackIcon = Icons.content_cut,
    this.radius = 12,
    this.semanticLabel,
  });

  @override
  State<MediaImage> createState() => _MediaImageState();
}

class _MediaImageState extends State<MediaImage> {
  Future<Uint8List?>? _f;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MediaImage old) {
    super.didUpdateWidget(old);
    if (old.mediaId != widget.mediaId) _load();
  }

  void _load() {
    final id = widget.mediaId;
    _f = (id == null || !Get.isRegistered<MediaRepository>())
        ? Future.value(null)
        : Get.find<MediaRepository>().bytes(id);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget fallback() => Container(
          width: widget.size,
          height: widget.size,
          color: p.amberSoft,
          child: Icon(widget.fallbackIcon, color: p.amberDeep, size: widget.size * 0.45),
        );
    return Semantics(
      image: true,
      label: widget.semanticLabel,
      excludeSemantics: widget.semanticLabel == null,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: FutureBuilder<Uint8List?>(
          future: _f,
          builder: (c, s) {
            if (s.connectionState != ConnectionState.done) {
              return Skeleton(width: widget.size, height: widget.size, radius: 0);
            }
            final b = s.data;
            if (b == null) return fallback();
            return Image.memory(b,
                width: widget.size,
                height: widget.size,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => fallback());
          },
        ),
      ),
    );
  }
}

class RatingChip extends StatelessWidget {
  final double rating;
  final int count;
  const RatingChip({super.key, required this.rating, required this.count});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (count == 0) {
      return Text('New', style: Theme.of(context).textTheme.bodySmall);
    }
    return Semantics(
      label: 'Rated ${rating.toStringAsFixed(1)} out of 5 from $count reviews',
      excludeSemantics: true,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.star_rounded, size: 18, color: p.amberDeep),
        const SizedBox(width: 2),
        Text(rating.toStringAsFixed(1),
            style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(width: 4),
        Text('($count)', style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}

/// Tappable 5-star input.
class StarInput extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const StarInput({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(5, (i) {
        final n = i + 1;
        return Semantics(
          button: true,
          selected: n <= value,
          label: '$n star${n > 1 ? 's' : ''}',
          child: InkResponse(
            onTap: () => onChanged(n),
            radius: 28,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(n <= value ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: 40, color: n <= value ? p.amberDeep : p.lineStrong),
            ),
          ),
        );
      }),
    );
  }
}

class TrimLogo extends StatelessWidget {
  final double height;
  const TrimLogo({super.key, this.height = 48});
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: 'Trim',
      image: true,
      child: Image.asset(
        dark ? 'assets/images/lockup-dark.png' : 'assets/images/lockup-light.png',
        height: height,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      ),
    );
  }
}

class PinLogo extends StatelessWidget {
  final double size;
  const PinLogo({super.key, this.size = 64});
  @override
  Widget build(BuildContext context) => Image.asset('assets/images/pin-192.png',
      height: size, width: size, semanticLabel: 'Trim logo');
}

/// Filled button that shows a spinner while [busy].
class BusyButton extends StatelessWidget {
  final String label;
  final bool busy;
  final VoidCallback? onPressed;
  final IconData? icon;
  const BusyButton(
      {super.key, required this.label, required this.busy, this.onPressed, this.icon});

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: busy ? null : onPressed,
        child: busy
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5))
            : Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
                Flexible(child: Text(label)),
              ]),
      );
}

class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const SectionHeader(this.title, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: TrimSpace.s2, top: TrimSpace.s4),
        child: Row(children: [
          Expanded(
              child: Semantics(
                  header: true,
                  child: Text(title, style: Theme.of(context).textTheme.titleMedium))),
          ?trailing,
        ]),
      );
}
