// The phone against the real C# engine: start example/server, then
// flutter test integration_test/server_test.dart -d <device> --dart-define=API=http://10.0.2.2:5199
import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile_device/attritect_mobile_device.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helpers.dart';

const api = String.fromEnvironment('API');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a page declared in C#: list, add, change, row action, delete and restore', (tester) async {
    final cache = DeviceCache();
    await cache.clear();
    final source = ApiSource(api, cache: cache);
    Future<bool> close(BuildContext context, CrudRow row) async =>
        (await source.save('tickets', '${row['id']}', {'title': row['title'], 'hours': row['hours'], 'closed': true})).ok;

    await tester.pumpWidget(CrudApp(title: 'Desk', source: source, actions: {'tickets.close': close}));
    await waitFor(tester, find.text('Tickets'));
    await tap(tester, find.text('Tickets'));
    await waitFor(tester, find.text('Ticket 01'));

    await tap(tester, find.byType(FloatingActionButton));
    await tester.enterText(find.byType(TextField).at(0), 'Ticket 02');
    await tester.enterText(find.byType(TextField).at(1), '3');
    await tap(tester, find.text('Save'));
    await waitFor(tester, find.textContaining('already')); // the server's own rule
    await tester.enterText(find.byType(TextField).at(0), 'A new one تجربة');
    await tap(tester, find.text('Save'));
    await waitFor(tester, find.text('A new one تجربة'));

    await menu(tester, 'Close ticket', row: 'A new one تجربة');
    await waitFor(tester, find.textContaining('Closed: ✓'));
    await tap(tester, find.descendant(of: find.widgetWithText(ListTile, 'A new one تجربة'), matching: find.byTooltip('More')));
    expect(find.text('Close ticket'), findsNothing, reason: 'CanClose is false now');
    await tap(tester, find.text('Delete'));
    await tap(tester, find.widgetWithText(FilledButton, 'Delete'));
    await waitFor(tester, find.text('Ticket 01'));
    expect(find.text('A new one تجربة'), findsNothing);

    await menu(tester, 'Deleted items');
    await waitFor(tester, find.text('A new one تجربة'));
    await tap(tester, find.byTooltip('Restore'));
    await tap(tester, find.widgetWithText(FilledButton, 'Restore'));
    await waitFor(tester, find.text('No deleted items.'));
    await tap(tester, find.byTooltip('Back'));
    await waitFor(tester, find.text('A new one تجربة'));
  }, skip: api.isEmpty);
}
