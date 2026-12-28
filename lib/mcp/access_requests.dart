import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../core/utils/invite_text.dart';
import '../models/access_request.dart';
import 'firestore_rest_client.dart';

export '../models/access_request.dart';

/// Changes to access that an assistant prepared, and that its user confirms in
/// the app. An assistant can be misled by text it reads, so it only gets to
/// ask: the app shows what would happen and does it as the user.
///
/// `POST /access-request` with the Firebase sign-in as bearer and the `token`
/// of the link in the body returns the change, to its own user only. With
/// `"use": true` the link ends, and only one of several requests at the same
/// moment gets it.
class AccessRequests {
  static const path = '/access-request';
  static const lasts = Duration(hours: 1);

  final FirestoreRestClient _store;
  final DateTime Function() _now;
  AccessRequests(this._store, {DateTime Function()? now})
      : _now = now ?? DateTime.now;

  /// Next to the codes of the sign-in, which the database deletes by itself
  static String _document(String token) =>
      'mcp_codes/access_${FirestoreRestClient.hashPat(token)}';

  /// Returns the link for the user.
  Future<String> prepare(String userId, AccessRequest request) async {
    final random = Random.secure();
    final token = base64Url
        .encode([for (var i = 0; i < 32; i++) random.nextInt(256)])
        .replaceAll('=', '');
    final ends = _now().add(lasts);
    await _store.createDocument(_document(token), {
      // Not "userId", which the codes of the sign-in have
      'forUserId': userId,
      'request': request.toMap(),
      'expiresAt': ends.toUtc().toIso8601String(),
      'deleteAt': FirestoreTime(ends.add(const Duration(days: 1))),
    });
    return accessRequestLink(token);
  }

  /// The change behind [token], or null if there is none for [userId] now.
  Future<AccessRequest?> open(String token, String userId,
      {bool use = false}) async {
    if (token.isEmpty || token.length > 100) return null;
    final path = _document(token);
    final found = await _store.readDocument(path);
    if (found == null ||
        found.data['forUserId'] != userId ||
        found.data['usedAt'] != null) {
      return null;
    }
    final ends = DateTime.tryParse('${found.data['expiresAt']}');
    if (ends == null || !_now().isBefore(ends)) return null;
    if (use &&
        !await _store.updateDocument(
            path, {'usedAt': _now().toUtc().toIso8601String()},
            ifUnchangedSince: found.version)) {
      return null;
    }
    final request = found.data['request'];
    return request is Map<String, dynamic>
        ? AccessRequest.fromMap(request)
        : null;
  }

  /// False if [request] is not about this
  Future<bool> handle(HttpRequest request) async {
    if (request.uri.path != path) return false;
    Future<void> answer(int status, [Map<String, Object?> body = const {}]) async {
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
        ..write(jsonEncode(body));
      await request.response.close();
    }

    if (request.method != 'POST') {
      await answer(HttpStatus.methodNotAllowed);
      return true;
    }
    Map<String, dynamic> sent;
    try {
      final body = await utf8.decoder.bind(request).join();
      if (body.length > 2000) throw const FormatException();
      sent = jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      await answer(HttpStatus.badRequest);
      return true;
    }
    final header = request.headers.value(HttpHeaders.authorizationHeader) ?? '';
    final user = header.startsWith('Bearer ')
        ? await _store.verifyIdToken(header.substring('Bearer '.length))
        : null;
    if (user == null) {
      await answer(HttpStatus.unauthorized);
      return true;
    }
    try {
      final found = await open('${sent['token'] ?? ''}', user['uid']!,
          use: sent['use'] == true);
      // The same answer whether it ended or belongs to somebody else
      await (found == null
          ? answer(HttpStatus.notFound)
          : answer(HttpStatus.ok, found.toMap()));
    } on StoreUnavailable {
      await answer(HttpStatus.serviceUnavailable);
    }
    return true;
  }
}
