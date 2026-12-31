// flutter test bench/files_bench.dart (add --dart-define=ROWS=5000): time and memory of the slow jobs on a real file.
import 'dart:convert';
import 'dart:io';

import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile/src/data/csv.dart';
import 'package:attritect_mobile_sqlite/attritect_mobile_sqlite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const count = int.fromEnvironment('ROWS', defaultValue: 50000);

CrudPageDef<CrudRow> _page(PageSchema schema) => CrudPageDef<CrudRow>(schema: schema, fromRow: (r) => r, toRow: (r) => r, newRow: () => {'id': 0});

void main() => test('files and deletes', () async {
      sqfliteFfiInit();
      final folder = Directory.systemTemp.createTempSync('attritect');
      final source = SqliteSource(
        file: '${folder.path}/bench.db',
        factory: databaseFactoryFfiNoIsolate,
        history: true,
        pages: [
          _page(const PageSchema(
            page: 'cities',
            title: 'Cities',
            itemTitle: '',
            lookupText: 'name',
            permissions: PermissionsSchema(restore: true, purge: true),
            fields: [FieldSchema(name: 'name', label: 'Name')],
            columns: [ColumnSchema(name: 'name', title: 'Name')],
            children: [ChildSchema(page: 'people', title: 'People', field: 'cityId')],
          )),
          _page(const PageSchema(
            page: 'people',
            title: 'People',
            itemTitle: '',
            parentPage: 'cities',
            parentField: 'cityId',
            columns: [ColumnSchema(name: 'name', title: 'Name')],
            fields: [
              FieldSchema(name: 'name', label: 'Name', required: true, maxLength: 80, pattern: r'^[^<>]*$'),
              FieldSchema(name: 'code', label: 'Code', unique: true),
              FieldSchema(name: 'price', label: 'Price', type: 'number', input: 'number'),
              FieldSchema(name: 'joined', label: 'Joined', type: 'date', input: 'date'),
              FieldSchema(name: 'cityId', label: 'City', type: 'integer', required: true, lookupPage: 'cities'),
            ],
          )),
        ],
      );
      Future<T> time<T>(String name, Future<T> Function() run) async {
        final before = ProcessInfo.currentRss, clock = Stopwatch()..start();
        final result = await run();
        stdout.writeln('${name.padRight(26)} ${clock.elapsedMilliseconds} ms, memory +${(ProcessInfo.currentRss - before) ~/ 1048576} MB');
        return result;
      }

      await source.insertAll('cities', [for (var i = 1; i <= 50; i++) {'name': 'City $i'}]);
      final lines = StringBuffer('Name,Code,Price,Joined,City\r\n');
      for (var i = 0; i < count; i++) {
        lines.write('Person $i,c$i,${i / 4},2026-01-${10 + i % 18},City ${i % 50 + 1}\r\n');
      }
      final file = CrudFile('a.csv', utf8.encode('$lines'));
      stdout.writeln('$count rows, file ${file.bytes.length ~/ 1024} KB');
      await time('read the file alone', () async => readCsv(utf8.decode(file.bytes)).length);
      await time('check', () => source.importFile('people', file, dryRun: true));
      final done = await time('import', () => source.importFile('people', file, dryRun: false));
      expect(done.value!['created'], count);
      await time('export', () => source.exportFile('people', 'csv', const CrudQuery()));
      await time('delete with ${count ~/ 50} children', () => source.delete('cities', '1'));
      await time('restore them', () => source.restoreDeleted('cities', '1'));
      expect((await source.list('people', const CrudQuery(filters: {'cityId': '1'}))).value!.total, count ~/ 50);
      await source.close();
      folder.deleteSync(recursive: true);
    }, timeout: const Timeout(Duration(minutes: 5)));
