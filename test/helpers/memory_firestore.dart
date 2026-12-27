import 'dart:typed_data';

import 'package:trippy/mcp/firestore_rest_client.dart';
import 'package:trippy/models/models.dart';

/// The database of the MCP server in memory, with versions like Firestore's
class MemoryFirestore extends FirestoreRestClient {
  final docs = <String, ({Map<String, dynamic> data, String version})>{};
  final accounts = <String, ({String? name, bool isGuest})>{};
  int _version = 0;

  /// Runs once, right before the next [commitAll]
  void Function()? before;

  /// Number of the next commits that do not get through
  int failing = 0;

  void put(String path, Map<String, Object?> data) => docs[path] = (
        data: FirestoreRestClient.decodeFields(FirestoreRestClient.encodeFields(
            StoreWrite.withoutNulls(data))),
        version: 'v${_version++}',
      );

  @override
  Future<({Map<String, dynamic> data, String version})?> readDocument(
          String path) async =>
      docs[path];

  @override
  Future<bool> commitAll(List<StoreWrite> writes) async {
    final now = before;
    before = null;
    now?.call();
    if (failing > 0) {
      failing--;
      throw StoreUnavailable();
    }
    for (final w in writes) {
      if (!w.fits(docs[w.path]?.version)) return false;
    }
    for (final w in writes) {
      final data = w.appliedTo(docs[w.path]?.data);
      data == null ? docs.remove(w.path) : put(w.path, data);
    }
    return true;
  }

  @override
  Future<void> createDocument(String path, Map<String, Object?> data) async {
    if (!await commitAll([StoreWrite.create(path, data)])) {
      throw StoreUnavailable();
    }
  }

  @override
  Future<bool> updateDocument(String path, Map<String, Object?> data,
          {String? ifUnchangedSince}) =>
      commitAll([StoreWrite.update(path, data, version: ifUnchangedSince)]);

  @override
  Future<void> deleteDocument(String path) async => docs.remove(path);

  @override
  Future<List<({String path, Map<String, dynamic> data, String version})>>
      listDocuments(String collection) async => [
            for (final MapEntry(:key, value: doc) in docs.entries)
              if (key.startsWith('$collection/') &&
                  !key.substring(collection.length + 1).contains('/'))
                (path: key, data: doc.data, version: doc.version),
          ];

  @override
  Future<List<({String path, Map<String, dynamic> data, String version})>>
      findDocuments(String collection, String field, String value) async => [
            for (final doc in await listDocuments(collection))
              if ((doc.data[field] as List? ?? const []).contains(value)) doc,
          ];

  /// Files without a link, by their path
  final files = <String, Uint8List>{};
  bool areFilesFailing = false;

  /// Such as the app has for its uploads
  String linkFor(String path) =>
      'https://firebasestorage.googleapis.com/v0/b/$projectId.firebasestorage.app/o/'
      '${Uri.encodeComponent(path)}?alt=media&token=t';

  @override
  Future<bool> storePrivateFile(String path, List<int> bytes,
      {required String mimeType}) async {
    if (areFilesFailing) return false;
    files[path] = Uint8List.fromList(bytes);
    return true;
  }

  @override
  Future<Uint8List?> readStoredFile(String path) async =>
      areFilesFailing ? null : files[path];

  @override
  Future<bool> removeFile(String path) async {
    if (areFilesFailing) return false;
    files.remove(path);
    return true;
  }

  @override
  Future<({String? name, bool isGuest})?> accountOf(String userId) async =>
      accounts[userId];

  @override
  Future<Map<String, String>?> verifyIdToken(String idToken) async =>
      idToken.startsWith('id-') ? {'uid': idToken.substring(3)} : null;

  Future<List<T>> _all<T>(
          String path, T Function(Map<String, dynamic>) read) async =>
      [for (final doc in await listDocuments(path)) read(doc.data)];

  bool _save(String path, Map<String, dynamic> data) {
    put(path, data);
    return true;
  }

  bool _delete(String path) => docs.remove(path) != null;

  @override
  Future<List<Trip>?> getTrips() => _all('trips', Trip.fromMap);
  @override
  Future<({bool found, TripGroup? group})?> getTripGroup(String id) async {
    final data = docs['trip_groups/$id']?.data;
    return data == null
        ? (found: false, group: null)
        : (found: true, group: TripGroup.fromMap(data));
  }

  @override
  Future<List<Activity>?> getActivities(String id) =>
      _all('trips/$id/activities', Activity.fromMap);
  @override
  Future<List<Stay>?> getStays(String id) =>
      _all('trips/$id/stays', Stay.fromMap);
  @override
  Future<List<Flight>?> getFlights(String id) =>
      _all('trips/$id/flights', Flight.fromMap);
  @override
  Future<List<Activity>?> getGroupActivities(String id) =>
      _all('trip_groups/$id/activities', Activity.fromMap);
  @override
  Future<List<Stay>?> getGroupStays(String id) =>
      _all('trip_groups/$id/stays', Stay.fromMap);
  @override
  Future<List<Flight>?> getGroupFlights(String id) =>
      _all('trip_groups/$id/flights', Flight.fromMap);
  @override
  Future<List<PhotoAlbum>?> getPhotoAlbums(
          {String? tripId, String? groupId}) async =>
      const [];
  @override
  Future<bool> createTrip(Trip trip) async => _save('trips/${trip.id}', {
        ...trip.toMap(),
        'memberIds': <String>{trip.ownerId, ...trip.members.keys}.toList(),
      });
  @override
  Future<bool> saveTripInvite(Trip trip) async => true;
  @override
  Future<bool> saveActivity(Activity a) async =>
      _save('trips/${a.tripId}/activities/${a.id}', a.toMap());
  @override
  Future<bool> saveStay(Stay s) async =>
      _save('trips/${s.tripId}/stays/${s.id}', s.toMap());
  @override
  Future<bool> saveFlight(Flight f) async =>
      _save('trips/${f.tripId}/flights/${f.id}', f.toMap());
  @override
  Future<bool> saveGroupActivity(String id, Activity a) async =>
      _save('trip_groups/$id/activities/${a.id}', a.toMap());
  @override
  Future<bool> saveGroupStay(String id, Stay s) async =>
      _save('trip_groups/$id/stays/${s.id}', s.toMap());
  @override
  Future<bool> saveGroupFlight(String id, Flight f) async =>
      _save('trip_groups/$id/flights/${f.id}', f.toMap());
  @override
  Future<bool> deleteActivity(String trip, String id) async =>
      _delete('trips/$trip/activities/$id');
  @override
  Future<bool> deleteGroupActivity(String group, String id) async =>
      _delete('trip_groups/$group/activities/$id');
}
