import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../controllers/scan_controller.dart';
import '../controllers/session_controller.dart';
import '../core/format.dart';
import '../data/repository.dart';
import '../theme/tokens.dart';
import 'booking_pages.dart';
import 'scope.dart';
import 'widgets.dart';

/// QR check-in. [standalone] adds a back button when opened from Home.
class ScanPage extends StatelessWidget {
  const ScanPage({super.key, this.standalone = false});
  final bool standalone;

  @override
  Widget build(BuildContext context) {
    return WithController<ScanController>(
      create: () => ScanController(Get.find<TrimRepository>(), Get.find<SessionController>()),
      builder: (context, c) => _ScanBody(c: c, standalone: standalone),
    );
  }
}

class _ScanBody extends StatefulWidget {
  const _ScanBody({required this.c, required this.standalone});
  final ScanController c;
  final bool standalone;
  @override
  State<_ScanBody> createState() => _ScanBodyState();
}

class _ScanBodyState extends State<_ScanBody> {
  final MobileScannerController _cam = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final _manual = TextEditingController();

  ScanController get c => widget.c;

  @override
  void dispose() {
    _cam.dispose();
    _manual.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture cap) async {
    final raw = cap.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
    if (raw == null) return;
    await _handle(raw);
  }

  Future<void> _handle(String raw) async {
    final r = await c.submit(raw);
    if (r != null) await _cam.stop();
  }

  Future<void> _next() async {
    c.reset();
    _manual.clear();
    await _cam.start();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final r = c.result.value;
      if (r != null) return ScanResultView(result: r, onNext: _next, onOpen: r.booking == null ? null : () => Get.to(() => BookingDetailPage(booking: r.booking!)));
      return Stack(fit: StackFit.expand, children: [
        if (!c.manualMode.value)
          MobileScanner(
            controller: _cam,
            onDetect: _onDetect,
            errorBuilder: (ctx, err) => _CameraError(onManual: () => c.manualMode.value = true),
          ),
        if (!c.manualMode.value) const _Frame(),
        if (c.manualMode.value) _manualEntry(context),
        Positioned(
          top: 8,
          left: 8,
          right: 8,
          child: SafeArea(
            child: Row(children: [
              if (widget.standalone)
                IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: Colors.black54, foregroundColor: Colors.white),
                    onPressed: Get.back,
                    icon: const Icon(Icons.arrow_back)),
              const Spacer(),
              if (!c.manualMode.value)
                IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: Colors.black54, foregroundColor: Colors.white),
                    tooltip: 'Torch',
                    onPressed: () => _cam.toggleTorch(),
                    icon: const Icon(Icons.flashlight_on)),
            ]),
          ),
        ),
        if (c.processing.value) const ColoredBox(color: Colors.black45, child: Center(child: CircularProgressIndicator())),
        if (!c.manualMode.value)
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: TrimRadius.pillAll),
                child: const Text('Point at the customer\'s booking QR', style: TextStyle(color: Colors.white)),
              ),
              const SizedBox(height: 12),
              BigButton(label: 'Enter code manually', icon: Icons.keyboard, outlined: true, onPressed: () => c.manualMode.value = true),
            ]),
          ),
      ]);
    });
  }

  Widget _manualEntry(BuildContext context) {
    final p = pal(context);
    return ColoredBox(
      color: p.surface,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('Enter booking code', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text('Paste the booking code the customer shares (the text inside their QR). Use this only if the camera cannot read it.', style: TrimText.bodySmall.copyWith(color: p.inkMuted)),
            const SizedBox(height: 16),
            TextField(
              controller: _manual,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Booking code',
                suffixIcon: IconButton(
                  tooltip: 'Paste',
                  icon: const Icon(Icons.paste),
                  onPressed: () async {
                    final d = await Clipboard.getData(Clipboard.kTextPlain);
                    if (d?.text != null) _manual.text = d!.text!.trim();
                  },
                ),
              ),
            ),
            const SizedBox(height: 16),
            BigButton(label: 'Check in', icon: Icons.login, busy: c.processing.value, onPressed: () => _handle(_manual.text)),
            const SizedBox(height: 12),
            BigButton(
                label: 'Use camera',
                icon: Icons.qr_code_scanner,
                outlined: true,
                onPressed: () {
                  c.manualMode.value = false;
                }),
          ]),
        ),
      ),
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame();
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Center(
          child: Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: TrimPalette.light.amber, width: 4),
            ),
          ),
        ),
      );
}

