import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile/src/data/validation.dart';
import 'package:attritect_mobile_example/crud_pages.g.dart';
import 'package:attritect_mobile_example/main.dart';
import 'package:attritect_mobile_sqlite/attritect_mobile_sqlite.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> open(WidgetTester tester, {List<String> languages = const ['en', 'ar-SA'], Map<String, FieldBuilder> fields = const {}}) async {
  await tester.pumpWidget(CrudApp(title: 'Shop', source: sampleData(), languages: languages, fields: fields));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('menu, list, and only the rows on screen are built', (tester) async {
    await open(tester);
    expect(find.text('Orders'), findsNothing, reason: 'a child page is not in the menu');
    await tap(tester, find.text('Customers'));
    expect(find.text('Customer 0001'), findsOneWidget);
    expect(tester.widgetList(find.byType(ListTile, skipOffstage: false)).length, lessThan(20));
    await tester.scrollUntilVisible(find.text('Customer 0060'), 500);
  });

  testWidgets('adds a row and shows broken rules under their fields', (tester) async {
    await open(tester);
    await tap(tester, find.text('Categories'));
    await tap(tester, find.byType(FloatingActionButton));
    await tap(tester, find.text('Save'));
    expect(find.text('Name is required.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Music');
    await tap(tester, find.text('Save'));
    expect(find.text('Music'), findsOneWidget);
  });

  testWidgets('edits a row in place, and asks before losing changes', (tester) async {
    await open(tester);
    await tap(tester, find.text('Categories'));
    await tap(tester, find.text('Books'));
    await tester.enterText(find.byType(TextField), 'Novels');
    await tester.pump();
    await tap(tester, find.byType(CloseButton));
    expect(find.text('You have unsaved changes. Close anyway?'), findsOneWidget);
    await tap(tester, find.text('Keep editing'));
    await tap(tester, find.text('Save'));
    expect(find.text('Novels'), findsOneWidget);
    expect(find.text('Books'), findsNothing);
  });

  testWidgets('deletes by swiping, after a question', (tester) async {
    await open(tester);
    await tap(tester, find.text('Categories'));
    await tester.drag(find.text('Games'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(find.text('Games'), findsNothing);
    expect(find.text('Tools'), findsOneWidget);
  });

  testWidgets('searches', (tester) async {
    await open(tester);
    await tap(tester, find.text('Customers'));
    await tap(tester, find.byIcon(Icons.search));
    await tester.enterText(find.byType(TextField).first, '0123');
    await tap(tester, find.widgetWithText(FilledButton, 'Search'));
    expect(find.text('Customer 0123'), findsOneWidget);
    expect(find.text('Customer 0001'), findsNothing);
  });

  testWidgets('child pages keep the parent for new rows', (tester) async {
    await open(tester);
    await tap(tester, find.text('Customers'));
    await tap(tester, find.byType(PopupMenuButton<VoidCallback>).first);
    await tap(tester, find.text('Orders'));
    await tap(tester, find.byType(FloatingActionButton));
    expect(find.text('Customer 0001'), findsOneWidget, reason: 'the parent is filled in, by name');
    expect(find.text('Open'), findsOneWidget, reason: 'the class starts as open');
    await tester.enterText(find.widgetWithText(TextField, 'Amount *'), '٧٧٧');
    await tap(tester, find.text('Save'));
    expect(find.textContaining('777.00'), findsOneWidget);
  });

  testWidgets('chooses a lookup by searching', (tester) async {
    await open(tester);
    await tap(tester, find.text('Products'));
    await tap(tester, find.byType(FloatingActionButton));
    await tap(tester, find.text('Category *'));
    await tester.enterText(find.byType(TextField).last, 'too');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Books'), findsNothing);
    await tap(tester, find.text('Tools'));
    expect(find.text('Tools'), findsOneWidget);
  });

  testWidgets('Arabic is right to left with Hijri dates and its own calendar', (tester) async {
    await open(tester, languages: ['ar-SA', 'en']..sort((a, b) => a == 'ar-SA' ? -1 : 1));
    await tap(tester, find.byIcon(Icons.translate));
    await tap(tester, find.text('العربية').last);
    await tap(tester, find.text('العملاء'));
    expect(Directionality.of(tester.element(find.text('Customer 0001'))), TextDirection.rtl);
    expect(find.textContaining('1441/05/07 AH'), findsOneWidget); // 2020-01-02
    await tap(tester, find.text('Customer 0001'));
    await tap(tester, find.text('1441/05/07 AH'));
    expect(find.text('جمادى الأولى'), findsOneWidget);
    await tap(tester, find.text('20'));
    await tap(tester, find.text('حسنًا'));
    expect(find.text('1441/05/20 AH'), findsOneWidget);
  });

  testWidgets('the same app on SQLite', (tester) async {
    sqfliteFfiInit();
    final source = SqliteSource(pages: crudPages, file: inMemoryDatabasePath, factory: databaseFactoryFfiNoIsolate);
    await tester.pumpWidget(CrudApp(source: source));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Categories'));
    expect(find.text('Nothing here yet.'), findsOneWidget);
    await tap(tester, find.byType(FloatingActionButton));
    await tester.enterText(find.byType(TextField), 'موسيقى');
    await tap(tester, find.text('Save'));
    expect(find.text('موسيقى'), findsOneWidget);
    await tap(tester, find.byType(FloatingActionButton));
    await tester.enterText(find.byType(TextField), 'موسيقى');
    await tap(tester, find.text('Save'));
    expect(find.text('Name is already used.'), findsOneWidget);
    await source.close();
  });

  testWidgets('one input can be replaced', (tester) async {
    await open(tester, fields: {'categories.name': (context, field, value, onChanged) => Text('mine: $value')});
    await tap(tester, find.text('Categories'));
    await tap(tester, find.text('Books'));
    expect(find.text('mine: Books'), findsOneWidget);
  });

  testWidgets('meets the tap size and label guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    await tap(tester, find.text('Customers'));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  test('a switch nobody touched is saved as off', () {
    const field = FieldSchema(name: 'closed', label: 'Closed', type: 'boolean');
    expect(startValue(field, const {}), isFalse);
    expect(startValue(field, const {'closed': true}), isTrue);
  });

  testWidgets('row actions: one with code, one that opens a page', (tester) async {
    Uri? opened;
    await tester.pumpWidget(CrudApp(title: 'Shop', source: sampleData(), actions: const {'orders.pay': pay}, onLink: (_, link) => opened = link));
    await tester.pumpAndSettle();
    Future<void> menu(Finder row, String item) async {
      await tap(tester, find.descendant(of: row, matching: find.byTooltip('More')));
      await tap(tester, find.text(item).last);
    }

    await tap(tester, find.text('Categories'));
    await menu(find.widgetWithText(ListTile, 'Games'), 'Products');
    expect(find.text('Product 1'), findsOneWidget);
    expect(find.text('Product 11'), findsNothing, reason: 'another category');
    await tap(tester, find.byTooltip('Search'));
    expect(find.text('Games'), findsWidgets, reason: 'the filter is shown by its name');
    await tap(tester, find.text('Clear'));
    expect(find.text('Product 11'), findsOneWidget);
    await tap(tester, find.byTooltip('Back'));
    await tap(tester, find.byTooltip('Back'));

    await tap(tester, find.text('Customers'));
    await menu(find.widgetWithText(ListTile, 'Customer 0001'), 'Orders');
    final open = find.byWidgetPredicate((w) => w is ListTile && w.subtitle is Text && ((w.subtitle! as Text).data ?? '').contains('Open'));
    final before = tester.widgetList(open).length;
    await menu(open.first, 'Mark as paid');
    expect(tester.widgetList(open).length, before - 1);
    final paid = find.byWidgetPredicate((w) => w is ListTile && w.subtitle is Text && ((w.subtitle! as Text).data ?? '').contains('Paid'));
    await tap(tester, find.descendant(of: paid.first, matching: find.byTooltip('More')));
    expect(find.text('Mark as paid'), findsNothing);
    expect(opened, isNull);
  });

  testWidgets('without a server: deleted rows, history and a file', (tester) async {
    final files = _Files();
    await tester.pumpWidget(CrudApp(title: 'Shop', source: sampleData(), files: files));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Products'));
    Future<void> pageMenu(String item) async {
      await tap(tester, find.descendant(of: find.byType(AppBar), matching: find.byTooltip('More')));
      await tap(tester, find.text(item));
    }

    final row = find.widgetWithText(ListTile, 'Product 1');
    await tap(tester, find.descendant(of: row, matching: find.byTooltip('More')));
    await tap(tester, find.text('Delete'));
    await tap(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(row, findsNothing);
    await pageMenu('Deleted items');
    await tap(tester, find.byTooltip('Restore'));
    await tap(tester, find.widgetWithText(FilledButton, 'Restore'));
    await tap(tester, find.byTooltip('Back'));
    await tap(tester, find.descendant(of: row, matching: find.byTooltip('More')));
    await tap(tester, find.text('History'));
    expect(find.text('Restored'), findsOneWidget);
    expect(find.text('Deleted'), findsOneWidget);
    await tap(tester, find.byTooltip('Back'));
    await pageMenu('Export: CSV');
    expect(files.saved!.name, startsWith('Products-'));
    await pageMenu('Import');
    expect(find.text('Excel'), findsNothing);
  });
}

class _Files implements CrudFiles {
  CrudFile? saved;
  @override
  Future<CrudFile?> pick() async => null;
  @override
  Future<bool> save(CrudFile file) async {
    saved = file;
    return true;
  }
}
