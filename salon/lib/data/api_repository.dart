import 'dart:convert';

import '../core/api_client.dart';
import '../core/errors.dart';
import 'models.dart';
import 'repository.dart';

/// Real implementation against the Trim API (spec §6).
class ApiRepository implements TrimRepository {
  ApiRepository(this.api);
  final ApiClient api;

  List<Map> _maps(dynamic d) => d is List ? d.whereType<Map>().toList() : <Map>[];
  Map _map(dynamic d) => d is Map ? d : <String, dynamic>{};
  String _salon(String id) => '/salons/$id';

  // ---- auth ----
  @override
  Future<AuthResult> login(String identifier, String password, {String? deviceLabel}) async {
    final e = await api.post('/auth/login',
        skipAuth: true,
        body: {
          'identifier': identifier,
          'password': password,
          if (deviceLabel != null) 'deviceLabel': deviceLabel,
          'client': 'salon_app',
        });
    final raw = _map(e.data);
    final r = AuthResult.fromJson(raw);
    await api.tokens.save(access: r.accessToken, refresh: r.refreshToken);
    await api.tokens.saveCachedSession(jsonEncode(raw));
    return r;
  }

  @override
  Future<void> logout() async {
    final rt = await api.tokens.readRefresh();
    try {
      if (rt != null) await api.post('/auth/logout'); // session comes from the access token
    } catch (_) {
      // best effort; always clear locally
    }
    await api.tokens.clear();
  }

  @override
  Future<void> changePassword(String current, String next) async {
    await api.post('/auth/change-password', body: {'currentPassword': current, 'newPassword': next});
  }

  @override
  Future<void> deleteAccount() async {
    await api.delete('/me');
  }

  @override
  Future<SessionInfo?> restoreSession() async {
    if (await api.tokens.readRefresh() == null) return null;
    try {
      final e = await api.get('/me');
      final m = _map(e.data);
      final user = AppUser.fromJson(_map(m['user'] ?? m));
      final ms = _maps(m['memberships']).map(Membership.fromJson).toList();
      final info = SessionInfo(user, ms);
      await api.tokens.saveCachedSession(jsonEncode(m));
      return info;
    } on ApiException catch (e) {
      if (e.isNetwork) rethrow;
      return null;
    }
  }

