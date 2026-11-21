// Plain data models parsed from the §6 API contract (camelCase JSON).

String? _s(Map m, String k) => m[k] == null ? null : '${m[k]}';
int _i(Map m, String k, [int d = 0]) {
  final v = m[k];
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? d;
  return d;
}

bool _b(Map m, String k, [bool d = false]) => m[k] is bool ? m[k] as bool : d;
DateTime _dt(Map m, String k) => DateTime.tryParse('${m[k]}')?.toUtc() ?? DateTime.now().toUtc();
List<T> _list<T>(dynamic v, T Function(Map) f) =>
    v is List ? v.whereType<Map>().map(f).toList() : <T>[];
List<String> _strs(dynamic v) => v is List ? v.map((e) => '$e').toList() : <String>[];

class Page<T> {
  Page(this.items, this.nextCursor);
  final List<T> items;
  final String? nextCursor;
}

class AppUser {
  AppUser({required this.id, required this.fullName, this.phone, this.email, this.mustChangePassword = false});
  final String id;
  final String fullName;
  final String? phone;
  final String? email;

  /// True for accounts created with a temporary password (openapi User.mustChangePassword).
  final bool mustChangePassword;
  factory AppUser.fromJson(Map j) => AppUser(
      id: _s(j, 'id') ?? '',
      fullName: _s(j, 'fullName') ?? '',
      phone: _s(j, 'phone') ?? _s(j, 'phoneE164'),
      email: _s(j, 'email'),
      mustChangePassword: _b(j, 'mustChangePassword'));
}

class Membership {
  Membership({
    required this.salonId,
    required this.salonName,
    required this.roleName,
    required this.permissions,
    this.staffId,
    this.planCode,
    this.subscriptionStatus,
    this.readOnly = false,
  });
  final String? staffId, planCode, subscriptionStatus;

  /// Server-computed read-only flag (openapi Membership.readOnly).
  final bool readOnly;
  final String salonId;
  final String salonName;
  final String roleName;
  final List<String> permissions;
  factory Membership.fromJson(Map j) => Membership(
        salonId: _s(j, 'salonId') ?? '',
        salonName: _s(j, 'salonName') ?? '',
        roleName: _s(j, 'roleName') ?? '',
        permissions: _strs(j['permissions']),
        staffId: _s(j, 'staffId'),
        planCode: _s(j, 'planCode'),
        subscriptionStatus: _s(j, 'subscriptionStatus'),
        readOnly: _b(j, 'readOnly'),
      );
}

class AuthResult {
  AuthResult({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
    required this.memberships,
  });
  final String accessToken;
  final String refreshToken;
  final AppUser user;
  final List<Membership> memberships;
  factory AuthResult.fromJson(Map j) => AuthResult(
        accessToken: _s(j, 'accessToken') ?? '',
        refreshToken: _s(j, 'refreshToken') ?? '',
        user: AppUser.fromJson((j['user'] as Map?) ?? {}),
        memberships: _list(j['memberships'], Membership.fromJson),
      );
}

class SalonProfile {
  SalonProfile({
    required this.id,
    required this.name,
    this.description,
    this.phone,
    this.addressLine,
    this.city,
    this.state,
    this.pincode,
    this.logoMediaId,
    this.brandColor,
    this.billFooter,
    this.status = 'approved',
    this.billPrefix,
  });
  final String id, name;
  final String? description, phone, addressLine, city, state, pincode, logoMediaId, brandColor, billFooter, billPrefix;
  final String status;
  factory SalonProfile.fromJson(Map j) => SalonProfile(
        id: _s(j, 'id') ?? '',
        name: _s(j, 'name') ?? '',
        description: _s(j, 'description'),
        phone: _s(j, 'phone'),
        addressLine: _s(j, 'addressLine'),
        city: _s(j, 'city'),
        state: _s(j, 'state'),
        pincode: _s(j, 'pincode'),
        logoMediaId: _s(j, 'logoMediaId'),
        brandColor: _s(j, 'brandColor'),
        billFooter: _s(j, 'billFooter'),
        status: _s(j, 'status') ?? 'approved',
      );
  String get addressText =>
      [addressLine, city, state, pincode].where((e) => e != null && e.isNotEmpty).join(', ');
}

