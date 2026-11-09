import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

typedef AccountSession = ({String username, String token});

abstract interface class AccountSessionStore {
  Future<AccountSession?> read(String scope);
  Future<void> write(String scope, AccountSession session);
  Future<void> clear(String scope);
}

class SecureAccountSessionStore implements AccountSessionStore {
  const SecureAccountSessionStore();

  static const storage = FlutterSecureStorage(
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );
  String _key(String scope) => 'nuclearledger.session.v1.$scope';

  @override
  Future<AccountSession?> read(String scope) async {
    final raw = await storage.read(key: _key(scope));
    if (raw == null) return null;
    final value = jsonDecode(raw);
    if (value case {'username': final String name, 'token': final String token}
        when name.isNotEmpty && token.isNotEmpty) {
      return (username: name, token: token);
    }
    return null;
  }

  @override
  Future<void> write(String scope, AccountSession session) => storage.write(
    key: _key(scope),
    value: jsonEncode({'username': session.username, 'token': session.token}),
  );

  @override
  Future<void> clear(String scope) => storage.delete(key: _key(scope));
}
