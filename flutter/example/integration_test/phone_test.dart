// What only a real Android or iPhone can show: its SQLite, secure storage and files.
// flutter test integration_test -d <device>
import 'dart:convert';
import 'dart:io';

import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile_device/attritect_mobile_device.dart';
import 'package:attritect_mobile_example/crud_pages.g.dart';
import 'package:attritect_mobile_example/main.dart';
import 'package:attritect_mobile_sqlite/attritect_mobile_sqlite.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helpers.dart';

/// A small server with the token rules of `Attritect.SignIn`: an access token works until [expire], a refresh token once.
class Server {
  late HttpServer http;
  int number = 0, refreshes = 0;
  String access = '', refresh = '';

  late final String address;
  void expire() => access = 'ended';

  Future<void> start() async {
    http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    address = 'http://127.0.0.1:${http.port}';
    http.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      final (status, answer) = _answer(request, body.isEmpty ? const {} : jsonDecode(body) as Map);
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(answer));
      await request.response.close();
    });
  }

  (int, Object) _tokens() {
    number++;
    return (200, {'accessToken': access = 'a$number', 'expiresIn': 900, 'refreshToken': refresh = 'r$number'});
  }

  (int, Object) _answer(HttpRequest request, Map body) {
    switch (request.uri.path) {
      case '/api/auth/sign-in':
        return body['password'] == 'demo' ? _tokens() : (401, {});
      case '/api/auth/refresh':
        refreshes++;
        return body['refreshToken'] == refresh ? _tokens() : (401, {});
      case '/api/crud/pages':
        if (request.headers.value('authorization') == 'Bearer $access') return (200, [{'id': 'cities', 'title': 'Cities'}]);
    }
    return (401, {});
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('rows stay in the phone\'s SQLite after a restart', (tester) async {
    final name = 'موسيقى ${DateTime.now().millisecondsSinceEpoch}';
    final first = SqliteSource(pages: crudPages, history: true, file: 'phone_test.db');
    await tester.pumpWidget(CrudApp(key: const ValueKey(1), source: first));
    await waitFor(tester, find.text('Categories'));
    await tap(tester, find.text('Categories'));
    await waitFor(tester, find.byType(FloatingActionButton));
    await tap(tester, find.byType(FloatingActionButton));
    await tester.enterText(find.byType(TextField), name);
    await tap(tester, find.text('Save'));
    await waitFor(tester, find.text(name));
    await first.save('products', null, {'name': name, 'categoryId': 1, 'price': 5});
    await first.delete('products', '${(await first.list('products', const CrudQuery())).value!.items.first['id']}');
    await first.close();

    final second = SqliteSource(pages: crudPages, history: true, file: 'phone_test.db');
    await tester.pumpWidget(CrudApp(key: const ValueKey(2), source: second));
    await waitFor(tester, find.text('Categories'));
    await tap(tester, find.text('Categories'));
    await waitFor(tester, find.text(name));
    final deleted = (await second.deleted('products', const CrudQuery())).value!.items.first;
    expect((await second.restoreDeleted('products', '${deleted['id']}')).ok, isTrue);
    expect((await second.changes('products', '${deleted['id']}')).value!.map((c) => c['action']), containsAll(['create', 'delete', 'restore']));
    await second.close();
  });

  testWidgets('signs in once with the phone\'s secure storage, and opens without a connection', (tester) async {
    final server = Server();
    await server.start();
    const store = SecureTokenStore(name: 'phone_test');
    await store.write(null);
    await DeviceCache().clear();
    ApiSource source() => ApiSource(server.address, auth: CrudAuth.server(server.address, store: store), cache: DeviceCache());

    await tester.pumpWidget(CrudApp(key: const ValueKey(1), source: source()));
    await waitFor(tester, find.byType(TextField));
    await tester.enterText(find.byType(TextField).at(0), 'demo');
    await tester.enterText(find.byType(TextField).at(1), 'demo');
    await tap(tester, find.byType(FilledButton));
    await waitFor(tester, find.text('Cities'));

    server.expire();
    await tester.pumpWidget(CrudApp(key: const ValueKey(2), source: source()));
    await waitFor(tester, find.text('Cities'));
    for (var i = 0; i < 50 && server.refreshes == 0; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(server.refreshes, 1);
    await tester.pump(const Duration(seconds: 1));

    await server.http.close(force: true);
    await tester.pumpWidget(CrudApp(key: const ValueKey(3), source: source()));
    await waitFor(tester, find.text('Cities'));
    await store.write(null);
  });

  testWidgets('a file of 2000 rows is imported, and a failed one leaves nothing', (tester) async {
    final source = SqliteSource(pages: crudPages, history: true, file: 'import_${DateTime.now().millisecondsSinceEpoch}.db');
    CrudFile file(int rows) => CrudFile('a.csv', utf8.encode('Name,Email\n${[for (var i = 0; i < rows; i++) 'P $i,p$i@example.com'].join('\n')}'));
    await tester.runAsync(() async {
      await source.database;
      final clock = Stopwatch()..start();
      expect((await source.importFile('customers', file(2000), dryRun: true)).value!['failed'], 0);
      final checked = clock.elapsedMilliseconds;
      expect((await source.importFile('customers', file(2000), dryRun: false)).value!['created'], 2000);
      debugPrint('IMPORT 2000 rows: check $checked ms, import ${clock.elapsedMilliseconds - checked} ms');
      await source.together(() async {
        await source.save('customers', '1', {...(await source.get('customers', '1')).value!, 'name': 'changed'});
        return const CrudResult<void>.failed(400);
      });
      expect((await source.get('customers', '1')).value!['name'], 'P 0');
      await source.close();
    });
  });

  testWidgets('2000 rows: list, Arabic and a form', (tester) async {
    await tester.pumpWidget(CrudApp(title: 'Shop', languages: const ['en', 'ar-SA'], source: sampleData()));
    await waitFor(tester, find.text('Customers'));
    await tap(tester, find.byIcon(Icons.translate));
    await tap(tester, find.text('العربية'));
    await tap(tester, find.text('العملاء'));
    await waitFor(tester, find.text('Customer 0001'));
    await tester.fling(find.byType(ListView), const Offset(0, -3000), 4000);
    await tester.pumpAndSettle();
    expect(find.text('Customer 0001'), findsNothing);
    await tap(tester, find.byType(FloatingActionButton));
    expect(find.byType(TextField), findsWidgets);
  });
}
