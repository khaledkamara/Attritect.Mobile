import 'package:flutter/foundation.dart' show debugPrint;

import '../format/crud_text.dart';
import '../schema/page_schema.dart';

final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Checks one value against its field's rules. Returns the message to show, or null.
String? validateField(FieldSchema field, Object? value, String culture) {
  final text = value == null ? '' : '$value';
  if (text.trim().isEmpty) return field.required ? _message('required', culture, field) : null;
  if (field.maxLength case final max? when text.length > max) return _message('maxLength', culture, field, max);
  if (field.minLength case final min? when text.length < min) return _message('minLength', culture, field, min);
  if (field.type == 'integer' && value is! int || field.type == 'number' && value is! num) return _message('number', culture, field);
  if (value is num) {
    if (field.min case final min? when value < min) return _message('min', culture, field, min);
    if (field.max case final max? when value > max) return _message('max', culture, field, max);
  }
  final pattern = field.pattern == 'email' ? _email : field.pattern == null ? null : _patterns.putIfAbsent(field.pattern!, () => _compile(field.pattern!));
  if (pattern != null && !pattern.hasMatch(text)) {
    return _message('pattern', culture, field);
  }
  return null;
}

final _patterns = <String, RegExp?>{};

/// The pattern must cover the whole value, as in C#. Null when Dart can't read it (C# knows more): the server checks it then.
RegExp? _compile(String pattern) {
  for (final unicode in [true, false]) {
    try {
      return RegExp('^(?:$pattern)\$', unicode: unicode);
    } on FormatException {
      continue;
    }
  }
  debugPrint('Not checked here, Dart cannot read this pattern: $pattern');
  return null;
}

/// What a new row's field starts with, from the Dart class. Empty text, 0 and false mean "nothing entered yet", except as an
/// enum's value.
Object? startValue(FieldSchema field, CrudRow newRow) {
  final value = newRow[field.name];
  if (field.type == 'boolean' && !field.required) return value == true; // a switch nobody touched is off, not unknown
  return field.type != 'enum' && (value == '' || value == 0 || value == false) ? null : value;
}

/// Every broken rule of a row, by field name.
Map<String, List<String>> validateRow(PageSchema schema, CrudRow values) => {
      for (final field in schema.fields)
        if (!field.readOnly)
          if (validateField(field, values[field.name], schema.culture) case final message?) field.name: [message],
    };

String invalidMessage(FieldSchema field, String culture) => _message('pattern', culture, field);

String uniqueMessage(FieldSchema field, String culture) => _message('unique', culture, field);

const _messages = {
  'required': ('{0} is required.', '{0} مطلوب.'),
  'maxLength': ('{0} can have at most {1} characters.', 'الحد الأقصى لـ {0} هو {1} حرفًا.'),
  'minLength': ('{0} needs at least {1} characters.', 'الحد الأدنى لـ {0} هو {1} أحرف.'),
  'number': ('{0} must be a number.', 'يجب أن يكون {0} رقمًا.'),
  'min': ('{0} must be {1} or more.', 'يجب ألا يقل {0} عن {1}.'),
  'max': ('{0} must be {1} or less.', 'يجب ألا يزيد {0} عن {1}.'),
  'pattern': ("{0} isn't valid.", '{0} غير صالح.'),
  'unique': ('{0} is already used.', '{0} مستخدم من قبل.'),
};

String _message(String rule, String culture, FieldSchema field, [num? limit]) {
  final (english, arabic) = _messages[rule]!;
  return (isArabic(culture) ? arabic : english).replaceAll('{0}', field.label).replaceAll('{1}', '${limit ?? ''}');
}
