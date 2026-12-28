import 'dart:convert';

import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile/src/widgets/crud_history.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final (rtl, shown) in [(false, 'Name: a → ب'), (true, 'Name: \u2068a\u2069 ← \u2068ب\u2069')]) {
    testWidgets('a change reads from old to new, rtl: $rtl', (tester) async {
      final entry = {'id': 1, 'rowId': '7', 'action': 'update', 'userName': 'sara', 'at': '2026-01-02T03:04:05Z', 'changes': [{'field': 'name', 'old': 'a', 'new': 'ب'}]};
      final api = ApiSource('https://a.test', client: MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode([entry])), 200)));
      final schema = PageSchema(page: 'cities', title: 'Cities', itemTitle: 'City', rtl: rtl, fields: const [FieldSchema(name: 'name', label: 'Name')]);
      await tester.pumpWidget(CrudScope(source: api, child: MaterialApp(localizationsDelegates: GlobalMaterialLocalizations.delegates, home: CrudHistory(schema: schema, id: '7'))));
      await tester.pumpAndSettle();
      expect(find.textContaining(shown), findsOneWidget);
    });
  }
}
