import 'dart:convert';

import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile/src/widgets/crud_list_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const schemaJson = '''{"culture":"en","direction":"ltr","calendar":"gregorian","page":"cities","title":"Cities","itemTitle":"City","key":"id",
"permissions":{"view":true,"create":true,"update":false,"delete":true},
"columns":[{"name":"name","title":"Name","type":"string","sortable":true,"format":null,"choices":null}],
"search":[],"fields":[{"name":"name","label":"Name","input":"text","type":"string","required":true,"maxLength":5,"pattern":null,"unique":false,"placeholder":null,"lookup":null,"default":null,"choices":null,"readOnly":false}],
"rowActions":[{"id":"edit"},{"id":"delete"}],"defaultSort":[{"name":"id","dir":"asc"}],"parent":null,"children":[]}''';

http.Response json(Object body, [int status = 200]) => http.Response.bytes(utf8.encode(body is String ? body : jsonEncode(body)), status);

class FakeStore implements TokenStore {
  String? token;
  @override
  Future<String?> read() async => token;
  @override
  Future<void> write(String? value) async => token = value;
}

void main() {
  test('sends the language, token and extra headers; reads Arabic', () async {
    late http.Request sent;
    final auth = CrudAuth(loginUrl: 'x', store: FakeStore()..token = '{"access":"abc"}');
    await auth.restore();
    final api = ApiSource('https://a.test/', auth: auth, headers: () => {'X-Tenant': '7'}, client: MockClient((r) async {
      sent = r;
      return json({'items': [{'id': 1, 'name': 'الرياض'}], 'total': 1});
    }))
      ..culture = 'ar-SA';
    final rows = await api.list('cities', const CrudQuery(filters: {'name': 'a&b'}));
    expect(sent.url.toString(), 'https://a.test/api/crud/cities?page=1&size=25&f.name=a%26b');
    expect((sent.headers['Accept-Language'], sent.headers['Authorization'], sent.headers['X-Tenant']), ('ar-SA', 'Bearer abc', '7'));
    expect(rows.value!.items.single['name'], 'الرياض');
  });

  test('problems keep their field errors; no connection is a result, not an exception', () async {
    final api = ApiSource('https://a.test', client: MockClient((r) async => r.method == 'POST'
        ? json({'title': 'Invalid', 'errors': {'name': ['Taken.']}}, 400)
        : throw http.ClientException('down')));
    expect((await api.save('cities', null, {})).errors, {'name': ['Taken.']});
    final offline = await api.get('cities', '1');
    expect((offline.status, offline.problem), (0, "Can't reach the server. Check your connection."));
  });

  test('a 401 signs out and forgets the token', () async {
    final store = FakeStore()..token = '{"access":"old"}';
    final auth = CrudAuth(loginUrl: 'x', store: store);
    await auth.restore();
    await ApiSource('https://a.test', auth: auth, client: MockClient((_) async => json('{}', 401))).menu();
    expect((auth.signedIn, store.token), (false, null));
  });

  test('a page declared in Dart keeps its look but takes the server\'s permissions', () async {
    final mine = CrudPageDef<CrudRow>(
      schema: const PageSchema(page: 'cities', title: 'My cities', itemTitle: 'City'),
      fromRow: (r) => r,
      toRow: (r) => r,
    );
    final api = ApiSource('https://a.test', pages: [mine], client: MockClient((_) async => json(schemaJson)));
    final schema = (await api.schema('cities')).value!;
    expect((schema.title, schema.permissions.update), ('My cities', false));
  });

  group('list', () {
    late List<int> ids;
    late CrudListController list;
    setUp(() async {
      ids = List.generate(10, (i) => i + 1);
      final api = ApiSource('https://a.test', client: MockClient((r) async {
        if (r.url.path.endsWith('schema')) return json(schemaJson);
        if (r.method == 'DELETE') {
          ids.remove(int.parse(r.url.pathSegments.last));
          return http.Response('', 204);
        }
        final page = int.parse(r.url.queryParameters['page']!), size = int.parse(r.url.queryParameters['size']!);
        return json({'items': [for (final id in ids.skip((page - 1) * size).take(size)) {'id': id, 'name': 'n$id'}], 'total': ids.length});
      }));
      list = CrudListController(api, 'cities', pageSize: 4);
      await list.open();
    });
    List<String> shown() => list.rows.map(list.idOf).toList();

    test('no row is skipped or repeated when rows are deleted between pages', () async {
      await list.delete('2');
      expect(shown(), ['1', '3', '4']);
      await list.loadMore();
      await list.loadMore();
      await list.loadMore();
      expect(shown(), ['1', '3', '4', '5', '6', '7', '8', '9', '10']);
      expect(list.hasMore, isFalse);
    });

    test('changing a row reloads only its page', () async {
      await list.loadMore();
      await list.reloadRow('6');
      expect(shown(), ['1', '2', '3', '4', '5', '6', '7', '8']);
    });

    test('rows deleted by someone else don\'t leave it loading forever', () async {
      await list.loadMore();
      ids.removeRange(5, 10);
      await list.loadMore();
      expect(list.hasMore, isFalse);
    });
  });

  testWidgets('signs in, and returns to the sign-in page when the token expires', (tester) async {
    var expired = false;
    final client = MockClient((r) async {
      if (r.url.path == '/login') return jsonDecode(r.body)['password'] == 'right' ? json({'token': 't'}) : json('{}', 401);
      if (expired) return json('{}', 401);
      if (r.url.path.endsWith('/pages')) return json([{'id': 'cities', 'title': 'Cities'}]);
      return r.url.path.endsWith('schema') ? json(schemaJson) : json({'items': [], 'total': 0});
    });
    final auth = CrudAuth(loginUrl: 'https://a.test/login', client: client);
    await tester.pumpWidget(CrudApp(source: ApiSource('https://a.test', auth: auth, client: client)));
    await tester.pumpAndSettle();

    Future<void> signIn(String password) async {
      await tester.enterText(find.byType(TextField).first, 'sara');
      await tester.enterText(find.byType(TextField).last, password);
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
    }

    await signIn('wrong');
    expect(find.text('Sign in failed. Check your details.'), findsOneWidget);
    await signIn('right');
    await tester.tap(find.text('Cities'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing here yet.'), findsOneWidget);
    expired = true;
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Abha');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Cities'), findsNothing);
  });
}
