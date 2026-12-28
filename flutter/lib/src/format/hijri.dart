import 'crud_text.dart';
import 'hijri_table.g.dart';

const _firstYear = 1318;
final _start = DateTime.utc(1900, 4, 30);
final _yearStarts = _buildYearStarts();

List<int> _buildYearStarts() {
  final starts = <int>[0];
  for (var i = 0; i < hijriMonths.length; i++) {
    var days = 0;
    for (var m = 1; m <= 12; m++) {
      days += _length(i, m);
    }
    starts.add(starts.last + days);
  }
  return starts;
}

int _length(int yearIndex, int month) => 29 + (hijriMonths[yearIndex] >> (month - 1) & 1);

/// An Umm al-Qura date, 1318 to 1500 (1900-04-30 to 2077-11-16), the same range as the web UIs.
class HijriDate {
  const HijriDate(this.year, this.month, this.day);

  final int year, month, day;

  /// The first and last Gregorian days this calendar covers.
  static DateTime get first => _start;
  static DateTime get last => _start.add(Duration(days: _yearStarts.last - 1));

  /// The Hijri date of a Gregorian day (its time and zone are ignored), or null outside the range.
  static HijriDate? fromGregorian(DateTime date) {
    var days = DateTime.utc(date.year, date.month, date.day).difference(_start).inDays;
    if (days < 0 || days >= _yearStarts.last) return null;
    var year = days ~/ 354;
    if (year >= hijriMonths.length) year = hijriMonths.length - 1;
    while (_yearStarts[year] > days) {
      year--;
    }
    while (_yearStarts[year + 1] <= days) {
      year++;
    }
    days -= _yearStarts[year];
    var month = 1;
    while (days >= _length(year, month)) {
      days -= _length(year, month++);
    }
    return HijriDate(year + _firstYear, month, days + 1);
  }

  /// Days in a month (29 or 30), or 0 outside the range.
  static int daysInMonth(int year, int month) {
    final index = year - _firstYear;
    return index < 0 || index >= hijriMonths.length || month < 1 || month > 12 ? 0 : _length(index, month);
  }

  /// Reads typed text: `1447/06/15`, `15-6-1447`, Arabic digits, an optional `AH` or `هـ`. Null when it isn't a valid date.
  static HijriDate? parse(String? text) {
    final match = _typed.firstMatch(latinDigits(text ?? ''));
    if (match == null) return null;
    final a = match[1]!, month = int.parse(match[2]!), c = match[3]!;
    final date = a.length == 4
        ? HijriDate(int.parse(a), month, int.parse(c))
        : c.length == 4
            ? HijriDate(int.parse(c), month, int.parse(a))
            : null;
    return date?.toGregorian() == null ? null : date;
  }

  static final _typed = RegExp(r'^\s*(\d{1,4})\s*[/\-.]\s*(\d{1,2})\s*[/\-.]\s*(\d{1,4})\s*(?:AH|هـ|ه)?\s*$', caseSensitive: false);

  /// The Gregorian day (UTC midnight), or null when the date doesn't exist, such as day 30 of a 29-day month.
  DateTime? toGregorian() {
    if (day < 1 || day > daysInMonth(year, month)) return null;
    final index = year - _firstYear;
    var days = _yearStarts[index] + day - 1;
    for (var m = 1; m < month; m++) {
      days += _length(index, m);
    }
    return _start.add(Duration(days: days));
  }

  /// The first day of the month [delta] months away.
  HijriDate addMonths(int delta) {
    final index = year * 12 + month - 1 + delta;
    return HijriDate(index ~/ 12, index % 12 + 1, 1);
  }

  /// The month's name, in Arabic for `ar*` cultures.
  static String monthName(int month, String? culture) => (isArabic(culture) ? _arabic : _english)[month - 1];

  /// `yyyy/MM/dd`.
  @override
  String toString() => '${'$year'.padLeft(4, '0')}/${'$month'.padLeft(2, '0')}/${'$day'.padLeft(2, '0')}';

  @override
  bool operator ==(Object other) => other is HijriDate && other.year == year && other.month == month && other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);
}

const _english = ['Muharram', 'Safar', 'Rabi al-Awwal', 'Rabi al-Thani', 'Jumada al-Ula', 'Jumada al-Akhirah', 'Rajab', "Sha'ban", 'Ramadan', 'Shawwal', 'Dhu al-Qadah', 'Dhu al-Hijjah'];
const _arabic = ['محرم', 'صفر', 'ربيع الأول', 'ربيع الآخر', 'جمادى الأولى', 'جمادى الآخرة', 'رجب', 'شعبان', 'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة'];
