import 'dart:convert';

import '../format/crud_format.dart';
import '../format/crud_text.dart';
import '../schema/page_schema.dart';
import 'crud_files.dart';
import 'crud_source.dart';
import 'csv.dart';
import 'local_source.dart';
import 'validation.dart';

CrudFile _file(PageSchema schema, Iterable<List<Object?>> rows) {
  final today = DateTime.now().toIso8601String().substring(0, 10);
  return CrudFile('${schema.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')}-$today.csv', utf8.encode(writeCsv(rows)));
}

/// The rows of a list, with every column and form field, so the file can be changed and imported again.
Future<CrudResult<CrudFile>> exportCsv(LocalSource source, String page, CrudQuery query) async {
  final schema = (await source.schema(page)).value;
  if (schema == null) return const CrudResult.failed(404);
  final fields = [
    for (final c in schema.columns) FieldSchema(name: c.name, label: c.title, type: c.type, choices: c.choices, lookupPage: _field(schema, c.name)?.lookupPage),
    for (final f in schema.fields) if (!schema.columns.any((c) => c.name == f.name)) f,
  ];
  final rows = (await source.list(page, CrudQuery(size: LocalSource.all, sort: query.sort, filters: query.filters))).value!.items;
  final names = <String, Map<String, String>>{};
  for (final field in fields.where((f) => f.lookupPage != null)) {
    final ids = {for (final row in rows) asText(row[field.name])}.toList();
    for (var i = 0; i < ids.length; i += 500) {
      final part = ids.skip(i).take(500).toList();
      (names[field.name] ??= {}).addAll({for (final item in (await source.lookup(field.lookupPage!, ids: part, take: 500)).value!) item.value: item.text});
    }
  }
  Object? cell(CrudRow row, FieldSchema field) {
    final value = row[field.name] as Object?, text = '${value ?? ''}';
    final chosen = names[field.name]?[text] ?? field.choices?.where((c) => c.value == text).firstOrNull?.text;
    if (chosen != null) return chosen;
    return switch (field.type) {
      'date' when text.length >= 10 => text.substring(0, 10),
      'dateTime' when text.length >= 19 => text.substring(0, 19).replaceFirst('T', ' '),
      _ => value,
    };
  }

  return CrudResult.ok(_file(schema, [
    [for (final f in fields) f.label],
    for (final row in rows) [for (final f in fields) cell(row, f)],
  ]));
}

Future<CrudResult<CrudFile>> csvTemplate(LocalSource source, String page) async {
  final schema = (await source.schema(page)).value;
  if (schema == null) return const CrudResult.failed(404);
  return CrudResult.ok(_file(schema, [
    [for (final f in schema.fields) if (!f.readOnly && f.name != schema.parentField) f.label],
  ]));
}

FieldSchema? _field(PageSchema schema, String name) => schema.fields.where((f) => f.name == name).firstOrNull;

