import 'dart:convert';
import 'dart:math';

import '../schema/page_schema.dart';
import 'crud_files.dart';
import 'crud_source.dart';
import 'local_files.dart';
import 'validation.dart';

/// One condition of a search, ready to run: the operator, and the value in the type of the column.
class LocalFilter {
  const LocalFilter(this.name, this.op, this.value, {this.wholeDay = false});

  final String name, op;
  final Object value;

  /// Compare only the day: "to 5 March" includes all of 5 March, whatever the time stored with it.
  final bool wholeDay;
}

/// What sources on the phone share: the rules checked when saving, the meaning of filters, deleted rows, history and CSV
/// files. Subclasses only store rows, so every one behaves the same.
abstract class LocalSource extends CrudSource {
  LocalSource({required super.pages, super.texts, this.history = false});

  /// Keeps who changed what. It grows with every change, so it is off unless you ask for it.
  @override
  final bool history;

  @override
  List<String> get fileFormats => const ['csv'];

  /// Everything to store: the pages, and the log of deleted rows and changes when something uses it.
  late final List<CrudPageDef<Object?>> stored = [...pages, if (history || pages.any((p) => p.schema.permissions.restore)) _log];

  @override
  CrudPageDef<Object?>? find(String page) => page == _log.schema.page ? _log : super.find(page);

  /// Runs [work] so that all of it is stored, or nothing.
  Future<T> together<T>(Future<T> Function() work);

  /// Adds objects without checking rules, such as sample data: `source.add(customersPage, [Customer()..name = 'Sara'])`.
  Future<void> add<T>(CrudPageDef<T> page, Iterable<T> items) => insertAll(page.schema.page, [
        for (final item in items) _withKey(page, page.toRow(item)),
      ]);

  /// Stores new rows. One without a key gets the next number.
  Future<List<Object>> insertAll(String page, List<CrudRow> rows);

  /// Writes some values of a row. False when it doesn't exist.
  Future<bool> change(String page, String id, CrudRow values);

  /// The id of a row, other than [except], with this value (letter case doesn't matter).
  Future<String?> holder(String page, String field, Object value, [String? except]);

  /// Removes a row and, first, the rows of its child pages. False when it doesn't exist.
  Future<bool> remove(String page, String id);

  @override
  Future<CrudResult<CrudRow>> save(String page, String? id, CrudRow values) async {
    final found = find(page);
    if (found == null) return const CrudResult.failed(404);
    final schema = found.schema.localized(culture, text);
    if (id == null ? !schema.permissions.create : !schema.permissions.update) return _forbidden();
    // Only form fields are written, so a caller can't change anything else.
    final allowed = {for (final f in schema.fields) if (!f.readOnly && values.containsKey(f.name)) f.name: values[f.name]};
    return together(() async {
      final errors = await check(schema, id, values);
      if (errors.isNotEmpty) return CrudResult.failed(400, errors: errors);
      if (id == null) {
        // A new row starts as the class does, so a property outside the form (such as a creation time) is stored too.
        final row = _withKey(found, {...?found.newRow?.call(), ...allowed});
        final key = '${(await insertAll(page, [row])).single}';
        if (history) await _write(page, key, 'change', {'action': 'create', 'values': row});
        return get(page, key);
      }
      final before = history ? (await get(page, id)).value : null;
      if (!await change(page, id, allowed)) return const CrudResult.failed(404);
      final changes = [
        if (before != null)
          for (final MapEntry(key: name, value: now) in allowed.entries)
            if (!_same(before[name], now)) {'field': name, 'old': before[name], 'new': now},
      ];
      if (changes.isNotEmpty) await _write(page, id, 'change', {'action': 'update', 'changes': changes});
      return get(page, id);
    });
  }

  /// Every broken rule of a row, by field name.
  Future<Map<String, List<String>>> check(PageSchema schema, String? id, CrudRow values) async {
    final errors = validateRow(schema, values);
    for (final field in schema.fields.where((f) => f.unique && !errors.containsKey(f.name))) {
      final value = values[field.name] as Object?;
      if (value != null && value != '' && await holder(schema.page, field.name, value, id) != null) errors[field.name] = [uniqueMessage(field, schema.culture)];
    }
    return errors;
  }

  @override
  Future<CrudResult<void>> delete(String page, String id) async {
    final schema = find(page)?.schema;
    if (schema == null) return const CrudResult.failed(404);
    if (!schema.permissions.delete) return _forbidden();
    final keep = schema.permissions.restore;
    return together(() async {
      final row = history || keep ? (await get(page, id)).value : null;
      final rows = row == null ? const <(String, CrudRow)>[] : await _withChildren(page, row);
      if (!await remove(page, id)) return const CrudResult.failed(404);
      if (keep) await _write(page, id, 'trash', {'rows': [for (final (page, row) in rows) {'page': page, 'row': row}]});
      if (history) {
        for (final (page, row) in rows) {
          await _write(page, '${row[find(page)!.schema.key]}', 'delete', {'action': 'delete', 'values': row});
        }
      }
      return const CrudResult.ok(null, 204);
    });
  }

