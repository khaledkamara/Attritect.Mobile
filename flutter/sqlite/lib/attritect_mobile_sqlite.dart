import 'dart:async';

import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:sqflite/sqflite.dart';

/// Keeps rows on the phone. Tables are made from the pages, and a new property adds its column by itself:
///
/// ```dart
/// void main() => runApp(CrudApp(title: 'Shop', source: SqliteSource(pages: crudPages)));
/// ```
///
/// Nothing is ever dropped: a removed property leaves its column and values in the file. Rows are not encrypted; they are in
/// the app's private folder.
class SqliteSource extends LocalSource {
  SqliteSource({required super.pages, super.texts, super.history, this.file = 'app.db', this.factory});

  /// The file's name in the app's database folder, or a full path.
  final String file;

  /// Another SQLite implementation, such as `sqflite_common_ffi` in tests.
  final DatabaseFactory? factory;

  /// The open database, for your own queries. It opens at the first call.
  Future<Database> get database => _database ??= _open();
  Future<Database>? _database;

  /// Inside [together], its transaction: SQLite waits for that one to end before it does anything else.
  Future<DatabaseExecutor> get _db async => Zone.current[this] as Transaction? ?? await database;

  /// Everything in [work] is stored, or nothing: not when it throws, and not when it ends with a failed [CrudResult].
  @override
  Future<T> together<T>(Future<T> Function() work) async {
    if (Zone.current[this] != null) return work();
    try {
      return await (await database).transaction((txn) async {
        final result = await runZoned(work, zoneValues: {this: txn});
        if (result is CrudResult && !result.ok) throw _Undo(result);
        return result;
      });
    } on _Undo catch (undo) {
      return undo.result as T;
    }
  }

  /// A full phone or a damaged file is an answer people can read, not a crash.
  Future<CrudResult<T>> _safe<T>(Future<CrudResult<T>> Function() work) async {
    if (Zone.current[this] != null) return work(); // the transaction has to see it, and undo everything
    try {
      return await work();
    } catch (error, stack) {
      debugPrint('SQLite: $error\n$stack');
      return CrudResult.failed(500, message: text('Storage'));
    }
  }

  @override
  Future<CrudResult<CrudRow>> save(String page, String? id, CrudRow values) => _safe(() => super.save(page, id, values));

  @override
  Future<CrudResult<void>> delete(String page, String id) => _safe(() => super.delete(page, id));

  @override
  Future<CrudResult<CrudRows>> deleted(String page, CrudQuery query) => _safe(() => super.deleted(page, query));

  @override
  Future<CrudResult<void>> restoreDeleted(String page, String id) => _safe(() => super.restoreDeleted(page, id));

  @override
  Future<CrudResult<void>> purge(String page, String id) => _safe(() => super.purge(page, id));

  @override
  Future<CrudResult<List<CrudRow>>> changes(String page, [String? id]) => _safe(() => super.changes(page, id));

  @override
  Future<CrudResult<void>> restoreChange(String page, String id, Object change) => _safe(() => super.restoreChange(page, id, change));

  @override
  Future<CrudResult<CrudFile>> exportFile(String page, String format, CrudQuery query) => _safe(() => super.exportFile(page, format, query));

  @override
  Future<CrudResult<CrudRow>> importFile(
    String page,
    CrudFile file, {
    required bool dryRun,
    Map<String, String> fixed = const {},
    bool validRows = false,
    String? match,
  }) =>
      _safe(() => super.importFile(page, file, dryRun: dryRun, fixed: fixed, validRows: validRows, match: match));

  Future<void> close() async {
    final open = _database;
    _database = null;
    if (open != null) await (await open).close();
  }

  Future<Database> _open() async {
    try {
      final db = await (factory ?? databaseFactory).openDatabase(file);
      await db.transaction((txn) async {
        for (final page in stored) {
          await _prepare(txn, page);
        }
      });
      return db;
    } catch (_) {
      _database = null; // the next call tries again
      rethrow;
    }
  }

