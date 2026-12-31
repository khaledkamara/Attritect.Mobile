import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint, mapEquals;
import 'package:http/http.dart' as http;

import '../format/crud_format.dart';
import '../schema/page_schema.dart';
import 'crud_auth.dart';
import 'crud_cache.dart';
import 'crud_files.dart';
import 'crud_source.dart';

/// Reads and writes through an Attritect API (C#, PHP, Python or TypeScript: they share one contract).
///
/// Pages declared on the server need nothing here: their description comes from the server. A page also declared in Dart is
/// drawn from the Dart class, with the permissions the server gives the signed-in person.
class ApiSource extends CrudSource {
  ApiSource(
    this.baseUrl, {
    super.pages,
    super.texts,
    this.prefix = 'api/crud',
    this.headers,
    this.cache,
    this.history = false,
    this.importExport = false,
    CrudAuth? auth,
    http.Client? client,
  })  : auth = auth ?? CrudAuth(),
        client = client ?? http.Client() {
    // What one person may open is not for the next one.
    this.auth.addListener(() {
      if (!this.auth.signedIn) cache?.clear().ignore();
    });
  }

  /// Such as `https://api.example.com`.
  final String baseUrl;
  final String prefix;
  final CrudAuth auth;
  final http.Client client;

  /// Adds headers to every call, such as the tenant.
  final Map<String, String> Function()? headers;

  /// Keeps the menu and page descriptions, so pages open at once and the menu shows without a connection.
  final CrudCache? cache;

  /// Shows who changed what (needs the Audit packages on the server).
  @override
  final bool history;

  /// Offers Excel and CSV files (needs the ImportExport packages on the server, and `CrudApp(files: ...)`).
  final bool importExport;

  @override
  List<String> get fileFormats => importExport ? const ['xlsx', 'csv'] : const [];

  static const timeout = Duration(seconds: 30);

  /// For Excel and CSV files, which the server reads or writes row by row.
  static const fileTimeout = Duration(minutes: 5);

  @override
  Future<CrudResult<List<PageInfo>>> menu() =>
      _cached('pages', (json) => [for (final page in json as List) PageInfo.fromJson(page as Json)]);

  @override
  Future<CrudResult<PageSchema>> schema(String page) => _cached('${_esc(page)}/schema', (json) {
        final server = PageSchema.fromJson(json as Json);
        return find(page)?.schema.localized(culture, text, permissions: server.permissions) ?? server;
      });

  @override
  Future<CrudResult<CrudRows>> list(String page, CrudQuery query) => send(
        'GET',
        '${_esc(page)}${_query(query)}',
        _rows,
      );

  @override
  Future<CrudResult<CrudRow>> get(String page, String id) => send('GET', '${_esc(page)}/${_esc(id)}', _row);

  @override
  Future<CrudResult<CrudRow>> save(String page, String? id, CrudRow values) =>
      id == null ? send('POST', _esc(page), _row, values) : send('PUT', '${_esc(page)}/${_esc(id)}', _row, values);

  @override
  Future<CrudResult<void>> delete(String page, String id) => send('DELETE', '${_esc(page)}/${_esc(id)}', (_) {});

  @override
  Future<CrudResult<List<LookupItem>>> lookup(String page, {String? search, List<String> ids = const [], int take = 30}) {
    final filter = ids.isNotEmpty
        ? ids.map((id) => '&ids=${_esc(id)}').join()
        : search == null || search.trim().isEmpty
            ? ''
            : '&q=${_esc(search.trim())}';
    return send('GET', '${_esc(page)}/lookup?take=$take$filter', (json) => [for (final item in json as List) LookupItem.fromJson(item as Json)]);
  }

  @override
  Future<CrudResult<CrudRows>> deleted(String page, CrudQuery query) => send('GET', '${_esc(page)}/deleted${_query(query)}', _rows);

