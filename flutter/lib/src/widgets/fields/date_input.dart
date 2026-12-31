import 'package:flutter/material.dart';

import '../../format/crud_format.dart';
import 'crud_input.dart';
import 'hijri_picker.dart';

/// A date, or a date and time. Opens the Hijri calendar when the page uses it; the saved value is always Gregorian.
class DateInput extends StatelessWidget {
  const DateInput(this.input, {super.key});

  final CrudInput input;

  Future<void> _choose(BuildContext context) async {
    final withTime = input.field.withTime;
    final current = DateTime.tryParse(input.value);
    final first = DateTime(1900), last = DateTime(2100);
    // C#'s empty date is the year 1: the calendar can't show it, so it opens at today.
    final start = current == null || current.isBefore(first) || current.isAfter(last) ? DateTime.now() : current;
    final day = input.schema.hijri
        ? await showHijriDatePicker(context, initial: start, culture: input.schema.culture)
        : await showDatePicker(context: context, initialDate: start, firstDate: first, lastDate: last);
    if (day == null || !context.mounted) return;
    final time = withTime ? await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(start)) : null;
    if (withTime && time == null) return;
    final chosen = DateTime(day.year, day.month, day.day, time?.hour ?? 0, time?.minute ?? 0).toIso8601String();
    input.onChanged(chosen.substring(0, withTime ? 16 : 10));
  }

  @override
  Widget build(BuildContext context) {
    final empty = input.value.isEmpty;
    final schema = input.schema;
    final text = empty ? '' : formatDate(input.value, withTime: input.field.withTime, hijri: schema.hijri, culture: schema.culture);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: input.enabled ? () => _choose(context) : null,
        child: InputDecorator(
          isEmpty: empty,
          decoration: input.decoration.copyWith(
            suffixIcon: empty || input.field.required || !input.enabled
                ? const Icon(Icons.calendar_today)
                : IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: MaterialLocalizations.of(context).clearButtonTooltip,
                    onPressed: () => input.onChanged(''),
                  ),
          ),
          child: Text(text),
        ),
      ),
    );
  }
}