  /// A row, then the rows of its child pages, and theirs.
  Future<List<(String, CrudRow)>> _withChildren(String page, CrudRow row) async {
    final schema = find(page)!.schema;
    return [
      (page, row),
      for (final child in schema.children)
        for (final item in (await list(child.page, CrudQuery(size: all, filters: {child.field: '${row[schema.key]}'}))).value!.items)
          ...await _withChildren(child.page, item),
    ];
  }

  @override
  Future<CrudResult<CrudRows>> deleted(String page, CrudQuery query) async {
    final schema = find(page)?.schema;
    if (schema == null || !schema.permissions.restore) return const CrudResult.failed(404);
    final kept = await _read({'kind': '$page/trash'});
    return CrudResult.ok(select(schema, [for (final entry in kept) (entry['rows'] as List).first['row'] as CrudRow], query));
  }

  @override
  Future<CrudResult<void>> restoreDeleted(String page, String id) async {
    if (find(page)?.schema.permissions.restore != true) return _forbidden();
    return together(() async {
      final entry = (await _read({'kind': '$page/trash', 'row': '$page/$id'})).firstOrNull;
      if (entry == null) return const CrudResult.failed(404);
      final result = await _putBack([for (final item in entry['rows'] as List) (item['page'] as String, item['row'] as CrudRow)]);
      if (result.ok) await remove(_log.schema.page, '${entry['id']}');
      return result;
    });
  }

  @override
  Future<CrudResult<void>> purge(String page, String id) async {
    if (find(page)?.schema.permissions.purge != true) return _forbidden();
    final entry = (await _read({'kind': '$page/trash', 'row': '$page/$id'})).firstOrNull;
    return entry != null && await remove(_log.schema.page, '${entry['id']}') ? const CrudResult.ok(null, 204) : const CrudResult.failed(404);
  }

  /// Stores deleted rows again, the first one being the parent of the others. Nothing is stored when one can't come back.
  Future<CrudResult<void>> _putBack(List<(String, CrudRow)> rows) async {
    for (final (index, (page, row)) in rows.indexed) {
      final schema = find(page)?.schema.localized(culture, text);
      if (schema == null) return const CrudResult.failed(404);
      if ((await get(page, '${row[schema.key]}')).ok) return CrudResult.failed(409, message: text('Already there'));
      final parent = row[schema.parentField];
      if (index == 0 && parent != null && !(await get(schema.parentPage!, '$parent')).ok) {
        return CrudResult.failed(409, message: text('Restore the parent first'));
      }
      for (final field in schema.fields.where((f) => f.unique)) {
        final value = row[field.name] as Object?;
        if (value != null && value != '' && await holder(page, field.name, value) != null) return CrudResult.failed(409, message: uniqueMessage(field, culture));
      }
    }
    for (final (page, row) in rows) {
      final key = (await insertAll(page, [row])).single;
      if (history) await _write(page, '$key', 'change', {'action': 'restore', 'values': row});
    }
    return const CrudResult.ok(null, 204);
  }

  @override
  Future<CrudResult<List<CrudRow>>> changes(String page, [String? id]) async {
    final schema = find(page)?.schema;
    if (schema == null || !history) return const CrudResult.failed(404);
    final entries = await _read(id == null ? {'kind': '$page/delete'} : {'row': '$page/$id'}, 200);
    return CrudResult.ok([
      for (final entry in entries)
        if (entry['action'] != null && (id != null || !(await get(page, entry['rowId'] as String)).ok))
          {...entry, if (entry['values'] case final CrudRow values) 'values': {...values}..remove(schema.key)},
    ]);
  }

  @override
  Future<CrudResult<void>> restoreChange(String page, String id, Object change) => together(() async {
        final schema = find(page)?.schema;
        if (schema == null || !history) return const CrudResult.failed(404);
        final entries = await _read({'row': '$page/$id'});
        final index = entries.indexWhere((e) => '${e['id']}' == '$change' && e['action'] != null);
        if (index < 0) return const CrudResult.failed(404);
        if (entries[index]['action'] == 'delete') {
          return schema.permissions.create ? _putBack([(page, entries[index]['values'] as CrudRow)]) : _forbidden();
        }
        final row = (await get(page, id)).value;
        if (row == null) return const CrudResult.failed(404);
        // Takes the newer changes back, one by one.
        for (final entry in entries.take(index)) {
          for (final c in entry['changes'] as List? ?? const []) {
            row[c['field'] as String] = c['old'];
          }
        }
        final result = await save(page, id, row);
        return result.ok ? const CrudResult.ok(null) : CrudResult.failed(result.status, errors: result.errors, message: result.message);
      });

