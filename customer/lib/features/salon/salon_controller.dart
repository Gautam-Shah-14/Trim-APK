import 'dart:async';

import 'package:get/get.dart';

import '../../core/api_exception.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';

/// Salon detail: profile, services (multi-select), staff, reviews.
class SalonController extends GetxController {
  final DiscoverRepository repo;
  final String salonId;
  SalonController(this.repo, this.salonId);

  final salon = Rxn<SalonDetail>();
  final state = ViewState.loading.obs;
  final error = RxnString();

  final reviews = <Review>[].obs;
  final reviewsState = ViewState.loading.obs;
  String? _cursor;
  final loadingMoreReviews = false.obs;

  final selected = <String>{}.obs;

  final liveStatus = Rxn<LiveStatus>();
  Timer? _liveTimer;

  int get totalPaise => salon.value == null
      ? 0
      : salon.value!.services
          .where((s) => selected.contains(s.id))
          .fold(0, (a, s) => a + s.pricePaise);
  int get totalMinutes => salon.value == null
      ? 0
      : salon.value!.services
          .where((s) => selected.contains(s.id))
          .fold(0, (a, s) => a + s.durationMin);

  bool get hasMoreReviews => _cursor != null;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  @override
  void onClose() {
    _liveTimer?.cancel();
    super.onClose();
  }

  void _startLivePolling() {
    _fetchLiveStatus();
    _liveTimer = Timer.periodic(const Duration(minutes: 5), (_) => _fetchLiveStatus());
  }

  Future<void> _fetchLiveStatus() async {
    try {
      liveStatus.value = await repo.liveStatus(salonId);
    } on ApiException {
      // non-critical: silently ignore
    }
  }

  Future<void> load() async {
    state.value = ViewState.loading;
    error.value = null;
    try {
      salon.value = await repo.salon(salonId);
      state.value = ViewState.ready;
      _startLivePolling();
    } on ApiException catch (e) {
      error.value = e.message;
      state.value = ViewState.error;
    }
    loadReviews();
  }

  Future<void> loadReviews() async {
    reviewsState.value = ViewState.loading;
    try {
      final p = await repo.reviews(salonId);
      reviews.assignAll(p.items);
      _cursor = p.nextCursor;
      reviewsState.value = p.items.isEmpty ? ViewState.empty : ViewState.ready;
    } on ApiException {
      reviewsState.value = ViewState.error;
    }
  }

  Future<void> moreReviews() async {
    if (_cursor == null || loadingMoreReviews.value) return;
    loadingMoreReviews.value = true;
    try {
      final p = await repo.reviews(salonId, cursor: _cursor);
      reviews.addAll(p.items);
      _cursor = p.nextCursor;
    } on ApiException {
      // ignore
    } finally {
      loadingMoreReviews.value = false;
    }
  }

  void toggle(String serviceId) {
    if (!selected.remove(serviceId)) selected.add(serviceId);
  }
}
