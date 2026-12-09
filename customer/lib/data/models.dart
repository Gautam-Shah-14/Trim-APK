import 'package:intl/intl.dart';

// Plain immutable models parsed from the API (camelCase JSON, spec section 6).

DateTime? _dt(Object? v) => v == null ? null : DateTime.tryParse('$v');
int _int(Object? v, [int d = 0]) => v is num ? v.toInt() : int.tryParse('$v') ?? d;
double? _dbl(Object? v) => v is num ? v.toDouble() : double.tryParse('$v');
List<String> _strs(Object? v) =>
    v is List ? v.map((e) => '$e').toList() : const <String>[];

String formatPaise(int paise) {
  final r = paise / 100;
  final f = NumberFormat.currency(
      locale: 'en_IN', symbol: '₹', decimalDigits: r == r.roundToDouble() ? 0 : 2);
  return f.format(r);
}

String formatDuration(int min) {
  if (min < 60) return '$min min';
  final h = min ~/ 60, m = min % 60;
  return m == 0 ? '$h hr' : '$h hr $m min';
}

class UserProfile {
  final String id;
  final String fullName;
  final String? phone;
  final String? email;
  final String? avatarMediaId;
  const UserProfile(
      {required this.id,
      required this.fullName,
      this.phone,
      this.email,
      this.avatarMediaId});

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
        id: '${j['id']}',
        fullName: '${j['fullName'] ?? ''}',
        phone: j['phone'] as String?,
        email: j['email'] as String?,
        avatarMediaId: j['avatarMediaId'] as String?,
      );

  UserProfile copyWith({String? fullName, String? avatarMediaId}) => UserProfile(
      id: id,
      fullName: fullName ?? this.fullName,
      phone: phone,
      email: email,
      avatarMediaId: avatarMediaId ?? this.avatarMediaId);
}

class AuthResult {
  final String accessToken;
  final String refreshToken;
  final UserProfile user;
  const AuthResult(this.accessToken, this.refreshToken, this.user);

  factory AuthResult.fromJson(Map<String, dynamic> j) => AuthResult(
        '${j['accessToken']}',
        '${j['refreshToken']}',
        UserProfile.fromJson((j['user'] as Map).cast<String, dynamic>()),
      );
}

class SalonSummary {
  final String id;
  final String name;
  final String? city;
  final String? addressLine;
  final double? distanceKm;
  final double rating;
  final int reviewCount;
  final String? logoMediaId;
  final List<String> photoMediaIds;
  final int? minPricePaise;
  final List<String> serviceNames;
  final List<String> categories;

  const SalonSummary({
    required this.id,
    required this.name,
    this.city,
    this.addressLine,
    this.distanceKm,
    this.rating = 0,
    this.reviewCount = 0,
    this.logoMediaId,
    this.photoMediaIds = const [],
    this.minPricePaise,
    this.serviceNames = const [],
    this.categories = const [],
  });

  factory SalonSummary.fromJson(Map<String, dynamic> j) => SalonSummary(
        id: '${j['id']}',
        name: '${j['name']}',
        city: j['city'] as String?,
        addressLine: j['addressLine'] as String?,
        distanceKm: _dbl(j['distanceKm']),
        rating: _dbl(j['ratingAvg'] ?? j['rating']) ?? 0,
        reviewCount: _int(j['ratingCount'] ?? j['reviewCount']),
        logoMediaId: j['logoMediaId'] as String?,
        photoMediaIds: _strs(j['photoMediaIds']),
        minPricePaise: (j['startingPricePaise'] ?? j['minPricePaise']) == null
            ? null
            : _int(j['startingPricePaise'] ?? j['minPricePaise']),
        serviceNames: _strs(j['serviceNames']),
        categories: _strs(j['categories']),
      );
}

class OpeningHours {
  final int weekday; // 0-6
  final String? opens;
  final String? closes;
  final bool isClosed;
  const OpeningHours(this.weekday, this.opens, this.closes, this.isClosed);
  factory OpeningHours.fromJson(Map<String, dynamic> j) => OpeningHours(
      _int(j['weekday']), j['opens'] as String?, j['closes'] as String?, j['isClosed'] == true);
}

class SalonService {
  final String id;
  final String name;
  final String category;
  final String? description;
  final int durationMin;
  final int pricePaise;
  final String audience;
  const SalonService({
    required this.id,
    required this.name,
    required this.category,
    this.description,
    required this.durationMin,
    required this.pricePaise,
    this.audience = 'all',
  });
  factory SalonService.fromJson(Map<String, dynamic> j) => SalonService(
        id: '${j['id']}',
        name: '${j['name']}',
        category: '${j['category'] ?? 'Other'}',
        description: j['description'] as String?,
        durationMin: _int(j['durationMin']),
        pricePaise: _int(j['pricePaise']),
        audience: '${j['audience'] ?? 'all'}',
      );
}

