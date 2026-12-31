// flutter test bench/sqlite_bench.dart (add --dart-define=ROWS=20000): median time of common calls on a real file.
import 'dart:io';

import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile_sqlite/attritect_mobile_sqlite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const count = int.fromEnvironment('ROWS', defaultValue: 100000);

void main() => test('speed', () async {
      sqfliteFfiInit();
      final folder = Directory.systemTemp.createTempSync('attritect');
      final source = SqliteSource(
        file: '${folder.path}/bench.db',
        factory: databaseFactoryFfiNoIsolate,
        pages: [
          CrudPageDef<CrudRow>(
            schema: const PageSchema(
              page: 'people',
              title: '',
              itemTitle: '',
              columns: [ColumnSchema(name: 'name', title: ''), ColumnSchema(name: 'price', title: '', type: 'number'), ColumnSchema(name: 'joined', title: '', type: 'date')],
              search: [SearchSchema(name: 'name', label: '', op: 'contains')],
              fields: [FieldSchema(name: 'name', label: ''), FieldSchema(name: 'code', label: '', unique: true)],
            ),
            fromRow: (r) => r,
            toRow: (r) => r,
            newRow: () => {'id': 0},
          ),
        ],
      );
      Future<void> time(String name, Future<Object?> Function() run, [int times = 15]) async {
        final taken = <int>[];
        for (var i = 0; i < times; i++) {
          final clock = Stopwatch()..start();
          await run();
          taken.add(clock.elapsedMicroseconds);
        }
        taken.sort();
        stdout.writeln('${name.padRight(24)} ${(taken[taken.length ~/ 2] / 1000).toStringAsFixed(2)} ms');
      }

      await time('add $count rows', () => source.insertAll('people', [
            for (var i = 0; i < count; i++) {'name': 'Person ${i * 7919 % count}', 'code': 'c$i', 'price': i / 7, 'joined': '20${10 + i % 15}-01-${10 + i % 18}'},
          ]), 1);
      Future<Object?> list({int page = 1, String? sort, Map<String, String> filters = const {}}) =>
          source.list('people', CrudQuery(page: page, sort: sort == null ? null : SortSchema(sort), filters: filters));
      await time('first page', list);
      await time('first page by name', () => list(sort: 'name'));
      await time('page 1000 by name', () => list(page: 1000, sort: 'name'));
      await time('search, many found', () => list(filters: {'name': '99'}));
      await time('search, none found', () => list(filters: {'name': 'zzz'}));
      await time('one row', () => source.get('people', '${count ~/ 2}'));
      await time('unique check alone', () => source.holder('people', 'code', 'nobody', '5'));
      var n = 0;
      await time('save (unique check)', () => source.save('people', '5', {'name': 'x', 'code': 'new${n++}'}));
      await source.close();
      folder.deleteSync(recursive: true);
    });
