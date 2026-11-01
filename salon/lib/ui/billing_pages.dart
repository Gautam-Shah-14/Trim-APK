
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../controllers/base.dart';
import '../controllers/bill_controller.dart';
import '../controllers/bills_controller.dart';
import '../controllers/session_controller.dart';
import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../services/bill_pdf.dart';
import '../theme/tokens.dart';
import 'scope.dart';
import 'widgets.dart';

Future<void> shareInvoicePdf(Invoice inv, {Map<String, String> labels = const {}}) async {
  final s = Get.find<SessionController>();
  final repo = Get.find<TrimRepository>();
  try {
    final salon = s.salon.value ?? await repo.getSalon(s.salonId);
    final logo = await repo.mediaBytes(salon.logoMediaId);
    final bytes = await BillPdf.build(
        invoice: inv, salon: salon, logo: logo == null ? null : Uint8List.fromList(logo), methodLabels: labels);
    await BillPdf.share(bytes, inv.invoiceNo);
  } catch (e) {
    UiFeedback.error('Could not create the PDF. ${errorText2(e)}');
  }
}

String errorText2(Object e) => e.toString().length > 80 ? 'Please retry.' : e.toString();

class BillsTab extends StatefulWidget {
  const BillsTab({super.key});
  @override
  State<BillsTab> createState() => _BillsTabState();
}

class _BillsTabState extends State<BillsTab> {
  late final BillsController c = Scope.bills();
  final s = Get.find<SessionController>();

  @override
  void initState() {
    super.initState();
    c.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: Obx(() => s.access.canViewBills
          ? FloatingActionButton.extended(
              backgroundColor: s.access.canBill ? pal(context).amber : pal(context).line,
              foregroundColor: pal(context).onAmber,
              onPressed: s.access.canBill ? () => Get.to(() => const QuickBillPage())?.then((_) => c.load()) : () => UiFeedbackText2.show(readOnlyHint(s)),
              icon: const Icon(Icons.add),
              label: const Text('New bill'),
            )
          : const SizedBox.shrink()),
      body: LoadView(
        c: c,
        onRetry: c.load,
        builder: () => Obx(() {
          if (c.items.isEmpty) {
            return ListView(children: const [SizedBox(height: 80), EmptyState(icon: Icons.receipt_long, title: 'No bills yet', subtitle: 'Bills you create will show up here.')]);
          }
          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 96, top: 8),
            itemCount: c.items.length + 1,
            itemBuilder: (_, i) {
              if (i == c.items.length) {
                return c.nextCursor.value == null
                    ? const SizedBox(height: 8)
                    : Padding(
                        padding: const EdgeInsets.all(16),
                        child: BigButton(label: 'Load more', outlined: true, busy: c.loadingMore.value, onPressed: c.loadMore));
              }
              final inv = c.items[i];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: ListTile(
                  minVerticalPadding: 12,
                  title: Text('${inv.invoiceNo} · ${inv.customerName}', style: TrimText.title),
                  subtitle: Text(fmtDateTime(inv.createdAt)),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(formatPaise(inv.totalPaise),
                        style: TrimText.title.copyWith(decoration: inv.isVoid ? TextDecoration.lineThrough : null)),
                    StatusChip(inv.status),
                  ]),
                  onTap: () => Get.to(() => InvoiceDetailPage(invoice: inv)),
                ),
              );
            },
          );
        }),
      ),
    );
  }
}

class UiFeedbackText2 {
  static void show(String m) => Get.snackbar('Not available', m, snackPosition: SnackPosition.BOTTOM, margin: const EdgeInsets.all(16));
}

class InvoiceDetailPage extends StatelessWidget {
  const InvoiceDetailPage({super.key, required this.invoice});
  final Invoice invoice;

