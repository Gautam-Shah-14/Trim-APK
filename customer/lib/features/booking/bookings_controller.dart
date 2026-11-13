import 'package:get/get.dart';

import '../../core/api_exception.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';

/// "My bookings": upcoming / past, cancel, review.
class BookingsController extends GetxController {
  final BookingRepository repo;
  final DateTime Function() clock;
  BookingsController(this.repo, {DateTime Function()? clock})
      : clock = clock ?? DateTime.now;

  final all = <Booking>[].obs;
  final state = ViewState.loading.obs;
  final error = RxnString();
  final busyId = RxnString();

  /// Called after every change to [all] (load, confirm, cancel, review).
  void Function(List<Booking>)? onChanged;

  List<Booking> get upcoming => all
      .where((b) => b.isUpcoming)
      .toList()
    ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  List<Booking> get past => all
      .where((b) => !b.isUpcoming)
      .toList()
    ..sort((a, b) => b.startsAt.compareTo(a.startsAt));

  /// Completed visits not yet reviewed -> prompt.
  List<Booking> get toReview =>
      all.where((b) => b.status == BookingStatus.completed && !b.reviewed).toList();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load({bool silent = false}) async {
    if (!silent) state.value = ViewState.loading;
    error.value = null;
    try {
      final p = await repo.list();
      all.assignAll(p.items);
      state.value = p.items.isEmpty ? ViewState.empty : ViewState.ready;
      onChanged?.call(all.toList());
    } on ApiException catch (e) {
      error.value = e.message;
      state.value = ViewState.error;
    }
  }

  /// Returns null on success or an error message.
  Future<String?> cancel(Booking b) async {
    busyId.value = b.id;
    try {
      final c = await repo.cancel(b.id);
      _replace(c);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } finally {
      busyId.value = null;
    }
  }

  Future<String?> submitReview(Booking b, int rating, String? comment) async {
    busyId.value = b.id;
    try {
      await repo.review(b.id, rating, comment);
      _replace(b.copyWith(reviewed: true));
      return null;
    } on ApiException catch (e) {
      if (e.isConflict) _replace(b.copyWith(reviewed: true));
      return e.message;
    } finally {
      busyId.value = null;
    }
  }

  void _replace(Booking c) {
    final i = all.indexWhere((x) => x.id == c.id);
    if (i >= 0) all[i] = c;
    all.refresh();
    onChanged?.call(all.toList());
  }

  /// Adds/updates a booking confirmed elsewhere (booking flow).
  void upsert(Booking b) {
    final i = all.indexWhere((x) => x.id == b.id);
    if (i >= 0) {
      all[i] = b;
    } else {
      all.insert(0, b);
    }
    state.value = ViewState.ready;
    onChanged?.call(all.toList());
  }
}
