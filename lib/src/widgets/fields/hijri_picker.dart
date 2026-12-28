import 'package:flutter/material.dart';

import '../../format/hijri.dart';

/// Chooses a day in the Umm al-Qura calendar. Gives the Gregorian day, or null when closed.
Future<DateTime?> showHijriDatePicker(BuildContext context, {required DateTime initial, required String culture}) =>
    showDialog<DateTime>(context: context, builder: (_) => _HijriPicker(HijriDate.fromGregorian(initial), culture));

class _HijriPicker extends StatefulWidget {
  const _HijriPicker(this.initial, this.culture);

  final HijriDate? initial;
  final String culture;

  @override
  State<_HijriPicker> createState() => _HijriPickerState();
}

class _HijriPickerState extends State<_HijriPicker> {
  late HijriDate _day = widget.initial ?? HijriDate.fromGregorian(DateTime.now())!;

  /// Another month or year, keeping the day when that month has it.
  void _go(int year, int month) {
    final length = HijriDate.daysInMonth(year, month);
    if (length > 0) setState(() => _day = HijriDate(year, month, _day.day > length ? length : _day.day));
  }

  @override
  Widget build(BuildContext context) {
    final words = MaterialLocalizations.of(context);
    final first = HijriDate(_day.year, _day.month, 1).toGregorian()!;
    final blanks = (first.weekday % 7 - words.firstDayOfWeekIndex + 7) % 7;
    final next = _day.addMonths(1), previous = _day.addMonths(-1);

    return AlertDialog(
      contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(icon: const Icon(Icons.chevron_left), tooltip: words.previousMonthTooltip, onPressed: () => _go(previous.year, previous.month)),
                Expanded(child: Center(child: Text(HijriDate.monthName(_day.month, widget.culture)))),
                IconButton(icon: const Icon(Icons.chevron_right), tooltip: words.nextMonthTooltip, onPressed: () => _go(next.year, next.month)),
                // Birth dates are far away: the year has its own list.
                DropdownButton<int>(
                  value: _day.year,
                  menuMaxHeight: 320,
                  underline: const SizedBox.shrink(),
                  items: [for (var y = 1318; y <= 1500; y++) DropdownMenuItem(value: y, child: Text('$y'))],
                  onChanged: (year) => _go(year!, _day.month),
                ),
              ],
            ),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (var i = 0; i < 7; i++) Center(child: Text(words.narrowWeekdays[(words.firstDayOfWeekIndex + i) % 7])),
                for (var i = 0; i < blanks; i++) const SizedBox.shrink(),
                for (var day = 1; day <= HijriDate.daysInMonth(_day.year, _day.month); day++) _cell(context, day),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(words.cancelButtonLabel)),
        TextButton(onPressed: () => Navigator.pop(context, _day.toGregorian()), child: Text(words.okButtonLabel)),
      ],
    );
  }

  Widget _cell(BuildContext context, int day) {
    final colors = Theme.of(context).colorScheme;
    final chosen = day == _day.day;
    return Semantics(
      selected: chosen,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => setState(() => _day = HijriDate(_day.year, _day.month, day)),
        child: DecoratedBox(
          decoration: BoxDecoration(shape: BoxShape.circle, color: chosen ? colors.primary : null),
          child: Center(child: Text('$day', style: TextStyle(color: chosen ? colors.onPrimary : null))),
        ),
      ),
    );
  }
}
