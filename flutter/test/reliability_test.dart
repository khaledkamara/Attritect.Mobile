// Bad connections, full phones, double taps and unusual data: each test is a mistake that was found once.
import 'dart:async';
import 'dart:convert';

import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile/src/data/validation.dart';
import 'package:attritect_mobile/src/widgets/crud_import.dart';
import 'package:attritect_mobile/src/widgets/crud_permissions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response json(Object? body, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(body)), status);

class Store implements TokenStore {
  Store([this.value]);
  String? value;
  bool broken = false;
  final waits = <int>[]; // milliseconds each write takes
  @override
  Future<String?> read() async => broken ? throw StateError('locked') : value;
  @override
  Future<void> write(String? token) async {
    await Future<void>.delayed(Duration(milliseconds: waits.isEmpty ? 0 : waits.removeAt(0)));
    value = token;
  }
}

class Cache implements CrudCache {
  final saved = <String, String>{};
  bool full = false;
  @override
  Future<String?> read(String key) async => saved[key];
  @override
  Future<void> write(String key, String? text) async => full ? throw StateError('disk full') : (text == null ? saved.remove(key) : saved[key] = text);
  @override
  Future<void> clear() async => full ? throw StateError('disk full') : saved.clear();
}

CrudPageDef<CrudRow> page(List<FieldSchema> fields, {CrudRow start = const {}}) => CrudPageDef(
      schema: PageSchema(page: 'things', title: 'Things', itemTitle: 'Thing', columns: const [ColumnSchema(name: 'name', title: 'Name')], fields: fields),
      fromRow: (r) => r,
      toRow: (r) => r,
      newRow: () => {'id': 0, ...start},
    );

const name = FieldSchema(name: 'name', label: 'Name');

/// Counts saves, and answers when told to.
class Slow extends MemorySource {
  Slow() : super(pages: [page(const [name])]);
  int saves = 0;
  bool down = false;
  Completer<void>? gate;
  @override
  Future<CrudResult<CrudRow>> save(String page, String? id, CrudRow values) async {
    saves++;
    await gate?.future;
    return super.save(page, id, values);
  }

  @override
  Future<CrudResult<CrudRows>> list(String page, CrudQuery query) async => down ? const CrudResult.failed(0, message: 'No connection') : super.list(page, query);
}

