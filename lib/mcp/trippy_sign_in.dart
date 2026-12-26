import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'firestore_rest_client.dart';

/// What an assistant is allowed to do with the trips of its user.
const readTrips = 'trips.read';
const changeTrips = 'trips.write';

/// An app that wants to use Trippy for somebody, as it describes itself.
typedef SignInClient = ({String id, String name, List<Uri> returnsTo});

/// The access that a request carried
typedef AssistantAccess = ({String userId, String name, Set<String> rights});

/// Why a sign-in or a renewal is not possible. [code] is one of OAuth.
class SignInProblem implements Exception {
  final String code;
  final String text;
  const SignInProblem(this.code, this.text);
}

/// Lets assistants ask a user for access: OAuth 2.1 with PKCE, as described by
/// the MCP authorization standard.
///
/// Access goes from here to the assistant's app only. The user sees the name
/// and website of the app on Trippy's Allow page, and the AI model sees
/// nothing of it. Only hashes of the access are stored.
class TrippySignIn {
  static const accessLasts = Duration(hours: 1);
  static const codeLasts = Duration(minutes: 1);

  /// After this long without use, the user has to allow the assistant again.
  static const unusedLasts = Duration(days: 90);

  static const accessPrefix = 'trippy_at_';
  static const _renewalPrefix = 'trippy_rt_';
  static const _registeredPrefix = 'app_';

  /// Who may use a name that people know, by the website that gets the access
  static const _known = {
    'claude.ai': 'Claude',
    'claude.com': 'Claude',
    'chatgpt.com': 'ChatGPT',
    'grok.com': 'Grok',
    // Muse, by Meta; it uses web/clients/muse.json of Trippy's website
    'agent.meta.ai': 'Muse',
    // Cursor's agents in the cloud. Grok Bot signs in through them too, under
    // the name Cursor, which the app shows as Grok Bot.
    'www.cursor.com': 'Cursor',
    'cursor.com': 'Cursor',
  };

  /// The address of this server, without a slash at the end
  final String publicUrl;

  /// Where the app with the Allow page is
  final String webUrl;
  final FirestoreRestClient _store;
  final Future<Map<String, dynamic>> Function(Uri address) _describe;
  final DateTime Function() _now;
  final Map<String, ({DateTime until, SignInClient client})> _clients = {};
  final _fetches = _PerMinute(30);

  TrippySignIn({
    required this.publicUrl,
    required this.webUrl,
    required this._store,
    Future<Map<String, dynamic>> Function(Uri address)? describe,
    DateTime Function()? now,
  })  : _describe = describe ?? fetchClientDescription,
        _now = now ?? DateTime.now;

  String get resource => '$publicUrl/mcp';
  String get _resourceMetadata =>
      '$publicUrl/.well-known/oauth-protected-resource/mcp';

  /// What a request without valid access is answered with
  String challenge({required bool hadAccess}) => [
        'Bearer resource_metadata="$_resourceMetadata"',
        'scope="$readTrips $changeTrips"',
        if (hadAccess) 'error="invalid_token"',
      ].join(', ');