class HoursRow {
  HoursRow({required this.weekday, required this.opens, required this.closes, required this.isClosed});
  final int weekday; // 0..6
  final String opens, closes; // HH:mm
  final bool isClosed;
  HoursRow copyWith({String? opens, String? closes, bool? isClosed}) => HoursRow(
      weekday: weekday,
      opens: opens ?? this.opens,
      closes: closes ?? this.closes,
      isClosed: isClosed ?? this.isClosed);
  factory HoursRow.fromJson(Map j) {
    String t(String k, String d) {
      final v = _s(j, k) ?? d;
      return v.length >= 5 ? v.substring(0, 5) : v;
    }

    return HoursRow(
        weekday: _i(j, 'weekday'), opens: t('opens', '10:00'), closes: t('closes', '20:00'), isClosed: _b(j, 'isClosed'));
  }
  Map<String, dynamic> toJson() =>
      {'weekday': weekday, 'opens': opens, 'closes': closes, 'isClosed': isClosed};
}

class Closure {
  Closure({required this.id, required this.date, this.reason});
  final String id, date; // date YYYY-MM-DD
  final String? reason;
  factory Closure.fromJson(Map j) =>
      Closure(id: _s(j, 'id') ?? _s(j, 'date') ?? '', date: _s(j, 'date') ?? '', reason: _s(j, 'reason'));
}

class Limits {
  Limits({this.maxStaff, this.maxBranches = 1, this.customRoles = false, this.analyticsLevel = 'basic', this.csvExport = false});
  final int? maxStaff; // null = unlimited
  final int maxBranches;
  final bool customRoles;
  final String analyticsLevel;
  final bool csvExport;
  factory Limits.fromJson(Map j) => Limits(
        maxStaff: j['maxStaff'] == null ? null : _i(j, 'maxStaff'),
        maxBranches: _i(j, 'maxBranches', 1),
        customRoles: _b(j, 'customRoles'),
        analyticsLevel: _s(j, 'analyticsLevel') ?? 'basic',
        csvExport: _b(j, 'csvExport'),
      );
}

/// Subscription + entitlements for the salon. Status per spec §4.
class Subscription {
  Subscription({
    required this.planCode,
    required this.status,
    this.trialEndsAt,
    this.currentPeriodEnd,
    Limits? limits,
    this.staffUsed = 0,
    this.readOnlyFlag = false,
  }) : limits = limits ?? Limits();

  /// Fallback for non-owners (GET /subscription is owner-only): built from the
  /// login membership. Limits are unknown, so only coarse plan hints are used.
  factory Subscription.fromMembership(Membership m) => Subscription(
        planCode: m.planCode ?? 'starter',
        status: m.subscriptionStatus ?? 'active',
        readOnlyFlag: m.readOnly,
        limits: Limits(customRoles: m.planCode == 'pro', analyticsLevel: m.planCode == 'pro' ? 'full' : 'basic'),
      );
  final String planCode;
  final String status; // trialing|active|past_due|halted|cancelled|expired
  final DateTime? trialEndsAt, currentPeriodEnd;
  final Limits limits;
  final int staffUsed;
  final bool readOnlyFlag;

  bool get isReadOnly => readOnlyFlag || const {'halted', 'expired', 'cancelled'}.contains(status);
  bool get isPastDue => status == 'past_due';
  bool get isTrial => status == 'trialing';

  int? trialDaysLeft([DateTime? now]) {
    if (!isTrial || trialEndsAt == null) return null;
    final d = trialEndsAt!.difference((now ?? DateTime.now()).toUtc());
    return d.isNegative ? 0 : (d.inHours / 24).ceil();
  }

  factory Subscription.fromJson(Map j) {
    final plan = j['plan'];
    final usage = j['usage'];
    return Subscription(
      planCode: plan is Map ? (_s(plan, 'code') ?? 'starter') : (_s(j, 'planCode') ?? 'starter'),
      status: _s(j, 'status') ?? 'active',
      trialEndsAt: j['trialEndsAt'] == null ? null : _dt(j, 'trialEndsAt'),
      currentPeriodEnd: j['currentPeriodEnd'] == null ? null : _dt(j, 'currentPeriodEnd'),
      limits: Limits.fromJson((j['limits'] as Map?) ?? (plan is Map ? plan : {})),
      staffUsed: usage is Map ? _i(usage, 'staff') : 0,
    );
  }
}