/// Checks every row first, then stores them all together. The answer has the same shape as the server's.
Future<CrudResult<CrudRow>> importCsv(
  LocalSource source,
  String page,
  CrudFile file, {
  required bool dryRun,
  required Map<String, String> fixed,
  required bool validRows,
  required String? match,
}) async {
  final schema = (await source.schema(page)).value;
  if (schema == null) return const CrudResult.failed(404);
  if (!schema.permissions.create || match != null && !schema.permissions.update) return CrudResult.failed(403, message: source.text('Forbidden'));
  if (!file.name.toLowerCase().endsWith('.csv')) return CrudResult.failed(400, message: source.text('CSV only'));

  final rows = readCsv(utf8.decode(file.bytes, allowMalformed: true));
  final headers = rows.isEmpty ? const <String>[] : [for (final h in rows.removeAt(0).$2) h.trim()];
  bool named(String header, Iterable<String?> names) => header.isNotEmpty && names.any((n) => n?.toLowerCase() == header.toLowerCase());
  String? title(String name) => schema.columns.where((c) => c.name == name).firstOrNull?.title;
  final columns = <int, FieldSchema>{};
  for (final field in schema.fields.where((f) => !f.readOnly && !fixed.containsKey(f.name))) {
    final index = headers.indexWhere((h) => named(h, [field.label, field.name, title(field.name)]));
    if (index >= 0) columns.putIfAbsent(index, () => field);
  }
  final key = match != schema.key ? -1 : headers.indexWhere((h) => named(h, [schema.key, title(schema.key), source.text('ID')]));

  final errors = <CrudRow>[], ready = <(String?, CrudRow)>[], seen = <String>{};
  var failed = 0;
  if (columns.isEmpty) {
    failed = rows.isEmpty ? 1 : rows.length;
    errors.add({'row': 0, 'message': source.text('No matching columns')});
    rows.clear();
  }
  final lookups = <String, (String?, String?)>{};
  for (final (line, cells) in rows) {
    final found = <String, List<String>>{}, typed = <String, Object?>{};
    for (final MapEntry(key: index, value: field) in columns.entries) {
      final text = index < cells.length ? cells[index].trim() : '';
      final (problem, value) = await _value(source, field, text, lookups, invalidMessage(field, schema.culture));
      problem == null ? typed[field.name] = value : found[field.name] = [problem];
    }
    for (final MapEntry(key: name, :value) in fixed.entries) {
      typed[name] = _field(schema, name)?.toJson(value) ?? value;
    }

    // The row to change, or null for a new one.
    String? id;
    if (key >= 0) {
      final text = key < cells.length ? cells[key].trim() : '';
      if (text.isNotEmpty && (await source.get(page, text)).ok) id = text;
    } else if (match != null && match != schema.key) {
      final value = typed[match];
      if (value != null && value != '') id = await source.holder(page, match, value);
    }
    final start = id == null ? source.find(page)!.newRow?.call() ?? const <String, dynamic>{} : (await source.get(page, id)).value!;
    final values = {
      for (final f in schema.fields)
        if (!f.readOnly)
          // An empty cell leaves a new row with what the class starts with, and empties an old one.
          f.name: typed.containsKey(f.name) && (id != null || typed[f.name] != null && typed[f.name] != '')
              ? typed[f.name]
              : id == null ? startValue(f, start) : start[f.name],
    };
    for (final MapEntry(key: name, value: messages) in (await source.check(schema, id, values)).entries) {
      found.putIfAbsent(name, () => messages);
    }
    for (final field in schema.fields.where((f) => f.unique)) {
      final value = values[field.name];
      if (value != null && value != '' && !seen.add('${field.name}\n$value'.toLowerCase())) found.putIfAbsent(field.name, () => [uniqueMessage(field, schema.culture)]);
    }
    if (id != null && !seen.add('\n$id')) found.putIfAbsent(schema.key, () => [source.text('Already there')]);
    if (found.isEmpty) {
      ready.add((id, {for (final e in values.entries) if (e.value != null || id != null) e.key: e.value}));
    } else {
      failed++;
      errors.addAll([for (final e in found.entries) {'row': line, 'field': e.key, 'message': e.value.first}]);
    }
  }

  final keep = !dryRun && ready.isNotEmpty && (failed == 0 || validRows);
  if (keep) {
    final problem = await source.together(() async {
      for (final (id, values) in ready) {
        final result = await source.save(page, id, values);
        if (!result.ok) return result;
      }
      return null;
    });
    if (problem != null) return problem;
  }
  final updated = ready.where((r) => r.$1 != null).length;
  return CrudResult.ok({
    'dryRun': dryRun,
    'imported': keep,
    'rows': rows.length,
    'failed': failed,
    'created': keep || dryRun ? ready.length - updated : 0,
    'updated': keep || dryRun ? updated : 0,
    'errors': errors,
    'unknownColumns': [for (final (i, h) in headers.indexed) if (h.isNotEmpty && i != key && !columns.containsKey(i)) h],
    'missingColumns': [for (final f in schema.fields) if (f.required && !f.readOnly && !fixed.containsKey(f.name) && !columns.containsValue(f)) f.label],
  });
}

/// What is wrong with the text of a cell ([invalid] when it can't be read), and otherwise the value to store.
Future<(String?, Object?)> _value(LocalSource source, FieldSchema field, String text, Map<String, (String?, String?)> lookups, String invalid) async {
  if (text.isEmpty) return (null, field.toJson(''));
  final wanted = text.toLowerCase();
  if (field.choices case final choices?) {
    final choice = choices.where((c) => c.text.toLowerCase() == wanted || c.value == text).firstOrNull;
    return choice == null ? (invalid, null) : (null, field.toJson(choice.value));
  }
  if (field.lookupPage case final page?) {
    if (!lookups.containsKey('$page\n$wanted')) {
      final named = (await source.lookup(page, search: text, take: LocalSource.all)).value!.where((i) => i.text.toLowerCase() == wanted).toList();
      lookups['$page\n$wanted'] = switch (named) {
        [] => (await source.get(page, text)).ok ? (null, text) : (invalid, null),
        [final one] => (null, one.value),
        _ => ('${field.label}: ${source.text('Several match')}', null),
      };
    }
    final (problem, id) = lookups['$page\n$wanted']!;
    return (problem, id == null ? null : field.toJson(id));
  }
  final plain = latinDigits(text);
  switch (field.type) {
    case 'boolean':
      final yes = const {'true', '1', 'yes', '✓', 'نعم'}.contains(wanted), no = const {'false', '0', 'no', '✗', 'لا'}.contains(wanted);
      return (yes || no ? null : invalid, yes);
    case 'date' || 'dateTime':
      final date = DateTime.tryParse(plain.replaceAll('/', '-'));
      // Dart reads February 30 as March 2.
      final day = RegExp(r'^\d{4}\D?\d\d\D?(\d\d)').firstMatch(plain)?[1], month = RegExp(r'^\d{4}\D?(\d\d)').firstMatch(plain)?[1];
      if (date == null || day == null || DateTime.utc(int.parse(plain.substring(0, 4)), int.parse(month!), int.parse(day)).day != int.parse(day)) return (invalid, null);
      return (null, field.type == 'date' ? date.toIso8601String().substring(0, 10) : date.toIso8601String());
    case 'integer' || 'number':
      return (null, field.toJson(plain.replaceAll('٫', '.'))); // text that is no number stays text, and the rules say so
  }
  return (null, text);
}
