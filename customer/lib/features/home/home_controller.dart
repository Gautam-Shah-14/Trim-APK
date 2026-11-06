import 'dart:async';

import 'package:get/get.dart';

import '../../core/api_exception.dart';
import '../../core/validators.dart';
import '../../data/models.dart';
import '../../data/repositories.dart';
import '../../services/services.dart';

const salonCategories = ['Hair', 'Beard & shave', 'Skin', 'Nails', 'Spa', 'Bridal'];

/// Salon discovery: nearby list, search, category filter, location/manual city.
class HomeController extends GetxController {
  final DiscoverRepository repo;
  final LocationService location;
  HomeController(this.repo, this.location);

  final salons = <SalonSummary>[].obs;
  final state = ViewState.loading.obs;
  final error = RxnString();
  final loadingMore = false.obs;
  final query = ''.obs;
  final category = RxnString();
  final sort = 'distance'.obs;

  /// Style Studio "Book this style": restrict to salons offering these service names.
  final serviceNames = <String>[].obs;
  final styleTitle = RxnString();
  final templateIds = <String>[].obs;

  final locationStatus = LocationStatus.error.obs;
  final locationAsked = false.obs;
  final city = Rxn<CityCenter>();
  double? _lat, _lng;
  String? _cursor;
  Timer? _debounce;

  bool get hasMore => _cursor != null;
  bool get hasLocation => _lat != null;

  @override
  void onInit() {
    super.onInit();
    detectLocation();
  }

  Future<void> detectLocation() async {
    final r = await location.current();
    locationAsked.value = true;
    locationStatus.value = r.status;
    if (r.ok) {
      _lat = r.lat;
      _lng = r.lng;
      city.value = null;
    }
    await load();
  }

  Future<void> chooseCity(CityCenter c) async {
    city.value = c;
    _lat = c.lat;
    _lng = c.lng;
    await load();
  }

  void onQueryChanged(String v) {
    query.value = v;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), load);
  }

  void setCategory(String? c) {
    category.value = category.value == c ? null : c;
    load();
  }

  void setSort(String s) {
    sort.value = s;
    load();
  }

  /// Entry point for Style Studio deep-link.
  Future<void> filterByStyle(String styleName, List<String> services,
      {List<String> templates = const []}) {
    styleTitle.value = styleName;
    serviceNames.assignAll(services);
    templateIds.assignAll(templates);
    return load();
  }

  void clearStyleFilter() {
    styleTitle.value = null;
    serviceNames.clear();
    templateIds.clear();
    load();
  }

  String? get _effectiveQuery {
    if (query.value.trim().isNotEmpty) return query.value.trim();
    if (serviceNames.isNotEmpty) return serviceNames.first;
    return null;
  }

  Future<void> load() async {
    state.value = ViewState.loading;
    error.value = null;
    _cursor = null;
    try {
      final effSort = _lat == null && sort.value == 'distance' ? 'rating' : sort.value;
      Paged<SalonSummary> p;
      if (templateIds.isNotEmpty && query.value.trim().isEmpty) {
        // "Book this style": salons offering any mapped service template (union, max 3 lookups).
        final seen = <String>{};
        final merged = <SalonSummary>[];
        for (final t in templateIds.take(3)) {
          final r = await repo.salons(
              lat: _lat,
              lng: _lng,
              radiusKm: _lat == null ? null : 25,
              category: category.value,
              templateId: t,
              sort: effSort);
          for (final s in r.items) {
            if (seen.add(s.id)) merged.add(s);
          }
        }
        p = Paged(merged, null);
      } else {
        p = await repo.salons(
          lat: _lat,
          lng: _lng,
          radiusKm: _lat == null ? null : 25,
          q: _effectiveQuery,
          category: category.value,
          sort: effSort,
        );
      }
      var items = p.items;
      if (serviceNames.isNotEmpty && templateIds.isEmpty) {
        // When the API returns service names, keep salons offering any mapped service.
        final want = serviceNames.map((e) => e.toLowerCase()).toSet();
        final filtered = items
            .where((s) =>
                s.serviceNames.isEmpty ||
                s.serviceNames.any((n) => want.contains(n.toLowerCase())))
            .toList();
        items = filtered;
      }
      salons.assignAll(items);
      _cursor = p.nextCursor;
      state.value = items.isEmpty ? ViewState.empty : ViewState.ready;
    } on ApiException catch (e) {
      error.value = e.message;
      state.value = ViewState.error;
    }
  }

  Future<void> loadMore() async {
    if (_cursor == null || loadingMore.value) return;
    loadingMore.value = true;
    try {
      final p = await repo.salons(
          lat: _lat, lng: _lng, q: _effectiveQuery, category: category.value,
          sort: sort.value, cursor: _cursor);
      salons.addAll(p.items);
      _cursor = p.nextCursor;
    } on ApiException {
      // keep what we have
    } finally {
      loadingMore.value = false;
    }
  }

  @override
  void onClose() {
    _debounce?.cancel();
    super.onClose();
  }
}
