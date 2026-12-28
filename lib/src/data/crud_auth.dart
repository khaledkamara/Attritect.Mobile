import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Keeps the sign-in token between runs. Implement it over your secure storage package; without one, people sign in
/// again each time the app starts.
abstract interface class TokenStore {
  Future<String?> read();

  /// Saves the token, or removes it when null.
  Future<void> write(String? token);
}

/// Signs people in against your own login endpoint and adds the token to every call. Does nothing without a [loginUrl].
class CrudAuth extends ChangeNotifier {
  CrudAuth({
    this.loginUrl = '',
    this.usernameField = 'username',
    this.passwordField = 'password',
    this.tokenPath = 'token',
    this.header = 'Authorization',
    this.scheme = 'Bearer',
    this.store,
    this.client,
  });

  /// The full address of your login endpoint, such as `https://api.example.com/api/login`.
  final String loginUrl;
  final String usernameField, passwordField, header, scheme;

  /// Where the token is in the answer: `token`, or a path such as `data.accessToken`.
  final String tokenPath;
  final TokenStore? store;
  final http.Client? client;

  String? _token;

  bool get enabled => loginUrl.isNotEmpty;
  bool get signedIn => !enabled || _token != null;

  Map<String, String> get headers => _token == null ? const {} : {header: scheme.isEmpty ? _token! : '$scheme $_token'};

  /// Reads the token of the last run.
  Future<void> restore() async => _set(await store?.read());

  /// Returns the status: 200 when signed in, 0 when the server couldn't be reached, otherwise what it answered.
  Future<int> signIn(String username, String password) async {
    try {
      final response = await (client?.post ?? http.post)(
        Uri.parse(loginUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({usernameField: username, passwordField: password}),
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) return response.statusCode;
      Object? token = jsonDecode(response.body);
      for (final part in tokenPath.split('.')) {
        token = token is Map ? token[part] : null;
      }
      if (token is! String || token.isEmpty) return 401;
      await store?.write(token);
      _set(token);
      return 200;
    } catch (_) {
      return 0;
    }
  }

  Future<void> signOut() async {
    if (_token == null) return;
    _set(null);
    await store?.write(null);
  }

  void _set(String? token) {
    if (token == _token) return;
    _token = token;
    notifyListeners();
  }
}
