import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile_example/crud_pages.g.dart';
import 'package:attritect_mobile_example/main.dart';
import 'package:attritect_mobile_example/models/customer.dart';
import 'package:attritect_mobile_example/models/order.dart';
import 'package:attritect_mobile_sqlite/attritect_mobile_sqlite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  group('generated pages', () {
    test('attributes become the page', () {
      final schema = customersPage.schema;
      expect((schema.title, schema.itemTitle, schema.group), ('Customers', 'Customer', 'Sales'));
      expect(schema.columns.map((c) => c.name), ['name', 'email', 'active', 'joined']);
      final name = schema.fields.first;
      expect((name.required, name.maxLength, name.pattern), (true, 60, r'^[^<>]*$'));
      expect(schema.children.single.field, 'customerId');
      expect(ordersPage.schema.fields.first.lookupPage, 'customers');
      expect(customersPage.newRow!()['active'], true, reason: 'a new row starts with the value the class gives');
      expect(ordersPage.schema.columns.last.choices!.map((c) => c.text), ['Open', 'Paid', 'Cancelled']);
    });

    test('objects become rows and back', () {
      final order = Order()
        ..id = 4
        ..amount = 9.5
        ..status = OrderStatus.paid
        ..placed = DateTime(2026, 2, 3, 4, 5);
      final row = ordersPage.toRow(order);
      expect(row['status'], 1);
      final back = ordersPage.fromRow(row);
      expect((back.id, back.amount, back.status, back.placed), (4, 9.5, OrderStatus.paid, order.placed));
      expect(ordersPage.fromRow({'amount': 5}).amount, 5.0, reason: 'JSON sends 5, not 5.0');
    });
  });

  // Every source on the phone passes the same tests, so changing one for another changes nothing for people.
  localSourceTests('memory', () => MemorySource(pages: crudPages, texts: arabic));
  localSourceTests('sqlite', () => SqliteSource(pages: crudPages, texts: arabic, file: inMemoryDatabasePath, factory: databaseFactoryFfiNoIsolate));
}

void localSourceTests(String name, LocalSource Function() create) {
  late LocalSource source;
  setUp(() async => await addSamples(source = create()));
  tearDown(() async {
    if (source case final SqliteSource sqlite) await sqlite.close();
  });

  group(name, () {
    test('search, sort and paging', () async {
      final result = await source.list('customers', const CrudQuery(size: 10, sort: SortSchema('joined', descending: true), filters: {'name': '000', 'active': 'true'}));
      expect(result.value!.total, 7); // 0001-0009 without 4 and 8
      expect(result.value!.items.first['name'], 'Customer 0009');
      final range = await source.list('customers', const CrudQuery(filters: {'joined.from': '2020-01-05', 'joined.to': '2020-01-07'}));
      expect(range.value!.total, 3);
      final unknown = await source.list('customers', const CrudQuery(filters: {'nope': '1'}));
      expect(unknown.value!.total, 0);
    });

    test('a range of date-times includes the whole last day', () async {
      final result = await source.list('orders', const CrudQuery(filters: {'placed.from': '2026-01-02', 'placed.to': '2026-01-03'}));
      expect(result.value!.total, 2);
    });

    test('rules are checked when saving', () async {
      final empty = await source.save('customers', null, {'name': '', 'joined': '2026-01-01'});
      expect(empty.errors['name'], ['Name is required.']);
      final taken = await source.save('customers', null, {'name': 'A', 'joined': '2026-01-01', 'email': 'C1@example.com'});
      expect(taken.errors['email'], ['Email is already used.']);
      final same = await source.save('customers', '1', {'name': 'A', 'joined': '2026-01-01', 'email': 'c1@example.com'});
      expect(same.ok, isTrue, reason: 'its own value is not taken');
      source.culture = 'ar-SA';
      final arabicText = await source.save('customers', null, {'name': '<b>', 'joined': '2026-01-01'});
      expect(arabicText.errors['name'], ['الاسم غير صالح.']);
    });

    test('values that are not form fields are ignored', () async {
      final saved = await source.save('customers', null, {'name': 'A', 'joined': '2026-01-01', 'id': 1, 'role': 'admin'});
      expect(saved.value!['id'], 2001);
      expect(saved.value!.containsKey('role'), isFalse);
    });

    test('deleting a parent deletes its children', () async {
      await source.delete('customers', '1');
      final left = await source.list('orders', const CrudQuery(filters: {'customerId': '1'}));
      expect(left.value!.total, 0);
    });

    test('lookups search, and label chosen values', () async {
      expect((await source.lookup('categories', search: 'oo')).value!.map((i) => i.text), ['Books', 'Tools']);
      expect((await source.lookup('categories', ids: ['2'])).value!.single.text, 'Games');
    });

    test('typed characters are only text, never part of a query', () async {
      for (final typed in ['%', '_', "' OR 1=1 --", r'\']) {
        expect((await source.list('customers', CrudQuery(filters: {'name': typed}))).value!.total, 0, reason: typed);
        expect((await source.lookup('customers', search: typed)).value, isEmpty, reason: typed);
      }
      await source.save('categories', null, {'name': "50% '_ off"});
      expect((await source.lookup('categories', search: "% '_")).value!.single.text, "50% '_ off");
      expect((await source.list('customers', const CrudQuery(size: 1, sort: SortSchema('name; DROP TABLE customers')))).value!.items, hasLength(1));
    });

    test('equal values keep one order, so no row is on two pages', () async {
      final seen = <Object?>{};
      for (var page = 1; page <= 4; page++) {
        final rows = await source.list('orders', CrudQuery(page: page, size: 15, sort: const SortSchema('status', descending: true)));
        seen.addAll(rows.value!.items.map((r) => r['id']));
        expect(rows.value!.total, 60);
      }
      expect(seen, hasLength(60));
      expect((await source.list('orders', const CrudQuery(page: 9, size: 15))).value!.total, 60, reason: 'past the end');
    });

    test('values come back as they were saved', () async {
      final values = {'customerId': 2, 'placed': '2026-03-04T05:06', 'amount': 12.25, 'status': 2};
      final saved = (await source.save('orders', null, values)).value!;
      final row = (await source.get('orders', '${saved['id']}')).value!;
      expect({for (final key in values.keys) key: row[key]}, values);
      expect((await source.get('customers', '4')).value!['active'], false);
    });

    test('missing rows and unknown pages are 404', () async {
      expect((await source.get('customers', '99999')).status, 404);
      expect((await source.delete('customers', '99999')).status, 404);
      expect((await source.save('customers', '99999', {'name': 'A', 'joined': '2026-01-01'})).status, 404);
      expect((await source.list('nope', const CrudQuery())).status, 404);
    });

    test('rows as objects', () async {
      final List<Customer> customers = await source.items(customersPage, const CrudQuery(size: 2));
      expect(customers.map((c) => c.name), ['Customer 0001', 'Customer 0002']);
    });
  });
}