  @override
  Widget build(BuildContext context) {
    final s = Get.find<SessionController>();
    final bills = Scope.bills();
    return Scaffold(
      appBar: AppBar(title: Text(invoice.invoiceNo)),
      body: Obx(() {
        final inv = bills.items.firstWhereOrNull((x) => x.id == invoice.id) ?? invoice;
        final p = pal(context);
        return ListView(padding: const EdgeInsets.all(16), children: [
          Row(children: [Expanded(child: Text(inv.customerName, style: Theme.of(context).textTheme.headlineSmall)), StatusChip(inv.status)]),
          Text(fmtDateTime(inv.createdAt), style: TrimText.bodySmall.copyWith(color: p.inkMuted)),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                for (final i in inv.items) _kv('${i.name} × ${i.qty}', formatPaise(i.totalPaise)),
                const Divider(),
                _kv('Subtotal', formatPaise(inv.subtotalPaise)),
                if (inv.discountPaise > 0) _kv('Discount', '− ${formatPaise(inv.discountPaise)}'),
                _kv('Total', formatPaise(inv.totalPaise), strong: true),
                const Divider(),
                for (final pay in inv.payments) _kv(pay.methodCode.toUpperCase(), formatPaise(pay.amountPaise)),
              ]),
            ),
          ),
          if (inv.isVoid) Padding(padding: const EdgeInsets.only(top: 12), child: Text('Voided: ${inv.voidedReason ?? ''}', style: TextStyle(color: p.danger))),
          const SizedBox(height: 16),
          BigButton(label: 'Share PDF', icon: Icons.share, onPressed: () => shareInvoicePdf(inv)),
          const SizedBox(height: 12),
          if (!inv.isVoid && s.access.has('billing.void'))
            BigButton(
              label: 'Void bill',
              icon: Icons.block,
              outlined: true,
              danger: true,
              busy: bills.busy.value,
              onPressed: s.access.canVoid
                  ? () async {
                      final r = await promptText(context, 'Void ${inv.invoiceNo}?', label: 'Reason (required)');
                      if (r != null) await bills.voidInvoice(inv, r);
                    }
                  : () => UiFeedbackText2.show(readOnlyHint(s)),
            ),
        ]);
      }),
    );
  }

  Widget _kv(String k, String v, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(k, style: strong ? TrimText.title : null)),
          Text(v, style: strong ? TrimText.title : null),
        ]),
      );
}

class QuickBillPage extends StatelessWidget {
  const QuickBillPage({super.key, this.booking});
  final Booking? booking;

  @override
  Widget build(BuildContext context) {
    final s = Get.find<SessionController>();
    return WithController<BillController>(
      create: () => BillController(Get.find<TrimRepository>(), s, booking: booking)..load(),
      builder: (context, c) => Scaffold(
        appBar: AppBar(title: const Text('Quick bill')),
        body: Obx(() {
          if (!s.access.canBill) return EmptyState(icon: Icons.lock_outline, title: 'Billing is unavailable', subtitle: readOnlyHint(s));
          if (c.loading.value) return const SkeletonList();
          if (c.loadError.value != null) return ErrorRetry(message: c.loadError.value!, onRetry: c.load);
          if (c.invoice.value != null) return _BillDone(c);
          return _BillForm(c);
        }),
      ),
    );
  }
}

class _BillForm extends StatelessWidget {
  const _BillForm(this.c);
  final BillController c;

