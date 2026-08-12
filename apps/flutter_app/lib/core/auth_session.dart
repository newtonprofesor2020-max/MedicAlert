import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

class AuthSession extends ChangeNotifier {
  AuthSession._({
    required this.client,
    required this.defaultTenantId,
    required SharedPreferences prefs,
    required bool authenticated,
    required String userName,
    required String role,
  })  : _prefs = prefs,
        _authenticated = authenticated,
        _userName = userName,
        _role = role;

  final ApiClient client;
  final String defaultTenantId;
  final SharedPreferences _prefs;

  bool _authenticated;
  String _userName;
  String _role;

  bool get isAuthenticated => _authenticated;
  String get userName => _userName;
  String get role => _role;

  static const _tokenKey = 'auth_token';
  static const _tenantKey = 'tenant_id';
  static const _userNameKey = 'user_name';
  static const _roleKey = 'user_role';

  static Future<AuthSession> load({
    required String baseUrl,
    required String defaultTenantId,
    required String defaultToken,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final savedToken = prefs.getString(_tokenKey);
    final savedTenant = prefs.getString(_tenantKey) ?? defaultTenantId;

    final client = ApiClient(
      baseUrl: baseUrl,
      tenantId: savedTenant,
      token: savedToken ?? '',
    );

    return AuthSession._(
      client: client,
      defaultTenantId: defaultTenantId,
      prefs: prefs,
      authenticated: savedToken != null && savedToken.isNotEmpty,
      userName: prefs.getString(_userNameKey) ?? '',
      role: prefs.getString(_roleKey) ?? '',
    );
  }

  Future<void> login({required String username, required String password}) async {
    final data = await client.postPublic('/auth/login', {
      'username': username.trim(),
      'password': password,
      'tenant_id': defaultTenantId,
    });

    final token = data['access_token'].toString();
    final tenantId = data['tenant_id'].toString();
    final profile = Map<String, dynamic>.from(data['profile'] as Map? ?? const {});
    final membership = Map<String, dynamic>.from(data['membership'] as Map? ?? const {});

    client.token = token;
    client.tenantId = tenantId;
    _authenticated = true;
    _userName = profile['full_name']?.toString() ?? username.trim();
    _role = membership['role']?.toString() ?? '';

    await _prefs.setString(_tokenKey, token);
    await _prefs.setString(_tenantKey, tenantId);
    await _prefs.setString(_userNameKey, _userName);
    await _prefs.setString(_roleKey, _role);
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      if (client.token.isNotEmpty) {
        await client.post('/auth/logout-all', <String, dynamic>{});
      }
    } catch (_) {
      // Si el backend no responde, igual cerramos la sesión local.
    }

    client.token = '';
    client.tenantId = defaultTenantId;
    _authenticated = false;
    _userName = '';
    _role = '';

    await _prefs.remove(_tokenKey);
    await _prefs.remove(_tenantKey);
    await _prefs.remove(_userNameKey);
    await _prefs.remove(_roleKey);
    notifyListeners();
  }
}
