/// Copies of server documents kept on the phone, for use without internet: a recipe saved for cooking, a form to fill
/// in the field, a page to read on a plane. Each copy is the document's JSON, as the server sent it, and at most one
/// picture. When the phone is online, [OfflineShelf.refreshAll] asks the server whether each document changed (with
/// its ETag, so an unchanged one costs no download) and replaces the copy when it did.
///
/// ```dart
/// final shelf = OfflineShelf(Directory('${(await getApplicationSupportDirectory()).path}/saved'));
/// await shelf.save(id: 'koshary', url: 'https://example.com/api/v1/dishes/koshary', title: 'Koshary', pictureUrl: photo);
/// final copies = await shelf.list();           // newest first
/// await shelf.refreshAll(canDownload: wifiOnly ? onWifi : null);
/// ```
///
/// Pure Dart (dart:io and package:http), so it works in any Flutter app and in tests without a phone. Files are not
/// encrypted: keep only what may sit on the phone in the clear.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// One document kept on the phone.
class OfflineCopy {
  OfflineCopy({
    required this.id,
    required this.url,
    required this.title,
    required this.body,
    required this.savedAt,
    required this.updatedAt,
    this.checkedAt,
    this.etag,
    this.pictureUrl,
    this.picturePath,
    this.gone = false,
    this.extra = const {},
  });

  /// Your key for the document, such as a slug. Letters, digits, `-`, `_` and `.` only.
  final String id;

  /// Where the document comes from; a refresh asks this address again.
  final String url;
  final String title;

  /// The document as the server sent it, decoded.
  final Map<String, dynamic> body;

  /// When it was first saved, and when its content last changed (the date to show people).
  final DateTime savedAt;
  final DateTime updatedAt;

  /// When the server was last asked, whether or not the document had changed.
  final DateTime? checkedAt;
  final String? etag;
  final String? pictureUrl;

  /// The picture's file on the phone, or null when it has none or it couldn't be downloaded.
  final String? picturePath;

  /// The server said the document no longer exists (404). The copy is kept until people remove it.
  final bool gone;

  /// Small values of your own kept with the copy, such as the language it was saved in.
  final Map<String, String> extra;

  Map<String, dynamic> toJson() => {
        'id': id,
        'url': url,
        'title': title,
        'body': body,
        'savedAt': savedAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        if (checkedAt != null) 'checkedAt': checkedAt!.toUtc().toIso8601String(),
        if (etag != null) 'etag': etag,
        if (pictureUrl != null) 'pictureUrl': pictureUrl,
        if (picturePath != null) 'picturePath': picturePath,
        if (gone) 'gone': true,
        if (extra.isNotEmpty) 'extra': extra,
      };

