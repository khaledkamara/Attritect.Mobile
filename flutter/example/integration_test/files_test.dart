// Saves and chooses a file with Android's own screens. Something outside the app has to tap there:
// node tool/android_files.mjs & flutter test integration_test/files_test.dart -d <device> --dart-define=FILES=true
import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile_device/attritect_mobile_device.dart';
import 'package:attritect_mobile_example/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a list goes out as a file, and comes back from it', (tester) async {
    await tester.pumpWidget(CrudApp(title: 'Shop', source: sampleData(), files: const DeviceFiles()));
    await waitFor(tester, find.text('Products'));
    await tap(tester, find.text('Products'));
    await waitFor(tester, find.text('Product 1'));
    await menu(tester, 'Export: CSV');
    await menu(tester, 'Import');
    await tap(tester, find.byIcon(Icons.attach_file));
    await waitFor(tester, find.textContaining(RegExp(r'^Products.*\.csv$')), seconds: 120);
    await tap(tester, find.text('Check'));
    await waitFor(tester, find.textContaining('New: 40'));
    await tap(tester, find.widgetWithText(FilledButton, 'Import'));
    await waitFor(tester, find.textContaining('✓ Imported'));
  }, skip: !const bool.fromEnvironment('FILES'), timeout: const Timeout(Duration(minutes: 5)));
}