  @override
  Future<CrudResult<void>> restoreDeleted(String page, String id) => send('POST', '${_esc(page)}/deleted/${_esc(id)}/restore', (_) {}, const {});

  @override
  Future<CrudResult<void>> purge(String page, String id) => send('DELETE', '${_esc(page)}/deleted/${_esc(id)}', (_) {});

  @override
  Future<CrudResult<List<CrudRow>>> changes(String page, [String? id]) =>
      send('GET', '${_esc(page)}/${id == null ? 'history/recent?action=delete' : '${_esc(id)}/history'}', (json) => (json as List).cast<CrudRow>());

  @override
  Future<CrudResult<void>> restoreChange(String page, String id, Object change) =>
      send('POST', '${_esc(page)}/${_esc(id)}/history/${_esc('$change')}/restore', (_) {}, const {});

  @override
  Future<CrudResult<CrudFile>> exportFile(String page, String format, CrudQuery query) =>
      _download('${_esc(page)}/export/$format${_query(query)}', '$page.$format');

  @override
  Future<CrudResult<CrudFile>> importTemplate(String page, String format, {bool children = false}) =>
      _download('${_esc(page)}/import/template/$format${children ? '?children=true' : ''}', '$page.$format');

  @override
  Future<CrudResult<CrudRow>> importFile(
    String page,
    CrudFile file, {
    required bool dryRun,
    Map<String, String> fixed = const {},
    bool validRows = false,
    String? match,
  }) =>
      _send(
        'POST',
        '${_esc(page)}/import/${file.name.toLowerCase().endsWith('.csv') ? 'csv' : 'xlsx'}?dryRun=$dryRun'
            '${fixed.entries.map((e) => '&f.${_esc(e.key)}=${_esc(e.value)}').join()}'
            '${validRows ? '&mode=validRows' : ''}${match == null ? '' : '&match=${_esc(match)}'}',
        (response) => _row(_json(response)),
        file.bytes,
        fileTimeout,
      );

  /// Everything a role can be given.
  Future<CrudResult<List<CrudRow>>> permissionCatalog() => send('GET', 'pages/permissions', (json) => (json as List).cast<CrudRow>());

  /// Sends one call. When the access token has ended, it gets a new one and tries once more; without one, the person is
  /// signed out and the app shows the sign-in page.
  Future<CrudResult<T>> send<T>(String method, String path, T Function(dynamic json) read, [Object? body]) =>
      _send(method, path, (response) => read(_json(response)), body);

