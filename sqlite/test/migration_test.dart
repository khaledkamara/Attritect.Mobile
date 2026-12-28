import 'dart:io';

import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile_sqlite/attritect_mobile_sqlite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

CrudPageDef<CrudRow> page(CrudRow start, {bool email = false}) => CrudPageDef(
      schema: PageSchema(
        page: 'people',
        title: 'People',
        itemTitle: 'Person',
        columns: [
          const ColumnSchema(name: 'name', title: 'Name'),
          if (email) const ColumnSchema(name: 'active', title: 'Active', type: 'boolean'),
          if (email) const ColumnSchema(name: 'joined', title: 'Joined', type: 'date'),
        ],
        fields: const [FieldSchema(name: 'name', label: 'Name')],
      ),
      fromRow: (r) => r,
      toRow: (r) => r,
      newRow: () => {...start},
    );

void main() {
  sqfliteFfiInit();
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('attritect'));
  tearDown(() => folder.deleteSync(recursive: true));
  SqliteSource open(CrudPageDef<CrudRow> def) =>
      SqliteSource(pages: [def], file: '${folder.path}/a.db', factory: databaseFactoryFfiNoIsolate);

  test('rows stay after closing; a new property gets the class\'s value, and a date stays empty', () async {
    final first = open(page({'id': 0, 'name': ''}));
    await first.save('people', null, {'name': 'سارة'});
    await first.close();

    final second = open(page({'id': 0, 'name': '', 'active': true, 'joined': '2026-01-01'}, email: true));
    final old = (await second.get('people', '1')).value!;
    expect((old['name'], old['active'], old['joined']), ('سارة', true, null));
    // A property outside the form is stored with the class's value.
    final added = (await second.save('people', null, {'name': 'B'})).value!;
    expect((added['id'], added['joined']), (2, '2026-01-01'));
    await second.close();

    final back = open(page({'id': 0, 'name': ''}));
    expect((await back.list('people', const CrudQuery())).value!.total, 2, reason: 'an older version of the app still opens it');
    await back.close();
  });

  test('a deleted number is not used again; text keys are made up', () async {
    final numbers = open(page({'id': 0, 'name': ''}));
    await numbers.save('people', null, {'name': 'A'});
    await numbers.delete('people', '1');
    expect((await numbers.save('people', null, {'name': 'B'})).value!['id'], 2);
    await numbers.close();

    final texts = SqliteSource(pages: [page({'id': '', 'name': ''})], file: inMemoryDatabasePath, factory: databaseFactoryFfiNoIsolate);
    final id = (await texts.save('people', null, {'name': 'A'})).value!['id'] as String;
    expect(id, hasLength(32));
    expect((await texts.get('people', id)).ok, isTrue);
    await texts.close();
  });
}