  @override
  Future<CrudResult<CrudFile>> exportFile(String page, String format, CrudQuery query) => exportCsv(this, page, query);

  @override
  Future<CrudResult<CrudFile>> importTemplate(String page, String format, {bool children = false}) async => csvTemplate(this, page);

  @override
  Future<CrudResult<CrudRow>> importFile(
    String page,
    CrudFile file, {
    required bool dryRun,
    Map<String, String> fixed = const {},
    bool validRows = false,
    String? match,
  }) =>
      importCsv(this, page, file, dryRun: dryRun, fixed: fixed, validRows: validRows, match: match);

  /// A form gives a time without its seconds, and empty text for nothing: neither is a change.
  static bool _same(Object? old, Object? now) =>
      old == now || (old ?? '') == (now ?? '') || old is String && now is String && now.length == 16 && now[10] == 'T' && old.startsWith(now);

  Future<void> _write(String page, String id, String kind, CrudRow data) => insertAll(_log.schema.page, [
        {'row': '$page/$id', 'kind': '$page/$kind', 'at': DateTime.now().toUtc().toIso8601String(), 'data': jsonEncode(data)},
      ]);

  /// Log entries, newest first.
  Future<List<CrudRow>> _read(Map<String, String> filters, [int size = all]) async => [
        for (final entry in (await list(_log.schema.page, CrudQuery(size: size, filters: filters))).value!.items)
          {
            ...jsonDecode(entry['data'] as String) as CrudRow,
            'id': entry['id'],
            'at': entry['at'],
            'rowId': (entry['row'] as String).substring((entry['kind'] as String).lastIndexOf('/') + 1),
          },
      ];

  /// The rows a query asks for: filtered, sorted, and one page of them.
  static CrudRows select(PageSchema schema, Iterable<CrudRow> rows, CrudQuery query) {
    final wanted = conditions(schema, query.filters);
    if (wanted == null) return const CrudRows([], 0);
    final found = [for (final row in rows) if (wanted.every((c) => _matches(row[c.name], c))) row];
    final sort = query.sort ?? schema.sort;
    if (sort != null) {
      found.sort((a, b) {
        final order = compare(a[sort.name], b[sort.name]);
        return order != 0 ? (sort.descending ? -order : order) : compare(a[schema.key], b[schema.key]);
      });
    }
    return CrudRows([for (final row in found.skip((query.page - 1) * query.size).take(query.size)) {...row}], found.length);
  }

  /// The search of a page as conditions, or null when nothing can match: a filter the page doesn't declare must not
  /// quietly show every row.
  static List<LocalFilter>? conditions(PageSchema schema, Map<String, String> filters) {
    final result = <LocalFilter>[];
    for (final MapEntry(:key, value: typed) in filters.entries) {
      final text = typed.trim();
      if (text.isEmpty) continue;
      final range = key.endsWith('.from') || key.endsWith('.to');
      final name = range ? key.substring(0, key.lastIndexOf('.')) : key;
      final search = schema.search.where((s) => s.name == name).firstOrNull;
      if (search == null && name != schema.parentField) return null;
      final op = range ? (key.endsWith('.from') ? 'gte' : 'lte') : search?.op ?? 'eq';
      final type = search?.type ?? schema.fields.where((f) => f.name == name).firstOrNull?.type ?? 'integer';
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

  /// Nulls first; numbers as numbers; ISO dates sort correctly as text.
  static int compare(Object? a, Object? b) {
    if (a == null || b == null) return a == b ? 0 : (a == null ? -1 : 1);
    if (a is num && b is num) return a.compareTo(b);
    return '$a'.toLowerCase().compareTo('$b'.toLowerCase());
  }

  static bool _matches(Object? stored, LocalFilter c) {
    if (stored == null) return c.op == 'notEq';
    final order = compare(c.wholeDay ? '$stored'.substring(0, 10) : stored, c.value);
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

  /// More rows than a phone holds: "give me every one".
  static const all = 1000000000;
}

/// Deleted rows and changes, stored like any page, so every kind of source keeps them the same way. `kind` counts as unique
/// and `row` as a parent only to give both an index.
final _log = CrudPageDef<CrudRow>(
  schema: const PageSchema(
    page: 'attritect_log',
    title: '',
    itemTitle: '',
    sort: SortSchema('id', descending: true),
    parentField: 'row',
    search: [SearchSchema(name: 'kind', label: '')],
    fields: [
      FieldSchema(name: 'row', label: ''),
      FieldSchema(name: 'kind', label: '', unique: true),
      FieldSchema(name: 'at', label: ''),
      FieldSchema(name: 'data', label: ''),
    ],
  ),
  fromRow: (row) => row,
  toRow: (row) => row,
  newRow: () => {'id': 0},
);
