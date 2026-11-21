import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/bills_controller.dart';
import '../controllers/bookings_controller.dart';
import '../controllers/services_controller.dart';
import '../controllers/session_controller.dart';
import '../controllers/settings_controllers.dart';
import '../controllers/staff_controller.dart';
import '../data/repository.dart';

/// Per-salon controllers shared across tabs. Dropped on salon switch / logout
/// so no data leaks between salons.
class Scope {
  static final List<void Function()> _deleters = [];

  static TrimRepository get _r => Get.find<TrimRepository>();
  static SessionController get _s => Get.find<SessionController>();

  static T _get<T extends GetxController>(T Function() make, {String? tag}) {
    if (Get.isRegistered<T>(tag: tag)) return Get.find<T>(tag: tag);
    _deleters.add(() => Get.delete<T>(tag: tag, force: true));
    return Get.put<T>(make(), tag: tag);
  }

  static BookingsController bookings(String tag) =>
      _get(() => BookingsController(_r, _s), tag: tag);
  static BillsController bills() => _get(() => BillsController(_r, _s));
  static ServicesController services() => _get(() => ServicesController(_r, _s));
  static StaffController staff() => _get(() => StaffController(_r, _s));
  static RolesController roles() => _get(() => RolesController(_r, _s));
  static PaymentMethodsController payments() => _get(() => PaymentMethodsController(_r, _s));
  static ProfileController profile() => _get(() => ProfileController(_r, _s));
  static ReviewsController reviews() => _get(() => ReviewsController(_r, _s));
  static CustomersController customers() => _get(() => CustomersController(_r, _s));
  static AnalyticsController analytics() => _get(() => AnalyticsController(_r, _s));

  static void reset() {
    for (final d in _deleters) {
      d();
    }
    _deleters.clear();
  }
}

/// Creates a page-scoped controller (unique tag) and deletes it on dispose.
class WithController<T extends GetxController> extends StatefulWidget {
  const WithController({super.key, required this.create, required this.builder});
  final T Function() create;
  final Widget Function(BuildContext context, T c) builder;
  @override
  State<WithController<T>> createState() => _WithControllerState<T>();
}

class _WithControllerState<T extends GetxController> extends State<WithController<T>> {
  late final String _tag = identityHashCode(this).toString();
  late final T c = Get.put<T>(widget.create(), tag: _tag);

  @override
  void dispose() {
    Get.delete<T>(tag: _tag, force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, c);
}
