import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile/src/format/crud_format.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

const hijri = PageSchema(page: 'p', title: 'P', itemTitle: 'P', hijri: true);
const gregorian = PageSchema(page: 'p', title: 'P', itemTitle: 'P');
DateTime riyadh(DateTime utc) => utc.add(const Duration(hours: 3));

String show(Object? value, String type, {String? format, PageSchema schema = gregorian, List<LookupItem>? choices}) =>
    display(value, ColumnSchema(name: 'x', title: 'X', type: type, format: format, choices: choices), schema, toZone: riyadh);

void main() {
  setUpAll(initializeDateFormatting);

  // The same cases as the web UIs (Attritect.Pro.Ui/core), so every UI shows the same text.
  test('query string', () {
    expect(
      queryString(page: 2, size: 20, sort: const SortSchema('name', descending: true), filters: {'name': 'a b', 'price.from': '5', 'empty': ' '}),
      '?page=2&size=20&sort=name:desc&f.name=a%20b&f.price.from=5',
    );
  });

  test('values', () {
    expect(show(true, 'boolean'), '✓');
    expect(show(false, 'boolean'), '');
    expect(show(null, 'string'), '');
    const choices = [LookupItem('1', 'Low'), LookupItem('3', 'Very high')];
    expect(show(3, 'enum', choices: choices), 'Very high');
    expect(show(7, 'enum', choices: choices), '7');
  });

  test('numbers', () {
    expect(show(1234.5, 'number', format: 'N2'), '1,234.50');
    expect(formatNumber(1234.5, 'N0', 'en'), '1,235');
    expect(formatNumber(1234.5, 'N2', 'de'), '1.234,50');
    expect(formatNumber(1234.5, 'F2', 'en'), '1234.50');
    expect(formatNumber(0.256, 'P1', 'en'), '25.6%');
    expect(formatNumber(0.256, 'P', 'en'), '25.60%');
    expect(formatNumber(3.14159, '0.00', 'en'), '3.14');
  });

  test('dates in both calendars and the reader\'s zone', () {
    expect(show('2026-11-24', 'date', schema: hijri), '1448/06/14 AH');
    expect(show('2026-11-24', 'date'), '11/24/2026');
    expect(show('2026-11-24T23:11:00Z', 'dateTime', schema: hijri), '1448/06/15 AH 02:11');
    expect(show('2026-11-24T23:11:00+00:00', 'dateTime', schema: hijri), '1448/06/15 AH 02:11');
    expect(show('2026-11-24T23:11:00', 'dateTime', schema: hijri), '1448/06/14 AH 23:11');
    expect(show('not a date', 'date'), 'not a date');
  });

  test('Hijri: every day of the range converts there and back', () {
    var day = HijriDate.first;
    var count = 0;
    while (!day.isAfter(HijriDate.last)) {
      if (HijriDate.fromGregorian(day)!.toGregorian() != day) fail('$day');
      day = day.add(const Duration(days: 1));
      count++;
    }
    expect(count, 64850);
    expect(HijriDate.last, DateTime.utc(2077, 11, 16));
    expect(HijriDate.fromGregorian(DateTime.utc(1900, 4, 29)), isNull);
    expect(HijriDate.fromGregorian(DateTime.utc(2077, 11, 17)), isNull);
    expect(HijriDate.fromGregorian(DateTime(2025, 6, 26, 23, 59)), const HijriDate(1447, 1, 1));
  });

  test('Hijri: typed text', () {
    const expected = HijriDate(1447, 6, 15);
    for (final text in ['1447/06/15', '15-6-1447', '١٤٤٧/٠٦/١٥ هـ', '1447.6.15 AH']) {
      expect(HijriDate.parse(text), expected, reason: text);
    }
    for (final text in ['nonsense', '1447/13/01', '1447/02/30', '', null]) {
      expect(HijriDate.parse(text), isNull, reason: '$text');
    }
    expect(const HijriDate(1447, 12, 1).addMonths(1), const HijriDate(1448, 1, 1));
    expect(const HijriDate(1447, 1, 9).addMonths(-1), const HijriDate(1446, 12, 1));
  });
}
