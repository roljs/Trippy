import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/mcp/firestore_rest_client.dart';
import 'package:trippy/mcp/guest_data.dart';

/// Documents in memory, with versions like Firestore's
class _Store extends FirestoreRestClient {
  final docs = <String, ({Map<String, dynamic> data, String version})>{};
  int _version = 0;

  /// Someone else changes this document once, right before the next update
  String? changedOnce;

  void put(String path, Map<String, Object?> data) => docs[path] = (
        data: FirestoreRestClient.decodeFields(
            FirestoreRestClient.encodeFields(data)),
        version: 'v${_version++}',
      );

  @override
  Future<List<({String path, Map<String, dynamic> data, String version})>>
      findDocuments(String collection, String field, String value) async => [
            for (final MapEntry(:key, value: doc) in docs.entries)
              if (key.startsWith('$collection/') &&
                  (doc.data[field] as List? ?? const []).contains(value))
                (path: key, data: doc.data, version: doc.version),
          ];

  @override
  Future<List<({String path, Map<String, dynamic> data, String version})>>
      listDocuments(String collection) async => [
            for (final MapEntry(:key, value: doc) in docs.entries)
              if (key.startsWith('$collection/'))
                (path: key, data: doc.data, version: doc.version),
          ];

  @override
  Future<({Map<String, dynamic> data, String version})?> readDocument(
          String path) async =>
      docs[path];

  @override
  Future<bool> updateDocument(String path, Map<String, Object?> data,
      {String? ifUnchangedSince}) async {
    if (changedOnce == path) {
      changedOnce = null;
      put(path, {...docs[path]!.data, 'title': 'Changed meanwhile'});
    }
    final old = docs[path];
    if (old == null ||
        (ifUnchangedSince != null && old.version != ifUnchangedSince)) {
      return false;
    }
    put(path, {...old.data, ...data});
    return true;
  }
}

void main() {
  late _Store store;

  setUp(() {
    store = _Store()
      ..put('trips/own', {
        'title': 'Guest trip',
        'ownerId': 'guest',
        'members': {'guest': 'owner'},
        'memberIds': ['guest'],
      })
      ..put('trips/shared', {
        'title': 'Shared trip',
        'ownerId': 'kim',
        'members': {'kim': 'owner', 'guest': 'editor', 'ann': 'viewer'},
        'isCoordinated': true,
        'coordinatorIds': ['kim'],
        'travelerUserIds': {'guest': 'p_1', 'lee': 'p_2'},
        'memberIds': ['kim', 'guest', 'ann'],
      })
      ..put('trips/other', {
        'title': 'Not theirs',
        'ownerId': 'kim',
        'members': {'kim': 'owner'},
        'memberIds': ['kim'],
      })
      ..put('trip_groups/lisbon', {
        'title': 'Lisbon in May',
        'createdByUserId': 'kim',
        'ownerUserId': 'guest',
        'memberUserIds': ['kim', 'guest'],
        'coordinators': {
          'guest': {'name': 'Sam'},
        },
        'partyTrips': {
          'kims': {'memberIds': ['kim'], 'displayName': 'Kim'},
          'own': {
            'memberIds': ['guest'],
            'displayName': 'Sam',
            'tripOwnerId': 'guest',
          },
        },
      });
  });

  test('the account takes the guest\'s place everywhere', () async {
    final moved = await GuestData(store).keep(guest: 'guest', account: 'ann');
    expect(moved, {'trips': 2, 'groups': 1});

    final own = store.docs['trips/own']!.data;
    expect(own['ownerId'], 'ann');
    expect(own['members'], {'ann': 'owner'});
    expect(own['memberIds'], ['ann']);

    // The higher role of both
    final shared = store.docs['trips/shared']!.data;
    expect(shared['members'], {'kim': 'owner', 'ann': 'editor'});
    expect(shared['memberIds'], ['kim', 'ann']);
    expect(shared['ownerId'], 'kim');
    expect(shared['coordinatorIds'], ['kim']);
    expect(shared['travelerUserIds'], {'ann': 'p_1', 'lee': 'p_2'});
    expect(own.containsKey('travelerUserIds'), isFalse);

    final group = store.docs['trip_groups/lisbon']!.data;
    expect(group['memberUserIds'], ['kim', 'ann']);
    expect((group['partyTrips'] as Map)['own'],
        {'memberIds': ['ann'], 'displayName': 'Sam', 'tripOwnerId': 'ann'});
    expect(group['createdByUserId'], 'kim');
    expect(group['ownerUserId'], 'ann');
    expect(group['coordinators'], {'ann': {'name': 'Sam'}});

    expect(store.docs['trips/other']!.data['memberIds'], ['kim']);
  });

  test('a change by someone else in between is kept', () async {
    store.changedOnce = 'trips/shared';
    await GuestData(store).keep(guest: 'guest', account: 'ann');
    final shared = store.docs['trips/shared']!.data;
    expect(shared['title'], 'Changed meanwhile');
    expect(shared['memberIds'], ['kim', 'ann']);
  });

  test('a guest with nothing moves nothing', () async {
    expect(await GuestData(store).keep(guest: 'nobody', account: 'ann'),
        {'trips': 0, 'groups': 0});
  });
}
