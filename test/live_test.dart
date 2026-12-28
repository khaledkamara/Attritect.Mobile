// Against the real C# server. Needs an API with customers, orders and roles, the user demo / demo, and
// access tokens that last 2 seconds; then:
// flutter test test/live_test.dart --dart-define=API=http://localhost:5199
import 'dart:convert';
import 'dart:io';

import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const address = String.fromEnvironment('API');

class Files implements CrudFiles {
  CrudFile? next, saved;
  @override
  Future<CrudFile?> pick() async => next;
  @override
  Future<bool> save(CrudFile file) async {
    saved = file;
    return true;
  }
}

void main() {
  if (address.isEmpty) return test('live server', () {}, skip: 'needs --dart-define=API=...');

  testWidgets('sign in once, then delete, restore, history, export, import and permissions', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    HttpOverrides.global = null;
    final files = Files();
    final source = ApiSource(address, auth: CrudAuth.server(address), headers: () => {'X-Tenant': '1'}, history: true, importExport: true);

    // Real calls need real time: let them answer, then draw.
    Future<void> settle() async {
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 12)));
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> tap(Finder finder) async {
      if (finder.hitTestable().evaluate().isEmpty) {
        fail('Not on screen: $finder. Shown: ${[for (final w in tester.widgetList<Text>(find.byType(Text))) w.data]}');
      }
      await tester.tap(finder.hitTestable().last);
      await settle();
    }

    // Its own connection: the app's one only answers while the app is drawn.
    Future<List<CrudRow>> rows(String page, [CrudQuery query = const CrudQuery()]) async => (await tester.runAsync(
          () => ApiSource(address, headers: () => {'X-Tenant': '1'}).list(page, query),
        ))!
            .value!
            .items;

    Finder row(String name) => find.ancestor(of: find.text(name), matching: find.byType(ListTile));
    Future<void> menu(String name, String item) async {
      await tap(find.descendant(of: row(name), matching: find.byTooltip('More')));
      await tap(find.text(item));
    }

    Future<void> pageMenu(String item) async {
      await tap(find.descendant(of: find.byType(AppBar), matching: find.byTooltip('More')));
      await tap(find.text(item));
    }

    await tester.pumpWidget(CrudApp(source: source, files: files));
    await settle();
    await tester.enterText(find.byType(TextField).at(0), 'demo');
    await tester.enterText(find.byType(TextField).at(1), 'demo');
    await tap(find.byType(FilledButton));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2500))); // the access token has ended
    await settle();

    await tap(find.text('customers'));
    expect(find.text('Tenant 1 customer 02'), findsOneWidget);

    await tap(row('Tenant 1 customer 02'));
    await tester.enterText(find.byType(TextField).at(1), 'new@example.com');
    await tap(find.text('Save'));
    await menu('Tenant 1 customer 02', 'History');
    expect(find.textContaining('c2@t1.example.com → new@example.com'), findsOneWidget);
    await tap(find.byTooltip('Back'));

    await menu('Tenant 1 customer 03', 'Delete');
    await tap(find.widgetWithText(FilledButton, 'Delete'));
    expect(find.text('Tenant 1 customer 03'), findsNothing);
    await pageMenu('Deleted items');
    expect(find.text('Tenant 1 customer 03'), findsOneWidget);
    await tap(find.byTooltip('Restore'));
    await tap(find.widgetWithText(FilledButton, 'Restore'));
    expect(find.text('No deleted items.'), findsOneWidget);
    await tap(find.byTooltip('Back'));
    expect(find.text('Tenant 1 customer 03'), findsOneWidget);

    await pageMenu('Export: CSV');
    final csv = utf8.decode(files.saved!.bytes);
    expect((files.saved!.name.endsWith('.csv'), csv.contains('Tenant 1 customer 45')), (true, true), reason: 'every row, not one page');
    await pageMenu('Export: Excel');
    expect(files.saved!.bytes.take(2), [0x50, 0x4b]);

    await pageMenu('Import');
    await tap(find.text('CSV'));
    final head = const LineSplitter().convert(utf8.decode(files.saved!.bytes)).first;
    files.next = CrudFile('new.csv', utf8.encode('$head\nImported one,,true,2026-01-02\n,,true,x\n')); // Name,Email,Active,Joined
    await tap(find.text('Choose an Excel or CSV file'));
    await tap(find.text('Check'));
    expect(find.textContaining('With problems: 1'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Import')).onPressed, isNull);
    await tap(find.text('Import nothing'));
    await tap(find.text('Import the other rows'));
    await tap(find.text('Check'));
    await tap(find.widgetWithText(FilledButton, 'Import'));
    final imported = await rows('customers', const CrudQuery(filters: {'name': 'Imported'}));
    expect(imported.single['joined'], startsWith('2026-01-02'));
    await tap(find.byTooltip('Back'));
    await tap(find.byTooltip('Back'));

    await tap(find.text('Roles'));
    await tap(find.byType(FloatingActionButton));
    await tester.enterText(find.byType(TextField).first, 'Clerk');
    await tap(find.text('Save'));
    await menu('Clerk', 'Permissions');
    await tap(find.text('customers'));
    await tap(find.widgetWithText(CheckboxListTile, 'View'));
    await tap(find.widgetWithText(CheckboxListTile, 'Delete permanently'));
    final granted = await rows('crud-role-permissions', const CrudQuery(filters: {'roleId': '1'}));
    expect(granted.map((r) => r['permission']), unorderedEquals(['crud:customers:view', 'crud:customers:purge']));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20)); // the idle connections close
  }, timeout: const Timeout(Duration(seconds: 80)));
}
