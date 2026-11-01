import 'package:get/get.dart';
import 'package:trim_salon/controllers/base.dart';
import 'package:trim_salon/controllers/session_controller.dart';
import 'package:trim_salon/core/token_store.dart';
import 'package:trim_salon/data/mock_repository.dart';

class Harness {
  Harness(this.repo, this.session, this.routes);
  final MockRepository repo;
  final SessionController session;
  final List<String> routes;
}

DateTime fixedNow() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day, 8);
}

/// Signs in with the given mock scenario identifier and returns the harness.
Future<Harness> signedIn(String identifier) async {
  Get.reset();
  final repo = MockRepository(now: fixedNow());
  final routes = <String>[];
  final session = SessionController(repo, MemoryTokenStore(), navigate: routes.add);
  UiFeedback.sink = (m, {bool error = false}) {};
  await session.login(identifier, 'password1');
  return Harness(repo, session, routes);
}
