import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Immutable pair of JWT access and refresh tokens.
@immutable
class TokenPair {
  const TokenPair({
    required this.accessToken,
    required this.refreshToken,
  });

  final String accessToken;
  final String refreshToken;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TokenPair &&
        other.accessToken == accessToken &&
        other.refreshToken == refreshToken;
  }

  @override
  int get hashCode => Object.hash(accessToken, refreshToken);
}

/// Persistent storage contract for auth tokens.
abstract interface class TokenStorage {
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  });

  Future<String?> readAccessToken();

  Future<String?> readRefreshToken();

  Future<TokenPair?> readTokenPair();

  Future<void> clearTokens();
}

/// Global Riverpod provider for token storage.
final tokenStorageProvider = Provider<TokenStorage>((ref) {
  return SecureTokenStorage();
});

/// Secure token storage using [FlutterSecureStorage] on mobile/desktop
/// and [SharedPreferences] fallback on Web (Build Plan Section 4).
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({
    FlutterSecureStorage? secureStorage,
    Future<SharedPreferences> Function()? prefsFactory,
    bool? forceWebFallback,
  })  : _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            ),
        _prefsFactory = prefsFactory ?? SharedPreferences.getInstance,
        _usePrefsFallback = forceWebFallback ?? kIsWeb;

  static const String _accessTokenKey = 'raahai_access_token';
  static const String _refreshTokenKey = 'raahai_refresh_token';

  final FlutterSecureStorage _secureStorage;
  final Future<SharedPreferences> Function() _prefsFactory;
  final bool _usePrefsFallback;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    if (_usePrefsFallback) {
      final prefs = await _prefsFactory();
      await Future.wait([
        prefs.setString(_accessTokenKey, accessToken),
        prefs.setString(_refreshTokenKey, refreshToken),
      ]);
      return;
    }

    try {
      await Future.wait([
        _secureStorage.write(key: _accessTokenKey, value: accessToken),
        _secureStorage.write(key: _refreshTokenKey, value: refreshToken),
      ]);
    } catch (_) {
      final prefs = await _prefsFactory();
      await Future.wait([
        prefs.setString(_accessTokenKey, accessToken),
        prefs.setString(_refreshTokenKey, refreshToken),
      ]);
    }
  }

  @override
  Future<String?> readAccessToken() async {
    if (_usePrefsFallback) {
      final prefs = await _prefsFactory();
      return prefs.getString(_accessTokenKey);
    }

    try {
      return await _secureStorage.read(key: _accessTokenKey);
    } catch (_) {
      final prefs = await _prefsFactory();
      return prefs.getString(_accessTokenKey);
    }
  }

  @override
  Future<String?> readRefreshToken() async {
    if (_usePrefsFallback) {
      final prefs = await _prefsFactory();
      return prefs.getString(_refreshTokenKey);
    }

    try {
      return await _secureStorage.read(key: _refreshTokenKey);
    } catch (_) {
      final prefs = await _prefsFactory();
      return prefs.getString(_refreshTokenKey);
    }
  }

  @override
  Future<TokenPair?> readTokenPair() async {
    final results = await Future.wait([
      readAccessToken(),
      readRefreshToken(),
    ]);
    final access = results[0];
    final refresh = results[1];
    if (access == null ||
        access.isEmpty ||
        refresh == null ||
        refresh.isEmpty) {
      return null;
    }
    return TokenPair(accessToken: access, refreshToken: refresh);
  }

  @override
  Future<void> clearTokens() async {
    if (_usePrefsFallback) {
      final prefs = await _prefsFactory();
      await Future.wait([
        prefs.remove(_accessTokenKey),
        prefs.remove(_refreshTokenKey),
      ]);
      return;
    }

    try {
      await Future.wait([
        _secureStorage.delete(key: _accessTokenKey),
        _secureStorage.delete(key: _refreshTokenKey),
      ]);
    } catch (_) {
      // Fallback cleanup below handles SharedPreferences too
    }

    final prefs = await _prefsFactory();
    await Future.wait([
      prefs.remove(_accessTokenKey),
      prefs.remove(_refreshTokenKey),
    ]);
  }
}
