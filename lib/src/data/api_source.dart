import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show mapEquals;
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
      if (!this.auth.signedIn) cache?.clear();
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
  final bool history;

  /// Offers Excel and CSV files (needs the ImportExport packages on the server, and `CrudApp(files: ...)`).
  final bool importExport;

  static const timeout = Duration(seconds: 30);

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

  /// Soft-deleted rows, with the filters and sort of the list.
  Future<CrudResult<CrudRows>> deleted(String page, CrudQuery query) => send('GET', '${_esc(page)}/deleted${_query(query)}', _rows);

  Future<CrudResult<void>> restoreDeleted(String page, String id) => send('POST', '${_esc(page)}/deleted/${_esc(id)}/restore', (_) {}, const {});

  /// Removes a soft-deleted row for good.
  Future<CrudResult<void>> purge(String page, String id) => send('DELETE', '${_esc(page)}/deleted/${_esc(id)}', (_) {});

  /// The changes of one row, newest first, or the rows deleted lately without an [id].
  Future<CrudResult<List<CrudRow>>> changes(String page, [String? id]) =>
      send('GET', '${_esc(page)}/${id == null ? 'history/recent?action=delete' : '${_esc(id)}/history'}', (json) => (json as List).cast<CrudRow>());

  /// Gives a row the values it had after one change.
  Future<CrudResult<void>> restoreChange(String page, String id, Object change) =>
      send('POST', '${_esc(page)}/${_esc(id)}/history/${_esc('$change')}/restore', (_) {}, const {});

  /// The rows of a list as a file. [format] is `xlsx` or `csv`.
  Future<CrudResult<CrudFile>> exportFile(String page, String format, CrudQuery query) =>
      _download('${_esc(page)}/export/$format${_query(query)}', '$page.$format');

  /// An empty file with the page's columns. [children] adds a sheet for each child page.
  Future<CrudResult<CrudFile>> importTemplate(String page, String format, {bool children = false}) =>
      _download('${_esc(page)}/import/template/$format${children ? '?children=true' : ''}', '$page.$format');

  /// Checks a file ([dryRun]) or adds its rows. [validRows] skips rows with problems; [match] updates rows with the same value.
  Future<CrudResult<CrudRow>> importFile(
    String page,
    CrudFile file, {
    required bool dryRun,
    Map<String, String> fixed = const {},
    bool validRows = false,
    String? match,
  }) =>
      send(
        'POST',
        '${_esc(page)}/import/${file.name.toLowerCase().endsWith('.csv') ? 'csv' : 'xlsx'}?dryRun=$dryRun'
            '${fixed.entries.map((e) => '&f.${_esc(e.key)}=${_esc(e.value)}').join()}'
            '${validRows ? '&mode=validRows' : ''}${match == null ? '' : '&match=${_esc(match)}'}',
        _row,
        file.bytes,
      );

  /// Everything a role can be given.
  Future<CrudResult<List<CrudRow>>> permissionCatalog() => send('GET', 'pages/permissions', (json) => (json as List).cast<CrudRow>());

  /// Sends one call. When the access token has ended, it gets a new one and tries once more; without one, the person is
  /// signed out and the app shows the sign-in page.
  Future<CrudResult<T>> send<T>(String method, String path, T Function(dynamic json) read, [Object? body]) =>
      _send(method, path, (response) => read(response.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes))), body);

  Future<CrudResult<T>> _send<T>(String method, String path, T Function(http.Response response) read, [Object? body]) async {
    try {
      if (!await auth.ready()) return CrudResult.failed(0, message: text('Offline'));
      final token = auth.headers;
      var response = await _call(method, path, body);
      if (response.statusCode == 401) {
        // Another call may have got a new token while this one was on its way.
        final renewed = mapEquals(token, auth.headers) ? await auth.refresh() : 200;
        if (renewed == 0) return CrudResult.failed(0, message: text('Offline'));
        if (renewed == 200) response = await _call(method, path, body);
        if (response.statusCode == 401) await auth.signOut();
      }
      return response.statusCode >= 200 && response.statusCode < 300
          ? CrudResult.ok(read(response), response.statusCode)
          : _problem(response.statusCode, utf8.decode(response.bodyBytes, allowMalformed: true));
    } catch (_) {
      return CrudResult.failed(0, message: text('Offline'));
    }
  }

  Future<http.Response> _call(String method, String path, Object? body) async {
    final request = http.Request(method, Uri.parse('${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/$prefix/$path'))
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
    return http.Response.fromStream(await client.send(request)).timeout(timeout);
  }

  Future<CrudResult<CrudFile>> _download(String path, String name) =>
      _send('GET', path, (response) => CrudFile(_fileName(response.headers['content-disposition']) ?? name, response.bodyBytes));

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
      if (result.ok) {
        await cache.write(key, jsonEncode(answer));
      } else if (result.status == 403 || result.status == 404) {
        await cache.write(key, null);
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
    final name = star != null ? Uri.decodeComponent(star) : RegExp(r'filename\s*=\s*"?([^";]+)').firstMatch(header ?? '')?[1];
    final last = name?.trim().split(RegExp(r'[/\\]')).last;
    return last == null || last.isEmpty ? null : last;
  }

  static CrudRow _row(dynamic json) => json is CrudRow ? json : {};
  static String _esc(String value) => Uri.encodeComponent(value);
}
