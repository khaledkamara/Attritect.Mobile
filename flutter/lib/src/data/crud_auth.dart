import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Keeps the sign-in between runs, so people sign in once. `SecureTokenStore` (package `attritect_mobile_device`) uses the
/// phone's secure storage. Without a store, people sign in again each time the app starts.
abstract interface class TokenStore {
  Future<String?> read();

  /// Saves the token, or removes it when null.
  Future<void> write(String? token);
}

/// Signs people in and keeps them signed in: a new access token is fetched by itself when the old one ends.
///
/// ```dart
/// CrudAuth.server('https://api.example.com', store: SecureTokenStore())   // a server with app.MapCrudSignIn()
/// CrudAuth(loginUrl: 'https://api.example.com/login', tokenPath: 'token') // your own endpoint
/// ```
///
/// Does nothing without a [loginUrl].
class CrudAuth extends ChangeNotifier {
  CrudAuth({
    this.loginUrl = '',
    this.refreshUrl = '',
    this.signOutUrl = '',
    this.usernameField = 'username',
    this.passwordField = 'password',
    this.tokenPath = 'token',
    this.header = 'Authorization',
    this.scheme = 'Bearer',
    this.store,
    this.client,
  });

  /// For a server that uses the `Attritect.SignIn` package.
  CrudAuth.server(String baseUrl, {String prefix = 'api/auth', TokenStore? store, http.Client? client})
      : this(
          loginUrl: '${_trim(baseUrl)}/$prefix/sign-in',
          refreshUrl: '${_trim(baseUrl)}/$prefix/refresh',
          signOutUrl: '${_trim(baseUrl)}/$prefix/sign-out',
          usernameField: 'userName',
          tokenPath: 'accessToken',
          store: store,
          client: client,
        );

  /// The full address of the login endpoint.
  final String loginUrl;

  /// Exchanges `{"refreshToken": ...}` for new tokens. Empty: a 401 signs the person out.
  final String refreshUrl;

  /// Told when the person signs out. Optional.
  final String signOutUrl;
  final String usernameField, passwordField, header, scheme;

  /// Where the access token is in the answer: `token`, or a path such as `data.accessToken`. `refreshToken` and `expiresIn`
  /// (seconds) are read next to it.
  final String tokenPath;
  final TokenStore? store;
  final http.Client? client;

  String? _access, _refresh;
  DateTime? _until;
  Future<int>? _refreshing;
  Future<void> _saving = Future.value();

  /// Changes at every sign-in and sign-out, so an answer that belongs to an earlier person can be ignored.
  int get session => _session;
  int _session = 0;

  bool get enabled => loginUrl.isNotEmpty;
  bool get signedIn => !enabled || _access != null || _refresh != null;

  Map<String, String> get headers => _access == null ? const {} : {header: scheme.isEmpty ? _access! : '$scheme $_access'};

  /// The password was right and the server wants the code of an authenticator app.
  bool get needsCode => _needsCode;
  bool _needsCode = false;

  /// Reads the sign-in of the last run. A damaged one means signing in again; one that can't be read now stays for the next
  /// run.
  Future<void> restore() async {
    String? saved;
    try {
      saved = await store?.read();
    } catch (error) {
      debugPrint('The sign-in could not be read: $error');
    }
    if (saved != null) {
      try {
        final json = jsonDecode(saved) as Map;
        _access = json['access'];
        _refresh = json['refresh'];
        _until = DateTime.tryParse('${json['until']}');
      } catch (_) {
        await _forget();
      }
    }
    notifyListeners(); // also when nobody is signed in: what was kept for the last person is removed
  }

  /// Returns the status: 200 when signed in, 0 when the server couldn't be reached, otherwise what it answered.
  Future<int> signIn(String username, String password, [String code = '']) async {
    final (status, json) = await _post(loginUrl, {usernameField: username, passwordField: password, if (code.isNotEmpty) 'code': code});
    _needsCode = status == 401 && json is Map && json['code'] == 'codeRequired';
    if (status != 200) return status;
    _session++;
    _access = _refresh = _until = null; // nothing of the person before
    final taken = await _take(json);
    if (!taken) await _save(null);
    notifyListeners();
    return taken ? 200 : 401;
  }

  /// Ends the session here at once, and on the server when it can be reached.
  Future<void> signOut() async {
    if (!enabled || !signedIn) return;
    final refresh = _refresh;
    await _forget();
    notifyListeners();
    if (signOutUrl.isNotEmpty && refresh != null) await _post(signOutUrl, {'refreshToken': refresh});
  }

  /// Makes sure there is a token to call with. False: signed in, but the server can't be reached for a new one now.
  Future<bool> ready() async {
    final ended = _until != null && DateTime.now().isAfter(_until!);
    if (_refresh == null || refreshUrl.isEmpty || (_access != null && !ended)) return true;
    return await refresh() != 0;
  }

  /// Fetches a new access token. Calls made at the same moment share one request. A refused one signs the person out; no
  /// connection doesn't (0).
  Future<int> refresh() => _refreshing ??= _renew().whenComplete(() => _refreshing = null);

  Future<int> _renew() async {
    final session = _session;
    if (_refresh == null || refreshUrl.isEmpty) {
      await signOut();
      return 401;
    }
    final (status, json) = await _post(refreshUrl, {'refreshToken': _refresh});
    if (session != _session) return signedIn ? 200 : 401;
    if (status == 200 && await _take(json)) return 200;
    // Only a clear "no" ends the session: a server that is restarting or busy must not sign everyone out.
    if (status != 200 && status != 400 && status != 401) return 0;
    await _forget();
    notifyListeners();
    return 401;
  }

  /// Uses and saves new tokens.
  Future<bool> _take(Object? json) async {
    final path = tokenPath.split('.');
    Object? at = json;
    for (final part in path.take(path.length - 1)) {
      at = at is Map ? at[part] : null;
    }
    if (at is! Map || at[path.last] is! String || at[path.last] == '') return false;
    _access = at[path.last] as String;
    _refresh = at['refreshToken'] is String ? at['refreshToken'] as String : _refresh;
    // A little early, so a token never ends on its way to the server.
    final seconds = at['expiresIn'] is num ? (at['expiresIn'] as num).toInt() : null;
    _until = seconds == null ? null : DateTime.now().add(Duration(seconds: seconds - min(30, seconds ~/ 10)));
    await _save(jsonEncode({'access': _access, 'refresh': _refresh, 'until': _until?.toIso8601String()}));
    return true;
  }

  Future<void> _forget() async {
    _session++;
    _access = _refresh = _until = null;
    await _save(null);
  }

  /// One write after the other, so a slow one can't bring back a sign-in that has ended. A phone whose secure storage fails
  /// still works until the app closes.
  Future<void> _save(String? value) => _saving = _saving.then((_) async {
        try {
          await store?.write(value);
        } catch (error) {
          debugPrint('The sign-in could not be saved: $error');
        }
      });

  Future<(int, Object?)> _post(String url, Object body) async {
    try {
      final response = await (client?.post ?? http.post)(Uri.parse(url), headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
          .timeout(const Duration(seconds: 30));
      Object? json;
      try {
        json = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        json = null;
      }
      return (response.statusCode, json);
    } catch (_) {
      return (0, null);
    }
  }

  static String _trim(String url) => url.replaceFirst(RegExp(r'/+$'), '');
}
