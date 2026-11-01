import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/format.dart';
import '../data/models.dart';

/// Builds the bill PDF (plain receipt: salon logo, items, discount, payments,
/// footer). It is NOT a GST tax invoice. PDF core fonts have no rupee glyph so
/// amounts print as "Rs.".
class BillPdf {
  static Future<Uint8List> build({
    required Invoice invoice,
    required SalonProfile salon,
    Uint8List? logo,
    Map<String, String> methodLabels = const {},
  }) async {
    final doc = pw.Document(title: invoice.invoiceNo, author: salon.name);
    pw.MemoryImage? logoImg;
    if (logo != null && logo.isNotEmpty) {
      try {
        logoImg = pw.MemoryImage(logo);
      } catch (_) {}
    }
    final dateStr = DateFormat('d MMM yyyy, h:mm a').format(invoice.createdAt.toLocal());
    final bold = pw.TextStyle(fontWeight: pw.FontWeight.bold);

    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a5,
      margin: const pw.EdgeInsets.all(28),
      build: (c) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
          if (logoImg != null) pw.Container(width: 48, height: 48, margin: const pw.EdgeInsets.only(right: 12), child: pw.Image(logoImg)),
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(salon.name, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
              if (salon.addressText.isNotEmpty) pw.Text(salon.addressText, style: const pw.TextStyle(fontSize: 9)),
              if ((salon.phone ?? '').isNotEmpty) pw.Text(salon.phone!, style: const pw.TextStyle(fontSize: 9)),
            ]),
          ),
        ]),
        pw.SizedBox(height: 14),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Text('Bill ${invoice.invoiceNo}', style: bold),
          pw.Text(dateStr, style: const pw.TextStyle(fontSize: 10)),
        ]),
        pw.Text('Customer: ${invoice.customerName}${(invoice.customerPhone ?? '').isEmpty ? '' : '  ${invoice.customerPhone}'}',
            style: const pw.TextStyle(fontSize: 10)),
        if (invoice.isVoid)
          pw.Padding(
              padding: const pw.EdgeInsets.only(top: 4),
              child: pw.Text('VOID${invoice.voidedReason == null ? '' : ' - ${invoice.voidedReason}'}',
                  style: pw.TextStyle(color: PdfColors.red, fontWeight: pw.FontWeight.bold))),
        pw.SizedBox(height: 10),
        pw.TableHelper.fromTextArray(
          headers: ['Item', 'Qty', 'Price', 'Amount'],
          data: [
            for (final i in invoice.items)
              [i.name, '${i.qty}', formatPaisePlain(i.unitPricePaise), formatPaisePlain(i.totalPaise)],
          ],
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
          cellStyle: const pw.TextStyle(fontSize: 10),
          cellAlignments: {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight},
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
        ),
        pw.SizedBox(height: 8),
        _kv('Subtotal', formatPaisePlain(invoice.subtotalPaise)),
        if (invoice.discountPaise > 0) _kv('Discount', '- ${formatPaisePlain(invoice.discountPaise)}'),
        if (invoice.taxPaise > 0) _kv('Tax', formatPaisePlain(invoice.taxPaise)),
        pw.Divider(),
        _kv('Total', formatPaisePlain(invoice.totalPaise), strong: true),
        pw.SizedBox(height: 6),
        for (final p in invoice.payments)
          _kv('Paid via ${methodLabels[p.methodCode] ?? p.methodCode}${(p.reference ?? '').isEmpty ? '' : ' (${p.reference})'}',
              formatPaisePlain(p.amountPaise)),
        pw.Spacer(),
        pw.Center(
            child: pw.Text((salon.billFooter ?? '').isEmpty ? 'Thank you! Visit again.' : salon.billFooter!,
                style: const pw.TextStyle(fontSize: 10), textAlign: pw.TextAlign.center)),
        pw.SizedBox(height: 4),
        pw.Center(child: pw.Text('Powered by Trim', style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600))),
      ]),
    ));
    return doc.save();
  }

  static pw.Widget _kv(String k, String v, {bool strong = false}) {
    final st = pw.TextStyle(fontSize: strong ? 13 : 10, fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal);
    return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [pw.Text(k, style: st), pw.Text(v, style: st)]));
  }

  /// Opens the system share sheet with the PDF.
  static Future<void> share(Uint8List bytes, String invoiceNo) =>
      Printing.sharePdf(bytes: bytes, filename: '$invoiceNo.pdf');
}
