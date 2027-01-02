import 'dart:convert';
import 'dart:io';

import 'package:attritect_mobile_offline/attritect_mobile_offline.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  var body = {'title': 'Koshary', 'steps': ['Boil']};
  var etag = '"v1"';
  var status = 200;
  var calls = 0;
  final client = MockClient((req) async {
    calls++;
    if (req.url.path.endsWith('.jpg')) return http.Response.bytes([1, 2, 3], 200, headers: {'content-type': 'image/jpeg'});
    if (status != 200) return http.Response('', status);
    if (req.headers['If-None-Match'] == etag) return http.Response('', 304, headers: {'etag': etag});
    return http.Response(jsonEncode(body), 200, headers: {'etag': etag, 'content-type': 'application/json'});
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('shelf');
    body = {'title': 'Koshary', 'steps': ['Boil']};
    etag = '"v1"';
    status = 200;
    calls = 0;
  });
  tearDown(() => dir.delete(recursive: true));

  test('saves a document and its picture, lists and removes it', () async {
    final shelf = OfflineShelf(dir, client: client);
    final copy = await shelf.save(id: 'koshary', url: 'https://x.test/api/koshary', title: 'Koshary', pictureUrl: 'https://x.test/k.jpg');
    expect(copy.body['title'], 'Koshary');
    expect(File(copy.picturePath!).lengthSync(), 3);
    expect((await shelf.list()).map((c) => c.id), ['koshary']);
    expect(await shelf.bytesUsed(), greaterThan(3));
    await shelf.remove('koshary');
    expect(await shelf.list(), isEmpty);
  });

  test('refresh sends the ETag, keeps an unchanged copy and replaces a changed one', () async {
    final shelf = OfflineShelf(dir, client: client);
    final first = await shelf.save(id: 'k', url: 'https://x.test/api/k', title: 'K');
    var r = await shelf.refreshAll();
    expect(r.unchanged, 1);
    expect((await shelf.get('k'))!.updatedAt, first.updatedAt);
    body = {'title': 'Koshary', 'steps': ['Boil', 'Fry onions']};
    etag = '"v2"';
    r = await shelf.refreshAll();
    expect(r.updated, 1);
    final next = (await shelf.get('k'))!;
    expect(next.body['steps'], hasLength(2));
    expect(next.etag, '"v2"');
    expect(next.savedAt, first.savedAt);
  });

  test('a document the server removed is kept and marked gone; an unreachable server changes nothing', () async {
    final shelf = OfflineShelf(dir, client: client);
    await shelf.save(id: 'k', url: 'https://x.test/api/k', title: 'K');
    status = 404;
    expect((await shelf.refreshAll()).gone, 1);
    expect((await shelf.get('k'))!.gone, isTrue);
    final down = OfflineShelf(dir, client: MockClient((_) async => throw const SocketException('down')));
    expect((await down.refreshAll()).failed, 1);
    expect((await down.get('k'))!.body['title'], 'Koshary');
  });

  test('canDownload false asks nothing', () async {
    final shelf = OfflineShelf(dir, client: client);
    await shelf.save(id: 'k', url: 'https://x.test/api/k', title: 'K');
    calls = 0;
    final r = await shelf.refreshAll(canDownload: () async => false);
    expect(r.skipped, isTrue);
    expect(calls, 0);
  });

  test('refuses ids that could leave the folder, and a save that fails keeps nothing', () async {
    final shelf = OfflineShelf(dir, client: client);
    expect(() => shelf.save(id: '../x', url: 'https://x.test/a', title: ''), throwsArgumentError);
    status = 500;
    await expectLater(shelf.save(id: 'k', url: 'https://x.test/api/k', title: 'K'), throwsA(isA<OfflineException>()));
    expect(await shelf.has('k'), isFalse);
  });
}
