/// Permission keys from spec §4.
class Perm {
  static const bookingView = 'booking.view';
  static const bookingCreate = 'booking.create';
  static const bookingUpdate = 'booking.update';
  static const bookingCancel = 'booking.cancel';
  static const checkinScan = 'checkin.scan';
  static const billingView = 'billing.view';
  static const billingCreate = 'billing.create';
  static const billingVoid = 'billing.void';
  static const servicesView = 'services.view';
  static const servicesEdit = 'services.edit';
  static const staffView = 'staff.view';
  static const staffManage = 'staff.manage';
  static const rolesManage = 'roles.manage';
  static const analyticsView = 'analytics.view';
  static const settingsEdit = 'settings.edit';
  static const paymentsConfigure = 'payments.configure';
  static const reviewsReply = 'reviews.reply';
  static const customersView = 'customers.view';

  static const all = [
    bookingView, bookingCreate, bookingUpdate, bookingCancel, checkinScan, billingView,
    billingCreate, billingVoid, servicesView, servicesEdit, staffView, staffManage,
    rolesManage, analyticsView, settingsEdit, paymentsConfigure, reviewsReply, customersView,
  ];

  static String label(String key) =>
      const {
        bookingView: 'View bookings',
        bookingCreate: 'Create bookings',
        bookingUpdate: 'Edit bookings',
        bookingCancel: 'Cancel bookings',
        checkinScan: 'Scan check-in',
        billingView: 'View bills',
        billingCreate: 'Create bills',
        billingVoid: 'Void bills',
        servicesView: 'View services',
        servicesEdit: 'Edit services',
        staffView: 'View staff',
        staffManage: 'Manage staff',
        rolesManage: 'Manage roles',
        analyticsView: 'View analytics',
        settingsEdit: 'Edit settings',
        paymentsConfigure: 'Configure payments',
        reviewsReply: 'Reply to reviews',
        customersView: 'View customers',
      }[key] ??
      key;
}

/// What the signed-in user may do in the active salon.
///
/// Combines the permission list returned at login with the subscription
/// read-only flag. Clients only hide UI; the server still enforces everything.
class Access {
  const Access(this.permissions, {this.readOnly = false});
  final Set<String> permissions;

  /// Subscription halted/expired/cancelled: no new bookings/bills/edits.
  final bool readOnly;

  static const none = Access({});

  bool has(String perm) => permissions.contains(perm);

  /// Write action: permission AND salon not read-only.
  bool canWrite(String perm) => has(perm) && !readOnly;

  // Check-in, viewing and status changes on existing bookings stay available in
  // read-only mode (spec §4).
  bool get canScan => has(Perm.checkinScan);
  bool get canViewBookings => has(Perm.bookingView);
  bool get canWalkIn => canWrite(Perm.bookingCreate);
  bool get canUpdateBooking => has(Perm.bookingUpdate);
  bool get canCancelBooking => has(Perm.bookingCancel);
  bool get canViewBills => has(Perm.billingView);
  bool get canBill => canWrite(Perm.billingCreate);
  bool get canVoid => canWrite(Perm.billingVoid);
  bool get canViewServices => has(Perm.servicesView);
  bool get canEditServices => canWrite(Perm.servicesEdit);
  bool get canViewStaff => has(Perm.staffView);
  bool get canManageStaff => canWrite(Perm.staffManage);
  bool get canManageRoles => canWrite(Perm.rolesManage);
  bool get canViewAnalytics => has(Perm.analyticsView);
  bool get canEditSettings => canWrite(Perm.settingsEdit);
  bool get canConfigurePayments => canWrite(Perm.paymentsConfigure);
  bool get canReply => canWrite(Perm.reviewsReply);
  bool get canViewCustomers => has(Perm.customersView);
}
