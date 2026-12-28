import 'dart:convert';

import 'package:http/http.dart' as http;

import '../format/crud_format.dart';
import '../schema/page_schema.dart';
import 'crud_auth.dart';
import 'crud_source.dart';

/// Reads and writes through an Attritect API (C#, PHP, Python or TypeScript: they share one contract).
///
/// Pages declared on the server need nothing here: their description comes from the server. A page also declared in Dart is
/// drawn from the Dart class, with the permissions the server gives the signed-in person.
class ApiSource extends CrudSource {
  ApiSource(this.baseUrl, {super.pages, super.texts, this.prefix = 'api/crud', this.headers, CrudAuth? auth, http.Client? client})
      : auth = auth ?? CrudAuth(),
        client = client ?? http.Client();

  /// Such as `https://api.example.com`.
  final String baseUrl;
  final String prefix;
  final CrudAuth auth;
  final http.Client client;

  /// Adds headers to every call, such as the tenant.
  final Map<String, String> Function()? headers;

  static const timeout = Duration(seconds: 30);

  @override
  Future<CrudResult<List<PageInfo>>> menu() =>
      send('GET', 'pages', (json) => [for (final page in json as List) PageInfo.fromJson(page as Json)]);

  @override
  Future<CrudResult<PageSchema>> schema(String page) => send('GET', '${_esc(page)}/schema', (json) {
        final server = PageSchema.fromJson(json as Json);
        return find(page)?.schema.localized(culture, text, permissions: server.permissions) ?? server;
      });

  @override
  Future<CrudResult<CrudRows>> list(String page, CrudQuery query) => send(
        'GET',
        '${_esc(page)}${queryString(page: query.page, size: query.size, sort: query.sort, filters: query.filters)}',
        (json) => CrudRows((json['items'] as List).cast<CrudRow>(), json['total'] as int),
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

  /// Sends one call. A 401 signs the person out, so the app shows the sign-in page.
  Future<CrudResult<T>> send<T>(String method, String path, T Function(dynamic json) read, [Object? body]) async {
    try {
      final request = http.Request(method, Uri.parse('${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/$prefix/$path'))
        ..headers.addAll({'Accept': 'application/json', 'Accept-Language': culture, ...auth.headers, ...?headers?.call()});
      if (body != null) {
        request
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode(body);
      }
      final response = await http.Response.fromStream(await client.send(request).timeout(timeout));
      final text = utf8.decode(response.bodyBytes);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return CrudResult.ok(read(text.isEmpty ? null : jsonDecode(text)), response.statusCode);
      }
      if (response.statusCode == 401) await auth.signOut();
      return _problem(response.statusCode, text);
    } catch (_) {
      return CrudResult.failed(0, message: text('Offline'));
    }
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

  static CrudRow _row(dynamic json) => json is CrudRow ? json : {};
  static String _esc(String value) => Uri.encodeComponent(value);
}