class ServiceTemplate {
  ServiceTemplate({
    required this.id,
    required this.category,
    required this.name,
    required this.audience,
    required this.defaultDurationMin,
    required this.suggestedPricePaise,
  });
  final String id, category, name, audience;
  final int defaultDurationMin, suggestedPricePaise;
  factory ServiceTemplate.fromJson(Map j) => ServiceTemplate(
        id: _s(j, 'id') ?? '',
        category: _s(j, 'category') ?? '',
        name: _s(j, 'name') ?? '',
        audience: _s(j, 'audience') ?? 'all',
        defaultDurationMin: _i(j, 'defaultDurationMin', 30),
        suggestedPricePaise: _i(j, 'suggestedPricePaise'),
      );
}

class SalonService {
  SalonService({
    required this.id,
    this.templateId,
    required this.category,
    required this.name,
    this.description,
    this.audience = 'all',
    required this.durationMin,
    this.bufferMin = 0,
    required this.pricePaise,
    this.isActive = true,
  });
  final String id, category, name, audience;
  final String? templateId, description;
  final int durationMin, bufferMin, pricePaise;
  final bool isActive;
  factory SalonService.fromJson(Map j) => SalonService(
        id: _s(j, 'id') ?? '',
        templateId: _s(j, 'templateId'),
        category: _s(j, 'category') ?? 'General',
        name: _s(j, 'name') ?? '',
        description: _s(j, 'description'),
        audience: _s(j, 'audience') ?? 'all',
        durationMin: _i(j, 'durationMin', 30),
        bufferMin: _i(j, 'bufferMin'),
        pricePaise: _i(j, 'pricePaise'),
        isActive: _b(j, 'isActive', true),
      );
}

class StaffMember {
  StaffMember({
    required this.id,
    this.userId,
    required this.displayName,
    this.roleId,
    this.roleName = '',
    this.photoMediaId,
    this.isActive = true,
    this.isBookable = true,
    this.serviceIds = const [],
    this.phone,
    this.email,
  });
  final String id, displayName, roleName;
  final String? userId, roleId, photoMediaId, phone, email;
  final bool isActive, isBookable;
  final List<String> serviceIds;
  factory StaffMember.fromJson(Map j) => StaffMember(
        id: _s(j, 'id') ?? '',
        userId: _s(j, 'userId'),
        displayName: _s(j, 'displayName') ?? _s(j, 'fullName') ?? '',
        roleId: _s(j, 'roleId'),
        roleName: _s(j, 'roleName') ?? '',
        photoMediaId: _s(j, 'photoMediaId'),
        isActive: _b(j, 'isActive', true),
        isBookable: _b(j, 'isBookable', true),
        serviceIds: _strs(j['serviceIds']),
        phone: _s(j, 'phone'),
        email: _s(j, 'email'),
      );
}

class SalonRole {
  SalonRole({required this.id, required this.name, required this.isSystem, required this.permissions});
  final String id, name;
  final bool isSystem;
  final List<String> permissions;
  factory SalonRole.fromJson(Map j) => SalonRole(
        id: _s(j, 'id') ?? '',
        name: _s(j, 'name') ?? '',
        isSystem: _b(j, 'isSystem'),
        permissions: _strs(j['permissions']),
      );
}

class BookingItem {
  BookingItem({required this.name, required this.durationMin, required this.pricePaise, this.serviceId});
  final String name;
  final String? serviceId;
  final int durationMin, pricePaise;
  factory BookingItem.fromJson(Map j) => BookingItem(
        serviceId: _s(j, 'serviceId'),
        name: _s(j, 'nameSnapshot') ?? _s(j, 'name') ?? '',
        durationMin: _i(j, 'durationMin'),
        pricePaise: _i(j, 'pricePaiseSnapshot') != 0 ? _i(j, 'pricePaiseSnapshot') : _i(j, 'pricePaise'),
      );
}

