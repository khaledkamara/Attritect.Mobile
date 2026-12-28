import 'package:intl/intl.dart';

import '../schema/page_schema.dart';
import 'hijri.dart';

/// Turns a UTC time into the time to show. The default is the phone's own zone.
typedef ToZone = DateTime Function(DateTime utc);

/// `?page=&size=&sort=&f.x=` for a list request: the same query the web UIs send. Empty filters are left out.
String queryString({required int page, required int size, SortSchema? sort, Map<String, String> filters = const {}}) => [
      '?page=$page&size=$size',
      if (sort != null) 'sort=${Uri.encodeComponent(sort.name)}:${sort.descending ? 'desc' : 'asc'}',
      for (final MapEntry(:key, :value) in filters.entries)
        if (value.trim().isNotEmpty) 'f.${Uri.encodeComponent(key)}=${Uri.encodeComponent(value)}',
    ].join('&');

/// A row value as plain text.
String asText(Object? value) => value is String || value is num || value is bool ? '$value' : '';

/// A row value as people read it: enum labels, a check mark for true, formatted numbers, dates in the schema's calendar.
String display(Object? value, ColumnSchema column, PageSchema schema, {ToZone? toZone}) {
  if (value == null || value == false) return '';
  if (column.choices != null) {
    final text = asText(value);
    for (final choice in column.choices!) {
      if (choice.value == text) return choice.text;
    }
  }
  if (value == true) return '✓';
  if (value is num) return formatNumber(value, column.format, schema.culture);
  if (column.type == 'date' || column.type == 'dateTime') {
    return formatDate(asText(value), withTime: column.type == 'dateTime', hijri: schema.hijri, culture: schema.culture, toZone: toZone);
  }
  return asText(value);
}

// Building a formatter costs far more than using one, so each combination is built once.
final _numbers = <String, NumberFormat>{};
final _dates = <String, DateFormat>{};

final _standard = RegExp(r'^([NnFfCcPp])(\d*)$');
final _custom = RegExp(r'^0(?:\.(0+))?$');

/// The number formats the engine uses: `N2`/`C2` (grouped), `F2` (plain), `P1` (percent) and `0.00`.
String formatNumber(num value, String? format, String culture) {
  if (format == null) return '$value';
  final cached = _numbers['$culture|$format'];
  if (cached != null) return cached.format(value);

  final standard = _standard.firstMatch(format);
  final custom = standard == null ? _custom.firstMatch(format) : null;
  if (standard == null && custom == null) return '$value';
  final digits = standard == null
      ? custom![1]?.length ?? 0
      : standard[2]!.isEmpty
          ? 2
          : int.parse(standard[2]!);
  final kind = standard?[1]!.toUpperCase() ?? 'F';
  final locale = intlLocale(culture, NumberFormat.localeExists);
  final result = kind == 'P' ? NumberFormat.percentPattern(locale) : NumberFormat.decimalPattern(locale);
  result
    ..minimumFractionDigits = digits
    ..maximumFractionDigits = digits;
  if (kind == 'F') result.turnOffGrouping();
  return (_numbers['$culture|$format'] = result).format(value);
}

final _marked = RegExp(r'(?:[zZ]|[+-]\d{2}:?\d{2})$');

/// A date or date-time in the schema's calendar; Hijri as `yyyy/MM/dd AH`. Times with a UTC marker or an offset are
/// moved to the reader's zone; times without one are shown as stored.
String formatDate(String text, {required bool withTime, required bool hijri, required String culture, ToZone? toZone}) {
  var date = DateTime.tryParse(text);
  if (date == null) return text;
  if (withTime && text.length > 10 && _marked.hasMatch(text)) date = (toZone ?? (utc) => utc.toLocal())(date.toUtc());
  if (hijri) {
    final day = HijriDate.fromGregorian(date);
    if (day != null) return withTime ? '$day AH ${_two(date.hour)}:${_two(date.minute)}' : '$day AH';
  }
  final format = _dates['$culture|$withTime'] ??= _dateFormat(intlLocale(culture, DateFormat.localeExists), withTime);
  return format.format(date);
}

DateFormat _dateFormat(String locale, bool withTime) => withTime ? DateFormat.yMd(locale).add_jm() : DateFormat.yMd(locale);

String _two(int value) => '$value'.padLeft(2, '0');

/// The locale `intl` knows for a culture: exact, else its language, else English.
String intlLocale(String culture, bool Function(String) exists) {
  final name = Intl.canonicalizedLocale(culture);
  if (exists(name)) return name;
  final language = name.split('_').first;
  return exists(language) ? language : 'en';
}
