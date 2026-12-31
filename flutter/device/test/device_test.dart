import 'dart:io';

import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile_device/attritect_mobile_device.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the sign-in is kept, and forgotten', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const TokenStore store = SecureTokenStore();
    expect(await store.read(), isNull);
    await store.write('{"refresh":"r"}');
    expect(await const SecureTokenStore().read(), '{"refresh":"r"}');
    await store.write(null);
    expect(await store.read(), isNull);
  });

  test('page descriptions stay between runs until they are cleared', () async {
    final folder = Directory.systemTemp.createTempSync('attritect');
    final cache = DeviceCache(folder: folder);
    expect(await cache.read('https://a.test/pages'), isNull);
    await cache.write('https://a.test/pages', '[{"title":"العملاء"}]');
    await cache.write('https://a.test/other', '[]');
    expect(await DeviceCache(folder: folder).read('https://a.test/pages'), '[{"title":"العملاء"}]');
    await cache.write('https://a.test/other', null);
    expect(await cache.read('https://a.test/other'), isNull);
    await cache.clear();
    expect(await cache.read('https://a.test/pages'), isNull);
    folder.deleteSync(recursive: true);
  });

  test('writing, reading and clearing at the same moment never fails or leaves something behind', () async {
    final folder = Directory.systemTemp.createTempSync('attritect');
    final cache = DeviceCache(folder: folder);
    await Future.wait([
      for (var i = 0; i < 20; i++) ...[cache.write('same', '$i'), cache.write('other $i', 'x'), cache.read('same')],
      cache.clear(),
    ]);
    expect(folder.listSync(), isEmpty);
    folder.deleteSync(recursive: true);
  });
}
