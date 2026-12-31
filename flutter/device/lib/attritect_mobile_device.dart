/// What `attritect_mobile` needs from the phone itself: secure storage, choosing and saving files, and a place for page
/// descriptions.
///
/// ```dart
/// void main() => runApp(CrudApp(
///       files: DeviceFiles(),
///       source: ApiSource(api, cache: DeviceCache(), auth: CrudAuth.server(api, store: SecureTokenStore())),
///     ));
/// ```
library;

import 'dart:io';

import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

/// Keeps the sign-in in the phone's secure storage (Android Keystore, iOS Keychain), so people sign in once.
///
/// Android: set `android:allowBackup="false"` in the manifest. A backup can't be read on another phone.
class SecureTokenStore implements TokenStore {
  const SecureTokenStore({this.name = 'attritect_sign_in', this.storage = const FlutterSecureStorage()});

  /// Give each server its own name when an app uses several.
  final String name;
  final FlutterSecureStorage storage;

  @override
  Future<String?> read() => storage.read(key: name);

  @override
  Future<void> write(String? token) => token == null ? storage.delete(key: name) : storage.write(key: name, value: token);
}

/// The phone's own screens for choosing and saving files. Needs no permissions.
class DeviceFiles implements CrudFiles {
  const DeviceFiles();

  @override
  Future<CrudFile?> pick() async {
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['xlsx', 'csv']);
    return file == null ? null : CrudFile(file.name, await file.readAsBytes());
  }

  @override
  Future<bool> save(CrudFile file) async => await FilePicker.saveFile(fileName: file.name, bytes: file.bytes) != null;
}

/// Page descriptions as small files in the app's cache folder. The phone may empty it: they are then fetched again.
class DeviceCache implements CrudCache {
  DeviceCache({Directory? folder}) : _folder = folder == null ? null : Future.value(folder);

  Future<Directory>? _folder;

  Future<Directory> get _open => _folder ??= () async {
        try {
          return await Directory('${(await getApplicationCacheDirectory()).path}/attritect').create(recursive: true);
        } catch (_) {
          _folder = null; // the next call tries again
          rethrow;
        }
      }();

  Future<void> _busy = Future.value();

  /// One after the other: two writes of a page share a file, and nothing may be written while the cache is emptied.
  Future<T> _next<T>(Future<T> Function() work) {
    final result = _busy.then((_) => work());
    _busy = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<File> _file(String key) async => File('${(await _open).path}/${key.fnv}.json');

  @override
  Future<String?> read(String key) => _next(() async {
    final file = await _file(key);
    if (!await file.exists()) return null;
    // The key is the first line, so two keys with one file name are never mixed up.
    final text = await file.readAsString();
    final end = text.indexOf('\n');
    return end > 0 && text.substring(0, end) == key ? text.substring(end + 1) : null;
  });

  @override
  Future<void> write(String key, String? text) => _next(() async {
    final file = await _file(key);
    if (text == null) {
      if (await file.exists()) await file.delete();
      return;
    }
    // Written next to it, then renamed: a half-written file is never read.
    final part = File('${file.path}.part');
    await part.writeAsString('$key\n$text', flush: true);
    await part.rename(file.path);
  });

  @override
  Future<void> clear() => _next(() async {
    await for (final file in (await _open).list()) {
      await file.delete();
    }
  });
}

extension on String {
  /// FNV-1a: the same on every run, unlike `hashCode`.
  String get fnv {
    var hash = 0x811c9dc5;
    for (final unit in codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16);
  }
}