  static dynamic _json(http.Response response) => response.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));

  Future<CrudResult<T>> _send<T>(String method, String path, T Function(http.Response response) read, [Object? body, Duration limit = timeout]) async {
    final session = auth.session;
    // Someone else may sign in while a call is on its way: it must not run again as that person, nor sign them out.
    CrudResult<T> ended() => CrudResult.failed(401, message: text('Unauthorized'));
    final http.Response response;
    try {
      if (!await auth.ready()) return CrudResult.failed(0, message: text('Offline'));
      if (session != auth.session) return ended();
      final token = auth.headers;
      var answer = await _call(method, path, body, limit);
      if (answer.statusCode == 401) {
        if (session != auth.session) return ended();
        // Another call may have got a new token while this one was on its way.
        final renewed = mapEquals(token, auth.headers) ? await auth.refresh() : 200;
        if (renewed == 0) return CrudResult.failed(0, message: text('Offline'));
        if (session != auth.session) return ended();
        if (renewed == 200) answer = await _call(method, path, body, limit);
        if (answer.statusCode == 401 && session == auth.session) await auth.signOut();
      }
      response = answer;
    } on TimeoutException {
      return CrudResult.failed(0, message: text(method == 'POST' ? 'No answer to a save' : 'Offline'));
    } catch (_) {
      return CrudResult.failed(0, message: text('Offline'));
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return _problem(response.statusCode, utf8.decode(response.bodyBytes, allowMalformed: true));
    }
    try {
      return CrudResult.ok(read(response), response.statusCode);
    } catch (error) {
      debugPrint('$method $path: the answer could not be read: $error');
      return CrudResult.failed(502, message: text('Bad answer'));
    }
  }

  /// Ends the connection too when [limit] has passed.
  Future<http.Response> _call(String method, String path, Object? body, Duration limit) async {
    final stop = Completer<void>();
    final request = http.AbortableRequest(method, Uri.parse('${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/$prefix/$path'), abortTrigger: stop.future)
      ..headers.addAll({'Accept': 'application/json', 'Accept-Language': culture, ...auth.headers, ...?headers?.call()});
    if (body is Uint8List) {
      request
        ..headers['Content-Type'] = 'application/octet-stream'
        ..bodyBytes = body;
    } else if (body != null) {
      request
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode(body);
    }
    return client.send(request).then(http.Response.fromStream).timeout(limit, onTimeout: () {
      stop.complete();
      throw TimeoutException(path, limit);
    });
  }

  Future<CrudResult<CrudFile>> _download(String path, String name) =>
      _send('GET', path, (response) => CrudFile(_fileName(response.headers['content-disposition']) ?? name, response.bodyBytes), null, fileTimeout);

  /// The answer of the last time at once, while a new one is fetched for the next time. Every save is still checked by the
  /// server, so an old description can't allow more than the person may do.
  Future<CrudResult<T>> _cached<T>(String path, T Function(dynamic json) read) async {
    final cache = this.cache;
    if (cache == null) return send('GET', path, read);
    final key = '$baseUrl/$prefix/$culture/$path', session = auth.session;
    Future<CrudResult<T>> fetch() async {
      Object? answer;
      final result = await send('GET', path, (json) => read(answer = json));
      if (session != auth.session) return result;
      try {
        if (result.ok) {
          await cache.write(key, jsonEncode(answer));
        } else if (result.status == 403 || result.status == 404) {
          await cache.write(key, null);
        }
      } catch (error) {
        debugPrint('The page could not be kept: $error'); // such as a full phone: the page itself is fine
      }
      return result;
    }

    try {
      final saved = await cache.read(key);
      if (saved != null) {
        final value = read(jsonDecode(saved));
        unawaited(fetch());
        return CrudResult.ok(value);
      }
    } catch (_) {
      // Written by another version of the app: fetch it again.
    }
    return fetch();
  }

  /// Reads an RFC 9457 problem response.
  CrudResult<T> _problem<T>(int status, String text) {
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      json = null;
    }
    if (json is! Json) return CrudResult.failed(status);
    final errors = json['errors'];
    return CrudResult.failed(
      status,
      message: (json['detail'] ?? json['title'])?.toString(),
      errors: errors is! Json ? const {} : {for (final e in errors.entries) e.key: [for (final m in e.value is List ? e.value as List : const []) '$m']},
    );
  }

  static String _query(CrudQuery q) => queryString(page: q.page, size: q.size, sort: q.sort, filters: q.filters);
  static CrudRows _rows(dynamic json) => CrudRows((json['items'] as List).cast<CrudRow>(), json['total'] as int);

  /// `filename*=UTF-8''x` wins over `filename="x"`. Only the name: never a path.
  static String? _fileName(String? header) {
    final star = RegExp(r"filename\*\s*=\s*utf-8''([^;]+)", caseSensitive: false).firstMatch(header ?? '')?[1];
    final name = star != null ? _decoded(star) : RegExp(r'filename\s*=\s*"?([^";]+)').firstMatch(header ?? '')?[1];
    final last = name?.trim().split(RegExp(r'[/\\]')).last;
    return last == null || last.isEmpty ? null : last;
  }

  static String? _decoded(String text) {
    try {
      return Uri.decodeComponent(text);
    } catch (_) {
      return null;
    }
  }

  static CrudRow _row(dynamic json) => json is CrudRow ? json : {};
  static String _esc(String value) => Uri.encodeComponent(value);
}
