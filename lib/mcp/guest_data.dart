import 'dart:convert';
import 'dart:io';

import 'firestore_rest_client.dart';

/// Moves what a guest made to their Google account, when that account was in
/// Trippy already and the guest account could not simply become it.
///
/// `POST /account/keep-guest`, with the Firebase sign-in of the account as
/// bearer and that of the guest as `guest` in the body. Both prove themselves,
/// so nobody can take the trips of someone else. Afterwards the account owns
/// the guest's trips and has the guest's place in groups.
class GuestData {
  static const path = '/account/keep-guest';

  final FirestoreRestClient _store;
  GuestData(this._store);

  /// False if the request is not about this
  Future<bool> handle(HttpRequest request) async {
    if (request.uri.path != path) return false;
    if (request.method != 'POST') {
      await _answer(request, HttpStatus.methodNotAllowed, {});
      return true;
    }
    final header = request.headers.value(HttpHeaders.authorizationHeader) ?? '';
    String? guestToken;
    try {
      final body = jsonDecode(await utf8.decoder.bind(request).join());
      if (body is Map && body['guest'] is String) guestToken = body['guest'];
    } catch (_) {
      // Answered below
    }
    if (!header.startsWith('Bearer ') || guestToken == null) {
      await _answer(request, HttpStatus.badRequest, {'error': 'Two sign-ins'});
      return true;
    }
    final account = await _store.verifyIdToken(
      header.substring('Bearer '.length),
    );
    final guest = await _store.verifyIdToken(guestToken);
    if (account == null ||
        guest == null ||
        account['guest'] == 'true' ||
        guest['guest'] != 'true' ||
        account['uid'] == guest['uid']) {
      await _answer(request, HttpStatus.forbidden, {'error': 'Not allowed'});
      return true;
    }
    try {
      final moved = await keep(guest: guest['uid']!, account: account['uid']!);
      await _answer(request, HttpStatus.ok, moved);
    } on StoreUnavailable {
      await _answer(request, HttpStatus.serviceUnavailable, {
        'error': 'Try again',
      });
    }
    return true;
  }

  /// Puts [account] wherever [guest] is. Each document changes only if nobody
  /// changed it in between, else it is read again.
  Future<Map<String, int>> keep({
    required String guest,
    required String account,
  }) async {
    String swap(Object? id) => id == guest ? account : '$id';
    List<String> swapAll(Object? ids) =>
        {for (final id in ids is List ? ids : const []) swap(id)}.toList();
    // What the account has already stays
    Map<String, Object?>? swapKey(Object? map) =>
        map is Map && map.containsKey(guest)
            ? {
                account: map[guest],
                for (final e in map.entries)
                  if (e.key != guest) '${e.key}': e.value,
              }
            : null;

    var trips = 0;
    for (final trip in await _store.findDocuments(
      'trips',
      'memberIds',
      guest,
    )) {
      await _change(trip, (data) {
        final members = Map<String, dynamic>.from(
          data['members'] as Map? ?? const <String, dynamic>{},
        );
        final role = members.remove(guest);
        if (role != null) {
          // The higher of both, if the account was in the trip already
          const rank = ['viewer', 'editor', 'owner'];
          final had = members[account];
          if (had == null || rank.indexOf('$role') > rank.indexOf('$had')) {
            members[account] = role;
          }
        }
        return {
          'members': members,
          'memberIds': swapAll(data['memberIds']),
          if (data['ownerId'] == guest) 'ownerId': account,
          if (data['coordinatorIds'] case final List ids)
            'coordinatorIds': swapAll(ids),
          'travelerUserIds': ?swapKey(data['travelerUserIds']),
        };
      });
      for (final doc
          in await _store.listDocuments('${trip.path}/travel_documents')) {
        if (doc.data['travelerId'] != guest) continue;
        await _store.updateDocument(doc.path, {'travelerId': account});
        await _store.updateDocument(
            'travel_document_secrets/${doc.path.split('/').last}', {
          'refs': [account]
        });
      }
      trips++;
    }

    var groups = 0;
    for (final group in await _store.findDocuments(
      'trip_groups',
      'memberUserIds',
      guest,
    )) {
      await _change(group, (data) {
        final parties = Map<String, dynamic>.from(
          data['partyTrips'] as Map? ?? const <String, dynamic>{},
        );
        for (final MapEntry(:key, :value) in parties.entries.toList()) {
          if (value is Map) {
            parties[key] = {
              ...value,
              'memberIds': swapAll(value['memberIds']),
              if (value['tripOwnerId'] == guest) 'tripOwnerId': account,
            };
          }
        }
        return {
          'memberUserIds': swapAll(data['memberUserIds']),
          'partyTrips': parties,
          if (data['createdByUserId'] == guest) 'createdByUserId': account,
          if (data['ownerUserId'] == guest) 'ownerUserId': account,
          'coordinators': ?swapKey(data['coordinators']),
        };
      });
      groups++;
    }
    return {'trips': trips, 'groups': groups};
  }

  Future<void> _change(
    ({String path, Map<String, dynamic> data, String version}) found,
    Map<String, Object?> Function(Map<String, dynamic> data) change,
  ) async {
    var now = found;
    for (var tries = 0; tries < 5; tries++) {
      if (await _store.updateDocument(
        now.path,
        change(now.data),
        ifUnchangedSince: now.version,
      )) {
        return;
      }
      final again = await _store.readDocument(now.path);
      if (again == null) return;
      now = (path: now.path, data: again.data, version: again.version);
    }
    throw StoreUnavailable();
  }

  static Future<void> _answer(
    HttpRequest request,
    int status,
    Map<String, Object?> body,
  ) async {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
      ..write(jsonEncode(body));
    await request.response.close();
  }
}