  /// Answers [request] if it belongs to the sign-in.
  Future<bool> handle(HttpRequest request, String from) async {
    final path = request.uri.path;
    final handler = switch ((request.method, path)) {
      (
        'GET',
        '/.well-known/oauth-protected-resource' ||
            '/.well-known/oauth-protected-resource/mcp'
      ) =>
        () => _answer(request, {
              'resource': resource,
              'authorization_servers': [publicUrl],
              'scopes_supported': [readTrips, changeTrips],
              'bearer_methods_supported': ['header'],
              'resource_name': 'Trippy',
              'resource_documentation': '$webUrl/agents.md',
            }),
      (
        'GET',
        '/.well-known/oauth-authorization-server' ||
            '/.well-known/oauth-authorization-server/mcp'
      ) =>
        () => _answer(request, {
              'issuer': publicUrl,
              'authorization_endpoint': '$publicUrl/authorize',
              'token_endpoint': '$publicUrl/token',
              'registration_endpoint': '$publicUrl/register',
              'revocation_endpoint': '$publicUrl/revoke',
              'scopes_supported': [readTrips, changeTrips],
              'response_types_supported': ['code'],
              'grant_types_supported': ['authorization_code', 'refresh_token'],
              'code_challenge_methods_supported': ['S256'],
              'token_endpoint_auth_methods_supported': ['none'],
              'authorization_response_iss_parameter_supported': true,
              'client_id_metadata_document_supported': true,
              'service_documentation': '$webUrl/agents.md',
            }),
      ('POST', '/register') => () => _register(request),
      ('GET', '/authorize') => () => _authorize(request, from),
      ('GET', '/authorize/check') => () => _check(request, from),
      ('POST', '/authorize/answer') => () => _allow(request, from),
      ('POST', '/token') => () => _token(request, from),
      ('POST', '/revoke') => () => _revoke(request),
      ('POST', '/apple/return') => () => _appleReturn(request),
      _ => null,
    };
    if (handler == null) return false;
    request.response.headers.set('Cache-Control', 'no-store');
    request.response.headers.set('Referrer-Policy', 'no-referrer');
    try {
      await handler();
    } on SignInProblem catch (e) {
      await _answer(
          request, {'error': e.code, 'error_description': e.text},
          status: HttpStatus.badRequest);
    } on StoreUnavailable {
      await _answer(request, {'error': 'temporarily_unavailable'},
          status: HttpStatus.serviceUnavailable);
    }
    return true;
  }

  // ---------- Sign in with Apple

  /// Hands Apple's answer on to the app in the browser, which cannot receive
  /// it itself. Nothing is checked or kept here: the app compares `state` with
  /// what it asked, and Firebase checks Apple's signature. The answer goes
  /// behind the `#`, so it is in no log, and only ever to Trippy's own site.
  Future<void> _appleReturn(HttpRequest request) async {
    final said = _form(await _body(request));
    String? name;
    try {
      final who = (jsonDecode(said['user'] ?? '{}') as Map)['name'];
      if (who is Map) {
        name = _cleanName([
          for (final part in ['firstName', 'lastName'])
            if (who[part] case final String text) text,
        ].join(' '));
      }
    } catch (_) {
      // It works without a name
    }
    final answer = Uri(queryParameters: {
      for (final key in ['state', 'id_token', 'error'])
        key: ?said[key],
      if (name != null && name.isNotEmpty) 'name': name,
    }).query;
    request.response
      // The browser has to ask for the page with GET
      ..statusCode = HttpStatus.seeOther
      ..headers.set(HttpHeaders.locationHeader, '$webUrl/apple#$answer');
    await request.response.close();
  }

  // ---------- Who asks

  /// Nothing is stored: the ID itself says what the app registered. Anybody
  /// can register anything, so knowing how to make one gives no advantage.
  Future<void> _register(HttpRequest request) async {
    final Object? sent;
    try {
      sent = jsonDecode(await _body(request));
    } on FormatException {
      throw const SignInProblem('invalid_client_metadata', 'This is not JSON.');
    }
    if (sent is! Map<String, dynamic>) {
      throw const SignInProblem('invalid_client_metadata', 'No description.');
    }
    final client = _clientFrom('', sent, 'invalid_redirect_uri');
    final described = {
      'n': client.name,
      'r': [for (final address in client.returnsTo) '$address'],
    };
    final id = _registeredPrefix +
        base64Url.encode(utf8.encode(jsonEncode(described))).replaceAll('=', '');
    if (id.length > 3000) {
      throw const SignInProblem(
          'invalid_client_metadata', 'The return addresses are too long.');
    }
    await _answer(
        request,
        {
          'client_id': id,
          'client_id_issued_at': _now().millisecondsSinceEpoch ~/ 1000,
          'client_name': client.name,
          'redirect_uris': described['r'],
          'grant_types': ['authorization_code', 'refresh_token'],
          'response_types': ['code'],
          'token_endpoint_auth_method': 'none',
          'scope': '$readTrips $changeTrips',
        },
        status: HttpStatus.created);
  }