class Booking {
  Booking({
    required this.id,
    required this.customerName,
    this.customerPhone,
    required this.staffId,
    this.staffName,
    this.source = 'app',
    required this.status,
    required this.startsAt,
    required this.endsAt,
    required this.totalDurationMin,
    required this.totalPricePaise,
    this.version = 0,
    this.items = const [],
    this.cancelledReason,
  });
  final String id, customerName, staffId, source, status;
  final String? customerPhone, staffName, cancelledReason;
  final DateTime startsAt, endsAt;
  final int totalDurationMin, totalPricePaise, version;
  final List<BookingItem> items;

  bool get isActive => const {'confirmed', 'checked_in', 'held'}.contains(status);
  bool get canCheckIn => status == 'confirmed';
  bool get canComplete => status == 'checked_in' || status == 'confirmed';
  bool get isCompleted => status == 'completed';
  String get serviceSummary => items.map((e) => e.name).join(', ');

  factory Booking.fromJson(Map j) => Booking(
        id: _s(j, 'id') ?? '',
        customerName: _s(j, 'customerName') ?? 'Customer',
        customerPhone: _s(j, 'customerPhone'),
        staffId: _s(j, 'staffId') ?? '',
        staffName: _s(j, 'staffName'),
        source: _s(j, 'source') ?? 'app',
        status: _s(j, 'status') ?? 'confirmed',
        startsAt: _dt(j, 'startsAt'),
        endsAt: _dt(j, 'endsAt'),
        totalDurationMin: _i(j, 'totalDurationMin'),
        totalPricePaise: _i(j, 'totalPricePaise'),
        version: _i(j, 'version'),
        items: _list(j['items'], BookingItem.fromJson),
        cancelledReason: _s(j, 'cancelledReason'),
      );
}

class Slot {
  Slot({required this.staffId, required this.startsAt, required this.endsAt});
  final String staffId;
  final DateTime startsAt, endsAt;
  factory Slot.fromJson(Map j) =>
      Slot(staffId: _s(j, 'staffId') ?? '', startsAt: _dt(j, 'startsAt'), endsAt: _dt(j, 'endsAt'));
}

class InvoiceItem {
  InvoiceItem({this.serviceId, required this.name, required this.qty, required this.unitPricePaise});
  final String? serviceId;
  final String name;
  final int qty, unitPricePaise;
  int get totalPaise => qty * unitPricePaise;
  factory InvoiceItem.fromJson(Map j) => InvoiceItem(
      serviceId: _s(j, 'serviceId'), name: _s(j, 'name') ?? '', qty: _i(j, 'qty', 1), unitPricePaise: _i(j, 'unitPricePaise'));
  Map<String, dynamic> toJson() =>
      {if (serviceId != null) 'serviceId': serviceId, 'name': name, 'qty': qty, 'unitPricePaise': unitPricePaise};
}

class InvoicePayment {
  InvoicePayment({required this.methodCode, required this.amountPaise, this.reference});
  final String methodCode;
  final int amountPaise;
  final String? reference;
  factory InvoicePayment.fromJson(Map j) => InvoicePayment(
      methodCode: _s(j, 'methodCode') ?? '', amountPaise: _i(j, 'amountPaise'), reference: _s(j, 'reference'));
  Map<String, dynamic> toJson() =>
      {'methodCode': methodCode, 'amountPaise': amountPaise, if (reference != null && reference!.isNotEmpty) 'reference': reference};
}

class Invoice {
  Invoice({
    required this.id,
    required this.invoiceNo,
    this.bookingId,
    required this.customerName,
    this.customerPhone,
    required this.subtotalPaise,
    required this.discountPaise,
    this.taxPaise = 0,
    required this.totalPaise,
    required this.status,
    this.voidedReason,
    required this.createdAt,
    this.items = const [],
    this.payments = const [],
  });
  final String id, invoiceNo, customerName, status;
  final String? bookingId, customerPhone, voidedReason;
  final int subtotalPaise, discountPaise, taxPaise, totalPaise;
  final DateTime createdAt;
  final List<InvoiceItem> items;
  final List<InvoicePayment> payments;
  bool get isVoid => status == 'void';
  factory Invoice.fromJson(Map j) => Invoice(
        id: _s(j, 'id') ?? '',
        invoiceNo: _s(j, 'invoiceNo') ?? '',
        bookingId: _s(j, 'bookingId'),
        customerName: _s(j, 'customerName') ?? '',
        customerPhone: _s(j, 'customerPhone'),
        subtotalPaise: _i(j, 'subtotalPaise'),
        discountPaise: _i(j, 'discountPaise'),
        taxPaise: _i(j, 'taxPaise'),
        totalPaise: _i(j, 'totalPaise'),
        status: _s(j, 'status') ?? 'paid',
        voidedReason: _s(j, 'voidedReason'),
        createdAt: _dt(j, 'createdAt'),
        items: _list(j['items'], InvoiceItem.fromJson),
        payments: _list(j['payments'], InvoicePayment.fromJson),
      );
}

