import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:vaakku/data/format.dart';

void main() {
  test('rupees use Indian grouping', () {
    expect(rupees(0), '₹0');
    expect(rupees(210000), '₹2,100');
    expect(rupees(99900), '₹999');
    expect(rupees(1240000), '₹12,400');
    expect(rupees(12345600), '₹1,23,456');
    expect(rupees(123456789000), '₹1,23,45,67,890');
    expect(rupees(4250), '₹42.50');
    expect(rupees(105), '₹1.05');
    expect(rupees(-1240000), '-₹12,400');
  });

  test('quantities drop needless decimals', () {
    expect(quantityText(50), '50');
    expect(quantityText(50.0), '50');
    expect(quantityText(12.5), '12.5');
    expect(quantityText(0.125), '0.125');
    expect(quantityText(150000), '1,50,000');
  });

  test('dates', () async {
    await initializeDateFormatting();
    expect(parseDay('2026-12-05'), DateTime(2026, 12, 5));
    expect(parseDay('5 Dec'), isNull);
    expect(parseDay(null), isNull);
    final now = DateTime(2026, 12, 1, 23, 59);
    expect(daysUntil(DateTime(2026, 12, 2), now), 1);
    expect(daysUntil(DateTime(2026, 12, 1), now), 0);
    expect(daysUntil(DateTime(2026, 11, 30), now), -1);
    expect(weekday(DateTime(2026, 12, 5), 'en'), 'Saturday');
    expect(weekday(DateTime(2026, 12, 5), 'hi'), 'शनिवार');
    expect(shortDate(DateTime(2026, 12, 5), 'en', now), '5 Dec');
    expect(shortDate(DateTime(2027, 1, 2), 'en', now), '2 Jan 2027');
  });

  test('phone numbers', () {
    expect(normalisePhone('99999 00001'), '+919999900001');
    expect(normalisePhone('099999 00001'), '+919999900001');
    expect(normalisePhone('919999900001'), '+919999900001');
    expect(normalisePhone('+91 99999-00001'), '+919999900001');
    expect(normalisePhone('12345'), isNull);
    expect(normalisePhone(''), isNull);
  });

  test('guest links', () {
    expect(guestTokenFrom('/guest/abc'), 'abc');
    expect(guestTokenFrom('https://x.web.app/#/guest/a%2Bb'), 'a+b');
    expect(guestTokenFrom('/guest/abc?utm=1'), 'abc');
    expect(guestTokenFrom('K7Q2'), isNull);
    expect(guestTokenFrom('/guest/'), isNull);
  });

  test('every language has every string', () {
    Set<String> keys(String l) =>
        (jsonDecode(File('lib/l10n/app_$l.arb').readAsStringSync()) as Map<String, dynamic>).keys
            .where((k) => !k.startsWith('@'))
            .toSet();
    final en = keys('en');
    for (final l in ['ml', 'hi', 'ta']) {
      expect(keys(l), en, reason: l);
    }
  });
}