  /// Creates the table of a page, or adds the columns it doesn't have yet.
  static Future<void> _prepare(DatabaseExecutor db, CrudPageDef<Object?> page) async {
    final schema = page.schema;
    final table = _name(schema.page);
    final start = page.newRow?.call() ?? const <String, dynamic>{};
    final keyType = start[schema.key] is String ? 'TEXT PRIMARY KEY' : 'INTEGER PRIMARY KEY AUTOINCREMENT';
    await db.execute('CREATE TABLE IF NOT EXISTS $table (${_name(schema.key)} $keyType)');

    // SQLite doesn't tell capital letters apart in names.
    final existing = {for (final column in await db.rawQuery('PRAGMA table_info($table)')) '${column['name']}'.toLowerCase()};
    for (final MapEntry(key: column, value: type) in _types(schema).entries) {
      if (existing.contains(column.toLowerCase()) || column == schema.key) continue;
      await db.execute('ALTER TABLE $table ADD COLUMN ${_name(column)} ${_sqlTypes[type] ?? 'TEXT'}');
      // Rows from before this property get what the class starts with, except dates: "now" would be made up.
      final value = start[column];
      if (value != null && !type.startsWith('date')) await db.execute('UPDATE $table SET ${_name(column)} = ?', [_toSql(value)]);
    }
    for (final column in {?schema.parentField, for (final f in schema.fields) if (f.unique) f.name}) {
      await db.execute('CREATE INDEX IF NOT EXISTS ${_name('${schema.page}_$column')} ON $table (${_name(column)} COLLATE NOCASE)');
    }
  }

  static const _sqlTypes = {'integer': 'INTEGER', 'enum': 'INTEGER', 'boolean': 'INTEGER', 'number': 'REAL'};

  /// Every stored property with its type.
  static Map<String, String> _types(PageSchema schema) => {
        for (final c in schema.columns) c.name: c.type,
        for (final s in schema.search) s.name: s.type,
        for (final f in schema.fields) f.name: f.type,
      };

  /// Names come from the generated pages, never from what people type; quoting allows any page id.
  static String _name(String name) => '"${name.replaceAll('"', '""')}"';

  /// The columns of a page, named as in its class: the file may still have other capital letters.
  static String _columns(PageSchema schema) => {schema.key, ..._types(schema).keys}.map((c) => '${_name(c)} AS ${_name(c)}').join(', ');

  static Object? _toSql(Object? value) => value is bool ? (value ? 1 : 0) : value;

  static CrudRow _fromSql(Map<String, Object?> row, Map<String, String> types) => {
        for (final MapEntry(:key, :value) in row.entries) key: types[key] == 'boolean' && value != null ? value == 1 : value,
      };

  @override
  Future<CrudResult<CrudRows>> list(String page, CrudQuery query) => _safe(() async {
    final schema = find(page)?.schema;
    if (schema == null) return const CrudResult.failed(404);
    final wanted = LocalSource.conditions(schema, query.filters);
    if (wanted == null) return const CrudResult.ok(CrudRows([], 0));

    final arguments = <Object?>[];
    final where = wanted.isEmpty ? '' : ' WHERE ${wanted.map((c) => _condition(c, arguments)).join(' AND ')}';
    final types = _types(schema);
    final sort = query.sort ?? schema.sort;
    // Only a declared property can be sorted by. The key makes the order the same on every page.
    final order = [
      if (sort != null && types.containsKey(sort.name)) '${_name(sort.name)} COLLATE NOCASE ${sort.descending ? 'DESC' : 'ASC'}',
      '${_name(schema.key)} ${sort?.name == schema.key && sort!.descending ? 'DESC' : 'ASC'}',
    ].join(', ');
    final table = _name(page), skip = (query.page - 1) * query.size;

    final db = await _db;
    final rows = await db.rawQuery('SELECT ${_columns(schema)} FROM $table$where ORDER BY $order LIMIT ? OFFSET ?', [...arguments, query.size, skip]);
    // A page that isn't full is the last one, so its rows give the total without counting.
    final last = rows.length < query.size && (rows.isNotEmpty || skip == 0);
    final total = last ? skip + rows.length : Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $table$where', arguments))!;
    return CrudResult.ok(CrudRows([for (final row in rows) _fromSql(row, types)], total));
  });