  Future<void> _addCustom(BuildContext context) async {
    final name = TextEditingController();
    final price = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Custom item'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Item name')),
          const SizedBox(height: 12),
          TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Price', prefixText: '₹ ')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Back')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
        ],
      ),
    );
    if (ok == true) {
      final paise = parseRupeesToPaise(price.text);
      if (name.text.trim().isEmpty || paise == null) {
        UiFeedback.error('Enter a name and a valid price.');
      } else {
        c.addCustom(name.text, paise);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Obx(() => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          TextFormField(
            initialValue: c.customerName.value,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Customer name', prefixIcon: Icon(Icons.person_outline)),
            onChanged: (v) => c.customerName.value = v,
          ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: c.customerPhone.value,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Phone (optional)', prefixIcon: Icon(Icons.phone_outlined)),
            onChanged: (v) => c.customerPhone.value = v,
          ),
          SectionHeader('Add services', trailing: TextButton.icon(onPressed: () => _addCustom(context), icon: const Icon(Icons.add), label: const Text('Custom item'))),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final sv in c.services)
              ActionChip(
                materialTapTargetSize: MaterialTapTargetSize.padded,
                label: Text('${sv.name} · ${formatPaise(sv.pricePaise)}'),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  c.addService(sv);
                },
              ),
          ]),
          const SectionHeader('Items'),
          if (c.lines.isEmpty) const DisabledReason('Tap a service above to add it.'),
          for (var i = 0; i < c.lines.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(c.lines[i].name, style: TrimText.title),
                      Text('${formatPaise(c.lines[i].unitPricePaise)} each', style: TrimText.caption.copyWith(color: p.inkMuted)),
                    ]),
                  ),
                  IconButton(iconSize: 28, onPressed: () => c.setQty(i, c.lines[i].qty - 1), icon: Icon(c.lines[i].qty == 1 ? Icons.delete_outline : Icons.remove_circle_outline), tooltip: 'Less'),
                  Text('${c.lines[i].qty}', style: TrimText.title),
                  IconButton(iconSize: 28, onPressed: () => c.setQty(i, c.lines[i].qty + 1), icon: const Icon(Icons.add_circle_outline), tooltip: 'More'),
                  SizedBox(width: 72, child: Text(formatPaise(c.lines[i].totalPaise), textAlign: TextAlign.end, style: TrimText.title)),
                ]),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Discount', prefixText: '₹ ', prefixIcon: Icon(Icons.percent)),
            onChanged: (v) => c.setDiscount(v.trim().isEmpty ? 0 : (parseRupeesToPaise(v) ?? -1)),
          ),
          const SizedBox(height: 16),
          Card(
            color: p.amberSoft,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Row(children: [const Expanded(child: Text('Subtotal')), Text(formatPaise(c.subtotal))]),
                if (c.discountPaise.value != 0) Row(children: [const Expanded(child: Text('Discount')), Text('− ${formatPaise(c.discountPaise.value)}')]),
                const SizedBox(height: 4),
                Row(children: [Expanded(child: Text('Total', style: TrimText.h3.copyWith(color: p.ink))), Text(formatPaise(c.total), style: TrimText.h2.copyWith(color: p.ink))]),
              ]),
            ),
          ),
          const SectionHeader('Payment'),
          if (c.enabledMethods.isEmpty) const DisabledReason('No payment methods are enabled. Enable at least one under More → Payment methods.'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in c.enabledMethods)
              ActionChip(
                avatar: const Icon(Icons.payments_outlined, size: 18),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                label: Text(c.payments.isEmpty ? 'Pay all ${m.label}' : '+ ${m.label}'),
                onPressed: c.lines.isEmpty ? null : () => c.payments.isEmpty ? c.payAllWith(m.code) : c.addPayment(m.code),
              ),
          ]),
          for (var i = 0; i < c.payments.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      initialValue: c.enabledCodes.contains(c.payments[i].methodCode) ? c.payments[i].methodCode : null,
                      items: [for (final m in c.enabledMethods) DropdownMenuItem(value: m.code, child: Text(m.label))],
                      onChanged: (v) => v == null ? null : c.setPaymentMethod(i, v),
                      decoration: const InputDecoration(labelText: 'Method'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      key: ValueKey('amt-$i-${c.payments[i].amountPaise}'),
                      initialValue: paiseToInput(c.payments[i].amountPaise),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹'),
                      onChanged: (v) => c.setPaymentAmount(i, parseRupeesToPaise(v) ?? 0),
                    ),
                  ),
                  IconButton(onPressed: () => c.removePayment(i), icon: const Icon(Icons.close), tooltip: 'Remove payment'),
                ]),
              ),
            ),
          if (c.payments.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                c.remaining == 0 ? 'Fully paid' : c.remaining > 0 ? 'Still to collect: ${formatPaise(c.remaining)}' : 'Over by ${formatPaise(-c.remaining)}',
                style: TrimText.title.copyWith(color: c.remaining == 0 ? p.success : p.danger),
              ),
            ),
          if (c.problems.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final e in c.problems) Text('• $e', style: TrimText.bodySmall.copyWith(color: p.danger, fontWeight: FontWeight.w600)),
              ]),
            ),
          const SizedBox(height: 20),
          BigButton(label: 'Save bill · ${formatPaise(c.total)}', icon: Icons.check, busy: c.submitting.value, onPressed: c.submit),
        ]));
  }
}

class _BillDone extends StatelessWidget {
  const _BillDone(this.c);
  final BillController c;
  @override
  Widget build(BuildContext context) {
    final inv = c.invoice.value!;
    final p = pal(context);
    final labels = {for (final m in c.methods) m.code: m.label};
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.check_circle, size: 96, color: p.success),
        const SizedBox(height: 12),
        Text('Bill saved', style: Theme.of(context).textTheme.headlineLarge),
        Text('${inv.invoiceNo} · ${formatPaise(inv.totalPaise)}', style: TrimText.title),
        const SizedBox(height: 32),
        BigButton(label: 'Share PDF', icon: Icons.share, onPressed: () => shareInvoicePdf(inv, labels: labels)),
        const SizedBox(height: 12),
        BigButton(label: 'Done', outlined: true, onPressed: Get.back),
      ]),
    );
  }
}
