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
    // The tapping from outside turns on Android's accessibility, which would count as a handle this test left open.
    tester.platformDispatcher.semanticsEnabledTestValue = false;
    addTearDown(tester.platformDispatcher.clearSemanticsEnabledTestValue);
    final files = _Files();
    await tester.pumpWidget(CrudApp(title: 'Shop', source: sampleData(), files: files));
    await waitFor(tester, find.text('Products'));
    await tap(tester, find.text('Products'));
    await waitFor(tester, find.text('Product 1'));
    await menu(tester, 'Export: CSV');
    final end = DateTime.now().add(const Duration(seconds: 120));
    while (files.saved == null && DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(files.saved, isTrue, reason: 'saved with Android\'s own screen');
    await tester.pumpAndSettle();
    await menu(tester, 'Import');
    await tap(tester, find.byIcon(Icons.attach_file));
    await waitFor(tester, find.textContaining(RegExp(r'^Products.*\.csv$')), seconds: 120);
    await tap(tester, find.text('Check'));
    await waitFor(tester, find.textContaining('New: 40'));
    await tap(tester, find.widgetWithText(FilledButton, 'Import'));
    await waitFor(tester, find.textContaining('✓ Imported'));
  }, skip: !const bool.fromEnvironment('FILES'), timeout: const Timeout(Duration(minutes: 5)));
}

/// The phone's own screens, and whether saving has ended.
class _Files implements CrudFiles {
  bool? saved;
  @override
  Future<CrudFile?> pick() => const DeviceFiles().pick();
  @override
  Future<bool> save(CrudFile file) async => saved = await const DeviceFiles().save(file);
}