  static SignInClient _clientFrom(
      String id, Map<String, dynamic> map, String problem) {
    final addresses = map['redirect_uris'];
    if (addresses is! List || addresses.isEmpty || addresses.length > 10) {
      throw SignInProblem(problem, 'One to ten redirect_uris are needed.');
    }
    final returnsTo = <Uri>[];
    for (final address in addresses) {
      final uri = address is String ? Uri.tryParse(address) : null;
      if (uri == null || !canReturnTo(uri)) {
        throw SignInProblem(problem,
            'A redirect URI must use https, or http on the same computer.');
      }
      returnsTo.add(uri);
    }
    final name = map['client_name'];
    return (
      id: id,
      name: _cleanName(name is String ? name : ''),
      returnsTo: returnsTo
    );
  }

  /// A name cannot pretend to be more than a name.
  static String _cleanName(String name) {
    final text = name
        .replaceAll(RegExp(r'[^\p{L}\p{N} .,&+()\-]', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return text.length > 40 ? text.substring(0, 40).trim() : text;
  }

  static bool _isOwnComputer(Uri uri) =>
      uri.scheme == 'http' &&
      const {'localhost', '127.0.0.1', '::1'}.contains(uri.host);

  static bool canReturnTo(Uri uri) =>
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      !uri.hasFragment &&
      (uri.scheme == 'https' || _isOwnComputer(uri));

  /// The same address. Programs on a computer get another port each time.
  static bool _isSameAddress(Uri registered, Uri asked) =>
      '$registered' == '$asked' ||
      _isOwnComputer(registered) &&
          _isOwnComputer(asked) &&
          registered.host == asked.host &&
          registered.path == asked.path &&
          registered.query == asked.query;

  Future<SignInClient> _client(String? id, String from) async {
    const unknown =
        SignInProblem('invalid_client', 'Trippy does not know this app.');
    if (id == null || id.isEmpty || id.length > 3000) throw unknown;
    if (id.startsWith(_registeredPrefix)) {
      try {
        final text = id.substring(_registeredPrefix.length);
        final map = jsonDecode(
                utf8.decode(base64Url.decode(base64Url.normalize(text))))
            as Map<String, dynamic>;
        return _clientFrom(
            id, {'client_name': map['n'], 'redirect_uris': map['r']}, 'invalid_client');
      } on SignInProblem {
        rethrow;
      } catch (_) {
        throw unknown;
      }
    }

    // The ID is the address of the app's own description of itself
    final address = Uri.tryParse(id);
    if (address == null ||
        address.scheme != 'https' ||
        address.host.isEmpty ||
        address.userInfo.isNotEmpty ||
        address.hasFragment ||
        address.path.length < 2) {
      throw unknown;
    }
    final seen = _clients[id];
    if (seen != null && seen.until.isAfter(_now())) return seen.client;
    if (!_fetches.take(from)) {
      throw const SignInProblem(
          'temporarily_unavailable', 'Too many sign-ins. Try again in a minute.');
    }
    final Map<String, dynamic> map;
    try {
      map = await _describe(address);
    } catch (e) {
      stderr.writeln('Could not read about an app: ${e.runtimeType}');
      throw const SignInProblem(
          'invalid_client', 'The app\'s description could not be loaded.');
    }
    if (map['client_id'] != id) throw unknown;
    final client = _clientFrom(id, map, 'invalid_client');
    if (_clients.length > 200) _clients.clear();
    _clients[id] =
        (until: _now().add(const Duration(minutes: 10)), client: client);
    return client;
  }

  // ---------- Asking the user

  /// Checks who asks and where the answer goes. As long as that is not
  /// certain, nothing may be sent there.
  Future<({SignInClient client, Uri returnTo})> _asker(
      Map<String, String> asked, String from) async {
    final client = await _client(asked['client_id'], from);
    final text = asked['redirect_uri'];
    final Uri? returnTo;
    if (text == null) {
      returnTo = client.returnsTo.length == 1 ? client.returnsTo.first : null;
    } else {
      returnTo = Uri.tryParse(text);
    }
    if (returnTo == null ||
        !canReturnTo(returnTo) ||
        !client.returnsTo.any((one) => _isSameAddress(one, returnTo!))) {
      throw const SignInProblem('invalid_request',
          'The app wants the answer at an address it did not register.');
    }
    return (client: client, returnTo: returnTo);
  }

  Set<String> _checkRequest(Map<String, String> asked) {
    if (asked['response_type'] != 'code') {
      throw const SignInProblem(
          'unsupported_response_type', 'Only code is supported.');
    }
    if (asked['code_challenge_method'] != 'S256' ||
        !RegExp(r'^[A-Za-z0-9_-]{43}$')
            .hasMatch(asked['code_challenge'] ?? '')) {
      throw const SignInProblem('invalid_request', 'PKCE with S256 is needed.');
    }
    _checkResource(asked['resource']);
    return _rights(asked['scope']);
  }

  void _checkResource(String? asked) {
    if (asked == null) return;
    final plain = asked.endsWith('/')
        ? asked.substring(0, asked.length - 1)
        : asked;
    if (plain != resource && plain != publicUrl) {
      throw const SignInProblem(
          'invalid_target', 'Access is only given for Trippy.');
    }
  }

  static Set<String> _rights(String? scope) {
    final asked = (scope ?? '').split(' ').where((s) => s.isNotEmpty).toSet();
    // Changing needs to see what is there
    if (asked.isEmpty || asked.contains(changeTrips)) {
      return {readTrips, changeTrips};
    }
    // Others, such as offline_access, change nothing
    return {readTrips};
  }

  Uri _back(Uri returnTo, Map<String, String> asked, Map<String, String> answer) =>
      returnTo.replace(queryParameters: {
        ...returnTo.queryParametersAll,
        ...answer,
        'state': ?asked['state'],
        'iss': publicUrl,
      });

  Future<void> _authorize(HttpRequest request, String from) async {
    final asked = request.uri.queryParameters;
    final ({SignInClient client, Uri returnTo}) asker;
    try {
      asker = await _asker(asked, from);
    } on SignInProblem catch (e) {
      return _problemPage(request, e.text);
    }
    try {
      _checkRequest(asked);
    } on SignInProblem catch (e) {
      return _redirect(
          request,
          _back(asker.returnTo, asked,
              {'error': e.code, 'error_description': e.text}));
    }
    await _redirect(
        request,
        Uri.parse('$webUrl/allow').replace(queryParameters: {
          for (final MapEntry(:key, :value) in asked.entries)
            if (_passedOn.contains(key)) key: value,
        }));
  }

  static const _passedOn = {
    'response_type', 'client_id', 'redirect_uri', 'code_challenge',
    'code_challenge_method', 'state', 'scope', 'resource',
  };

  ({String name, String? website, bool isKnown}) _shown(
      ({SignInClient client, Uri returnTo}) asker) {
    final said = asker.client.name;
    if (_isOwnComputer(asker.returnTo)) {
      return (
        name: said.isEmpty ? 'A program' : said,
        website: null,
        isKnown: false
      );
    }
    final host = asker.returnTo.host.toLowerCase();
    final known = _known[host];
    return (
      name: known ?? (said.isEmpty ? host : said),
      website: host,
      isKnown: known != null
    );
  }

  /// What the Allow page shows
  Future<void> _check(HttpRequest request, String from) async {
    final asked = request.uri.queryParameters;
    final asker = await _asker(asked, from);
    final rights = _checkRequest(asked);
    final shown = _shown(asker);
    await _answer(request, {
      'name': shown.name,
      // Null for a program on the user's own computer
      'website': shown.website,
      'known': shown.isKnown,
      'canChange': rights.contains(changeTrips),
    });
  }

  /// The user chose on the Allow page. The page sends its Firebase sign-in, so
  /// the choice cannot be made for somebody else.
  Future<void> _allow(HttpRequest request, String from) async {
    final Map<String, String> asked;
    final bool allows;
    try {
      final sent = jsonDecode(await _body(request)) as Map<String, dynamic>;
      asked = {
        for (final MapEntry(:key, :value) in (sent['request'] as Map).entries)
          if (value is String) '$key': value,
      };
      allows = sent['allow'] == true;
    } catch (_) {
      throw const SignInProblem('invalid_request', 'The answer is not complete.');
    }
    final asker = await _asker(asked, from);
    final rights = _checkRequest(asked);
    if (!allows) {
      return _answer(request, {
        'to': '${_back(asker.returnTo, asked, {
              'error': 'access_denied',
              'error_description': 'The user did not allow it.',
            })}',
      });
    }

