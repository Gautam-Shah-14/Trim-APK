import '../core/errors.dart';
import '../core/format.dart';
import '../core/permissions.dart';
import 'models.dart';
import 'repository.dart';

/// In-memory fixtures so every screen runs without a backend.
///
/// Login identifiers pick a scenario (password: anything >= 8 chars):
///  * `owner`      owner of one salon, trial
///  * `multi`      owner of two salons (shows the salon switcher)
///  * `stylist`    stylist role (booking.view, checkin.scan, services.view)
///  * `reception`  receptionist
///  * `expired`    owner, subscription expired (read-only mode)
///  * `pastdue`    owner, past_due banner
///  * `starter`    owner, starter plan (staff limit 3 reached, no custom roles)
class MockRepository implements TrimRepository {
  MockRepository({this.latency = Duration.zero, this._now}) {
    _seed();
  }

  final Duration latency;
  final DateTime? _now;
  DateTime get now => _now ?? DateTime.now();

  /// Fixed QR token the scanner screen accepts in mock mode. Payload {"b":"bk-1","s":"salon-1"}.
  static const demoQr = 'eyJiIjoiYmstMSIsInMiOiJzYWxvbi0xIn0.c2ln';
  static const alreadyQr = 'eyJiIjoiYmstMiIsInMiOiJzYWxvbi0xIn0.c2ln';
  static const outOfWindowQr = 'eyJiIjoiYmstOSIsInMiOiJzYWxvbi0xIn0.c2ln';

  String _scenario = 'owner';
  bool _signedIn = false;
  int _seq = 100;
  final Map<String, Booking> _bookings = {};
  final Map<String, List<Invoice>> _invoices = {};
  final Map<String, Invoice> _idemInvoice = {};
  late List<SalonService> _services;
  late List<StaffMember> _staff;
  late List<SalonRole> _roles;
  late List<PaymentMethod> _methods;
  late List<Review> _reviews;
  late SalonProfile _salon;
  late List<HoursRow> _hours;
  final List<Closure> _closures = [];

  static const _ownerPerms = Perm.all;
  static const _recPerms = [
    Perm.bookingView, Perm.bookingCreate, Perm.bookingUpdate, Perm.bookingCancel, Perm.checkinScan,
    Perm.billingView, Perm.billingCreate, Perm.servicesView, Perm.customersView,
  ];
  static const _stylistPerms = [Perm.bookingView, Perm.checkinScan, Perm.servicesView];

