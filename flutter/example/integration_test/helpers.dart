import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Real files, calls and other apps' screens take real time.
Future<void> waitFor(WidgetTester tester, Finder finder, {int seconds = 15}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (finder.evaluate().isEmpty && DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (finder.evaluate().isEmpty) fail('Not on screen: $finder. Shown: ${[for (final w in tester.widgetList<Text>(find.byType(Text))) w.data]}');
  await tester.pumpAndSettle();
}

/// Opens the menu of a row, or of the page without one, and chooses [item].
Future<void> menu(WidgetTester tester, String item, {String? row}) async {
  final place = row == null ? find.byType(AppBar) : find.widgetWithText(ListTile, row);
  await tap(tester, find.descendant(of: place.last, matching: find.byTooltip('More')));
  await tap(tester, find.text(item).last);
}