  static OfflineCopy fromJson(Map<String, dynamic> j) => OfflineCopy(
        id: j['id'] as String,
        url: j['url'] as String,
        title: j['title'] as String? ?? '',
        body: (j['body'] as Map).cast<String, dynamic>(),
        savedAt: DateTime.parse(j['savedAt'] as String),
        updatedAt: DateTime.parse(j['updatedAt'] as String),
        checkedAt: j['checkedAt'] == null ? null : DateTime.parse(j['checkedAt'] as String),
        etag: j['etag'] as String?,
        pictureUrl: j['pictureUrl'] as String?,
        picturePath: j['picturePath'] as String?,
        gone: j['gone'] == true,
        extra: ((j['extra'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v')),
      );

  OfflineCopy _with({
    String? title,
    Map<String, dynamic>? body,
    DateTime? updatedAt,
    DateTime? checkedAt,
    String? etag,
    String? pictureUrl,
    String? picturePath,
    bool? gone,
    bool clearPicture = false,
  }) =>
      OfflineCopy(
        id: id,
        url: url,
        title: title ?? this.title,
        body: body ?? this.body,
        savedAt: savedAt,
        updatedAt: updatedAt ?? this.updatedAt,
        checkedAt: checkedAt ?? this.checkedAt,
        etag: etag ?? this.etag,
        pictureUrl: clearPicture ? null : (pictureUrl ?? this.pictureUrl),
        picturePath: clearPicture ? null : (picturePath ?? this.picturePath),
        gone: gone ?? this.gone,
        extra: extra,
      );
}

/// What a refresh did, for a message such as "2 recipes updated".
class RefreshResult {
  const RefreshResult({this.updated = 0, this.unchanged = 0, this.gone = 0, this.failed = 0, this.skipped = false});

  final int updated, unchanged, gone, failed;

  /// Nothing was asked, because [OfflineShelf.refreshAll]'s `canDownload` said no (for example, not on Wi-Fi).
  final bool skipped;
}

/// Why a save failed, in words people can be shown.
class OfflineException implements Exception {
  const OfflineException(this.message, {this.status});
  final String message;
  final int? status;
  @override
  String toString() => 'OfflineException: $message';
}

/// The folder of copies. One subfolder per document: `copy.json` and its picture.
class OfflineShelf {
  OfflineShelf(this.folder, {http.Client? client, this.headers = const {}, this.timeout = const Duration(seconds: 30), this.maxPictureBytes = 5 << 20})
      : _client = client ?? http.Client();

  final Directory folder;
  final http.Client _client;

  /// Sent with every request, such as `Accept-Language`.
  final Map<String, String> headers;
  final Duration timeout;

  /// A larger picture is not kept (the document still is).
  final int maxPictureBytes;

  static final _safeId = RegExp(r'^[A-Za-z0-9._-]{1,120}$');

  final _changes = StreamController<void>.broadcast();

  /// Fires after every save, removal and refresh, so a list on screen can reload.
  Stream<void> get changes => _changes.stream;

  Directory _dir(String id) {
    if (!_safeId.hasMatch(id) || id == '.' || id == '..') throw ArgumentError.value(id, 'id', 'letters, digits, - _ and . only');
    return Directory('${folder.path}${Platform.pathSeparator}$id');
  }

  File _file(String id) => File('${_dir(id).path}${Platform.pathSeparator}copy.json');

  /// Downloads the document (and its picture) and keeps it. Saving again replaces the copy but keeps its first date.
  /// Throws [OfflineException] when the server can't be reached or doesn't answer with JSON.
  Future<OfflineCopy> save({
    required String id,
    required String url,
    required String title,
    String? pictureUrl,
    Map<String, String> extra = const {},
  }) async {
    final old = await get(id);
    final http.Response res;
    try {
      res = await _client.get(Uri.parse(url), headers: {...headers, 'Accept': 'application/json'}).timeout(timeout);
    } on Object {
      throw const OfflineException('The server could not be reached.');
    }
    if (res.statusCode != 200) throw OfflineException('The server answered ${res.statusCode}.', status: res.statusCode);
    final body = _decode(res);
    if (body == null) throw const OfflineException('The server did not send a document.');
    final now = DateTime.now().toUtc();
    final dir = _dir(id);
    await dir.create(recursive: true);
    final picture = pictureUrl == null ? null : await _picture(dir, pictureUrl);
    final copy = OfflineCopy(
      id: id,
      url: url,
      title: title,
      body: body,
      savedAt: old?.savedAt ?? now,
      updatedAt: now,
      checkedAt: now,
      etag: res.headers['etag'],
      pictureUrl: picture == null ? null : pictureUrl,
      picturePath: picture,
      extra: extra,
    );
    await _write(copy);
    _changes.add(null);
    return copy;
  }

  /// The copy, or null when it isn't kept (or its file is damaged).
  Future<OfflineCopy?> get(String id) async {
    final file = _file(id);
    if (!await file.exists()) return null;
    try {
      return OfflineCopy.fromJson((jsonDecode(await file.readAsString()) as Map).cast<String, dynamic>());
    } on Object {
      return null;
    }
  }

  Future<bool> has(String id) => _file(id).exists();

  /// All copies, the most recently saved first.
  Future<List<OfflineCopy>> list() async {
    if (!await folder.exists()) return [];
    final out = <OfflineCopy>[];
    await for (final entry in folder.list()) {
      if (entry is! Directory) continue;
      final id = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (!_safeId.hasMatch(id)) continue;
      final copy = await get(id);
      if (copy != null) out.add(copy);
    }
    out.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return out;
  }

  /// Removes the copy and its picture.
  Future<void> remove(String id) async {
    final dir = _dir(id);
    if (await dir.exists()) await dir.delete(recursive: true);
    _changes.add(null);
  }

  /// Bytes the copies take on the phone.
  Future<int> bytesUsed() async {
    if (!await folder.exists()) return 0;
    var total = 0;
    await for (final entry in folder.list(recursive: true)) {
      if (entry is File) total += await entry.length();
    }
    return total;
  }

  /// Asks the server about every copy and replaces the ones that changed. A copy whose server can't be reached stays as it is.
  /// With `canDownload`, nothing is asked unless it answers true (give it a Wi-Fi check for a "Wi-Fi only" setting).
  Future<RefreshResult> refreshAll({Future<bool> Function()? canDownload, String? Function(OfflineCopy copy)? pictureFor}) async {
    if (canDownload != null && !await canDownload()) return const RefreshResult(skipped: true);
    var updated = 0, unchanged = 0, gone = 0, failed = 0;
    for (final copy in await list()) {
      switch (await refresh(copy, pictureFor: pictureFor)) {
        case RefreshOutcome.updated:
          updated++;
        case RefreshOutcome.unchanged:
          unchanged++;
        case RefreshOutcome.gone:
          gone++;
        case RefreshOutcome.failed:
          failed++;
      }
    }
    _changes.add(null);
    return RefreshResult(updated: updated, unchanged: unchanged, gone: gone, failed: failed);
  }

  /// Asks the server about one copy. `pictureFor` reads the picture address out of a new body, when it can change.
  Future<RefreshOutcome> refresh(OfflineCopy copy, {String? Function(OfflineCopy copy)? pictureFor}) async {
    final http.Response res;
    try {
      res = await _client
          .get(Uri.parse(copy.url), headers: {...headers, 'Accept': 'application/json', if (copy.etag != null) 'If-None-Match': copy.etag!})
          .timeout(timeout);
    } on Object {
      return RefreshOutcome.failed;
    }
    final now = DateTime.now().toUtc();
    if (res.statusCode == 304) {
      await _write(copy._with(checkedAt: now, gone: false));
      return RefreshOutcome.unchanged;
    }
    if (res.statusCode == 404 || res.statusCode == 410) {
      await _write(copy._with(checkedAt: now, gone: true));
      return RefreshOutcome.gone;
    }
    final body = res.statusCode == 200 ? _decode(res) : null;
    if (body == null) return RefreshOutcome.failed;
    if (jsonEncode(body) == jsonEncode(copy.body)) {
      await _write(copy._with(checkedAt: now, etag: res.headers['etag'], gone: false));
      return RefreshOutcome.unchanged;
    }
    var next = copy._with(body: body, updatedAt: now, checkedAt: now, etag: res.headers['etag'], gone: false);
    final newPicture = pictureFor?.call(next);
    if (pictureFor != null && newPicture != copy.pictureUrl) {
      final dir = _dir(copy.id);
      if (copy.picturePath != null) {
        final old = File(copy.picturePath!);
        if (await old.exists()) await old.delete();
      }
      final path = newPicture == null ? null : await _picture(dir, newPicture);
      next = path == null ? next._with(clearPicture: true) : next._with(pictureUrl: newPicture, picturePath: path);
    }
    await _write(next);
    return RefreshOutcome.updated;
  }

  Map<String, dynamic>? _decode(http.Response res) {
    try {
      final value = jsonDecode(utf8.decode(res.bodyBytes));
      return value is Map ? value.cast<String, dynamic>() : null;
    } on Object {
      return null;
    }
  }

  /// Downloads a picture into the copy's folder; null when it fails or is too large. Only http and https addresses.
  Future<String?> _picture(Directory dir, String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) return null;
    try {
      final res = await _client.get(uri, headers: headers).timeout(timeout);
      if (res.statusCode != 200 || res.bodyBytes.length > maxPictureBytes || res.bodyBytes.isEmpty) return null;
      final type = res.headers['content-type'] ?? '';
      final ext = type.contains('png') ? 'png' : type.contains('webp') ? 'webp' : type.contains('gif') ? 'gif' : 'jpg';
      final file = File('${dir.path}${Platform.pathSeparator}picture.$ext');
      await file.writeAsBytes(res.bodyBytes, flush: true);
      return file.path;
    } on Object {
      return null;
    }
  }

  /// Writes to a temporary file first, so a phone that switches off mid-write never leaves half a copy.
  Future<void> _write(OfflineCopy copy) async {
    final file = _file(copy.id);
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(copy.toJson()), flush: true);
    await tmp.rename(file.path);
  }

  /// Closes the HTTP client this shelf made.
  void close() {
    _client.close();
    _changes.close();
  }
}

/// What a refresh of one copy did.
enum RefreshOutcome { updated, unchanged, gone, failed }
