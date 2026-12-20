import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import '../auth/auth_service.dart';

/// The user has to connect the account (again).
class PhotoAuthRequired implements Exception {
  const PhotoAuthRequired();

  @override
  String toString() => 'Connect your account first.';
}

/// Gives access to the user's account at one photo service. Tokens never leave
/// this device.
abstract class PhotoTokenSource {
  Future<bool> isConnected();
  Future<void> connect();
  Future<void> disconnect();

  /// Throws [PhotoAuthRequired] when the user has to connect again.
  Future<String> accessToken();
}

/// Where tokens are kept.
abstract class PhotoTokenStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Keystore on Android, Keychain on Apple devices, encrypted storage on web.
class SecurePhotoTokenStore implements PhotoTokenStore {
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Opens [url] for the user to sign in and returns the address it ends at.
typedef OAuthBrowser = Future<String> Function(Uri url, String callbackScheme);

Future<String> _systemBrowser(Uri url, String callbackScheme) =>
    FlutterWebAuth2.authenticate(
      url: url.toString(),
      callbackUrlScheme: callbackScheme,
    );

/// OAuth 2.0 with PKCE, for services that take public clients.
class OAuthTokenSource implements PhotoTokenSource {
  final Uri authorizeUrl;
  final Uri tokenUrl;
  final String clientId;
  final String redirectUri;
  final List<String> scopes;

  /// Keeps accounts of different Trippy users on one device apart.
  final String storageKey;
  final PhotoTokenStore store;
  final http.Client client;
  final OAuthBrowser browser;
  final DateTime Function() now;

  OAuthTokenSource({
    required this.authorizeUrl,
    required this.tokenUrl,
    required this.clientId,
    required this.redirectUri,
    required this.scopes,
    required this.storageKey,
    required this.store,
    required this.client,
    this.browser = _systemBrowser,
    this.now = DateTime.now,
  });

  Future<String>? _refreshing;

  static String _random() {
    final random = Random.secure();
    return base64Url
        .encode(List<int>.generate(32, (_) => random.nextInt(256)))
        .replaceAll('=', '');
  }

  Future<Map<String, dynamic>?> _read() async {
    final raw = await store.read(storageKey);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> isConnected() async => await _read() != null;

  @override
  Future<void> disconnect() => store.delete(storageKey);

  @override
  Future<void> connect() async {
    final verifier = _random();
    final state = _random();
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    final result = Uri.parse(await browser(
      authorizeUrl.replace(queryParameters: {
        'client_id': clientId,
        'response_type': 'code',
        'redirect_uri': redirectUri,
        'scope': scopes.join(' '),
        'state': state,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
      }),
      Uri.parse(redirectUri).scheme,
    ));
    final code = result.queryParameters['code'];
    if (code == null || result.queryParameters['state'] != state) {
      throw StateError(result.queryParameters['error_description'] ??
          'The sign-in was not completed.');
    }
    await _request({
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': redirectUri,
      'code_verifier': verifier,
    });
  }

  Future<String> _request(
    Map<String, String> body, {
    String? refreshToken,
  }) async {
    final response = await client.post(
      tokenUrl,
      body: {'client_id': clientId, ...body},
    );
    if (response.statusCode == 400 || response.statusCode == 401) {
      if (refreshToken != null) {
        await disconnect();
        throw const PhotoAuthRequired();
      }
    }
    if (response.statusCode != 200) {
      throw StateError('Sign-in failed (${response.statusCode}).');
    }
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final token = json['access_token'] as String;
    final seconds = (json['expires_in'] as num?)?.toInt() ?? 3600;
    await store.write(
      storageKey,
      jsonEncode({
        'accessToken': token,
        // Not every service sends a new one each time.
        'refreshToken': json['refresh_token'] ?? refreshToken,
        'expiresAt':
            now().add(Duration(seconds: seconds)).millisecondsSinceEpoch,
      }),
    );
    return token;
  }

  @override
  Future<String> accessToken() async {
    final saved = await _read();
    if (saved == null) throw const PhotoAuthRequired();
    final expires =
        DateTime.fromMillisecondsSinceEpoch(saved['expiresAt'] as int);
    if (expires.isAfter(now().add(const Duration(minutes: 1)))) {
      return saved['accessToken'] as String;
    }
    final refreshToken = saved['refreshToken'] as String?;
    if (refreshToken == null) {
      await disconnect();
      throw const PhotoAuthRequired();
    }
    // Shared, because a refresh token may only work once.
    return _refreshing ??= _request(
      {'grant_type': 'refresh_token', 'refresh_token': refreshToken},
      refreshToken: refreshToken,
    ).whenComplete(() => _refreshing = null);
  }
}

/// Uses the Google account through the sign-in the app already has.
class GoogleTokenSource implements PhotoTokenSource {
  final List<String> scopes;

  GoogleTokenSource(this.scopes);

  Future<GoogleSignInAuthorizationClient> _client() async {
    await AuthService.ensureGoogleSignInInitialized();
    return GoogleSignIn.instance.authorizationClient;
  }

  @override
  Future<bool> isConnected() async {
    try {
      return await (await _client()).authorizationForScopes(scopes) != null;
    } catch (e) {
      debugPrint('Google Drive is not available: $e');
      return false;
    }
  }

  @override
  Future<void> connect() async =>
      (await _client()).authorizeScopes(scopes);

  @override
  Future<void> disconnect() async {
    final client = await _client();
    final current = await client.authorizationForScopes(scopes);
    if (current == null) return;
    await client.clearAuthorizationToken(accessToken: current.accessToken);
  }

  @override
  Future<String> accessToken() async {
    final current = await (await _client()).authorizationForScopes(scopes);
    if (current == null) throw const PhotoAuthRequired();
    return current.accessToken;
  }
}