class Files implements CrudFiles {
  @override
  Future<CrudFile?> pick() async => throw StateError('no file app');
  @override
  Future<bool> save(CrudFile file) async => throw StateError('no file app');
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('connection', () {
    testWidgets('a server that never answers is given up on', (tester) async {
      final api = ApiSource('https://a.test', client: MockClient((_) => Completer<http.Response>().future));
      CrudResult<CrudRow>? got;
      unawaited(api.get('things', '1').then((r) => got = r));
      await tester.pump(const Duration(seconds: 31));
      expect(got?.status, 0);
    });

    testWidgets('a save without an answer says it may have been saved', (tester) async {
      final api = ApiSource('https://a.test', client: MockClient((_) => Completer<http.Response>().future));
      CrudResult<CrudRow>? got;
      unawaited(api.save('things', null, {}).then((r) => got = r));
      await tester.pump(const Duration(seconds: 31));
      expect(got?.message, contains('may have been saved'));
    });

    testWidgets('a big file gets more time than a page', (tester) async {
      final api = ApiSource('https://a.test', client: MockClient((_) => Future.delayed(const Duration(minutes: 2), () => http.Response('a,b', 200))));
      CrudResult<CrudFile>? got;
      unawaited(api.exportFile('things', 'csv', const CrudQuery()).then((r) => got = r));
      await tester.pump(const Duration(minutes: 3));
      expect(got?.ok, isTrue);
    });

    test('an answer that can\'t be read is not called a lost connection', () async {
      final api = ApiSource('https://a.test', client: MockClient((_) async => http.Response('<html>', 200)));
      final result = await api.list('things', const CrudQuery());
      expect((result.ok, result.message?.contains('connection')), (false, false));
    });

    test('a file with a damaged name still downloads', () async {
      final api = ApiSource('https://a.test', client: MockClient((_) async => http.Response('a', 200, headers: {'content-disposition': "attachment; filename*=UTF-8''a%ZZ.csv"})));
      expect((await api.exportFile('things', 'csv', const CrudQuery())).value?.name, 'things.csv');
    });

    test('a full phone still opens pages', () async {
      final cache = Cache()..full = true;
      final api = ApiSource('https://a.test', cache: cache, client: MockClient((_) async => json([{'id': 'a', 'title': 'A'}])));
      expect((await api.menu()).ok, isTrue);
      cache.saved['https://a.test/api/crud/en/pages'] = '[]';
      expect((await api.menu()).ok, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 5)); // the write in the background fails quietly too
    });
  });

  group('sign-in', () {
    CrudAuth auth(Store store, Future<http.Response> Function(http.Request) answer) =>
        CrudAuth(loginUrl: 'https://a.test/login', refreshUrl: 'https://a.test/refresh', store: store, client: MockClient(answer));

    test('secure storage that can\'t be read now doesn\'t lose the sign-in', () async {
      final store = Store('{"access":"a","refresh":"r"}')..broken = true;
      await auth(store, (_) async => json({})).restore();
      expect(store.value, isNotNull);
    });

    test('the token of the person before is never used for the next one', () async {
      final store = Store('{"access":"a","refresh":"first"}');
      final one = auth(store, (_) async => json({'token': 'b'}));
      await one.restore();
      await one.signIn('second', 'x');
      expect(store.value, isNot(contains('first')));
    });

    test('a slow save never brings back a sign-in after signing out', () async {
      final store = Store()..waits.addAll([20, 0]);
      final one = auth(store, (_) async => json({'token': 'b'}));
      final signIn = one.signIn('a', 'x');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await one.signOut();
      await signIn;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(store.value, isNull);
    });

    test('a late answer for one person neither signs out nor acts as the next', () async {
      final store = Store();
      final hold = Completer<void>();
      final sent = <String>[];
      late CrudAuth one;
      final client = MockClient((r) async {
        if (r.url.path == '/login') return json({'token': jsonDecode(r.body)['username']});
        sent.add(r.headers['Authorization']!);
        if (sent.length == 1) await hold.future;
        return json({}, 401);
      });
      one = CrudAuth(loginUrl: 'https://a.test/login', store: store, client: client);
      final api = ApiSource('https://a.test', auth: one, client: client);
      await one.signIn('sara', 'x');
      final late_ = api.save('things', null, {'name': 'by sara'});
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await one.signOut();
      await one.signIn('omar', 'x');
      hold.complete();
      expect((await late_).ok, isFalse);
      expect(sent, ['Bearer sara']);
      expect(one.signedIn, isTrue);
    });

    test('a menu kept by someone who isn\'t signed in anymore is not shown to the next person', () async {
      final cache = Cache()..saved['https://a.test/api/crud/en/pages'] = '[{"id":"secret","title":"Secret"}]';
      final client = MockClient((r) async => json(r.url.path == '/login' ? {'token': 't'} : []));
      final api = ApiSource('https://a.test', auth: CrudAuth(loginUrl: 'https://a.test/login', client: client), client: client, cache: cache);
      await api.auth.restore();
      await api.auth.signIn('omar', 'x');
      expect((await api.menu()).value, isEmpty);
    });

    testWidgets('a server with a problem is not a wrong password', (tester) async {
      final client = MockClient((_) async => json({}, 503));
      await tester.pumpWidget(CrudApp(source: ApiSource('https://a.test', auth: CrudAuth(loginUrl: 'https://a.test/login', client: client), client: client)));
      await tester.pumpAndSettle();
      await tap(tester, find.byType(FilledButton));
      expect(find.text('Sign in failed. Check your details.'), findsNothing);
      expect(find.textContaining('busy'), findsOneWidget);
    });
  });

  group('screens', () {
    testWidgets('two quick taps save once', (tester) async {
      final source = Slow();
      await tester.pumpWidget(CrudApp(source: source));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Things'));
      await tap(tester, find.byType(FloatingActionButton));
      await tester.enterText(find.byType(TextField), 'A');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(source.saves, 1);
    });

    testWidgets('going back while saving still shows the new row', (tester) async {
      final source = Slow()..gate = Completer();
      await tester.pumpWidget(CrudApp(source: source));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Things'));
      await tap(tester, find.byType(FloatingActionButton));
      await tester.enterText(find.byType(TextField), 'Mine');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(seconds: 1));
      source.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Mine'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsOneWidget);
    });

    testWidgets('"Try again" works after a failed refresh', (tester) async {
      final source = Slow();
      await source.save('things', null, {'name': 'A'});
      await tester.pumpWidget(CrudApp(source: source));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Things'));
      source.down = true;
      await tester.fling(find.text('A'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(find.text('No connection'), findsOneWidget);
      source.down = false;
      await tap(tester, find.text('Try again'));
      expect(find.text('No connection'), findsNothing);
    });

    testWidgets('a date outside the calendar, such as C#\'s empty date, still opens it', (tester) async {
      final source = MemorySource(pages: [page(const [FieldSchema(name: 'at', label: 'At', type: 'date', input: 'date')])]);
      await source.insertAll('things', [{'name': 'A', 'at': '0001-01-01'}]);
      await tester.pumpWidget(CrudApp(source: source));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Things'));
      await tap(tester, find.text('A'));
      await tap(tester, find.byIcon(Icons.calendar_today).evaluate().isEmpty ? find.text('At') : find.byIcon(Icons.calendar_today));
      expect(find.byType(DatePickerDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a file screen that fails says so', (tester) async {
      final source = MemorySource(pages: [page(const [name])]);
      await tester.pumpWidget(MaterialApp(home: CrudScope(source: source, files: Files(), child: Scaffold(body: CrudImport(schema: source.pages.single.schema)))));
      await tap(tester, find.byIcon(Icons.attach_file));
      expect(tester.takeException(), isNull);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('a role with more permissions than one page of the server shows them all', (tester) async {
      final granted = [for (var i = 0; i < 130; i++) {'id': i, 'permission': i == 129 ? 'crud:last:view' : 'crud:p$i:view'}];
      final api = ApiSource('https://a.test', client: MockClient((r) async {
        if (r.url.path.endsWith('/schema')) {
          return json({'culture': 'en', 'direction': 'ltr', 'calendar': 'gregorian', 'page': 'x', 'title': 'x', 'itemTitle': 'x', 'key': 'id',
            'permissions': {'view': true, 'create': true, 'update': true, 'delete': true}, 'columns': [], 'search': [], 'fields': [], 'rowActions': [], 'defaultSort': [], 'parent': null, 'children': []});
        }
        if (r.url.path.endsWith('/pages/permissions')) return json([{'permission': 'last', 'title': 'Last', 'actions': ['view'], 'rights': []}]);
        final number = int.parse(r.url.queryParameters['page']!); // the server never gives more than 100 at once
        return json({'items': granted.skip((number - 1) * 100).take(100).toList(), 'total': granted.length});
      }));
      await tester.pumpWidget(MaterialApp(home: CrudScope(source: api, child: const CrudPermissions(role: '1', title: 'Admin'))));
      await tester.pumpAndSettle();
      expect(tester.widget<ExpansionTile>(find.byType(ExpansionTile)).subtitle, isA<Text>().having((t) => t.data, 'data', isNot('—')));
    });
  });

  group('rules', () {
    String? check(String pattern, String value) => validateField(FieldSchema(name: 'a', label: 'A', pattern: pattern), value, 'en');

    test('a pattern covers the whole value, as in C#', () {
      expect(check(r'\d{5}', '12345'), isNull);
      expect(check(r'\d{5}', 'abc123456'), isNotNull);
      expect(check('a|b', 'ab'), isNotNull);
      expect(check(r'^[^<>]*$', 'x'), isNull);
    });

    test('a pattern with letters of any language works; one Dart can\'t read is left to the server', () {
      expect(check(r'\p{L}+', 'سارة'), isNull);
      expect(check(r'(?>a+)b', 'zzz'), isNull);
    });
  });

  test('a CSV date that doesn\'t exist is a mistake, not another day', () async {
    final source = MemorySource(pages: [page(const [name, FieldSchema(name: 'at', label: 'At', type: 'date', input: 'date')])]);
    Future<Object?> failed(String at) async =>
        (await source.importFile('things', CrudFile('a.csv', utf8.encode('Name,At\nA,$at')), dryRun: true)).value!['failed'];
    expect((await failed('2026-02-30'), await failed('2026-02-28'), await failed('2026-02-28 10:30')), (1, 0, 0));
  });
}
