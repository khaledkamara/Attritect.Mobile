import 'dart:convert';

import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class Store implements TokenStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String? token) async => value = token;
}

class Cache implements CrudCache {
  final saved = <String, String>{};
  @override
  Future<String?> read(String key) async => saved[key];
  @override
  Future<void> write(String key, String? text) async => text == null ? saved.remove(key) : saved[key] = text;
  @override
  Future<void> clear() async => saved.clear();
}

/// A server with the rules of the C# package: an access token works until [expire], a refresh token once.
class Server {
  int number = 0, refreshes = 0, refreshStatus = 200;
  String access = '', refresh = '';
  bool down = false, codeNeeded = false;
  List<Object> pages = [{'id': 'cities', 'title': 'Cities'}];
  final calls = <String>[];

  void expire() => access = 'ended';

  http.Response _json(Object? body, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(body)), status);

  http.Response _tokens() {
    number++;
    return _json({'accessToken': access = 'a$number', 'expiresIn': 900, 'refreshToken': refresh = 'r$number'});
  }

  late final client = MockClient((request) async {
    if (down) throw http.ClientException('down');
    calls.add(request.url.path);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    switch (request.url.path) {
      case '/api/auth/sign-in':
        final body = jsonDecode(request.body) as Map;
        if (body['userName'] != 'sara' || body['password'] != 'right') return _json({}, 401);
        return codeNeeded && body['code'] != '123456' ? _json({'code': 'codeRequired'}, 401) : _tokens();
      case '/api/auth/refresh':
        refreshes++;
        if (refreshStatus != 200) return _json({}, refreshStatus);
        return jsonDecode(request.body)['refreshToken'] == refresh ? _tokens() : _json({}, 401);
      case '/api/auth/sign-out':
        refresh = '';
        return http.Response('', 204);
    }
    return request.headers['Authorization'] == 'Bearer $access' ? _json(pages) : _json({}, 401);
  });
}

void main() {
  late Server server;
  late Store store;
  late Cache cache;
  CrudAuth auth() => CrudAuth.server('https://a.test/', store: store, client: server.client);
  ApiSource api([CrudAuth? use]) => ApiSource('https://a.test', auth: use ?? auth(), client: server.client, cache: cache);
  setUp(() => (server, store, cache) = (Server(), Store(), Cache()));

  test('tokens from another call of the server are taken and kept, a wrong shape changes nothing', () async {
    final a = auth();
    expect(await a.signIn('sara', 'right'), 200);
    final before = a.headers;
    expect(a.refreshToken, 'r1');
    expect(await a.useTokens({'nothing': 'here'}), isFalse);
    expect(a.headers, before);
    expect(await a.useTokens({'accessToken': 'switched', 'refreshToken': 'r-switched', 'expiresIn': 900}), isTrue);
    expect(a.headers['Authorization'], 'Bearer switched');
    expect(jsonDecode(store.value!)['refresh'], 'r-switched');
    expect(a.refreshToken, 'r-switched');
  });

  test('after signing in once, a restarted app is still signed in', () async {
    expect(await auth().signIn('sara', 'right'), 200);
    server.expire();
    final next = api();
    await next.auth.restore();
    expect(next.auth.signedIn, isTrue);
    expect((await next.menu()).ok, isTrue);
    expect(store.value, contains('r2'), reason: 'the new refresh token is saved');
  });

  test('many calls with an ended token share one refresh', () async {
    final source = api();
    await source.auth.signIn('sara', 'right');
    server.expire();
    final results = await Future.wait([for (var i = 0; i < 5; i++) source.send('GET', 'x$i', (_) {})]);
    expect(results.every((r) => r.ok), isTrue);
    expect(server.refreshes, 1);
  });

  test('no connection or a busy server never signs anyone out', () async {
    final source = api();
    await source.auth.signIn('sara', 'right');
    server
      ..expire()
      ..refreshStatus = 503;
    expect((await source.send('GET', 'x', (_) {})).status, 0);
    server.down = true;
    expect((await source.send('GET', 'x', (_) {})).status, 0);
    expect(source.auth.signedIn, isTrue);
    server
      ..down = false
      ..refreshStatus = 200;
    expect((await source.send('GET', 'x', (_) {})).ok, isTrue);
  });

  test('a session ended on the server signs out and leaves nothing behind', () async {
    final source = api();
    await source.auth.signIn('sara', 'right');
    await source.menu();
    expect(cache.saved, isNotEmpty);
    server
      ..expire()
      ..refresh = 'ended';
    expect((await source.send('GET', 'x', (_) {})).status, 401);
    expect((source.auth.signedIn, store.value, cache.saved.isEmpty), (false, null, true));
  });

  test('signing out ends the session on the server too', () async {
    final source = api();
    await source.auth.signIn('sara', 'right');
    await source.auth.signOut();
    expect((server.refresh, store.value, source.auth.signedIn), ('', null, false));
  });

  test('signing out while a token is being fetched stays signed out', () async {
    final source = api();
    await source.auth.signIn('sara', 'right');
    server.expire();
    final call = source.send('GET', 'x', (_) {});
    await Future<void>.delayed(const Duration(milliseconds: 7)); // the refresh is on its way
    await source.auth.signOut();
    await call;
    expect((source.auth.signedIn, store.value), (false, null));
  });

  test('a damaged saved sign-in means signing in again, not a crash', () async {
    store.value = 'not json';
    final source = auth();
    await source.restore();
    expect((source.signedIn, store.value), (false, null));
  });

  test('the menu opens without a connection, and changes show the next time', () async {
    final source = api();
    await source.auth.signIn('sara', 'right');
    await source.menu();
    server.pages = [{'id': 'cities', 'title': 'Towns'}];
    expect((await source.menu()).value!.single.title, 'Cities');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    server.down = true;
    expect((await source.menu()).value!.single.title, 'Towns');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  });

  testWidgets('asks for the authenticator code when the server wants one', (tester) async {
    server.codeNeeded = true;
    await tester.pumpWidget(CrudApp(source: api()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'sara');
    await tester.enterText(find.byType(TextField).at(1), 'right');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('Sign in failed. Check your details.'), findsNothing);
    await tester.enterText(find.byType(TextField).at(2), '١٢٣٤٥٦');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('Cities'), findsOneWidget);
  });
}
