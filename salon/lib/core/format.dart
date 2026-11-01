import 'package:intl/intl.dart';

/// Integer paise -> "₹1,299" or "₹1,299.50".
String formatPaise(int paise) {
  final neg = paise < 0;
  final abs = paise.abs();
  final rupees = abs ~/ 100;
  final rem = abs % 100;
  final f = NumberFormat.decimalPattern('en_IN');
  final s = rem == 0 ? f.format(rupees) : '${f.format(rupees)}.${rem.toString().padLeft(2, '0')}';
  return '${neg ? '-' : ''}₹$s';
}

/// PDF core fonts have no rupee glyph, so PDFs use "Rs.".
String formatPaisePlain(int paise) => formatPaise(paise).replaceFirst('₹', 'Rs. ');

/// Parse user text like "499" or "499.50" into paise, null if invalid.
int? parseRupeesToPaise(String input) {
  final t = input.trim().replaceAll(',', '');
  if (t.isEmpty) return null;
  final m = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(t);
  if (m == null) return null;
  final r = int.parse(m.group(1)!);
  final p = m.group(2) == null ? 0 : int.parse(m.group(2)!.padRight(2, '0'));
  return r * 100 + p;
}

String paiseToInput(int paise) =>
    paise % 100 == 0 ? '${paise ~/ 100}' : (paise / 100).toStringAsFixed(2);

String fmtTime(DateTime d) => DateFormat('h:mm a').format(d.toLocal());
String fmtDate(DateTime d) => DateFormat('EEE, d MMM').format(d.toLocal());
String fmtDateTime(DateTime d) => DateFormat('d MMM, h:mm a').format(d.toLocal());
String isoDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

String fmtDuration(int min) {
  if (min < 60) return '$min min';
  final h = min ~/ 60, m = min % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return (parts.first[0] + parts.last[0]).toUpperCase();
}
