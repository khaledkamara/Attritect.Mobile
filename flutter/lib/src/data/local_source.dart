import 'dart:math';

import '../schema/page_schema.dart';
import 'crud_source.dart';
import 'validation.dart';

/// One condition of a search, ready to run: the operator, and the value in the type of the column.
class LocalFilter {
  const LocalFilter(this.name, this.op, this.value, {this.wholeDay = false});

  final String name, op;
  final Object value;

  /// Compare only the day: "to 5 March" includes all of 5 March, whatever the time stored with it.
  final bool wholeDay;
}

/// What sources on the phone share: the rules checked when saving, and the meaning of filters. Subclasses only store rows,
/// so every one behaves the same.
abstract class LocalSource extends CrudSource {
  LocalSource({required super.pages, super.texts});

  /// Adds objects without checking rules, such as sample data: `source.add(customersPage, [Customer()..name = 'Sara'])`.
  Future<void> add<T>(CrudPageDef<T> page, Iterable<T> items) => insertAll(page.schema.page, [
        for (final item in items) _withKey(page, page.toRow(item)),
      ]);

  /// Stores new rows. One without a key gets the next number.
  Future<List<Object>> insertAll(String page, List<CrudRow> rows);

  /// Writes some values of a row. False when it doesn't exist.
  Future<bool> change(String page, String id, CrudRow values);

  /// Whether another row than [id] has this value (letter case doesn't matter).
  Future<bool> taken(String page, String field, Object value, String? id);

  /// Removes a row and, first, the rows of its child pages. False when it doesn't exist.
  Future<bool> remove(String page, String id);

  @override
  Future<CrudResult<CrudRow>> save(String page, String? id, CrudRow values) async {
    final found = find(page);
    if (found == null) return const CrudResult.failed(404);
    final schema = found.schema.localized(culture, text);
    if (id == null ? !schema.permissions.create : !schema.permissions.update) return _forbidden();

    final errors = validateRow(schema, values);
    for (final field in schema.fields.where((f) => f.unique && !errors.containsKey(f.name))) {
      final value = values[field.name];
      if (value != null && value != '' && await taken(page, field.name, value as Object, id)) errors[field.name] = [uniqueMessage(field, culture)];
    }
    if (errors.isNotEmpty) return CrudResult.failed(400, errors: errors);

    // Only form fields are written, so a caller can't change anything else.
    final allowed = {for (final f in schema.fields) if (!f.readOnly && values.containsKey(f.name)) f.name: values[f.name]};
    if (id != null) return await change(page, id, allowed) ? get(page, id) : const CrudResult.failed(404);
    // A new row starts as the class does, so a property outside the form (such as a creation time) is stored too.
    final row = _withKey(found, {...?found.newRow?.call(), ...allowed});
    final key = (await insertAll(page, [row])).single;
    return get(page, '$key');
  }

  @override
  Future<CrudResult<void>> delete(String page, String id) async {
    final schema = find(page)?.schema;
    if (schema == null) return const CrudResult.failed(404);
    if (!schema.permissions.delete) return _forbidden();
    return await remove(page, id) ? const CrudResult.ok(null, 204) : const CrudResult.failed(404);
  }

  /// The search of a page as conditions, or null when nothing can match: a filter the page doesn't declare must not
  /// quietly show every row.
  List<LocalFilter>? conditions(PageSchema schema, Map<String, String> filters) {
    final result = <LocalFilter>[];
    for (final MapEntry(:key, value: typed) in filters.entries) {
      final text = typed.trim();
      if (text.isEmpty) continue;
      final range = key.endsWith('.from') || key.endsWith('.to');
      final name = range ? key.substring(0, key.lastIndexOf('.')) : key;
      final search = schema.search.where((s) => s.name == name).firstOrNull;
      if (search == null && name != schema.parentField) return null;
      final op = range ? (key.endsWith('.from') ? 'gte' : 'lte') : search?.op ?? 'eq';
      final type = search?.type ?? 'integer';
      final Object value = switch (type) {
        'boolean' => text == 'true',
        'integer' || 'number' || 'enum' => num.tryParse(text) ?? text,
        _ => text,
      };
      result.add(LocalFilter(name, op, value, wholeDay: op == 'lte' && text.length == 10 && type.startsWith('date')));
    }
    return result;
  }

  CrudResult<T> _forbidden<T>() => CrudResult.failed(403, message: text('Forbidden'));

  /// A number key of 0 means "give it one"; an empty text key gets a random one.
  static CrudRow _withKey(CrudPageDef<Object?> page, CrudRow row) {
    final key = page.schema.key;
    if (row[key] == 0) return row..remove(key);
    if (row[key] == '') row[key] = [for (var i = 0; i < 4; i++) _random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0')].join();
    return row;
  }

  static final _random = Random.secure();
}
