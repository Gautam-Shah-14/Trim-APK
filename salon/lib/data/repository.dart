import 'models.dart';

/// Swappable data layer. `ApiRepository` talks to the Trim API (§6);
/// `MockRepository` serves in-memory fixtures (`--dart-define=USE_MOCK=true`).
/// Controllers only ever depend on this interface. Methods throw `ApiException`.
class SessionInfo {
  SessionInfo(this.user, this.memberships);
  final AppUser user;
  final List<Membership> memberships;
}

abstract class TrimRepository {
  // ---- auth ----
  Future<AuthResult> login(String identifier, String password, {String? deviceLabel});
  Future<void> logout();
  Future<void> changePassword(String current, String next);
  Future<void> deleteAccount();

  /// Restores a stored session on boot (GET /me incl. memberships); null if none/invalid.
  Future<SessionInfo?> restoreSession();

  /// Returns the last cached session (from secure storage) for offline boot.
  Future<SessionInfo?> restoreCachedSession();

  // ---- salon ----
  Future<SalonProfile> getSalon(String salonId);
  Future<SalonProfile> updateSalon(String salonId, Map<String, dynamic> patch);
  Future<List<HoursRow>> getHours(String salonId);
  Future<void> putHours(String salonId, List<HoursRow> rows);
  Future<List<Closure>> getClosures(String salonId);
  Future<Closure> addClosure(String salonId, String date, String? reason);
  Future<void> deleteClosure(String salonId, String closureId);
  Future<Subscription> subscription(String salonId);

  // ---- media ----
  Future<String> uploadImage({required String kind, required String mime, required List<int> bytes, String? salonId});
  String? mediaUrl(String? mediaId);
  Future<List<int>?> mediaBytes(String? mediaId);

  // ---- services ----
  Future<List<ServiceTemplate>> serviceTemplates();
  Future<List<SalonService>> services(String salonId);
  Future<SalonService> createService(String salonId, Map<String, dynamic> body);
  Future<SalonService> updateService(String salonId, String serviceId, Map<String, dynamic> patch);
  Future<void> deleteService(String salonId, String serviceId);

  // ---- staff & roles ----
  Future<List<StaffMember>> staff(String salonId);
  Future<StaffMember> createStaff(String salonId,
      {required String fullName, String? phone, String? email, required String tempPassword, required String roleId});
  Future<StaffMember> updateStaff(String salonId, String staffId, Map<String, dynamic> patch);
  Future<void> setStaffActive(String salonId, String staffId, bool active);
  Future<void> setStaffServices(String salonId, String staffId, List<String> serviceIds);
  Future<List<SalonRole>> roles(String salonId);
  Future<List<String>> permissionKeys();
  Future<SalonRole> createRole(String salonId, String name, List<String> permissions);
  Future<SalonRole> updateRole(String salonId, String roleId, {String? name, List<String>? permissions});
  Future<void> deleteRole(String salonId, String roleId);

  // ---- bookings ----
  Future<List<Booking>> bookings(String salonId, {required String date, String? staffId, String? status});
  Future<List<Slot>> availability(String salonId, {required List<String> serviceIds, String? staffId, required String date});
  Future<Booking> createWalkIn(String salonId,
      {required String customerName,
      String? customerPhone,
      required String staffId,
      required List<String> serviceIds,
      required DateTime startsAt,
      required String idempotencyKey});
  Future<Booking> reschedule(String salonId, String bookingId,
      {required DateTime startsAt, String? staffId, required int version});
  Future<void> cancelBooking(String salonId, String bookingId, {String? reason});
  Future<void> markNoShow(String salonId, String bookingId);
  Future<void> completeBooking(String salonId, String bookingId);
  Future<Booking> checkin(String salonId, String qrToken);

  // ---- billing ----
  Future<Invoice> createInvoice(String salonId,
      {String? bookingId,
      required String customerName,
      String? customerPhone,
      required List<InvoiceItem> items,
      required int discountPaise,
      required List<InvoicePayment> payments,
      required String idempotencyKey});
  Future<Page<Invoice>> invoices(String salonId, {String? cursor, int limit = 20});
  Future<Invoice> invoice(String salonId, String invoiceId);
  Future<Invoice> voidInvoice(String salonId, String invoiceId, String reason);

  // ---- payment methods ----
  Future<List<PaymentMethod>> paymentMethods(String salonId);
  Future<List<PaymentMethod>> putPaymentMethods(String salonId, List<PaymentMethod> methods);

  // ---- reviews ----
  Future<Page<Review>> reviews(String salonId, {String? cursor});
  Future<Review> replyReview(String salonId, String reviewId, String text);

  // ---- customers ----
  Future<Page<Customer>> customers(String salonId, {String? cursor, int limit = 50});

  // ---- analytics ----
  Future<AnalyticsSummary> analytics(String salonId, {required DateTime from, required DateTime to});
}