class StaffMember {
  final String id;
  final String displayName;
  final String? photoMediaId;
  final List<String> serviceIds;
  const StaffMember(
      {required this.id,
      required this.displayName,
      this.photoMediaId,
      this.serviceIds = const []});
  factory StaffMember.fromJson(Map<String, dynamic> j) => StaffMember(
        id: '${j['id']}',
        displayName: '${j['displayName']}',
        photoMediaId: j['photoMediaId'] as String?,
        serviceIds: _strs(j['serviceIds']),
      );
}

class SalonDetail {
  final SalonSummary summary;
  final String? description;
  final String? phone;
  final double? lat, lng;
  final List<OpeningHours> hours;
  final List<SalonService> services;
  final List<StaffMember> staff;
  final int cancelCutoffMin;
  const SalonDetail(this.summary,
      {this.cancelCutoffMin = 120,
      this.description,
      this.phone,
      this.lat,
      this.lng,
      this.hours = const [],
      this.services = const [],
      this.staff = const []});

  factory SalonDetail.fromJson(Map<String, dynamic> j) {
    List<T> list<T>(String k, T Function(Map<String, dynamic>) f) =>
        (j[k] is List)
            ? (j[k] as List).map((e) => f((e as Map).cast<String, dynamic>())).toList()
            : <T>[];
    return SalonDetail(
      SalonSummary.fromJson(j),
      description: j['description'] as String?,
      phone: j['phone'] as String?,
      cancelCutoffMin: j['cancelCutoffMin'] == null ? 120 : _int(j['cancelCutoffMin'], 120),
      lat: _dbl(j['lat']),
      lng: _dbl(j['lng']),
      hours: list('hours', OpeningHours.fromJson),
      services: list('services', SalonService.fromJson),
      staff: list('staff', StaffMember.fromJson),
    );
  }

  /// Services that at least one bookable staff member can perform.
  /// Per spec, a staff member with empty serviceIds performs all services.
  List<SalonService> get bookableServices {
    final hasGeneralist = staff.any((m) => m.serviceIds.isEmpty);
    if (hasGeneralist) return services;
    final covered = <String>{};
    for (final m in staff) {
      covered.addAll(m.serviceIds);
    }
    return services.where((s) => covered.contains(s.id)).toList();
  }

  List<String> get categories {
    final s = <String>{};
    for (final e in bookableServices) {
      s.add(e.category);
    }
    return s.toList();
  }
}

class Slot {
  final String staffId;
  final DateTime startsAt;
  final DateTime endsAt;
  const Slot(this.staffId, this.startsAt, this.endsAt);
  factory Slot.fromJson(Map<String, dynamic> j) =>
      Slot('${j['staffId']}', DateTime.parse('${j['startsAt']}'), DateTime.parse('${j['endsAt']}'));
}

class LiveStatus {
  final int queueCount;
  final String? nextFreeSlot;
  final DateTime updatedAt;
  const LiveStatus({required this.queueCount, this.nextFreeSlot, required this.updatedAt});
  factory LiveStatus.fromJson(Map<String, dynamic> j) => LiveStatus(
    queueCount: _int(j['queueCount']),
    nextFreeSlot: j['nextFreeSlot'] as String?,
    updatedAt: DateTime.parse('${j['updatedAt']}'),
  );
}

class BookingItem {
  final String name;
  final int durationMin;
  final int pricePaise;
  const BookingItem(this.name, this.durationMin, this.pricePaise);
  factory BookingItem.fromJson(Map<String, dynamic> j) => BookingItem(
      '${j['name'] ?? j['nameSnapshot']}',
      _int(j['durationMin']),
      _int(j['pricePaise'] ?? j['pricePaiseSnapshot']));
}

enum BookingStatus { held, confirmed, checkedIn, completed, cancelled, noShow, expired }

BookingStatus parseStatus(String s) {
  switch (s) {
    case 'held':
      return BookingStatus.held;
    case 'confirmed':
      return BookingStatus.confirmed;
    case 'checked_in':
      return BookingStatus.checkedIn;
    case 'completed':
      return BookingStatus.completed;
    case 'cancelled':
      return BookingStatus.cancelled;
    case 'no_show':
      return BookingStatus.noShow;
    default:
      return BookingStatus.expired;
  }
}

class Booking {
  final String id;
  final String salonId;
  final String? salonName;
  final String staffId;
  final String? staffName;
  final BookingStatus status;
  final DateTime startsAt;
  final DateTime endsAt;
  final int totalDurationMin;
  final int totalPricePaise;
  final DateTime? holdExpiresAt;
  final String? qrToken;
  final List<BookingItem> items;
  final bool reviewed;
  final int version;
  final DateTime? createdAt;

  /// Salon IANA time zone when the API includes it (not in the current contract).
  final String? timezone;