  @override
  Future<SessionInfo?> restoreCachedSession() async {
    if (await api.tokens.readRefresh() == null) return null;
    final raw = await api.tokens.readCachedSession();
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map;
      final user = AppUser.fromJson(_map(m['user'] ?? m));
      final ms = _maps(m['memberships']).map(Membership.fromJson).toList();
      if (ms.isEmpty) return null;
      return SessionInfo(user, ms);
    } catch (_) {
      return null;
    }
  }

  // ---- salon ----
  @override
  Future<SalonProfile> getSalon(String id) async => SalonProfile.fromJson(_map((await api.get(_salon(id))).data));

  @override
  Future<SalonProfile> updateSalon(String id, Map<String, dynamic> patch) async =>
      SalonProfile.fromJson(_map((await api.patch(_salon(id), body: patch)).data));

  @override
  Future<List<HoursRow>> getHours(String id) async =>
      _maps((await api.get('${_salon(id)}/hours')).data).map(HoursRow.fromJson).toList();

  @override
  Future<void> putHours(String id, List<HoursRow> rows) async {
    await api.put('${_salon(id)}/hours', body: {'hours': rows.map((e) => e.toJson()).toList()});
  }

  @override
  Future<List<Closure>> getClosures(String id) async =>
      _maps((await api.get('${_salon(id)}/closures')).data).map(Closure.fromJson).toList();

  @override
  Future<Closure> addClosure(String id, String date, String? reason) async => Closure.fromJson(
      _map((await api.post('${_salon(id)}/closures', body: {'date': date, if (reason != null && reason.isNotEmpty) 'reason': reason})).data));

  @override
  Future<void> deleteClosure(String id, String closureId) async {
    await api.delete('${_salon(id)}/closures/$closureId');
  }

  @override
  Future<Subscription> subscription(String id) async =>
      Subscription.fromJson(_map((await api.get('${_salon(id)}/subscription')).data));

  // ---- media ----
  @override
  Future<String> uploadImage(
      {required String kind, required String mime, required List<int> bytes, String? salonId}) async {
    final e = await api.post('/media', body: {
      'kind': kind,
      'mime': mime,
      'dataBase64': base64Encode(bytes),
      if (salonId != null) 'salonId': salonId,
    });
    return '${_map(e.data)['id']}';
  }

  @override
  String? mediaUrl(String? id) {
    if (id == null || id.isEmpty) return null;
    return '${api.dio.options.baseUrl}/media/$id';
  }

  @override
  Future<List<int>?> mediaBytes(String? id) async {
    if (id == null || id.isEmpty) return null;
    try {
      return await api.getBytes('/media/$id');
    } catch (_) {
      return null;
    }
  }

  // ---- services ----
  @override
  Future<List<ServiceTemplate>> serviceTemplates() async =>
      _maps((await api.get('/service-templates')).data).map(ServiceTemplate.fromJson).toList();

  @override
  Future<List<SalonService>> services(String id) async =>
      _maps((await api.get('${_salon(id)}/services')).data).map(SalonService.fromJson).toList();

  @override
  Future<SalonService> createService(String id, Map<String, dynamic> body) async =>
      SalonService.fromJson(_map((await api.post('${_salon(id)}/services', body: body)).data));

  @override
  Future<SalonService> updateService(String id, String sid, Map<String, dynamic> patch) async =>
      SalonService.fromJson(_map((await api.patch('${_salon(id)}/services/$sid', body: patch)).data));

  @override
  Future<void> deleteService(String id, String sid) async {
    await api.delete('${_salon(id)}/services/$sid');
  }

  // ---- staff & roles ----
  @override
  Future<List<StaffMember>> staff(String id) async =>
      _maps((await api.get('${_salon(id)}/staff')).data).map(StaffMember.fromJson).toList();

  @override
  Future<StaffMember> createStaff(String id,
      {required String fullName, String? phone, String? email, required String tempPassword, required String roleId}) async {
    final e = await api.post('${_salon(id)}/staff', body: {
      'fullName': fullName,
      if (phone != null && phone.isNotEmpty) 'phone': phone,
      if (email != null && email.isNotEmpty) 'email': email,
      'tempPassword': tempPassword,
      'roleId': roleId,
    });
    return StaffMember.fromJson(_map(e.data));
  }

  @override
  Future<StaffMember> updateStaff(String id, String staffId, Map<String, dynamic> patch) async =>
      StaffMember.fromJson(_map((await api.patch('${_salon(id)}/staff/$staffId', body: patch)).data));

  @override
  Future<void> setStaffActive(String id, String staffId, bool active) async {
    await api.post('${_salon(id)}/staff/$staffId/${active ? 'reactivate' : 'deactivate'}');
  }

  @override
  Future<void> setStaffServices(String id, String staffId, List<String> serviceIds) async {
    await api.put('${_salon(id)}/staff/$staffId/services', body: {'serviceIds': serviceIds});
  }

  @override
  Future<List<SalonRole>> roles(String id) async =>
      _maps((await api.get('${_salon(id)}/roles')).data).map(SalonRole.fromJson).toList();

  @override
  Future<List<String>> permissionKeys() async {
    final d = (await api.get('/permissions')).data;
    if (d is List) {
      return d.map((e) => e is Map ? '${e['key'] ?? e['permission']}' : '$e').toList();
    }
    return [];
  }

  @override
  Future<SalonRole> createRole(String id, String name, List<String> permissions) async =>
      SalonRole.fromJson(_map((await api.post('${_salon(id)}/roles', body: {'name': name, 'permissions': permissions})).data));

  @override
  Future<SalonRole> updateRole(String id, String roleId, {String? name, List<String>? permissions}) async =>
      SalonRole.fromJson(_map((await api.patch('${_salon(id)}/roles/$roleId',
              body: {if (name != null) 'name': name, if (permissions != null) 'permissions': permissions}))
          .data));

  @override
  Future<void> deleteRole(String id, String roleId) async {
    await api.delete('${_salon(id)}/roles/$roleId');
  }

  // ---- bookings ----
  @override
  Future<List<Booking>> bookings(String id, {required String date, String? staffId, String? status}) async {
    final e = await api.get('${_salon(id)}/bookings', query: {
      'date': date,
      if (staffId != null) 'staffId': staffId,
      if (status != null) 'status': status,
      'limit': 100,
    });
    return _maps(e.data).map(Booking.fromJson).toList();
  }

  @override
  Future<List<Slot>> availability(String id,
      {required List<String> serviceIds, String? staffId, required String date}) async {
    final e = await api.get('${_salon(id)}/availability', query: {
      'serviceIds': serviceIds.join(','),
      if (staffId != null) 'staffId': staffId,
      'date': date,
    });
    return _maps(_map(e.data)['slots']).map(Slot.fromJson).toList();
  }

  @override
  Future<Booking> createWalkIn(String id,
      {required String customerName,
      String? customerPhone,
      required String staffId,
      required List<String> serviceIds,
      required DateTime startsAt,
      required String idempotencyKey}) async {
    final e = await api.post('${_salon(id)}/bookings',
        headers: {'Idempotency-Key': idempotencyKey},
        body: {
          'customerName': customerName,
          if (customerPhone != null && customerPhone.isNotEmpty) 'customerPhone': customerPhone,
          'staffId': staffId,
          'serviceIds': serviceIds,
          'startsAt': startsAt.toUtc().toIso8601String(),
        });
    return Booking.fromJson(_map(e.data));
  }

  @override
  Future<Booking> reschedule(String id, String bookingId,
      {required DateTime startsAt, String? staffId, required int version}) async {
    final e = await api.patch('${_salon(id)}/bookings/$bookingId', body: {
      'startsAt': startsAt.toUtc().toIso8601String(),
      if (staffId != null) 'staffId': staffId,
      'version': version,
    });
    return Booking.fromJson(_map(e.data));
  }

  @override
  Future<void> cancelBooking(String id, String bookingId, {String? reason}) async {
    await api.post('${_salon(id)}/bookings/$bookingId/cancel', body: {if (reason != null && reason.isNotEmpty) 'reason': reason});
  }

  @override
  Future<void> markNoShow(String id, String bookingId) async {
    await api.post('${_salon(id)}/bookings/$bookingId/no-show');
  }

  @override
  Future<void> completeBooking(String id, String bookingId) async {
    await api.post('${_salon(id)}/bookings/$bookingId/complete');
  }

  @override
  Future<Booking> checkin(String id, String qrToken) async =>
      Booking.fromJson(_map((await api.post('${_salon(id)}/checkin', body: {'qrToken': qrToken})).data));

  // ---- billing ----
  @override
  Future<Invoice> createInvoice(String id,
      {String? bookingId,
      required String customerName,
      String? customerPhone,
      required List<InvoiceItem> items,
      required int discountPaise,
      required List<InvoicePayment> payments,
      required String idempotencyKey}) async {
    final e = await api.post('${_salon(id)}/invoices',
        headers: {'Idempotency-Key': idempotencyKey},
        body: {
          if (bookingId != null) 'bookingId': bookingId,
          'customerName': customerName,
          if (customerPhone != null && customerPhone.isNotEmpty) 'customerPhone': customerPhone,
          'items': items.map((e) => e.toJson()).toList(),
          'discountPaise': discountPaise,
          'payments': payments.map((e) => e.toJson()).toList(),
        });
    return Invoice.fromJson(_map(e.data));
  }

  @override
  Future<Page<Invoice>> invoices(String id, {String? cursor, int limit = 20}) async {
    final e = await api.get('${_salon(id)}/invoices', query: {'limit': limit, if (cursor != null) 'cursor': cursor});
    return Page(_maps(e.data).map(Invoice.fromJson).toList(), e.meta['nextCursor'] as String?);
  }

  @override
  Future<Invoice> invoice(String id, String invoiceId) async =>
      Invoice.fromJson(_map((await api.get('${_salon(id)}/invoices/$invoiceId')).data));

  @override
  Future<Invoice> voidInvoice(String id, String invoiceId, String reason) async =>
      Invoice.fromJson(_map((await api.post('${_salon(id)}/invoices/$invoiceId/void', body: {'reason': reason})).data));

  // ---- payment methods ----
  @override
  Future<List<PaymentMethod>> paymentMethods(String id) async =>
      _maps((await api.get('${_salon(id)}/payment-methods')).data).map(PaymentMethod.fromJson).toList();

  @override
  Future<List<PaymentMethod>> putPaymentMethods(String id, List<PaymentMethod> methods) async {
    final e = await api.put('${_salon(id)}/payment-methods', body: {'methods': methods.map((m) => m.toJson()).toList()});
    final l = _maps(e.data).map(PaymentMethod.fromJson).toList();
    return l.isEmpty ? methods : l;
  }

  // ---- reviews ----
  @override
  Future<Page<Review>> reviews(String id, {String? cursor}) async {
    final e = await api.get('${_salon(id)}/reviews', query: {'limit': 20, if (cursor != null) 'cursor': cursor});
    return Page(_maps(e.data).map(Review.fromJson).toList(), e.meta['nextCursor'] as String?);
  }

  @override
  Future<Review> replyReview(String id, String reviewId, String text) async =>
      Review.fromJson(_map((await api.post('${_salon(id)}/reviews/$reviewId/reply', body: {'replyText': text})).data));

  // ---- customers ----
  @override
  Future<Page<Customer>> customers(String id, {String? cursor, int limit = 50}) async {
    final e = await api.get('${_salon(id)}/customers', query: {'limit': limit, if (cursor != null) 'cursor': cursor});
    return Page(_maps(e.data).map(Customer.fromJson).toList(), e.meta['nextCursor'] as String?);
  }

  // ---- analytics ----
  @override
  Future<AnalyticsSummary> analytics(String id, {required DateTime from, required DateTime to}) async {
    String d(DateTime x) => '${x.year.toString().padLeft(4, '0')}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
    final e = await api.get('${_salon(id)}/analytics/summary', query: {'from': d(from), 'to': d(to)});
    return AnalyticsSummary.fromJson(_map(e.data));
  }
}
