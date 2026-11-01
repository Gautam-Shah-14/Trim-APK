import 'package:get/get.dart';

import '../data/models.dart';
import '../data/repository.dart';
import 'base.dart';
import 'session_controller.dart';

/// Bills history with cursor paging + void.
class BillsController extends GetxController with Loadable {
  BillsController(this.repo, this.session);
  final TrimRepository repo;
  final SessionController session;

  final items = <Invoice>[].obs;
  final nextCursor = RxnString();
  final loadingMore = false.obs;
  final busy = false.obs;

  @override
  bool get hasData => items.isNotEmpty;

  Future<void> load() => runLoad(() async {
        final p = await repo.invoices(session.salonId);
        items.assignAll(p.items);
        nextCursor.value = p.nextCursor;
      });

  Future<void> loadMore() async {
    if (nextCursor.value == null || loadingMore.value) return;
    loadingMore.value = true;
    try {
      final p = await repo.invoices(session.salonId, cursor: nextCursor.value);
      items.addAll(p.items);
      nextCursor.value = p.nextCursor;
    } catch (e) {
      session.fail(e);
    } finally {
      loadingMore.value = false;
    }
  }

  Future<bool> voidInvoice(Invoice inv, String reason) async {
    if (reason.trim().length < 3) {
      UiFeedback.error('Give a reason (at least 3 characters).');
      return false;
    }
    busy.value = true;
    try {
      final v = await repo.voidInvoice(session.salonId, inv.id, reason.trim());
      final i = items.indexWhere((x) => x.id == inv.id);
      if (i >= 0) items[i] = v;
      UiFeedback.info('${inv.invoiceNo} voided');
      return true;
    } catch (e) {
      session.fail(e);
      return false;
    } finally {
      busy.value = false;
    }
  }
}
