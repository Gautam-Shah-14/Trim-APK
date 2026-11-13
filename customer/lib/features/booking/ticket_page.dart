import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:screen_brightness/screen_brightness.dart';

import '../../app/theme.dart';
import '../../core/api_exception.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';
import '../../widgets/common.dart';
import 'bookings_controller.dart';
import 'bookings_page.dart' show ReviewSheet;

/// Booking ticket: big QR, brightness boosted while visible.
class TicketPage extends StatefulWidget {
  const TicketPage({super.key});
  @override
  State<TicketPage> createState() => _TicketPageState();
}

class _TicketPageState extends State<TicketPage> {
  // Arguments: a Booking, or a booking id from a notification deep link.
  Booking? _b = Get.arguments is Booking ? Get.arguments as Booking : null;
  final String _id =
      Get.arguments is Booking ? (Get.arguments as Booking).id : '${Get.arguments}';
  Booking get booking => _b!;
  set booking(Booking v) => _b = v;
  String? error;
  bool loading = false;
  bool _boosted = false;

  @override
  void initState() {
    super.initState();
    _boost();
    if (_b == null || booking.qrToken == null) _refresh();
  }

  Future<void> _boost() async {
    try {
      await ScreenBrightness.instance.setApplicationScreenBrightness(1.0);
      _boosted = true;
    } catch (_) {
      // Not supported on this device: QR still displays fine.
    }
  }

  @override
  void dispose() {
    if (_boosted) {
      ScreenBrightness.instance.resetApplicationScreenBrightness().catchError((_) {});
    }
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final b = await Get.find<BookingRepository>().get(_id);
      if (mounted) setState(() => booking = b);
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Cancel this booking?'),
        content: const Text('The time will be released for other customers.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Cancel booking')),
        ],
      ),
    );
    if (ok != true) return;
    String? err;
    if (Get.isRegistered<BookingsController>()) {
      err = await Get.find<BookingsController>().cancel(booking);
    } else {
      try {
        booking = await Get.find<BookingRepository>().cancel(booking.id);
      } on ApiException catch (e) {
        err = e.message;
      }
    }
    if (err != null) {
      toast(err, error: true);
    } else {
      toast('Booking cancelled');
      Get.back();
    }
  }

  Future<void> _review() async {
    final res = await showModalBottomSheet<(int, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ReviewSheet(salonName: booking.salonName ?? 'the salon'),
    );
    if (res == null) return;
    String? err;
    if (Get.isRegistered<BookingsController>()) {
      err = await Get.find<BookingsController>().submitReview(booking, res.$1, res.$2);
    } else {
      try {
        await Get.find<BookingRepository>().review(booking.id, res.$1, res.$2);
      } on ApiException catch (e) {
        err = e.message;
      }
    }
    if (err == null && mounted) setState(() => booking = booking.copyWith(reviewed: true));
    toast(err ?? 'Thanks for your review!', error: err != null);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = context.pal;
    if (_b == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Your booking')),
        body: error != null
            ? ErrorState(message: error!, onRetry: _refresh)
            : const Center(child: CircularProgressIndicator()),
      );
    }
    final b = booking;
    final showQr = b.qrToken != null && (b.status == BookingStatus.confirmed || b.status == BookingStatus.checkedIn);
    return Scaffold(
      appBar: AppBar(title: const Text('Your booking')),
      body: ListView(padding: const EdgeInsets.all(TrimSpace.s4), children: [
        Card(
          shape: RoundedRectangleBorder(
              borderRadius: TrimRadius.lgAll, side: BorderSide(color: p.line)),
          child: Padding(
            padding: const EdgeInsets.all(TrimSpace.s5),
            child: Column(children: [
              Text(b.salonName ?? 'Salon', style: t.headlineSmall, textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text(DateFormat('EEEE, d MMM • h:mm a').format(b.startsAt.toLocal()),
                  style: t.bodyLarge),
              const SizedBox(height: TrimSpace.s4),
              if (showQr)
                Semantics(
                  label: 'Check-in QR code. Show this to the salon.',
                  image: true,
                  child: Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(12),
                    child: QrImageView(
                      data: b.qrToken!,
                      size: 260,
                      backgroundColor: Colors.white,
                      errorCorrectionLevel: QrErrorCorrectLevel.M,
                    ),
                  ),
                )
              else if (loading)
                const Skeleton(width: 260, height: 260, radius: 12)
              else if (error != null)
                ErrorState(message: error!, onRetry: _refresh)
              else
                _StatusNote(b),
              const SizedBox(height: TrimSpace.s3),
              if (showQr) Text('Show this QR at the salon to check in', style: t.bodyMedium),
              const SizedBox(height: TrimSpace.s2),
              Chip(label: Text(statusLabel(b.status))),
            ]),
          ),
        ),
        const SizedBox(height: TrimSpace.s4),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(TrimSpace.s4),
            child: Column(children: [
              for (final i in b.items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    Expanded(child: Text(i.name)),
                    Text(formatPaise(i.pricePaise)),
                  ]),
                ),
              const Divider(height: TrimSpace.s4),
              Row(children: [
                Expanded(child: Text('Total, pay at the salon', style: t.titleSmall)),
                Text(formatPaise(b.totalPricePaise), style: t.titleMedium),
              ]),
              if (b.staffName != null) ...[
                const SizedBox(height: TrimSpace.s2),
                Row(children: [Text('Stylist: ${b.staffName}')]),
              ],
            ]),
          ),
        ),
        const SizedBox(height: TrimSpace.s4),
        if (b.status == BookingStatus.completed && !b.reviewed)
          FilledButton.icon(
              onPressed: _review, icon: const Icon(Icons.rate_review_outlined), label: const Text('Rate visit')),
        if (b.canCancel(DateTime.now()))
          OutlinedButton.icon(
              onPressed: _cancel, icon: const Icon(Icons.event_busy), label: const Text('Cancel booking'))
        else if (b.status == BookingStatus.confirmed)
          Text('It is too close to the start time to cancel online. Please call the salon.',
              style: t.bodySmall, textAlign: TextAlign.center),
      ]),
    );
  }
}

class _StatusNote extends StatelessWidget {
  final Booking b;
  const _StatusNote(this.b);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: TrimSpace.s5),
        child: Text(
          switch (b.status) {
            BookingStatus.completed => 'Visit completed. Thanks for choosing Trim!',
            BookingStatus.cancelled => 'This booking was cancelled.',
            BookingStatus.noShow => 'Marked as a no-show.',
            BookingStatus.expired => 'This hold expired.',
            _ => 'QR not available.',
          },
          textAlign: TextAlign.center,
        ),
      );
}

String statusLabel(BookingStatus s) => switch (s) {
      BookingStatus.held => 'On hold',
      BookingStatus.confirmed => 'Confirmed',
      BookingStatus.checkedIn => 'Checked in',
      BookingStatus.completed => 'Completed',
      BookingStatus.cancelled => 'Cancelled',
      BookingStatus.noShow => 'No-show',
      BookingStatus.expired => 'Expired',
    };