class _CameraError extends StatelessWidget {
  const _CameraError({required this.onManual});
  final VoidCallback onManual;
  @override
  Widget build(BuildContext context) => ColoredBox(
        color: pal(context).surface,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.no_photography, size: 48),
              const SizedBox(height: 12),
              Text('Camera is unavailable. Allow camera access in Settings, or enter the code manually.',
                  textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 16),
              BigButton(label: 'Enter code manually', icon: Icons.keyboard, onPressed: onManual),
            ]),
          ),
        ),
      );
}

({Color bg, Color fg, IconData icon, String title, String body}) scanStyle(BuildContext c, ScanResult r) {
  final p = pal(c);
  switch (r.outcome) {
    case ScanOutcome.success:
      return (bg: p.success, fg: p.onSolid, icon: Icons.check_circle, title: 'Checked in', body: r.booking == null ? '' : '${r.booking!.customerName}\n${fmtTime(r.booking!.startsAt)} · ${r.booking!.serviceSummary}');
    case ScanOutcome.alreadyCheckedIn:
      return (bg: p.amber, fg: p.onAmber, icon: Icons.error_outline, title: 'Already checked in', body: 'This booking was scanned before. Do not check in twice.');
    case ScanOutcome.wrongSalon:
      return (bg: p.danger, fg: p.onSolid, icon: Icons.storefront, title: 'Wrong salon', body: r.message ?? 'This booking is for a different salon.');
    case ScanOutcome.outOfWindow:
      return (bg: p.info, fg: p.onSolid, icon: Icons.schedule, title: 'Outside time window', body: 'Check-in opens 30 minutes before the booking and closes 60 minutes after it ends.');
    case ScanOutcome.invalidQr:
      return (bg: p.ink, fg: p.surface, icon: Icons.qr_code_2, title: 'Invalid QR', body: r.message ?? 'This QR is not a valid Trim booking.');
    case ScanOutcome.noPermission:
      return (bg: p.danger, fg: p.onSolid, icon: Icons.lock_outline, title: 'Not allowed', body: r.message ?? 'Your role cannot check customers in.');
    case ScanOutcome.readOnlyPlan:
      return (bg: p.danger, fg: p.onSolid, icon: Icons.lock_outline, title: 'Plan is read-only', body: r.message ?? '');
    case ScanOutcome.offline:
      return (bg: p.ink, fg: p.surface, icon: Icons.cloud_off, title: 'No connection', body: 'Could not reach Trim. Check the internet and scan again.');
    case ScanOutcome.error:
      return (bg: p.ink, fg: p.surface, icon: Icons.error, title: 'Something went wrong', body: r.message ?? 'Try again.');
  }
}

/// Full-screen, colour-coded scan result.
class ScanResultView extends StatelessWidget {
  const ScanResultView({super.key, required this.result, required this.onNext, this.onOpen});
  final ScanResult result;
  final VoidCallback onNext;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final s = scanStyle(context, result);
    return Semantics(
      liveRegion: true,
      label: '${s.title}. ${s.body}',
      child: ColoredBox(
        color: s.bg,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              const Spacer(),
              Icon(s.icon, size: 120, color: s.fg),
              const SizedBox(height: 16),
              Text(s.title, textAlign: TextAlign.center, style: TrimText.h1.copyWith(color: s.fg)),
              const SizedBox(height: 12),
              Text(s.body, textAlign: TextAlign.center, style: TrimText.body.copyWith(color: s.fg)),
              const Spacer(),
              if (onOpen != null) ...[
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(kTouch), foregroundColor: s.fg, side: BorderSide(color: s.fg, width: 2)),
                  onPressed: onOpen,
                  child: const Text('Open booking'),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(kTouch + 8), backgroundColor: s.fg, foregroundColor: s.bg),
                onPressed: onNext,
                child: const Text('Scan next'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
