import 'package:intl/intl.dart';

/// Indian grouping: 1234567 -> 12,34,567.
String groupIndian(int n) {
  final s = n.abs().toString();
  final sign = n < 0 ? '-' : '';
  if (s.length <= 3) return '$sign$s';
  var head = s.substring(0, s.length - 3);
  final parts = <String>[];
  while (head.length > 2) {
    parts.insert(0, head.substring(head.length - 2));
    head = head.substring(0, head.length - 2);
  }
  if (head.isNotEmpty) parts.insert(0, head);
  return '$sign${parts.join(',')},${s.substring(s.length - 3)}';
}

/// Paise to rupees; paise are shown only when there are any.
String rupees(int paise) {
  final a = paise.abs();
  final frac = a % 100;
  final whole = groupIndian(a ~/ 100);
  return '${paise < 0 ? '-' : ''}₹$whole${frac == 0 ? '' : '.${frac.toString().padLeft(2, '0')}'}';
}

String quantityText(num q) {
  if (q == q.roundToDouble()) return groupIndian(q.round());
  return q.toString().contains('.') ? q.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '') : '$q';
}

DateTime? parseDay(String? ymd) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(ymd ?? '');
  if (m == null) return null;
  return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

/// Calendar days from [now] to [day], immune to the time of day.
int daysUntil(DateTime day, DateTime now) =>
    DateTime.utc(day.year, day.month, day.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;

String weekday(DateTime d, String locale) => DateFormat.EEEE(locale).format(d);

/// "5 Dec", with the year only when it is not this year.
String shortDate(DateTime d, String locale, DateTime now) =>
    '${d.day} ${DateFormat.MMM(locale).format(d)}${d.year == now.year ? '' : ' ${d.year}'}';

/// Accepts a bare 10-digit Indian number or a full +number; null when neither.
String? normalisePhone(String raw) {
  final s = raw.replaceAll(RegExp(r'[\s\-()]'), '');
  if (RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(s)) return s;
  if (RegExp(r'^0?[6-9]\d{9}$').hasMatch(s)) return '+91${s.substring(s.length - 10)}';
  if (RegExp(r'^91[6-9]\d{9}$').hasMatch(s)) return '+$s';
  return null;
}

/// Pulls the token out of a pasted guest link or route; null when it is not one.
String? guestTokenFrom(String s) {
  final m = RegExp(r'(?:^|#|/)/?guest/([^/?#\s]+)').firstMatch(s.trim());
  return m == null ? null : Uri.decodeComponent(m[1]!);
}