    final header = request.headers.value(HttpHeaders.authorizationHeader) ?? '';
    final user = header.startsWith('Bearer ')
        ? await _store.verifyIdToken(header.substring('Bearer '.length))
        : null;
    // Guests have no email address, and no account to connect to
    if (user == null || (user['email'] ?? '').isEmpty) {
      return _answer(request, {'error': 'login_required'},
          status: HttpStatus.unauthorized);
    }

    final code = _random();
    final shown = _shown(asker);
    final ends = _now().add(codeLasts);
    await _store.createDocument('mcp_codes/${_hash(code)}', {
      'userId': user['uid'],
      'clientId': asker.client.id,
      'redirectUri': asked['redirect_uri'],
      'challenge': asked['code_challenge'],
      'rights': rights.toList(),
      'name': shown.name,
      'website': shown.website ?? 'This computer',
      'expiresAt': ends.toUtc().toIso8601String(),
      'deleteAt': FirestoreTime(ends.add(const Duration(days: 1))),
    });
    await _answer(request, {
      'to': '${_back(asker.returnTo, asked, {'code': code})}',
    });
  }

  // ---------- Giving access

  Future<void> _token(HttpRequest request, String from) async {
    final sent = _form(await _body(request));
    _checkResource(sent['resource']);
    final given = switch (sent['grant_type']) {
      'authorization_code' => await _exchange(sent),
      'refresh_token' => await _renew(sent),
      _ => throw const SignInProblem(
          'unsupported_grant_type', 'Use authorization_code or refresh_token.'),
    };
    await _answer(request, given);
  }

  static const _codeNotValid =
      SignInProblem('invalid_grant', 'The code is not valid any more.');
  static const _renewalNotValid = SignInProblem('invalid_grant',
      'The access ended. Ask the user to allow it again.');

  Future<Map<String, Object?>> _exchange(Map<String, String> sent) async {
    final path = 'mcp_codes/${_hash(sent['code'] ?? '')}';
    final stored = await _store.readDocument(path);
    if (stored == null) throw _codeNotValid;
    final code = stored.data;

    if (code['connectionId'] case final String used) {
      // Somebody else has it too, so what it gave is not safe either
      await _store.deleteDocument('mcp_connections/$used');
      throw _codeNotValid;
    }
    final verifier = sent['code_verifier'] ?? '';
    final challenge = base64Url
        .encode(sha256.convert(utf8.encode(verifier)).bytes)
        .replaceAll('=', '');
    final asked = sent['redirect_uri'];
    if (_hasPassed(code['expiresAt']) ||
        code['clientId'] != sent['client_id'] ||
        (asked != null && asked != code['redirectUri']) ||
        !RegExp(r'^[A-Za-z0-9._~-]{43,128}$').hasMatch(verifier) ||
        !_same(challenge, code['challenge'] as String)) {
      throw _codeNotValid;
    }

    final id = _random(16);
    // Only one of two requests at the same time gets through
    if (!await _store.updateDocument(path, {'connectionId': id},
        ifUnchangedSince: stored.version)) {
      throw _codeNotValid;
    }
    final now = _now().toUtc();
    final (keys, answer) = _newKeys(id, now, code['rights'] as List);
    await _store.createDocument('mcp_connections/$id', {
      'userId': code['userId'],
      'name': code['name'],
      'website': code['website'],
      'clientId': code['clientId'],
      'rights': code['rights'],
      'createdAt': now.toIso8601String(),
      'enabled': true,
      ...keys,
    });
    return answer;
  }

  Future<Map<String, Object?>> _renew(Map<String, String> sent) async {
    final key = _split(sent['refresh_token'], _renewalPrefix);
    if (key == null) throw _renewalNotValid;
    final path = 'mcp_connections/${key.id}';
    // Noting the last use changes the connection too, so this may need
    // another try
    for (var tries = 0; tries < 3; tries++) {
      final stored = await _store.readDocument(path);
      if (stored == null) throw _renewalNotValid;
      final connection = stored.data;
      if (!_same(
              _hash(key.secret), connection['renewalHash'] as String? ?? '') ||
          connection['clientId'] != sent['client_id']) {
        // An old one is used again, so it may have been stolen
        await _store.deleteDocument(path);
        throw _renewalNotValid;
      }
      if (_hasEnded(connection)) throw _renewalNotValid;
      final (keys, answer) =
          _newKeys(key.id, _now().toUtc(), connection['rights'] as List);
      if (await _store.updateDocument(path, keys,
          ifUnchangedSince: stored.version)) {
        return answer;
      }
    }
    throw StoreUnavailable();
  }

  /// A new access and renewal: what is stored, and what the app gets
  (Map<String, Object?>, Map<String, Object?>) _newKeys(
      String id, DateTime now, List<Object?> rights) {
    final access = _random(), renewal = _random();
    return (
      {
        'accessHash': _hash(access),
        'accessEndsAt': now.add(accessLasts).toIso8601String(),
        'renewalHash': _hash(renewal),
        'expiresAt': now.add(unusedLasts).toIso8601String(),
        'deleteAt': FirestoreTime(now.add(unusedLasts)),
      },
      {
        'access_token': '$accessPrefix${id}_$access',
        'token_type': 'Bearer',
        'expires_in': accessLasts.inSeconds,
        'refresh_token': '$_renewalPrefix${id}_$renewal',
        'scope': rights.join(' '),
      }
    );
  }

  Future<void> _revoke(HttpRequest request) async {
    final token = _form(await _body(request))['token'];
    final access = _split(token, accessPrefix);
    final key = access ?? _split(token, _renewalPrefix);
    if (key != null) {
      final path = 'mcp_connections/${key.id}';
      final stored = await _store.readDocument(path);
      final hash = stored?.data[access == null ? 'renewalHash' : 'accessHash'];
      if (hash is String && _same(_hash(key.secret), hash)) {
        await _store.deleteDocument(path);
      }
    }
    // The answer is the same for a token that never existed
    await _answer(request, const {});
  }

  /// Who [token] belongs to, or null if it is not valid or was ended.
  Future<AssistantAccess?> check(String token) async {
    final key = _split(token, accessPrefix);
    if (key == null) return null;
    final path = 'mcp_connections/${key.id}';
    final stored = await _store.readDocument(path);
    if (stored == null) return null;
    final connection = stored.data;
    if (!_same(_hash(key.secret), connection['accessHash'] as String? ?? '') ||
        _hasPassed(connection['accessEndsAt']) ||
        _hasEnded(connection)) {
      return null;
    }
    final now = _now();
    final used = connection['lastUsedAt'];
    if (used == null || FirestoreRestClient.isLastUsedStale(used, now)) {
      try {
        await _store.updateDocument(
            path, {'lastUsedAt': now.toUtc().toIso8601String()});
      } on StoreUnavailable {
        // Only for display
      }
    }
    return (
      userId: connection['userId'] as String,
      name: connection['name'] as String? ?? '',
      rights: {for (final r in connection['rights'] as List) '$r'},
    );
  }

  // ---------- Small things

  bool _hasPassed(Object? time) {
    final at = DateTime.tryParse('$time');
    return at == null || !at.isAfter(_now());
  }

  bool _hasEnded(Map<String, dynamic> connection) =>
      connection['enabled'] != true || _hasPassed(connection['expiresAt']);

  static String _hash(String text) =>
      sha256.convert(utf8.encode(text)).toString();

  /// Takes the same time wherever the texts differ
  static bool _same(String a, String b) {
    if (a.length != b.length) return false;
    var different = 0;
    for (var i = 0; i < a.length; i++) {
      different |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return different == 0;
  }

  static final _secure = Random.secure();
  static String _random([int bytes = 32]) => [
        for (var i = 0; i < bytes; i++)
          _secure.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ].join();

  static ({String id, String secret})? _split(String? token, String prefix) {
    final match = RegExp('^$prefix([0-9a-f]{32})_([0-9a-f]{64})\$')
        .firstMatch(token ?? '');
    return match == null ? null : (id: match[1]!, secret: match[2]!);
  }

  static Map<String, String> _form(String body) {
    try {
      return Uri.splitQueryString(body);
    } catch (_) {
      throw const SignInProblem('invalid_request', 'This is not a form.');
    }
  }

  static Future<String> _body(HttpRequest request) =>
      readLimited(request, 64 * 1024).catchError(
          (Object _) => throw const SignInProblem(
              'invalid_request', 'The request could not be read.'));

  static Future<void> _answer(HttpRequest request, Map<String, Object?> body,
      {int status = HttpStatus.ok}) async {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await request.response.close();
  }

  static Future<void> _redirect(HttpRequest request, Uri to) =>
      request.response.redirect(to, status: HttpStatus.found);

  static Future<void> _problemPage(HttpRequest request, String text) async {
    const escape = HtmlEscape();
    request.response
      ..statusCode = HttpStatus.badRequest
      ..headers.contentType = ContentType.html
      ..headers.set('Content-Security-Policy',
          "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'")
      ..write('<!doctype html><html lang="en"><meta charset="utf-8">'
          '<meta name="viewport" content="width=device-width">'
          '<title>Trippy</title><style>body{font:16px/1.5 system-ui;'
          'max-width:32rem;margin:15vh auto;padding:0 20px;color:#14262e}'
          'h1{font-size:1.5rem;line-height:1.25}</style>'
          '<h1>This app can\'t be connected</h1>'
          '<p>${escape.convert(text)} Nothing was shared with it.</p>'
          '<p>Start again from the app, or ask its makers for help.</p></html>');
    await request.response.close();
  }
}