  static String _condition(LocalFilter c, List<Object?> arguments) {
    final column = _name(c.name);
    if (c.op == 'contains' || c.op == 'startsWith') {
      final text = '${c.value}'.replaceAllMapped(RegExp(r'[\\%_]'), (m) => '\\${m[0]}');
      arguments.add('${c.op == 'contains' ? '%' : ''}$text%');
      return "$column LIKE ? ESCAPE '\\'";
    }
    arguments.add(_toSql(c.value));
    final operator = const {'notEq': '<>', 'gt': '>', 'gte': '>=', 'lt': '<', 'lte': '<='}[c.op] ?? '=';
    final compared = c.wholeDay ? 'substr($column, 1, 10) $operator ?' : '$column $operator ? COLLATE NOCASE';
    return c.op == 'notEq' ? '($column IS NULL OR $compared)' : compared;
  }

  @override
  Future<CrudResult<CrudRow>> get(String page, String id) => _safe(() async {
    final schema = find(page)?.schema;
    if (schema == null) return const CrudResult.failed(404);
    final rows = await (await _db).rawQuery('SELECT ${_columns(schema)} FROM ${_name(page)} WHERE ${_name(schema.key)} = ?', [id]);
    return rows.isEmpty ? const CrudResult.failed(404) : CrudResult.ok(_fromSql(rows.single, _types(schema)));
  });

  @override
  Future<List<Object>> insertAll(String page, List<CrudRow> rows) => together(() async {
        final key = find(page)!.schema.key;
        final batch = (await _db).batch();
        for (final row in rows) {
          batch.insert(_name(page), _row(row));
        }
        final numbers = await batch.commit();
        return [for (final (i, row) in rows.indexed) (row[key] ?? numbers[i]) as Object];
      });

  @override
  Future<bool> change(String page, String id, CrudRow values) async =>
      await (await _db).update(_name(page), _row(values), where: '${_name(find(page)!.schema.key)} = ?', whereArgs: [id]) > 0;

  static Map<String, Object?> _row(CrudRow row) => {for (final MapEntry(:key, :value) in row.entries) _name(key): _toSql(value)};

  @override
  Future<String?> holder(String page, String field, Object value, [String? except]) async {
    final key = _name(find(page)!.schema.key), other = except == null ? '' : ' AND $key <> ?';
    final rows = await (await _db).rawQuery(
      'SELECT $key AS id FROM ${_name(page)} WHERE ${_name(field)} = ? COLLATE NOCASE$other LIMIT 1',
      [_toSql(value), ?except],
    );
    return rows.isEmpty ? null : '${rows.single['id']}';
  }

  @override
  Future<bool> remove(String page, String id) async => together(() async => _remove(await _db, page, id));

  Future<bool> _remove(DatabaseExecutor db, String page, String id) async {
    final schema = find(page)!.schema;
    for (final child in schema.children) {
      final childKey = _name(find(child.page)!.schema.key);
      for (final row in await db.rawQuery('SELECT $childKey AS id FROM ${_name(child.page)} WHERE ${_name(child.field)} = ? COLLATE NOCASE', [id])) {
        await _remove(db, child.page, '${row['id']}');
      }
    }
    return await db.delete(_name(page), where: '${_name(schema.key)} = ?', whereArgs: [id]) > 0;
  }

  @override
  Future<CrudResult<List<LookupItem>>> lookup(String page, {String? search, List<String> ids = const [], int take = 30}) => _safe(() async {
    final schema = find(page)?.schema;
    if (schema == null) return const CrudResult.failed(404);
    final key = _name(schema.key), text = _name(schema.lookupText ?? schema.key);
    final arguments = <Object?>[...ids];
    final where = [
      if (ids.isNotEmpty) '$key IN (${List.filled(ids.length, '?').join(', ')})',
      if (search != null && search.trim().isNotEmpty) _condition(LocalFilter(schema.lookupText ?? schema.key, 'contains', search.trim()), arguments),
    ].join(' AND ');
    final rows = await (await _db).rawQuery(
      'SELECT $key AS value, $text AS text FROM ${_name(page)}${where.isEmpty ? '' : ' WHERE $where'} ORDER BY $text COLLATE NOCASE LIMIT ?',
      [...arguments, take],
    );
    return CrudResult.ok([for (final row in rows) LookupItem('${row['value']}', '${row['text'] ?? ''}')]);
  });
}

/// Ends a transaction without keeping anything, and carries the answer out of it.
class _Undo implements Exception {
  _Undo(this.result);

  final CrudResult<Object?> result;
}
