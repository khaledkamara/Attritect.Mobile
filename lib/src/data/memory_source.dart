import '../schema/page_schema.dart';
import 'crud_source.dart';
import 'validation.dart';

/// Keeps rows in memory: for demos, tests and trying a design before there is a server. Rows are lost when the app closes.
class MemorySource extends CrudSource {
  MemorySource({required super.pages, super.texts, Map<String, List<CrudRow>> rows = const {}}) {
    for (final MapEntry(:key, value: list) in rows.entries) {
      for (final row in list) {
        _insert(key, row);
      }
    }
  }

  final _tables = <String, Map<String, CrudRow>>{};
  final _lastId = <String, int>{};

  /// Adds objects, such as sample data: `source.add(customersPage, [Customer()..name = 'Sara'])`.
  void add<T>(CrudPageDef<T> page, Iterable<T> items) {
    for (final item in items) {
      final row = page.toRow(item);
      if (row[page.schema.key] == 0) row.remove(page.schema.key);
      _insert(page.schema.page, row);
    }
  }

  @override
  Future<CrudResult<CrudRows>> list(String page, CrudQuery query) async {
    final schema = find(page)?.schema;
    if (schema == null) return const CrudResult.failed(404);
    final tests = [for (final MapEntry(:key, :value) in query.filters.entries) if (value.trim().isNotEmpty) _test(schema, key, value.trim())];
    final rows = [for (final row in _table(page).values) if (tests.every((matches) => matches(row))) row];
    final sort = query.sort ?? schema.sort;
    if (sort != null) {
      rows.sort((a, b) => sort.descending ? _compare(b[sort.name], a[sort.name]) : _compare(a[sort.name], b[sort.name]));
    }
    return CrudResult.ok(CrudRows(rows.skip((query.page - 1) * query.size).take(query.size).toList(), rows.length));
  }

  @override
  Future<CrudResult<CrudRow>> get(String page, String id) async {
    final row = _table(page)[id];
    return row == null ? const CrudResult.failed(404) : CrudResult.ok({...row});
  }

  @override
  Future<CrudResult<CrudRow>> save(String page, String? id, CrudRow values) async {
    final schema = find(page)?.schema.localized(culture, text);
    if (schema == null) return const CrudResult.failed(404);
    if (id == null ? !schema.permissions.create : !schema.permissions.update) return CrudResult.failed(403, message: text('Forbidden'));
    if (id != null && !_table(page).containsKey(id)) return const CrudResult.failed(404);

    final errors = validateRow(schema, values);
    for (final field in schema.fields.where((f) => f.unique && !errors.containsKey(f.name))) {
      final value = values[field.name];
      final taken = value != null && value != '' && _table(page).entries.any((e) => e.key != id && _same(e.value[field.name], value));
      if (taken) errors[field.name] = [uniqueMessage(field, culture)];
    }
    if (errors.isNotEmpty) return CrudResult.failed(400, errors: errors);

    // Only form fields are written, so a caller can't change anything else.
    final allowed = {for (final f in schema.fields) if (!f.readOnly && values.containsKey(f.name)) f.name: values[f.name]};
    if (id == null) return CrudResult.ok({..._insert(page, allowed)}, 201);
    return CrudResult.ok({..._table(page)[id]!..addAll(allowed)});
  }

  @override
  Future<CrudResult<void>> delete(String page, String id) async {
    final schema = find(page)?.schema;
    if (schema?.permissions.delete == false) return CrudResult.failed(403, message: text('Forbidden'));
    if (_table(page).remove(id) == null) return const CrudResult.failed(404);
    for (final child in schema?.children ?? const <ChildSchema>[]) {
      final rows = _table(child.page).entries.where((e) => '${e.value[child.field]}' == id).map((e) => e.key).toList();
      for (final childId in rows) {
        await delete(child.page, childId);
      }
    }
    return const CrudResult.ok(null, 204);
  }

  @override
  Future<CrudResult<List<LookupItem>>> lookup(String page, {String? search, List<String> ids = const [], int take = 30}) async {
    final schema = find(page)?.schema;
    if (schema == null) return const CrudResult.failed(404);
    final wanted = (search ?? '').trim().toLowerCase();
    return CrudResult.ok(_table(page)
        .entries
        .where((e) => ids.isEmpty || ids.contains(e.key))
        .map((e) => LookupItem(e.key, '${e.value[schema.lookupText ?? schema.key] ?? ''}'))
        .where((item) => item.text.toLowerCase().contains(wanted))
        .take(take)
        .toList());
  }

  Map<String, CrudRow> _table(String page) => _tables[page] ??= {};

  CrudRow _insert(String page, CrudRow values) {
    final key = find(page)?.schema.key ?? 'id';
    final given = values[key];
    final last = _lastId[page] ?? 0;
    final id = given ?? last + 1;
    if (id is int && id > last) _lastId[page] = id;
    return _table(page)['$id'] = {...values, key: id};
  }

  static bool _same(Object? a, Object? b) => a is String && b is String ? a.trim().toLowerCase() == b.trim().toLowerCase() : a == b;

  /// Nulls first; numbers as numbers; ISO dates sort correctly as text.
  static int _compare(Object? a, Object? b) {
    if (a == null || b == null) return a == b ? 0 : (a == null ? -1 : 1);
    if (a is num && b is num) return a.compareTo(b);
    return '$a'.toLowerCase().compareTo('$b'.toLowerCase());
  }

  static bool Function(CrudRow) _test(PageSchema schema, String key, String text) {
    final range = key.endsWith('.from') || key.endsWith('.to');
    final name = range ? key.substring(0, key.lastIndexOf('.')) : key;
    final search = schema.search.where((s) => s.name == name).firstOrNull;
    // A filter the page doesn't declare matches nothing, except the parent's id: showing every row would be misleading.
    if (search == null && name != schema.parentField) return (_) => false;
    final number = search == null || {'number', 'integer', 'enum'}.contains(search.type);
    final Object wanted = number ? num.tryParse(text) ?? text : text;
    final op = range ? (key.endsWith('.from') ? 'gte' : 'lte') : search?.op ?? 'eq';
    // "To 5 March" includes all of 5 March, whatever the time stored with it.
    final wholeDay = op == 'lte' && text.length == 10 && search!.type.startsWith('date');

    return (row) {
      final value = row[name];
      if (value == null) return op == 'notEq';
      if (value is bool) return op == 'notEq' ? '$value' != text : '$value' == text;
      final Object stored = wholeDay ? '$value'.substring(0, 10) : value;
      return switch (op) {
        'contains' => '$value'.toLowerCase().contains(text.toLowerCase()),
        'startsWith' => '$value'.toLowerCase().startsWith(text.toLowerCase()),
        'notEq' => _compare(stored, wanted) != 0,
        'gt' => _compare(stored, wanted) > 0,
        'gte' => _compare(stored, wanted) >= 0,
        'lt' => _compare(stored, wanted) < 0,
        'lte' => _compare(stored, wanted) <= 0,
        _ => _compare(stored, wanted) == 0,
      };
    };
  }
}