/// Reads text that comes from outside, up to [limit] bytes.
Future<String> readLimited(Stream<List<int>> from, int limit,
        {bool toTheEnd = false}) async =>
    utf8.decode(await readBytes(from, limit, toTheEnd: toTheEnd));

/// More was sent than is accepted
class TooLong extends FormatException {
  const TooLong() : super('Too long');
}

/// Throws [TooLong] if there are more than [limit] bytes. With [toTheEnd], the
/// rest is received first, without keeping it: a caller that is still sending
/// does not see an answer. Cloud Run accepts no request over 32 MB.
Future<Uint8List> readBytes(Stream<List<int>> from, int limit,
    {bool toTheEnd = false}) async {
  final bytes = BytesBuilder(copy: false);
  var length = 0;
  await for (final part in from.timeout(const Duration(seconds: 10))) {
    length += part.length;
    if (length <= limit) {
      bytes.add(part);
    } else {
      bytes.clear();
      if (!toTheEnd || length > 32 * 1024 * 1024) throw const TooLong();
    }
  }
  if (length > limit) throw const TooLong();
  return bytes.takeBytes();
}

/// For addresses that come from outside: reaches only what everybody on the
/// internet can reach, and nothing that only this server can.
HttpClient publicOnlyClient(Duration patience) => HttpClient()
  ..connectionTimeout = patience
  ..userAgent = 'Trippy'
  ..findProxy = ((_) => 'DIRECT')
  // Connects to the address that was checked, not to whatever the name
  // means a moment later
  ..connectionFactory = (uri, _, _) async {
    final found = await InternetAddress.lookup(uri.host).timeout(patience);
    if (found.isEmpty || !found.every(isPublicAddress)) {
      throw const SocketException('Not a public address');
    }
    final port = uri.hasPort ? uri.port : 443;
    Future<Socket> connect() async {
      final plain = await Socket.connect(found.first, port, timeout: patience);
      return SecureSocket.secure(plain, host: uri.host);
    }

    return ConnectionTask.fromSocket(connect(), () {});
  };

