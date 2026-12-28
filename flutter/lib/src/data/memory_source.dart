import '../schema/page_schema.dart';
import 'crud_source.dart';
import 'local_source.dart';

/// Keeps rows in memory: for demos, tests and trying a design. Rows are lost when the app closes; `SqliteSource` (package
/// `attritect_mobile_sqlite`) works the same and keeps them.
class MemorySource extends LocalSource {
  MemorySource({required super.pages, super.texts});

  final _tables = <String, Map<String, CrudRow>>{};
  final _lastId = <String, int>{};

  Map<String, CrudRow> _table(String page) => _tables[page] ??= {};

  @override
  Future<CrudResult<CrudRows>> list(String page, CrudQuery query) async {
    final schema = find(page)?.schema;
    if (schema == null) return const CrudResult.failed(404);
    final wanted = conditions(schema, query.filters);
    if (wanted == null) return const CrudResult.ok(CrudRows([], 0));
    final rows = [for (final row in _table(page).values) if (wanted.every((c) => _matches(row[c.name], c))) row];
    final sort = query.sort ?? schema.sort;
    if (sort != null) {
      rows.sort((a, b) {
        final order = _compare(a[sort.name], b[sort.name]);
        return order != 0 ? (sort.descending ? -order : order) : _compare(a[schema.key], b[schema.key]);
      });
    }
    return CrudResult.ok(CrudRows([for (final row in rows.skip((query.page - 1) * query.size).take(query.size)) {...row}], rows.length));
  }

  @override
  Future<CrudResult<CrudRow>> get(String page, String id) async {
    final row = _table(page)[id];
    return row == null ? const CrudResult.failed(404) : CrudResult.ok({...row});
  }

  @override
  Future<List<Object>> insertAll(String page, List<CrudRow> rows) async {
    final key = find(page)!.schema.key;
    return [
      for (final row in rows) _insert(page, key, row),
    ];
  }

  Object _insert(String page, String key, CrudRow row) {
    final last = _lastId[page] ?? 0;
    final id = row[key] as Object? ?? last + 1;
    if (id is int && id > last) _lastId[page] = id;
    _table(page)['$id'] = {...row, key: id};
    return id;
  }

  @override
  Future<bool> change(String page, String id, CrudRow values) async => (_table(page)[id]?..addAll(values)) != null;

  @override
  Future<bool> taken(String page, String field, Object value, String? id) async =>
      _table(page).entries.any((e) => e.key != id && _compare(e.value[field], value) == 0);

  @override
  Future<bool> remove(String page, String id) async {
    if (!_table(page).containsKey(id)) return false;
    for (final child in find(page)!.schema.children) {
      final rows = _table(child.page).entries.where((e) => '${e.value[child.field]}' == id).map((e) => e.key).toList();
      for (final childId in rows) {
        await remove(child.page, childId);
      }
    }
    return _table(page).remove(id) != null;
  }

  @override
  Future<CrudResult<List<LookupItem>>> lookup(String page, {String? search, List<String> ids = const [], int take = 30}) async {
    final schema = find(page)?.schema;
    if (schema == null) return const CrudResult.failed(404);
    final wanted = (search ?? '').trim().toLowerCase();
    final items = [
      for (final MapEntry(:key, value: row) in _table(page).entries)
        if (ids.isEmpty || ids.contains(key)) LookupItem(key, '${row[schema.lookupText ?? schema.key] ?? ''}'),
    ].where((item) => item.text.toLowerCase().contains(wanted)).toList()
      ..sort((a, b) => _compare(a.text, b.text));
    return CrudResult.ok(items.take(take).toList());
  }

  /// Nulls first; numbers as numbers; ISO dates sort correctly as text.
  static int _compare(Object? a, Object? b) {
    if (a == null || b == null) return a == b ? 0 : (a == null ? -1 : 1);
    if (a is num && b is num) return a.compareTo(b);
    return '$a'.toLowerCase().compareTo('$b'.toLowerCase());
  }

  static bool _matches(Object? stored, LocalFilter c) {
    if (stored == null) return c.op == 'notEq';
    final order = _compare(c.wholeDay ? '$stored'.substring(0, 10) : stored, c.value);
    return switch (c.op) {
      'contains' => '$stored'.toLowerCase().contains('${c.value}'.toLowerCase()),
      'startsWith' => '$stored'.toLowerCase().startsWith('${c.value}'.toLowerCase()),
      'notEq' => order != 0,
      'gt' => order > 0,
      'gte' => order >= 0,
      'lt' => order < 0,
      'lte' => order <= 0,
      _ => order == 0,
    };
  }
}
