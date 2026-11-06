import '../core/config.dart';
import '../data/models.dart';

/// Spec 11.11: never poll availability faster than every 10 s. Repeat requests
/// for the same query inside the window are answered from memory; [force] is for
/// user-visible conflicts (e.g. SLOT_TAKEN) where fresh data is required.
class AvailabilityGate {
  AvailabilityGate({DateTime Function()? clock, Duration? minGap})
      : _clock = clock ?? DateTime.now,
        minGap = minGap ?? AppConfig.availabilityMinGap;

  final DateTime Function() _clock;
  final Duration minGap;
  final Map<String, ({DateTime at, List<Slot> slots})> _cache = {};

  Future<List<Slot>> fetch(String key, Future<List<Slot>> Function() load, {bool force = false}) async {
    final hit = _cache[key];
    if (!force && hit != null && _clock().difference(hit.at) < minGap) return hit.slots;
    final slots = await load();
    _cache[key] = (at: _clock(), slots: slots);
    return slots;
  }

  void clear() => _cache.clear();
}