class PaymentMethod {
  PaymentMethod({required this.code, required this.label, required this.isEnabled, this.upiId});
  final String code, label;
  final bool isEnabled;
  final String? upiId;
  PaymentMethod copyWith({bool? isEnabled, String? upiId, String? label}) => PaymentMethod(
      code: code, label: label ?? this.label, isEnabled: isEnabled ?? this.isEnabled, upiId: upiId ?? this.upiId);
  factory PaymentMethod.fromJson(Map j) => PaymentMethod(
      code: _s(j, 'code') ?? '', label: _s(j, 'label') ?? _s(j, 'code') ?? '', isEnabled: _b(j, 'isEnabled'), upiId: _s(j, 'upiId'));
  Map<String, dynamic> toJson() =>
      {'code': code, 'label': label, 'isEnabled': isEnabled, 'upiId': upiId};
}

class Review {
  Review({
    required this.id,
    required this.rating,
    this.comment,
    this.customerName,
    required this.status,
    this.replyText,
    this.replyAt,
    required this.createdAt,
  });
  final String id, status;
  final int rating;
  final String? comment, customerName, replyText;
  final DateTime? replyAt;
  final DateTime createdAt;
  factory Review.fromJson(Map j) => Review(
        id: _s(j, 'id') ?? '',
        rating: _i(j, 'rating', 5),
        comment: _s(j, 'comment'),
        customerName: _s(j, 'customerName'),
        status: _s(j, 'status') ?? 'visible',
        replyText: _s(j, 'replyText'),
        replyAt: j['replyAt'] == null ? null : _dt(j, 'replyAt'),
        createdAt: _dt(j, 'createdAt'),
      );
}

class Customer {
  Customer({
    required this.id,
    required this.name,
    this.phone,
    this.email,
    this.bookingCount = 0,
    this.lastVisit,
    this.totalSpentPaise = 0,
  });
  final String id, name;
  final String? phone, email;
  final int bookingCount, totalSpentPaise;
  final DateTime? lastVisit;
  factory Customer.fromJson(Map j) => Customer(
        id: _s(j, 'id') ?? '',
        name: _s(j, 'name') ?? _s(j, 'customerName') ?? '',
        phone: _s(j, 'phone') ?? _s(j, 'customerPhone'),
        email: _s(j, 'email'),
        bookingCount: _i(j, 'bookingCount'),
        lastVisit: j['lastVisit'] == null ? null : _dt(j, 'lastVisit'),
        totalSpentPaise: _i(j, 'totalSpentPaise'),
      );
}

class DayPoint {
  DayPoint(this.date, this.bookings, this.revenuePaise);
  final String date;
  final int bookings, revenuePaise;
}

class AnalyticsSummary {
  AnalyticsSummary({
    required this.bookings,
    required this.completed,
    required this.noShows,
    required this.revenuePaise,
    this.daily = const [],
  });
  final int bookings, completed, noShows, revenuePaise;
  final List<DayPoint> daily;
  factory AnalyticsSummary.fromJson(Map j) => AnalyticsSummary(
        bookings: _i(j, 'bookings'),
        completed: _i(j, 'completed'),
        noShows: _i(j, 'noShows'),
        revenuePaise: _i(j, 'revenuePaise'),
        daily: _list(j['daily'] ?? j['dailySeries'],
            (m) => DayPoint(_s(m, 'date') ?? '', _i(m, 'bookings'), _i(m, 'revenuePaise'))),
      );
}