/// Loads what an app says about itself.
Future<Map<String, dynamic>> fetchClientDescription(Uri address) async {
  const patience = Duration(seconds: 5);
  final client = publicOnlyClient(patience);
  try {
    return await () async {
      final request = await client.getUrl(address);
      request
        ..followRedirects = false
        ..headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        throw const HttpException('No description');
      }
      return jsonDecode(await readLimited(response, 32 * 1024))
          as Map<String, dynamic>;
    }()
        .timeout(patience * 2);
  } finally {
    client.close(force: true);
  }
}

/// Whether everybody on the internet reaches the same thing at [address]
bool isPublicAddress(InternetAddress address) {
  final b = address.rawAddress;
  if (b.length == 16) {
    // An IPv4 address in the form of an IPv6 one
    if (b.take(10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff) {
      return isPublicAddress(InternetAddress.fromRawAddress(b.sublist(12)));
    }
    // Only 2000::/3 is in use, without tunnels and examples
    return b[0] & 0xe0 == 0x20 &&
        !(b[0] == 0x20 && b[1] == 0x02) &&
        !(b[0] == 0x20 && b[1] == 0x01 && b[2] < 2) &&
        !(b[0] == 0x20 && b[1] == 0x01 && b[2] == 0x0d && b[3] == 0xb8);
  }
  return !(b[0] == 0 ||
      b[0] == 10 ||
      b[0] == 127 ||
      b[0] >= 224 ||
      (b[0] == 100 && b[1] >= 64 && b[1] < 128) ||
      (b[0] == 169 && b[1] == 254) ||
      (b[0] == 172 && b[1] >= 16 && b[1] < 32) ||
      (b[0] == 192 && b[1] == 168) ||
      (b[0] == 192 && b[1] == 0) ||
      (b[0] == 198 && (b[1] == 18 || b[1] == 19)) ||
      (b[0] == 198 && b[1] == 51 && b[2] == 100) ||
      (b[0] == 203 && b[1] == 0 && b[2] == 113));
}

/// Lets each address do something only so often.
class _PerMinute {
  final int _limit;
  final Map<String, ({DateTime since, int count})> _seen = {};
  _PerMinute(this._limit);

  bool take(String address) {
    final now = DateTime.now();
    bool isOld(DateTime since) =>
        now.difference(since) >= const Duration(minutes: 1);
    if (_seen.length > 1000) _seen.removeWhere((_, v) => isOld(v.since));
    final seen = _seen[address];
    if (seen == null || isOld(seen.since)) {
      _seen[address] = (since: now, count: 1);
      return true;
    }
    _seen[address] = (since: seen.since, count: seen.count + 1);
    return seen.count < _limit;
  }
}