  const Booking({
    this.createdAt,
    this.timezone,
    required this.id,
    required this.salonId,
    this.salonName,
    required this.staffId,
    this.staffName,
    required this.status,
    required this.startsAt,
    required this.endsAt,
    required this.totalDurationMin,
    required this.totalPricePaise,
    this.holdExpiresAt,
    this.qrToken,
    this.items = const [],
    this.reviewed = false,
    this.version = 0,
  });

  factory Booking.fromJson(Map<String, dynamic> j) => Booking(
        id: '${j['id']}',
        salonId: '${j['salonId']}',
        salonName: j['salonName'] as String?,
        staffId: '${j['staffId']}',
        staffName: j['staffName'] as String?,
        status: parseStatus('${j['status']}'),
        startsAt: DateTime.parse('${j['startsAt']}'),
        endsAt: DateTime.parse('${j['endsAt']}'),
        totalDurationMin: _int(j['totalDurationMin']),
        totalPricePaise: _int(j['totalPricePaise']),
        holdExpiresAt: _dt(j['holdExpiresAt']),
        qrToken: j['qrToken'] as String?,
        items: (j['items'] is List)
            ? (j['items'] as List)
                .map((e) => BookingItem.fromJson((e as Map).cast<String, dynamic>()))
                .toList()
            : const [],
        reviewed: j['hasReview'] == true || j['reviewed'] == true,
        version: _int(j['version']),
        createdAt: _dt(j['createdAt']),
        timezone: j['timezone'] as String?,
      );

  Booking copyWith({BookingStatus? status, String? qrToken, bool? reviewed}) => Booking(
        id: id,
        salonId: salonId,
        salonName: salonName,
        staffId: staffId,
        staffName: staffName,
        status: status ?? this.status,
        startsAt: startsAt,
        endsAt: endsAt,
        totalDurationMin: totalDurationMin,
        totalPricePaise: totalPricePaise,
        holdExpiresAt: holdExpiresAt,
        qrToken: qrToken ?? this.qrToken,
        items: items,
        reviewed: reviewed ?? this.reviewed,
        version: version,
        createdAt: createdAt,
        timezone: timezone,
      );

  bool get isUpcoming =>
      status == BookingStatus.confirmed || status == BookingStatus.checkedIn;

  /// Customer may cancel until `cutoff` before the start (spec: default 2 h).
  bool canCancel(DateTime now, {Duration cutoff = const Duration(hours: 2)}) =>
      status == BookingStatus.confirmed && now.isBefore(startsAt.subtract(cutoff));
}

class Review {
  final String id;
  final int rating;
  final String? comment;
  final String customerName;
  final DateTime createdAt;
  final String? replyText;
  const Review(
      {required this.id,
      required this.rating,
      this.comment,
      required this.customerName,
      required this.createdAt,
      this.replyText});
  factory Review.fromJson(Map<String, dynamic> j) => Review(
        id: '${j['id']}',
        rating: _int(j['rating']),
        comment: j['comment'] as String?,
        customerName: '${j['customerName'] ?? 'Customer'}',
        createdAt: _dt(j['createdAt']) ?? DateTime.now(),
        replyText: j['replyText'] as String?,
      );
}

class Paged<T> {
  final List<T> items;
  final String? nextCursor;
  const Paged(this.items, this.nextCursor);
}

class Hairstyle {
  final String id;
  final String name;
  final String audience; // men|women|unisex
  final List<String> faceShapes;
  final String length;
  final String description;
  final List<String> tags;
  final String maintenance;
  final String? imageMediaId;
  final List<String> serviceNames;

  /// Bookable service templates this style maps to (API: serviceTemplateIds).
  final List<String> serviceTemplateIds;

  const Hairstyle({
    required this.id,
    required this.name,
    required this.audience,
    required this.faceShapes,
    required this.length,
    required this.description,
    this.tags = const [],
    this.maintenance = 'medium',
    this.imageMediaId,
    this.serviceNames = const [],
    this.serviceTemplateIds = const [],
  });

  factory Hairstyle.fromJson(Map<String, dynamic> j) {
    var names = _strs(j['serviceNames']);
    if (names.isEmpty && j['services'] is List) {
      names = (j['services'] as List)
          .whereType<Map>()
          .map((e) => '${e['name']}')
          .toList();
    }
    return Hairstyle(
      id: '${j['id']}',
      name: '${j['name']}',
      audience: '${j['audience']}',
      faceShapes: _strs(j['faceShapes']),
      length: '${j['length'] ?? 'medium'}',
      description: '${j['description'] ?? ''}',
      tags: _strs(j['tags']),
      maintenance: '${j['maintenance'] ?? 'medium'}',
      imageMediaId: j['imageMediaId'] as String?,
      serviceNames: names,
      serviceTemplateIds: _strs(j['serviceTemplateIds']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'audience': audience,
        'faceShapes': faceShapes,
        'length': length,
        'description': description,
        'tags': tags,
        'maintenance': maintenance,
        'imageMediaId': imageMediaId,
        'serviceNames': serviceNames,
        'serviceTemplateIds': serviceTemplateIds,
      };
}
