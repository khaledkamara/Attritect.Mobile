import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile_example/crud_pages.g.dart';
import 'package:attritect_mobile_example/main.dart';
import 'package:attritect_mobile_example/models/customer.dart';
import 'package:attritect_mobile_example/models/order.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late MemorySource source;
  setUp(() => source = sampleData());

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

  group('memory source', () {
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

    test('rows as objects', () async {
      final List<Customer> customers = await source.items(customersPage, const CrudQuery(size: 2));
      expect(customers.map((c) => c.name), ['Customer 0001', 'Customer 0002']);
    });
  });
}
