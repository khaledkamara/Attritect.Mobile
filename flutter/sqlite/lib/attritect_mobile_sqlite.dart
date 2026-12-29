import 'dart:async';

import 'package:attritect_mobile/attritect_mobile.dart';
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

  @override
  Future<T> together<T>(Future<T> Function() work) async => Zone.current[this] != null
      ? work()
      : (await database).transaction((txn) => runZoned(work, zoneValues: {this: txn}));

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

    final existing = {for (final column in await db.rawQuery('PRAGMA table_info($table)')) column['name']};
    for (final MapEntry(key: column, value: type) in _types(schema).entries) {
      if (existing.contains(column) || column == schema.key) continue;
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

  static Object? _toSql(Object? value) => value is bool ? (value ? 1 : 0) : value;

  static CrudRow _fromSql(Map<String, Object?> row, Map<String, String> types) => {
        for (final MapEntry(:key, :value) in row.entries) key: types[key] == 'boolean' && value != null ? value == 1 : value,
      };

  @override
  Future<CrudResult<CrudRows>> list(String page, CrudQuery query) async {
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
    final rows = await db.rawQuery('SELECT * FROM $table$where ORDER BY $order LIMIT ? OFFSET ?', [...arguments, query.size, skip]);
    // A page that isn't full is the last one, so its rows give the total without counting.
    final last = rows.length < query.size && (rows.isNotEmpty || skip == 0);
    final total = last ? skip + rows.length : Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $table$where', arguments))!;
    return CrudResult.ok(CrudRows([for (final row in rows) _fromSql(row, types)], total));
  }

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
  Future<CrudResult<CrudRow>> get(String page, String id) async {
    final schema = find(page)?.schema;
    if (schema == null) return const CrudResult.failed(404);
    final rows = await (await _db).query(_name(page), where: '${_name(schema.key)} = ?', whereArgs: [id]);
    return rows.isEmpty ? const CrudResult.failed(404) : CrudResult.ok(_fromSql(rows.single, _types(schema)));
  }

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
      for (final row in await db.rawQuery('SELECT $childKey AS id FROM ${_name(child.page)} WHERE ${_name(child.field)} = ?', [id])) {
        await _remove(db, child.page, '${row['id']}');
      }
    }
    return await db.delete(_name(page), where: '${_name(schema.key)} = ?', whereArgs: [id]) > 0;
  }

  @override
  Future<CrudResult<List<LookupItem>>> lookup(String page, {String? search, List<String> ids = const [], int take = 30}) async {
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
  }
}