  Future<T> _t<T>(T v) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    return v;
  }

  void _seed() {
    _salon = SalonProfile(
        id: 'salon-1',
        name: 'Glow Studio',
        description: 'Unisex salon in Indiranagar',
        phone: '+919800000001',
        addressLine: '12, 100 Feet Rd',
        city: 'Bengaluru',
        state: 'Karnataka',
        pincode: '560038',
        billFooter: 'Thank you! Visit again.');
    _hours = List.generate(
        7, (i) => HoursRow(weekday: i, opens: '10:00', closes: '20:00', isClosed: i == 0));
    _services = [
      SalonService(id: 'sv-1', category: 'Hair', name: 'Haircut', durationMin: 30, pricePaise: 35000),
      SalonService(id: 'sv-2', category: 'Hair', name: 'Hair spa', durationMin: 60, pricePaise: 90000),
      SalonService(id: 'sv-3', category: 'Beard & shave', name: 'Beard trim', durationMin: 15, pricePaise: 15000),
      SalonService(id: 'sv-4', category: 'Skin', name: 'Facial', durationMin: 45, pricePaise: 120000),
      SalonService(id: 'sv-5', category: 'Skin', name: 'Threading', durationMin: 10, pricePaise: 5000, isActive: false),
    ];
    _roles = [
      SalonRole(id: 'r-owner', name: 'owner', isSystem: true, permissions: List.of(Perm.all)),
      SalonRole(id: 'r-manager', name: 'manager', isSystem: true, permissions: Perm.all.where((p) => p != Perm.rolesManage).toList()),
      SalonRole(id: 'r-rec', name: 'receptionist', isSystem: true, permissions: List.of(_recPerms)),
      SalonRole(id: 'r-sty', name: 'stylist', isSystem: true, permissions: List.of(_stylistPerms)),
    ];
    _staff = [
      StaffMember(id: 'st-1', displayName: 'Aarav Mehta', roleId: 'r-owner', roleName: 'owner', serviceIds: ['sv-1', 'sv-3']),
      StaffMember(id: 'st-2', displayName: 'Meera Nair', roleId: 'r-sty', roleName: 'stylist', serviceIds: ['sv-1', 'sv-2', 'sv-4']),
      StaffMember(id: 'st-3', displayName: 'Rohan Das', roleId: 'r-sty', roleName: 'stylist', serviceIds: ['sv-1', 'sv-3'], isActive: false),
    ];
    _methods = [
      PaymentMethod(code: 'cash', label: 'Cash', isEnabled: true),
      PaymentMethod(code: 'card', label: 'Card', isEnabled: true),
      PaymentMethod(code: 'upi', label: 'UPI', isEnabled: true, upiId: 'glow@upi'),
      PaymentMethod(code: 'wallet', label: 'Wallet', isEnabled: false),
      PaymentMethod(code: 'bank_transfer', label: 'Bank transfer', isEnabled: false),
      PaymentMethod(code: 'other', label: 'Other', isEnabled: false),
    ];
    _reviews = [
      Review(id: 'rv-1', rating: 5, comment: 'Lovely haircut, quick service.', customerName: 'Priya', status: 'visible', createdAt: now.subtract(const Duration(days: 1)).toUtc()),
      Review(id: 'rv-2', rating: 3, comment: 'Waited 20 minutes.', customerName: 'Karan', status: 'visible', replyText: 'Sorry about that, we are adding a stylist.', replyAt: now.toUtc(), createdAt: now.subtract(const Duration(days: 3)).toUtc()),
    ];
    final today = DateTime(now.year, now.month, now.day);
    DateTime at(int h, [int m = 0]) => today.add(Duration(hours: h, minutes: m)).toUtc();
    Booking b(String id, String name, String staff, String sn, String status, DateTime s, int dur, int price, List<BookingItem> items, {String source = 'app'}) =>
        Booking(id: id, customerName: name, customerPhone: '+9198000000${id.length}', staffId: staff, staffName: sn, status: status, source: source, startsAt: s, endsAt: s.add(Duration(minutes: dur)), totalDurationMin: dur, totalPricePaise: price, items: items);
    for (final bk in [
      b('bk-1', 'Priya Sharma', 'st-2', 'Meera Nair', 'confirmed', at(11), 75, 210000, [BookingItem(serviceId: 'sv-1', name: 'Haircut', durationMin: 30, pricePaise: 35000), BookingItem(serviceId: 'sv-4', name: 'Facial', durationMin: 45, pricePaise: 120000)]),
      b('bk-2', 'Karan Patel', 'st-1', 'Aarav Mehta', 'checked_in', at(10), 30, 35000, [BookingItem(serviceId: 'sv-1', name: 'Haircut', durationMin: 30, pricePaise: 35000)]),
      b('bk-3', 'Walk-in Sam', 'st-1', 'Aarav Mehta', 'confirmed', at(15), 15, 15000, [BookingItem(serviceId: 'sv-3', name: 'Beard trim', durationMin: 15, pricePaise: 15000)], source: 'walk_in'),
      b('bk-4', 'Neha Roy', 'st-2', 'Meera Nair', 'completed', at(9), 60, 90000, [BookingItem(serviceId: 'sv-2', name: 'Hair spa', durationMin: 60, pricePaise: 90000)]),
      b('bk-9', 'Late Lata', 'st-2', 'Meera Nair', 'confirmed', at(18), 30, 35000, [BookingItem(serviceId: 'sv-1', name: 'Haircut', durationMin: 30, pricePaise: 35000)]),
    ]) {
      _bookings[bk.id] = bk;
    }
  }

  // ---- auth ----
  @override
  Future<AuthResult> login(String identifier, String password, {String? deviceLabel}) async {
    if (password.length < 8) {
      throw ApiException(status: 401, code: 'UNAUTHENTICATED', message: 'Invalid credentials');
    }
    _scenario = identifier.toLowerCase();
    _signedIn = true;
    return _t(AuthResult(accessToken: 'mock-access', refreshToken: 'mock-refresh', user: _user, memberships: _memberships));
  }

  AppUser get _user => AppUser(id: 'u-1', fullName: 'Aarav Mehta', phone: '+919800000001');

  List<Membership> get _memberships {
    List<String> perms;
    String role;
    if (_scenario.contains('stylist')) {
      perms = _stylistPerms;
      role = 'stylist';
    } else if (_scenario.contains('rec')) {
      perms = _recPerms;
      role = 'receptionist';
    } else {
      perms = _ownerPerms;
      role = 'owner';
    }
    final l = [Membership(salonId: 'salon-1', salonName: 'Glow Studio', roleName: role, permissions: perms)];
    if (_scenario.contains('multi')) {
      l.add(Membership(salonId: 'salon-2', salonName: 'Trim & Tone (Koramangala)', roleName: 'manager', permissions: Perm.all.where((p) => p != Perm.rolesManage).toList()));
    }
    return l;
  }

  @override
  Future<void> logout() async {
    _signedIn = false;
  }

  @override
  Future<void> changePassword(String current, String next) async {
    if (current.length < 8) {
      throw ApiException(status: 422, code: 'VALIDATION_FAILED', message: 'Current password is wrong', details: [
        {'field': 'currentPassword', 'issue': 'incorrect'}
      ]);
    }
  }

  @override
  Future<void> deleteAccount() async {
    await Future.delayed(const Duration(milliseconds: 300));
    _signedIn = false;
  }

  @override
  Future<SessionInfo?> restoreSession() async => _signedIn ? SessionInfo(_user, _memberships) : null;

  @override
  Future<SessionInfo?> restoreCachedSession() async => _signedIn ? SessionInfo(_user, _memberships) : null;

  // ---- salon ----
  @override
  Future<SalonProfile> getSalon(String salonId) => _t(_salon);

  @override
  Future<SalonProfile> updateSalon(String salonId, Map<String, dynamic> p) async {
    _guard();
    _salon = SalonProfile(
        id: _salon.id,
        name: (p['name'] ?? _salon.name) as String,
        description: (p['description'] ?? _salon.description) as String?,
        phone: (p['phone'] ?? _salon.phone) as String?,
        addressLine: (p['addressLine'] ?? _salon.addressLine) as String?,
        city: (p['city'] ?? _salon.city) as String?,
        state: (p['state'] ?? _salon.state) as String?,
        pincode: (p['pincode'] ?? _salon.pincode) as String?,
        logoMediaId: (p['logoMediaId'] ?? _salon.logoMediaId) as String?,
        brandColor: _salon.brandColor,
        billFooter: (p['billFooter'] ?? _salon.billFooter) as String?);
    return _t(_salon);
  }

  @override
  Future<List<HoursRow>> getHours(String salonId) => _t(List.of(_hours));
  @override
  Future<void> putHours(String salonId, List<HoursRow> rows) async {
    _guard();
    _hours = rows;
  }

  @override
  Future<List<Closure>> getClosures(String salonId) => _t(List.of(_closures));
  @override
  Future<Closure> addClosure(String salonId, String date, String? reason) async {
    _guard();
    final c = Closure(id: 'cl-${_seq++}', date: date, reason: reason);
    _closures.add(c);
    return c;
  }

  @override
  Future<void> deleteClosure(String salonId, String closureId) async {
    _closures.removeWhere((c) => c.id == closureId);
  }

  bool get _readOnly => _scenario.contains('expired');

  void _guard() {
    if (_readOnly) {
      throw ApiException(status: 403, code: 'SUBSCRIPTION_INACTIVE', message: 'Subscription inactive');
    }
  }

  @override
  Future<Subscription> subscription(String salonId) async {
    if (_scenario.contains('expired')) {
      return _t(Subscription(planCode: 'pro', status: 'expired', limits: Limits(customRoles: true, analyticsLevel: 'full')));
    }
    if (_scenario.contains('pastdue')) {
      return _t(Subscription(planCode: 'starter', status: 'past_due', currentPeriodEnd: now.add(const Duration(days: 3)).toUtc(), limits: Limits(maxStaff: 3), staffUsed: 2));
    }
    if (_scenario.contains('starter')) {
      return _t(Subscription(planCode: 'starter', status: 'active', currentPeriodEnd: now.add(const Duration(days: 20)).toUtc(), limits: Limits(maxStaff: 3), staffUsed: 3));
    }
    return _t(Subscription(planCode: 'pro', status: 'trialing', trialEndsAt: now.add(const Duration(days: 9)).toUtc(), limits: Limits(customRoles: true, analyticsLevel: 'full', csvExport: true), staffUsed: 3));
  }

  // ---- media ----
  @override
  Future<String> uploadImage({required String kind, required String mime, required List<int> bytes, String? salonId}) async {
    if (bytes.length > 200 * 1024) {
      throw ApiException(status: 422, code: 'VALIDATION_FAILED', message: 'Image too large');
    }
    return 'media-${_seq++}';
  }

  @override
  String? mediaUrl(String? mediaId) => null; // no images offline
  @override
  Future<List<int>?> mediaBytes(String? mediaId) async => null;

  // ---- services ----
  @override
  Future<List<ServiceTemplate>> serviceTemplates() => _t([
        ServiceTemplate(id: 'tp-1', category: 'Hair', name: 'Haircut', audience: 'all', defaultDurationMin: 30, suggestedPricePaise: 40000),
        ServiceTemplate(id: 'tp-2', category: 'Hair', name: 'Keratin / smoothening', audience: 'all', defaultDurationMin: 120, suggestedPricePaise: 450000),
        ServiceTemplate(id: 'tp-3', category: 'Nails', name: 'Manicure', audience: 'women', defaultDurationMin: 40, suggestedPricePaise: 60000),
        ServiceTemplate(id: 'tp-4', category: 'Beard & shave', name: 'Clean shave', audience: 'men', defaultDurationMin: 20, suggestedPricePaise: 20000),
        ServiceTemplate(id: 'tp-5', category: 'Spa', name: 'Head massage', audience: 'all', defaultDurationMin: 20, suggestedPricePaise: 25000),
      ]);

  @override
  Future<List<SalonService>> services(String salonId) => _t(List.of(_services));

  @override
  Future<SalonService> createService(String salonId, Map<String, dynamic> body) async {
    _guard();
    final s = SalonService(
        id: 'sv-${_seq++}',
        templateId: body['templateId'] as String?,
        category: (body['category'] ?? 'General') as String,
        name: body['name'] as String,
        description: body['description'] as String?,
        durationMin: body['durationMin'] as int,
        bufferMin: (body['bufferMin'] ?? 0) as int,
        pricePaise: body['pricePaise'] as int);
    _services.add(s);
    return s;
  }

  @override
  Future<SalonService> updateService(String salonId, String serviceId, Map<String, dynamic> p) async {
    _guard();
    final i = _services.indexWhere((s) => s.id == serviceId);
    final o = _services[i];
    final n = SalonService(
        id: o.id,
        templateId: o.templateId,
        category: (p['category'] ?? o.category) as String,
        name: (p['name'] ?? o.name) as String,
        description: o.description,
        audience: o.audience,
        durationMin: (p['durationMin'] ?? o.durationMin) as int,
        bufferMin: (p['bufferMin'] ?? o.bufferMin) as int,
        pricePaise: (p['pricePaise'] ?? o.pricePaise) as int,
        isActive: (p['isActive'] ?? o.isActive) as bool);
    _services[i] = n;
    return n;
  }

  @override
  Future<void> deleteService(String salonId, String serviceId) async {
    _guard();
    _services.removeWhere((s) => s.id == serviceId);
  }

  // ---- staff & roles ----
  @override
  Future<List<StaffMember>> staff(String salonId) => _t(List.of(_staff));

  @override
  Future<StaffMember> createStaff(String salonId, {required String fullName, String? phone, String? email, required String tempPassword, required String roleId}) async {
    _guard();
    final sub = await subscription(salonId);
    final active = _staff.where((s) => s.isActive).length;
    final max = sub.limits.maxStaff;
    if (max != null && (active >= max || sub.staffUsed >= max)) {
      throw ApiException(status: 402, code: 'PLAN_LIMIT', message: 'Staff limit reached', details: {'limit': 'max_staff'});
    }
    final r = _roles.firstWhere((r) => r.id == roleId);
    final s = StaffMember(id: 'st-${_seq++}', displayName: fullName, roleId: roleId, roleName: r.name, phone: phone, email: email);
    _staff.add(s);
    return s;
  }

  @override
  Future<StaffMember> updateStaff(String salonId, String staffId, Map<String, dynamic> p) async {
    _guard();
    final i = _staff.indexWhere((s) => s.id == staffId);
    final o = _staff[i];
    if (p['roleId'] != null && o.roleName == 'owner' && _staff.where((s) => s.roleName == 'owner' && s.isActive).length <= 1) {
      throw ApiException(status: 409, code: 'CONFLICT', message: 'The last owner cannot be demoted');
    }
    final roleId = (p['roleId'] ?? o.roleId) as String?;
    final role = _roles.where((r) => r.id == roleId).firstOrNull;
    final n = StaffMember(
        id: o.id, displayName: (p['displayName'] ?? o.displayName) as String, roleId: roleId, roleName: role?.name ?? o.roleName,
        photoMediaId: (p['photoMediaId'] ?? o.photoMediaId) as String?, isActive: o.isActive, isBookable: (p['isBookable'] ?? o.isBookable) as bool, serviceIds: o.serviceIds);
    _staff[i] = n;
    return n;
  }

  @override
  Future<void> setStaffActive(String salonId, String staffId, bool active) async {
    _guard();
    final i = _staff.indexWhere((s) => s.id == staffId);
    final o = _staff[i];
    if (!active && o.roleName == 'owner' && _staff.where((s) => s.roleName == 'owner' && s.isActive).length <= 1) {
      throw ApiException(status: 409, code: 'CONFLICT', message: 'The last owner cannot be deactivated');
    }
    _staff[i] = StaffMember(id: o.id, displayName: o.displayName, roleId: o.roleId, roleName: o.roleName, isActive: active, isBookable: o.isBookable, serviceIds: o.serviceIds);
  }

  @override
  Future<void> setStaffServices(String salonId, String staffId, List<String> serviceIds) async {
    _guard();
    final i = _staff.indexWhere((s) => s.id == staffId);
    final o = _staff[i];
    _staff[i] = StaffMember(id: o.id, displayName: o.displayName, roleId: o.roleId, roleName: o.roleName, isActive: o.isActive, isBookable: o.isBookable, serviceIds: serviceIds);
  }

  @override
  Future<List<SalonRole>> roles(String salonId) => _t(List.of(_roles));
  @override
  Future<List<String>> permissionKeys() => _t(List.of(Perm.all));

  @override
  Future<SalonRole> createRole(String salonId, String name, List<String> permissions) async {
    _guard();
    final sub = await subscription(salonId);
    if (!sub.limits.customRoles) {
      throw ApiException(status: 403, code: 'PLAN_LIMIT', message: 'Custom roles need Pro', details: {'limit': 'custom_roles'});
    }
    final r = SalonRole(id: 'r-${_seq++}', name: name, isSystem: false, permissions: permissions);
    _roles.add(r);
    return r;
  }

  @override
  Future<SalonRole> updateRole(String salonId, String roleId, {String? name, List<String>? permissions}) async {
    _guard();
    final i = _roles.indexWhere((r) => r.id == roleId);
    final o = _roles[i];
    _roles[i] = SalonRole(id: o.id, name: name ?? o.name, isSystem: o.isSystem, permissions: permissions ?? o.permissions);
    return _roles[i];
  }

  @override
  Future<void> deleteRole(String salonId, String roleId) async {
    _guard();
    _roles.removeWhere((r) => r.id == roleId && !r.isSystem);
  }

  // ---- bookings ----
  @override
  Future<List<Booking>> bookings(String salonId, {required String date, String? staffId, String? status}) async {
    final l = _bookings.values.where((b) => isoDate(b.startsAt.toLocal()) == date && (staffId == null || b.staffId == staffId) && (status == null || b.status == status)).toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return _t(l);
  }

  @override
  Future<List<Slot>> availability(String salonId, {required List<String> serviceIds, String? staffId, required String date}) async {
    final day = DateTime.parse(date);
    var dur = 0;
    for (final id in serviceIds) {
      dur += _services.firstWhere((s) => s.id == id).durationMin;
    }
    dur = ((dur + 4) ~/ 5) * 5;
    final out = <Slot>[];
    final cands = _staff.where((s) => s.isActive && (staffId == null || s.id == staffId) && serviceIds.every(s.serviceIds.contains));
    for (final st in cands) {
      for (var m = 10 * 60; m + dur <= 20 * 60; m += 30) {
        final s = DateTime(day.year, day.month, day.day, m ~/ 60, m % 60).toUtc();
        final e = s.add(Duration(minutes: dur));
        if (s.isBefore(now.toUtc())) continue;
        final clash = _bookings.values.any((b) => b.staffId == st.id && b.isActive && b.startsAt.isBefore(e) && b.endsAt.isAfter(s));
        if (!clash) out.add(Slot(staffId: st.id, startsAt: s, endsAt: e));
      }
    }
    return _t(out);
  }

  @override
  Future<Booking> createWalkIn(String salonId, {required String customerName, String? customerPhone, required String staffId, required List<String> serviceIds, required DateTime startsAt, required String idempotencyKey}) async {
    _guard();
    final items = serviceIds.map((id) {
      final s = _services.firstWhere((s) => s.id == id);
      return BookingItem(serviceId: s.id, name: s.name, durationMin: s.durationMin, pricePaise: s.pricePaise);
    }).toList();
    final dur = items.fold<int>(0, (a, b) => a + b.durationMin);
    final end = startsAt.add(Duration(minutes: dur));
    final clash = _bookings.values.any((b) => b.staffId == staffId && b.isActive && b.startsAt.isBefore(end) && b.endsAt.isAfter(startsAt));
    if (clash) {
      final alts = (await availability(salonId, serviceIds: serviceIds, staffId: staffId, date: isoDate(startsAt.toLocal())))
          .where((s) => s.startsAt.isAfter(startsAt))
          .take(3)
          .map((s) => {'staffId': s.staffId, 'startsAt': s.startsAt.toIso8601String(), 'endsAt': s.endsAt.toIso8601String()})
          .toList();
      throw ApiException(status: 409, code: 'SLOT_TAKEN', message: 'That time was just taken', details: {'alternatives': alts});
    }
    final st = _staff.firstWhere((s) => s.id == staffId);
    final b = Booking(id: 'bk-${_seq++}', customerName: customerName, customerPhone: customerPhone, staffId: staffId, staffName: st.displayName, source: 'walk_in', status: 'confirmed', startsAt: startsAt.toUtc(), endsAt: end.toUtc(), totalDurationMin: dur, totalPricePaise: items.fold<int>(0, (a, b) => a + b.pricePaise), items: items);
    _bookings[b.id] = b;
    return _t(b);
  }

  Booking _upd(Booking o, {String? status, DateTime? s, String? staffId}) {
    final start = s ?? o.startsAt;
    return Booking(id: o.id, customerName: o.customerName, customerPhone: o.customerPhone, staffId: staffId ?? o.staffId, staffName: o.staffName, source: o.source, status: status ?? o.status, startsAt: start, endsAt: start.add(Duration(minutes: o.totalDurationMin)), totalDurationMin: o.totalDurationMin, totalPricePaise: o.totalPricePaise, version: o.version + 1, items: o.items);
  }

  @override
  Future<Booking> reschedule(String salonId, String bookingId, {required DateTime startsAt, String? staffId, required int version}) async {
    _guard();
    final o = _bookings[bookingId]!;
    if (o.version != version) {
      throw ApiException(status: 409, code: 'VERSION_MISMATCH', message: 'Booking changed');
    }
    final n = _upd(o, s: startsAt.toUtc(), staffId: staffId);
    _bookings[bookingId] = n;
    return _t(n);
  }

  @override
  Future<void> cancelBooking(String salonId, String bookingId, {String? reason}) async {
    _bookings[bookingId] = _upd(_bookings[bookingId]!, status: 'cancelled');
  }

  @override
  Future<void> markNoShow(String salonId, String bookingId) async {
    _bookings[bookingId] = _upd(_bookings[bookingId]!, status: 'no_show');
  }

  @override
  Future<void> completeBooking(String salonId, String bookingId) async {
    _bookings[bookingId] = _upd(_bookings[bookingId]!, status: 'completed');
  }

  @override
  Future<Booking> checkin(String salonId, String qrToken) async {
    final t = qrToken.trim();
    if (t == outOfWindowQr) {
      throw ApiException(status: 409, code: 'OUT_OF_WINDOW', message: 'Outside check-in window');
    }
    final id = t == demoQr ? 'bk-1' : t == alreadyQr ? 'bk-2' : null;
    if (id == null) throw ApiException(status: 422, code: 'VALIDATION_FAILED', message: 'Invalid QR');
    final o = _bookings[id]!;
    if (o.status == 'checked_in') {
      throw ApiException(status: 409, code: 'ALREADY_CHECKED_IN', message: 'Already checked in');
    }
    final n = _upd(o, status: 'checked_in');
    _bookings[id] = n;
    return _t(n);
  }

  // ---- billing ----
  @override
  Future<Invoice> createInvoice(String salonId, {String? bookingId, required String customerName, String? customerPhone, required List<InvoiceItem> items, required int discountPaise, required List<InvoicePayment> payments, required String idempotencyKey}) async {
    _guard();
    final prev = _idemInvoice[idempotencyKey];
    if (prev != null) return prev;
    final sub = items.fold<int>(0, (a, b) => a + b.totalPaise);
    final total = sub - discountPaise;
    final paid = payments.fold<int>(0, (a, b) => a + b.amountPaise);
    if (paid != total) {
      throw ApiException(status: 422, code: 'VALIDATION_FAILED', message: 'Payments must equal total', details: [
        {'field': 'payments', 'issue': 'sum_mismatch'}
      ]);
    }
    final enabled = _methods.where((m) => m.isEnabled).map((m) => m.code).toSet();
    if (payments.any((p) => !enabled.contains(p.methodCode))) {
      throw ApiException(status: 422, code: 'VALIDATION_FAILED', message: 'Payment method not enabled');
    }
    final list = _invoices.putIfAbsent(salonId, () => []);
    final inv = Invoice(id: 'inv-${_seq++}', invoiceNo: 'GLW-${now.year}-${(list.length + 1).toString().padLeft(6, '0')}', bookingId: bookingId, customerName: customerName, customerPhone: customerPhone, subtotalPaise: sub, discountPaise: discountPaise, totalPaise: total, status: 'paid', createdAt: now.toUtc(), items: items, payments: payments);
    list.insert(0, inv);
    _idemInvoice[idempotencyKey] = inv;
    if (bookingId != null && _bookings.containsKey(bookingId)) {
      _bookings[bookingId] = _upd(_bookings[bookingId]!, status: 'completed');
    }
    return _t(inv);
  }

  @override
  Future<Page<Invoice>> invoices(String salonId, {String? cursor, int limit = 20}) async {
    final all = _invoices[salonId] ?? [];
    final start = int.tryParse(cursor ?? '0') ?? 0;
    final slice = all.skip(start).take(limit).toList();
    final next = start + limit < all.length ? '${start + limit}' : null;
    return _t(Page(slice, next));
  }

  @override
  Future<Invoice> invoice(String salonId, String invoiceId) async =>
      (_invoices[salonId] ?? []).firstWhere((i) => i.id == invoiceId);

  @override
  Future<Invoice> voidInvoice(String salonId, String invoiceId, String reason) async {
    _guard();
    final l = _invoices[salonId]!;
    final i = l.indexWhere((x) => x.id == invoiceId);
    final o = l[i];
    l[i] = Invoice(id: o.id, invoiceNo: o.invoiceNo, bookingId: o.bookingId, customerName: o.customerName, customerPhone: o.customerPhone, subtotalPaise: o.subtotalPaise, discountPaise: o.discountPaise, totalPaise: o.totalPaise, status: 'void', voidedReason: reason, createdAt: o.createdAt, items: o.items, payments: o.payments);
    return l[i];
  }

  // ---- payment methods ----
  @override
  Future<List<PaymentMethod>> paymentMethods(String salonId) => _t(List.of(_methods));
  @override
  Future<List<PaymentMethod>> putPaymentMethods(String salonId, List<PaymentMethod> methods) async {
    _guard();
    _methods = List.of(methods);
    return _t(_methods);
  }

  // ---- reviews ----
  @override
  Future<Page<Review>> reviews(String salonId, {String? cursor}) => _t(Page(List.of(_reviews), null));

  @override
  Future<Review> replyReview(String salonId, String reviewId, String text) async {
    _guard();
    final i = _reviews.indexWhere((r) => r.id == reviewId);
    final o = _reviews[i];
    _reviews[i] = Review(id: o.id, rating: o.rating, comment: o.comment, customerName: o.customerName, status: o.status, replyText: text, replyAt: now.toUtc(), createdAt: o.createdAt);
    return _reviews[i];
  }

  // ---- customers ----
  @override
  Future<Page<Customer>> customers(String salonId, {String? cursor, int limit = 50}) => _t(Page([
        Customer(id: 'c1', name: 'Ravi Kumar', phone: '9876543210', bookingCount: 5, lastVisit: now.subtract(const Duration(days: 2)), totalSpentPaise: 350000),
        Customer(id: 'c2', name: 'Priya Sharma', phone: '9876543211', email: 'priya@example.com', bookingCount: 12, lastVisit: now.subtract(const Duration(days: 7)), totalSpentPaise: 980000),
        Customer(id: 'c3', name: 'Amit Patel', bookingCount: 1, lastVisit: now.subtract(const Duration(days: 30)), totalSpentPaise: 60000),
      ], null));

  // ---- analytics ----
  @override
  Future<AnalyticsSummary> analytics(String salonId, {required DateTime from, required DateTime to}) => _t(AnalyticsSummary(
        bookings: 42,
        completed: 35,
        noShows: 3,
        revenuePaise: 5240000,
        daily: List.generate(7, (i) => DayPoint('d$i', 4 + (i * 3) % 7, 400000 + i * 90000)),
      ));
}
