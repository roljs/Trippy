import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../../models/models.dart';
import 'trip_group_link.dart';
import 'trip_repository.dart';

class FirestoreTripRepository implements TripRepository {
  final FirebaseFirestore _firestore;

  FirestoreTripRepository([FirebaseFirestore? firestore])
      : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _tripsCollection =>
      _firestore.collection('trips');

  CollectionReference<Map<String, dynamic>> get _groupsCollection =>
      _firestore.collection('trip_groups');

  CollectionReference<Map<String, dynamic>> get _groupInvitesCollection =>
      _firestore.collection('group_invites');

  DocumentReference<Map<String, dynamic>> _groupDoc(String groupId) =>
      _groupsCollection.doc(groupId);

  CollectionReference<Map<String, dynamic>> _groupSubcollection(
    String groupId,
    GroupItemType itemType,
  ) =>
      _groupDoc(groupId).collection(itemType.collectionName);

  CollectionReference<Map<String, dynamic>> _partyDetailsCollection(
    String groupId,
    GroupItemType itemType,
    String itemId,
  ) =>
      _groupSubcollection(groupId, itemType)
          .doc(itemId)
          .collection('party_details');

  DocumentReference<Map<String, dynamic>> _tripDoc(String tripId) =>
      _tripsCollection.doc(tripId);

  CollectionReference<Map<String, dynamic>> _staysCollection(String tripId) =>
      _tripDoc(tripId).collection('stays');

  DocumentReference<Map<String, dynamic>> _stayDoc(
    String tripId,
    String stayId,
  ) =>
      _staysCollection(tripId).doc(stayId);

  CollectionReference<Map<String, dynamic>> _flightsCollection(String tripId) =>
      _tripDoc(tripId).collection('flights');

  DocumentReference<Map<String, dynamic>> _flightDoc(
    String tripId,
    String flightId,
  ) =>
      _flightsCollection(tripId).doc(flightId);

  CollectionReference<Map<String, dynamic>> _activitiesCollection(
    String tripId,
  ) =>
      _tripDoc(tripId).collection('activities');

  DocumentReference<Map<String, dynamic>> _activityDoc(
    String tripId,
    String activityId,
  ) =>
      _activitiesCollection(tripId).doc(activityId);

  // Helper to normalize Firestore timestamps or missing doc IDs
  void _sanitizeTimestamps(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final val = map[key];
      if (val is Timestamp) {
        map[key] = val.toDate().toIso8601String();
      }
    }
  }

  TripGroup? _groupFromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data == null) return null;
    final map = Map<String, dynamic>.from(data);
    if (map['id'] == null || (map['id'] as String).isEmpty) {
      map['id'] = doc.id;
    }
    _sanitizeTimestamps(map, ['startDate', 'endDate', 'createdAt', 'updatedAt']);
    if (map['partyTrips'] is Map) {
      final parties = Map<String, dynamic>.from(map['partyTrips'] as Map);
      for (final entry in parties.entries) {
        if (entry.value is Map) {
          final p = Map<String, dynamic>.from(entry.value as Map);
          _sanitizeTimestamps(p, ['joinedAt']);
          parties[entry.key] = p;
        }
      }
      map['partyTrips'] = parties;
    }
    return TripGroup.fromMap(map);
  }

  GroupInvitePreview? _invitePreviewFromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    if (data == null) return null;
    final map = Map<String, dynamic>.from(data);
    if (map['inviteCode'] == null || (map['inviteCode'] as String).isEmpty) {
      map['inviteCode'] = doc.id;
    }
    _sanitizeTimestamps(map, ['startDate', 'endDate', 'updatedAt']);
    return GroupInvitePreview.fromMap(map);
  }

  GroupPartyDetails? _partyDetailsFromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    if (data == null) return null;
    final map = Map<String, dynamic>.from(data);
    if (map['partyTripId'] == null || (map['partyTripId'] as String).isEmpty) {
      map['partyTripId'] = doc.id;
    }
    _sanitizeTimestamps(map, ['updatedAt']);
    return GroupPartyDetails.fromMap(map);
  }

  Trip? _tripFromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data == null) return null;
    final map = Map<String, dynamic>.from(data);
    if (map['id'] == null || (map['id'] as String).isEmpty) {
      map['id'] = doc.id;
    }
    _sanitizeTimestamps(map, ['startDate', 'endDate', 'createdAt', 'updatedAt', 'lastModifiedAt']);
    return Trip.fromMap(map);
  }

  Stay? _stayFromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data == null) return null;
    final map = Map<String, dynamic>.from(data);
    if (map['id'] == null || (map['id'] as String).isEmpty) {
      map['id'] = doc.id;
    }
    _sanitizeTimestamps(map, ['checkInDate', 'checkOutDate', 'promotedAt', 'lastModifiedAt']);
    if (map['overnightFlight'] is Map) {
      final flightMap =
          Map<String, dynamic>.from(map['overnightFlight'] as Map);
      _sanitizeTimestamps(flightMap, ['departureTime', 'arrivalTime']);
      map['overnightFlight'] = flightMap;
    }
    return Stay.fromMap(map);
  }

  Flight? _flightFromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data == null) return null;
    final map = Map<String, dynamic>.from(data);
    if (map['id'] == null || (map['id'] as String).isEmpty) {
      map['id'] = doc.id;
    }
    _sanitizeTimestamps(map, ['departureTime', 'arrivalTime', 'promotedAt', 'lastModifiedAt']);
    return Flight.fromMap(map);
  }

  Activity? _activityFromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data == null) return null;
    final map = Map<String, dynamic>.from(data);
    if (map['id'] == null || (map['id'] as String).isEmpty) {
      map['id'] = doc.id;
    }
    _sanitizeTimestamps(map, ['date', 'promotedAt', 'lastModifiedAt']);
    return Activity.fromMap(map);
  }

  CollectionReference<Map<String, dynamic>> _tripPhotoAlbums(String tripId) =>
      _tripDoc(tripId).collection('photo_albums');

  CollectionReference<Map<String, dynamic>> _groupPhotoAlbums(String groupId) =>
      _groupDoc(groupId).collection('photo_albums');

  DocumentReference<Map<String, dynamic>> _photoAlbumDoc(PhotoAlbum album) =>
      (album.groupId == null
              ? _tripPhotoAlbums(album.ownerTripId)
              : _groupPhotoAlbums(album.groupId!))
          .doc(album.id);

  List<PhotoAlbum> _photoAlbumsFrom(
    QuerySnapshot<Map<String, dynamic>> snapshot, {
    String? groupId,
  }) =>
      [
        for (final doc in snapshot.docs)
          PhotoAlbum.fromMap({...doc.data(), 'id': doc.id}, groupId: groupId),
      ];

  Map<String, dynamic> _cleanMap(Map<String, dynamic> map) {
    final clean = <String, dynamic>{};
    for (final entry in map.entries) {
      if (entry.value != null) {
        if (entry.value is Map<String, dynamic>) {
          clean[entry.key] = _cleanMap(entry.value as Map<String, dynamic>);
        } else {
          clean[entry.key] = entry.value;
        }
      }
    }
    return clean;
  }

  Map<String, dynamic> _tripToFirestore(Trip trip) {
    final map = trip.toMap();
    // Maintain memberIds array for efficient indexed queries
    final memberIds = <String>{trip.ownerId, ...trip.members.keys};
    map['memberIds'] = memberIds.toList();
    return _cleanMap(map);
  }

  // --- Trips ---

  @override
  Stream<List<Trip>> watchTripsForUser(String userId) {
    if (userId.isEmpty) return Stream.value(const <Trip>[]);

    final memberQuery = _tripsCollection.where(
      'memberIds',
      arrayContains: userId,
    );
    final ownerQuery = _tripsCollection.where(
      'ownerId',
      isEqualTo: userId,
    );

    late final StreamController<List<Trip>> controller;
    Map<String, DocumentSnapshot<Map<String, dynamic>>> memberDocs = {};
    Map<String, DocumentSnapshot<Map<String, dynamic>>> ownerDocs = {};
    StreamSubscription? memberSub;
    StreamSubscription? ownerSub;
    bool memberFailed = false;
    bool ownerFailed = false;
    bool hasEmitted = false;
    // Attempt the memberIds auto-heal at most once per doc per listen, so a
    // rejected write can never trigger an endless write/snapshot loop.
    final healAttempted = <String>{};

    void emitMerged() {
      final allDocs = <String, DocumentSnapshot<Map<String, dynamic>>>{
        ...memberDocs,
        ...ownerDocs,
      };

      // Auto-heal if an owned trip is missing memberIds
      for (final doc in ownerDocs.values) {
        final data = doc.data();
        if (data != null) {
          final mIds = data['memberIds'];
          if ((mIds is! List || !mIds.contains(userId)) &&
              healAttempted.add(doc.id)) {
            final membersMap = data['members'] is Map
                ? (data['members'] as Map).keys.cast<String>()
                : <String>[];
            final healed = <String>{userId, ...membersMap}.toList();
            doc.reference.update({'memberIds': healed}).ignore();
          }
        }
      }

      final trips = <Trip>[];
      for (final doc in allDocs.values) {
        try {
          final trip = _tripFromSnapshot(doc);
          if (trip != null) trips.add(trip);
        } catch (_) {
          // Skip a single malformed trip doc instead of breaking the whole list.
        }
      }
      trips.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      if (!controller.isClosed) {
        hasEmitted = true;
        controller.add(trips);
      }
    }

    // Only surface an error when BOTH queries failed and nothing was ever
    // delivered; a single failing query must not blank out the trip list
    // (that caused an error/retry flicker loop in the UI).
    void handleQueryError(Object err, StackTrace stack) {
      if (controller.isClosed) return;
      if (memberFailed && ownerFailed && !hasEmitted) {
        controller.addError(err, stack);
      } else {
        emitMerged();
      }
    }

    controller = StreamController<List<Trip>>(
      onListen: () {
        memberSub = memberQuery.snapshots().listen(
          (snap) {
            memberDocs = {for (final d in snap.docs) d.id: d};
            emitMerged();
          },
          onError: (Object err, StackTrace stack) {
            memberFailed = true;
            handleQueryError(err, stack);
          },
        );

        ownerSub = ownerQuery.snapshots().listen(
          (snap) {
            ownerDocs = {for (final d in snap.docs) d.id: d};
            emitMerged();
          },
          onError: (Object err, StackTrace stack) {
            ownerFailed = true;
            handleQueryError(err, stack);
          },
        );
      },
      onCancel: () {
        memberSub?.cancel();
        ownerSub?.cancel();
      },
    );

    return controller.stream;
  }

  @override
  Future<List<Trip>> getTripsForUser(String userId) async {
    if (userId.isEmpty) return const <Trip>[];

    final memberQuery = _tripsCollection.where(
      'memberIds',
      arrayContains: userId,
    );
    final ownerQuery = _tripsCollection.where(
      'ownerId',
      isEqualTo: userId,
    );

    final results = await Future.wait([
      memberQuery.get(),
      ownerQuery.get().catchError((_) => memberQuery.limit(0).get()),
    ]);

    final allDocs = <String, DocumentSnapshot<Map<String, dynamic>>>{};
    for (final snap in results) {
      for (final doc in snap.docs) {
        allDocs[doc.id] = doc;
        // Auto-heal missing memberIds for owned trips
        final data = doc.data();
        if (data['ownerId'] == userId) {
          final mIds = data['memberIds'];
          if (mIds is! List || !mIds.contains(userId)) {
            final membersMap = data['members'] is Map
                ? (data['members'] as Map).keys.cast<String>()
                : <String>[];
            final healed = <String>{userId, ...membersMap}.toList();
            doc.reference.update({'memberIds': healed}).ignore();
          }
        }
      }
    }

    final trips = allDocs.values
        .map((doc) => _tripFromSnapshot(doc))
        .whereType<Trip>()
        .toList();
    trips.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return trips;
  }

  @override
  Future<Trip?> getTripById(String tripId) async {
    final doc = await _tripDoc(tripId).get();
    if (!doc.exists) return null;
    return _tripFromSnapshot(doc);
  }

  DocumentReference<Map<String, dynamic>> _tripInviteDoc(String code) =>
      _firestore.collection('trip_invites').doc(code.trim().toUpperCase());

  static final _validCode = RegExp(r'^[A-Z0-9-]{4,40}$');

  Map<String, dynamic> _tripInviteData(Trip trip) => {
        'inviteCode': trip.inviteCode.trim().toUpperCase(),
        'tripId': trip.id,
        'defaultInviteRole': trip.defaultInviteRole.name,
        'updatedAt': DateTime.now().toIso8601String(),
      };

  Future<Map<String, dynamic>?> _tripInvite(String inviteCode) async {
    final code = inviteCode.trim().toUpperCase();
    if (!_validCode.hasMatch(code)) return null;
    return (await _tripInviteDoc(code).get()).data();
  }

  Future<Trip?> _readableTrip(String tripId) async {
    try {
      return await getTripById(tripId);
    } on FirebaseException catch (e) {
      if (_isRefused(e)) return null;
      rethrow;
    }
  }

  @override
  Future<Trip?> getTripByInviteCode(String inviteCode) async {
    final invite = await _tripInvite(inviteCode);
    return invite == null ? null : _readableTrip(invite['tripId'] as String);
  }

  @override
  Future<void> publishTripInvite(Trip trip) async {
    if (!_validCode.hasMatch(trip.inviteCode.trim().toUpperCase())) return;
    await _tripInviteDoc(trip.inviteCode).set(_tripInviteData(trip));
  }

  @override
  Future<Trip> resetTripInviteCode(Trip trip, String newCode) async {
    final now = DateTime.now();
    final updated = trip.copyWith(
      inviteCode: newCode.trim().toUpperCase(),
      updatedAt: now,
    );
    final old = _tripInviteDoc(trip.inviteCode);
    // Two trips may have had the same code; the invite is then the other one's.
    final ownsOld = (await old.get()).data()?['tripId'] == trip.id;
    final batch = _firestore.batch();
    batch.update(_tripDoc(trip.id), {
      'inviteCode': updated.inviteCode,
      'updatedAt': now.toIso8601String(),
    });
    if (ownsOld) batch.delete(old);
    batch.set(_tripInviteDoc(updated.inviteCode), _tripInviteData(updated));
    await batch.commit();
    return updated;
  }

  @override
  Future<Trip> createTrip(Trip trip) async {
    final stamped = trip.copyWith(
      lastModifiedAt: trip.lastModifiedAt ?? DateTime.now(),
      lastModifiedSource: trip.lastModifiedSource ?? 'ui',
    );
    final data = _tripToFirestore(stamped);
    await _tripDoc(trip.id).set(data, SetOptions(merge: true));
    return stamped;
  }

  @override
  Future<void> updateTrip(Trip trip) async {
    final stamped = trip.copyWith(
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: trip.lastModifiedSource ?? 'ui',
    );
    // Without what has its own way to change: an old copy of the trip would
    // bring back a replaced code, someone who left or a former group.
    final data = _tripToFirestore(stamped)
      ..removeWhere((field, _) => _changedElsewhere.contains(field));
    await _tripDoc(trip.id).set(data, SetOptions(merge: true));
    if (stamped.isInGroup) {
      try {
        await _syncTripToGroup(trip.id);
      } on FirebaseException catch (e) {
        // Saved, and the group gets it with the next change
        debugPrint('Could not update the group of a trip: ${e.code}');
      }
    }
  }

  static const _changedElsewhere = {
    'ownerId',
    'members',
    'memberIds',
    'inviteCode',
    'groupId',
    'groupPartyName',
    'groupPartyColor',
    'groupDefaultVisibility',
    'groupMemberUserIds',
  };

  /// Tells the group what it may know about the trip, as both are now.
  Future<void> _syncTripToGroup(String tripId) =>
      _firestore.runTransaction((tx) async {
        final trip = _tripFromSnapshot(await tx.get(_tripDoc(tripId)));
        final groupId = trip?.groupId ?? '';
        if (groupId.isEmpty) return;
        final group = _groupFromSnapshot(await tx.get(_groupDoc(groupId)));
        final change = _partyChange(group, trip!);
        if (change != null) tx.update(_groupDoc(groupId), change);
      });

  /// What to change in [group] so that it describes [trip], or null if
  /// nothing.
  Map<Object, Object?>? _partyChange(TripGroup? group, Trip trip) {
    final old = group?.partyTrips[trip.id];
    if (group == null || old == null || group.isDissolved) return null;
    final party = old.describing(trip);
    final before = old.toMap();
    final after = _cleanMap(party.toMap());
    final sameMembers = setEquals(
      old.memberIds.toSet(),
      party.memberIds.toSet(),
    );
    if (sameMembers) after['memberIds'] = old.memberIds;
    if (sameMembers &&
        after.entries.every(
          (e) => e.key == 'memberIds' || before[e.key] == e.value,
        )) {
      return null;
    }
    final members = group
        .withParties({...group.partyTrips, trip.id: party})
        .memberUserIds;
    final joining = members.toSet().difference(group.memberUserIds.toSet());
    final leaving = group.memberUserIds.toSet().difference(members.toSet());
    return {
      FieldPath(['partyTrips', trip.id]): after,
      // Not the whole list if possible, as in linkTripToGroup.
      if (joining.isNotEmpty && leaving.isNotEmpty)
        'memberUserIds': members
      else if (joining.isNotEmpty)
        'memberUserIds': FieldValue.arrayUnion([...joining])
      else if (leaving.isNotEmpty)
        'memberUserIds': FieldValue.arrayRemove([...leaving]),
      'updatedAt': DateTime.now().toIso8601String(),
    };
  }

  Future<void> _deleteSubcollection(
    CollectionReference<Map<String, dynamic>> collectionRef,
  ) async {
    final snapshot = await collectionRef.get();
    if (snapshot.docs.isEmpty) return;
    final batch = _firestore.batch();
    for (final doc in snapshot.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
  }

  @override
  Future<void> deleteTrip(String tripId) async {
    await _deleteSubcollection(_staysCollection(tripId));
    await _deleteSubcollection(_flightsCollection(tripId));
    await _deleteSubcollection(_activitiesCollection(tripId));
    await _deleteSubcollection(_tripPhotoAlbums(tripId));
    final trip = await getTripById(tripId);
    if (trip != null &&
        (await _tripInvite(trip.inviteCode))?['tripId'] == tripId) {
      // Before the trip goes, as its owner is who may do this. A leftover
      // invite leads nowhere, so it does not stop the deletion.
      try {
        await _tripInviteDoc(trip.inviteCode).delete();
      } on FirebaseException catch (_) {}
    }
    await _tripDoc(tripId).delete();
  }

  @override
  Future<void> leaveTrip(String tripId, String userId) =>
      _firestore.runTransaction((tx) async {
        final data = (await tx.get(_tripDoc(tripId))).data();
        if (data == null) return;
        final members =
            Map<String, dynamic>.from(data['members'] as Map? ?? const {});
        final isOwner = data['ownerId'] == userId;
        if (members.remove(userId) == null && !isOwner) return;
        final change = <String, Object?>{
          'members': members,
          'memberIds': [
            for (final id in data['memberIds'] as List? ?? const [])
              if (id != userId) id,
          ],
          'updatedAt': DateTime.now().toIso8601String(),
        };
        if (isOwner) {
          final next = nextTripOwner(members);
          if (next == null) throw StateError('Nobody to hand the trip to');
          members[next] = MemberRole.owner.name;
          change['ownerId'] = next;
        }
        // The group learns of it too, so that they are not in it any more
        final groupId = data['groupId'] as String? ?? '';
        final mayTellGroup = isOwner ||
            MemberRole.fromString(data['members']?[userId] as String?).canEdit;
        Map<Object, Object?>? groupChange;
        if (groupId.isNotEmpty && mayTellGroup) {
          final group = _groupFromSnapshot(await tx.get(_groupDoc(groupId)));
          groupChange = _partyChange(
            group,
            Trip.fromMap({...data, ...change, 'id': tripId}),
          );
        }
        tx.update(_tripDoc(tripId), change);
        if (groupChange != null) tx.update(_groupDoc(groupId), groupChange);
      });

  @override
  Stream<List<PhotoAlbum>> watchTripPhotoAlbums(String tripId) =>
      _tripPhotoAlbums(tripId).snapshots().map(_photoAlbumsFrom);

  @override
  Stream<List<PhotoAlbum>> watchGroupPhotoAlbums(String groupId) =>
      _groupPhotoAlbums(groupId)
          .snapshots()
          .map((s) => _photoAlbumsFrom(s, groupId: groupId));

  @override
  Future<void> savePhotoAlbum(PhotoAlbum album, {PhotoAlbum? previous}) async {
    final batch = _firestore.batch();
    batch.set(_photoAlbumDoc(album), album.toMap());
    if (previous != null && previous.groupId != album.groupId) {
      batch.delete(_photoAlbumDoc(previous));
    }
    await batch.commit();
  }

  @override
  Future<void> deletePhotoAlbum(PhotoAlbum album) =>
      _photoAlbumDoc(album).delete();

  @override
  Future<void> setPrimaryPhotoAlbum(
    PhotoAlbum album, {
    required List<PhotoAlbum> siblings,
  }) async {
    final now = DateTime.now().toIso8601String();
    final batch = _firestore.batch();
    for (final other in siblings) {
      if (other.id == album.id ||
          !other.isPrimary ||
          other.groupId != album.groupId) {
        continue;
      }
      batch.update(
        _photoAlbumDoc(other),
        {'isPrimary': false, 'updatedAt': now},
      );
    }
    batch.update(
      _photoAlbumDoc(album),
      {'isPrimary': true, 'updatedAt': now},
    );
    await batch.commit();
  }

  /// Moves the albums [tripId] shared back to the trip, in one atomic batch.
  Future<void> _takeBackPhotoAlbums(String groupId, String tripId) async {
    final owned = await _groupPhotoAlbums(groupId)
        .where('ownerTripId', isEqualTo: tripId)
        .get();
    if (owned.docs.isEmpty) return;
    final now = DateTime.now();
    final batch = _firestore.batch();
    for (final album in _photoAlbumsFrom(owned, groupId: groupId)) {
      final own =
          album.copyWith(clearGroup: true, isPrimary: false, updatedAt: now);
      batch.set(_photoAlbumDoc(own), own.toMap());
      batch.delete(_photoAlbumDoc(album));
    }
    await batch.commit();
  }

  @override
  Future<bool> joinTripWithCode(String inviteCode, String userId) async {
    final invite = await _tripInvite(inviteCode);
    if (invite == null) return false;
    final tripId = invite['tripId'] as String;

    // Someone already in the trip keeps their role; using the code again only
    // adds them to the group if they are missing from it.
    var trip = await _readableTrip(tripId);
    if (trip == null || !trip.members.containsKey(userId)) {
      final now = DateTime.now().toIso8601String();
      try {
        // Written without reading the trip first, which only members may do.
        await _tripDoc(tripId).update({
          FieldPath(['members', userId]): invite['defaultInviteRole'],
          FieldPath(['memberIds']): FieldValue.arrayUnion([userId]),
          // Proves to security rules that this user has the code.
          FieldPath(['joinCode']):
              '${inviteCode.trim().toUpperCase()}:$userId',
          FieldPath(['updatedAt']): now,
          FieldPath(['lastModifiedAt']): now,
          FieldPath(['lastModifiedSource']): 'ui',
        });
      } on FirebaseException catch (e) {
        // The trip is gone or the code was replaced a moment ago.
        if (_isRefused(e) || e.code == 'not-found') return false;
        rethrow;
      }
      trip = await getTripById(tripId);
    }

    // A group can only be read by its members, so null means not in it yet.
    final groupId = trip?.groupId ?? '';
    if (groupId.isNotEmpty && await getTripGroup(groupId) == null) {
      try {
        // Only the joining user is added: security rules let them change
        // nothing else.
        await _groupDoc(groupId).update({
          FieldPath(['partyTrips', tripId, 'memberIds']):
              FieldValue.arrayUnion([userId]),
          FieldPath(['memberUserIds']): FieldValue.arrayUnion([userId]),
          FieldPath(['updatedAt']): DateTime.now().toIso8601String(),
        });
      } on FirebaseException catch (e) {
        // The group was deleted or no longer has this trip: the trip is enough.
        if (!_isRefused(e) && e.code != 'not-found') rethrow;
      }
    }
    return true;
  }

  @override
  Future<void> updateDayLocations(
    String tripId,
    DateTime date,
    List<String> locations,
  ) async {
    final trip = await getTripById(tripId);
    if (trip == null) return;

    final newDayLocations = Map<String, List<String>>.from(trip.dayLocations);
    final key = Trip.dateToKey(date);
    if (locations.isEmpty) {
      newDayLocations.remove(key);
    } else {
      newDayLocations[key] = List<String>.from(locations);
    }

    final updated = trip.copyWith(
      dayLocations: newDayLocations,
      updatedAt: DateTime.now(),
    );
    await updateTrip(updated);
  }

  // --- Stays ---

  @override
  Stream<List<Stay>> watchStays(String tripId) {
    return _staysCollection(tripId).snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => _stayFromSnapshot(doc))
          .whereType<Stay>()
          .toList();
    });
  }

  @override
  Future<List<Stay>> getStays(String tripId) async {
    final snapshot = await _staysCollection(tripId).get();
    return snapshot.docs
        .map((doc) => _stayFromSnapshot(doc))
        .whereType<Stay>()
        .toList();
  }

  @override
  Future<void> addStay(Stay stay) async {
    final stamped = stay.copyWith(
      lastModifiedAt: stay.lastModifiedAt ?? DateTime.now(),
      lastModifiedSource: stay.lastModifiedSource ?? 'ui',
    );
    await _stayDoc(stamped.tripId, stamped.id).set(
      _cleanMap(stamped.toMap()),
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> updateStay(Stay stay) async {
    final stamped = stay.copyWith(
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: stay.lastModifiedSource ?? 'ui',
    );
    await _stayDoc(stamped.tripId, stamped.id).set(
      _cleanMap(stamped.toMap()),
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> deleteStay(String tripId, String stayId) async {
    final stayDoc = await _stayDoc(tripId, stayId).get();
    final stay = stayDoc.exists ? _stayFromSnapshot(stayDoc) : null;

    await _stayDoc(tripId, stayId).delete();

    // If stay is backed by a flight, reset flight's isNightStay flag
    String? targetFlightId;
    if (stayId.startsWith('stay_flight_')) {
      targetFlightId = stayId.substring('stay_flight_'.length);
    } else if (stayId.startsWith('flight_stay_')) {
      targetFlightId = stayId.substring('flight_stay_'.length);
    } else if (stay?.overnightFlight != null) {
      targetFlightId = stay!.overnightFlight!.id;
    }

    if (targetFlightId != null) {
      final flightRef = _flightDoc(tripId, targetFlightId);
      final flightDoc = await flightRef.get();
      if (flightDoc.exists) {
        await flightRef.update({'isNightStay': false});
      }
    }

    // Remove linked activities
    final linkedIds = stay?.linkedActivityIds ?? const [];
    final actsByStay = await _activitiesCollection(tripId)
        .where('stayId', isEqualTo: stayId)
        .get();

    final batch = _firestore.batch();
    for (final doc in actsByStay.docs) {
      batch.delete(doc.reference);
    }
    for (final linkedId in linkedIds) {
      batch.delete(_activityDoc(tripId, linkedId));
    }
    await batch.commit();
  }

  // --- Activities ---

  @override
  Stream<List<Activity>> watchActivities(String tripId) {
    return _activitiesCollection(tripId).snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => _activityFromSnapshot(doc))
          .whereType<Activity>()
          .toList();
    });
  }

  @override
  Future<List<Activity>> getActivities(String tripId) async {
    final snapshot = await _activitiesCollection(tripId).get();
    return snapshot.docs
        .map((doc) => _activityFromSnapshot(doc))
        .whereType<Activity>()
        .toList();
  }

  @override
  Future<void> addActivity(Activity activity) async {
    final stamped = activity.copyWith(
      lastModifiedAt: activity.lastModifiedAt ?? DateTime.now(),
      lastModifiedSource: activity.lastModifiedSource ?? 'ui',
    );
    await _activityDoc(stamped.tripId, stamped.id).set(
      _cleanMap(stamped.toMap()),
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> updateActivity(Activity activity) async {
    final stamped = activity.copyWith(
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: activity.lastModifiedSource ?? 'ui',
    );
    final map = _cleanMap(stamped.toMap());
    if (stamped.stayId == null) {
      map['stayId'] = FieldValue.delete();
    }
    if (stamped.flightId == null) {
      map['flightId'] = FieldValue.delete();
    }
    if (stamped.fromStayId == null) {
      map['fromStayId'] = FieldValue.delete();
    }
    if (stamped.toStayId == null) {
      map['toStayId'] = FieldValue.delete();
    }
    await _activityDoc(stamped.tripId, stamped.id).set(
      map,
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> deleteActivity(String tripId, String activityId) async {
    final actDoc = await _activityDoc(tripId, activityId).get();
    final activity = actDoc.exists ? _activityFromSnapshot(actDoc) : null;

    await _activityDoc(tripId, activityId).delete();

    // If activity was linked to a flight, unlink it
    if (activity?.flightId != null) {
      final flightRef = _flightDoc(tripId, activity!.flightId!);
      final flightDoc = await flightRef.get();
      if (flightDoc.exists) {
        await flightRef.update({
          'linkedActivityIds': FieldValue.arrayRemove([activityId]),
        });
      }
    }

    // If activity was linked to a stay, unlink it
    if (activity?.stayId != null) {
      final stayRef = _stayDoc(tripId, activity!.stayId!);
      final stayDoc = await stayRef.get();
      if (stayDoc.exists) {
        await stayRef.update({
          'linkedActivityIds': FieldValue.arrayRemove([activityId]),
        });
      }
    }
  }

  // --- Flights ---

  @override
  Stream<List<Flight>> watchFlights(String tripId) {
    return _flightsCollection(tripId).snapshots().map((snapshot) {
      return snapshot.docs
          .map((doc) => _flightFromSnapshot(doc))
          .whereType<Flight>()
          .toList();
    });
  }

  @override
  Future<List<Flight>> getFlights(String tripId) async {
    final snapshot = await _flightsCollection(tripId).get();
    return snapshot.docs
        .map((doc) => _flightFromSnapshot(doc))
        .whereType<Flight>()
        .toList();
  }

  @override
  Future<void> addFlight(Flight flight) async {
    final stamped = flight.copyWith(
      lastModifiedAt: flight.lastModifiedAt ?? DateTime.now(),
      lastModifiedSource: flight.lastModifiedSource ?? 'ui',
    );
    await _flightDoc(stamped.tripId, stamped.id).set(
      _cleanMap(stamped.toMap()),
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> updateFlight(Flight flight) async {
    final stamped = flight.copyWith(
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: flight.lastModifiedSource ?? 'ui',
    );
    await _flightDoc(stamped.tripId, stamped.id).set(
      _cleanMap(stamped.toMap()),
      SetOptions(merge: true),
    );
  }

  @override
  Future<void> deleteFlight(String tripId, String flightId) async {
    final flightDoc = await _flightDoc(tripId, flightId).get();
    final flight = flightDoc.exists ? _flightFromSnapshot(flightDoc) : null;

    await _flightDoc(tripId, flightId).delete();

    // Remove linked activities
    final linkedIds = flight?.linkedActivityIds ?? const [];
    final actsByFlight = await _activitiesCollection(tripId)
        .where('flightId', isEqualTo: flightId)
        .get();

    final batch = _firestore.batch();
    for (final doc in actsByFlight.docs) {
      batch.delete(doc.reference);
    }
    for (final linkedId in linkedIds) {
      batch.delete(_activityDoc(tripId, linkedId));
    }
    await batch.commit();
  }

  // --- Group Trips ---

  static final Map<String, Object> _clearedGroupFields = {
    for (final field in const [
      'groupId',
      'groupPartyName',
      'groupPartyColor',
      'groupDefaultVisibility',
      'groupMemberUserIds',
    ])
      field: FieldValue.delete(),
  };

  DocumentReference<Map<String, dynamic>> _inviteDoc(TripGroup group) =>
      _groupInvitesCollection.doc(group.inviteCode.trim().toUpperCase());

  void _setInvitePreview(Transaction tx, TripGroup group) {
    tx.set(
      _inviteDoc(group),
      _cleanMap(group.toInvitePreview().toMap()),
      SetOptions(merge: true),
    );
  }

  @override
  Stream<List<TripGroup>> watchGroupsForUser(String userId) {
    if (userId.isEmpty) return Stream.value(const <TripGroup>[]);

    bool hasEmitted = false;
    return _groupsCollection
        .where('memberUserIds', arrayContains: userId)
        .snapshots()
        .map((snap) {
          final groups = <TripGroup>[];
          for (final doc in snap.docs) {
            try {
              final group = _groupFromSnapshot(doc);
              if (group != null) groups.add(group);
            } catch (_) {
              // Skip a single malformed group instead of breaking the list.
            }
          }
          hasEmitted = true;
          return sortGroupTrips(groups);
        })
        // Keep showing the last list on a later error, as watchTripsForUser does.
        .handleError((Object _) {}, test: (_) => hasEmitted);
  }

  @override
  Stream<TripGroup?> watchTripGroup(String groupId) {
    if (groupId.isEmpty) return Stream.value(null);
    return _groupDoc(groupId).snapshots().map(_groupFromSnapshot).transform(
      StreamTransformer.fromHandlers(
        handleError: (error, stackTrace, sink) => _isRefused(error)
            ? sink.add(null)
            : sink.addError(error, stackTrace),
      ),
    );
  }

  bool _isRefused(Object error) =>
      error is FirebaseException && error.code == 'permission-denied';

  @override
  Future<TripGroup?> getTripGroup(String groupId) async {
    if (groupId.isEmpty) return null;
    try {
      return _groupFromSnapshot(await _groupDoc(groupId).get());
    } on FirebaseException catch (e) {
      if (_isRefused(e)) return null;
      rethrow;
    }
  }

  @override
  Future<GroupInvitePreview?> getGroupInviteByCode(String inviteCode) async {
    final clean = inviteCode.trim().toUpperCase();
    if (clean.isEmpty) return null;
    final doc = await _groupInvitesCollection.doc(clean).get();
    if (!doc.exists) return null;
    return _invitePreviewFromSnapshot(doc);
  }

  @override
  Future<TripGroup> resetGroupInviteCode(
    TripGroup group,
    String newCode,
  ) async {
    final code = newCode.trim().toUpperCase();
    final now = DateTime.now();
    return _firestore.runTransaction((tx) async {
      final latest = _groupFromSnapshot(await tx.get(_groupDoc(group.id)));
      ensureGroupIsActive(latest);
      final updated = latest!.copyWith(inviteCode: code, updatedAt: now);
      final old = await tx.get(_inviteDoc(latest));
      tx.update(_groupDoc(group.id), {
        'inviteCode': code,
        'updatedAt': now.toIso8601String(),
      });
      if (old.data()?['groupId'] == group.id) tx.delete(old.reference);
      tx.set(_inviteDoc(updated), _cleanMap(updated.toInvitePreview().toMap()));
      return updated;
    });
  }

  @override
  Future<TripGroup> createTripGroup({
    required TripGroup group,
    Trip? initialPartyTrip,
    String? partyDisplayName,
    String? partyColorHex,
    GroupVisibilityDefault defaultVisibility = GroupVisibilityDefault.shared,
  }) async {
    ensureValidGroupDates(group.startDate, group.endDate);
    final now = DateTime.now();
    final emptyGroup = group
        .copyWith(
          inviteCode: group.inviteCode.trim().toUpperCase(),
          ownerUserId: group.effectiveOwnerUserId,
          updatedAt: now,
        )
        .withParties(const {});
    final link = initialPartyTrip == null
        ? null
        : TripGroupLink.build(
            group: emptyGroup,
            trip: initialPartyTrip,
            partyDisplayName: partyDisplayName,
            partyColorHex: partyColorHex,
            defaultVisibility: defaultVisibility,
            now: now,
            fallbackPartyName: 'Host',
          );
    final created = link?.group ?? emptyGroup;

    final batch = _firestore.batch();
    batch.set(_groupDoc(created.id), _cleanMap(created.toMap()));
    batch.set(
      _inviteDoc(created),
      _cleanMap(created.toInvitePreview().toMap()),
    );
    if (link != null) {
      batch.set(
        _tripDoc(link.trip.id),
        _tripToFirestore(link.trip),
        SetOptions(merge: true),
      );
    }
    await batch.commit();
    return created;
  }

  @override
  Future<TripGroup?> joinTripGroup({
    required String inviteCode,
    required Trip partyTrip,
    required String partyDisplayName,
    required String partyColorHex,
    GroupVisibilityDefault defaultVisibility = GroupVisibilityDefault.shared,
  }) async {
    final clean = inviteCode.trim().toUpperCase();
    if (clean.isEmpty) return null;

    final now = DateTime.now();
    final inviteDoc = _groupInvitesCollection.doc(clean);
    // Only members can read a group, so this works from its invite. Security
    // rules let a newcomer in because the same commit updates that invite: its
    // id is the code, which proves they have it.
    final groupId = await _firestore.runTransaction<String?>((tx) async {
      final preview = _invitePreviewFromSnapshot(await tx.get(inviteDoc));
      if (preview == null) return null;
      final savedTrip = _tripFromSnapshot(await tx.get(_tripDoc(partyTrip.id)));
      final link = TripGroupLink.fromInvite(
        invite: preview,
        trip: savedTrip ?? partyTrip,
        partyDisplayName: partyDisplayName,
        partyColorHex: partyColorHex,
        defaultVisibility: defaultVisibility,
        now: now,
      );
      tx.update(_groupDoc(preview.groupId), {
        FieldPath(['partyTrips', partyTrip.id]): link.party.toMap(),
        'memberUserIds': FieldValue.arrayUnion(link.party.memberIds),
        'updatedAt': now.toIso8601String(),
      });
      tx.update(inviteDoc, {
        // Always a change, even if someone else joins in the same millisecond:
        // otherwise security rules refuse it instead of retrying.
        'partyCount': FieldValue.increment(1),
        if (preview.partyCount == 0) 'hostPartyName': link.party.displayName,
        'updatedAt': now.toIso8601String(),
      });
      tx.set(
        _tripDoc(partyTrip.id),
        _tripToFirestore(link.trip),
        SetOptions(merge: true),
      );
      return preview.groupId;
    });
    return groupId == null ? null : getTripGroup(groupId);
  }

  @override
  Future<TripGroup> linkTripToGroup({
    required String groupId,
    required Trip trip,
    required String partyDisplayName,
    required String partyColorHex,
    GroupVisibilityDefault defaultVisibility = GroupVisibilityDefault.shared,
  }) {
    final now = DateTime.now();
    return _firestore.runTransaction((tx) async {
      final group = _groupFromSnapshot(await tx.get(_groupDoc(groupId)));
      ensureGroupIsActive(group);
      final savedTrip = _tripFromSnapshot(await tx.get(_tripDoc(trip.id)));
      final link = TripGroupLink.build(
        group: group!,
        trip: savedTrip ?? trip,
        partyDisplayName: partyDisplayName,
        partyColorHex: partyColorHex,
        defaultVisibility: defaultVisibility,
        now: now,
      );

      tx.update(_groupDoc(groupId), {
        FieldPath(['partyTrips', trip.id]): link.party.toMap(),
        // Not the whole list: if someone else joins at the same moment, that
        // would drop them, and security rules refuse it instead of retrying.
        'memberUserIds': FieldValue.arrayUnion(link.party.memberIds),
        'updatedAt': now.toIso8601String(),
      });
      _setInvitePreview(tx, link.group);
      tx.set(
        _tripDoc(trip.id),
        _tripToFirestore(link.trip),
        SetOptions(merge: true),
      );
      return link.group;
    });
  }

  @override
  Future<void> updateTripGroupDetails(
    String groupId, {
    required String title,
    required String destination,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    ensureValidGroupDates(startDate, endDate);
    final now = DateTime.now();
    await _firestore.runTransaction((tx) async {
      final group = _groupFromSnapshot(await tx.get(_groupDoc(groupId)));
      ensureGroupIsActive(group);
      final updated = group!.copyWith(
        title: title.trim(),
        destination: destination.trim(),
        startDate: startDate,
        endDate: endDate,
        updatedAt: now,
      );
      tx.update(_groupDoc(groupId), {
        'title': updated.title,
        'destination': updated.destination,
        'startDate': startDate.toIso8601String(),
        'endDate': endDate.toIso8601String(),
        'updatedAt': now.toIso8601String(),
      });
      _setInvitePreview(tx, updated);
    });
  }

  @override
  Future<void> transferGroupOwnership(
    String groupId,
    String newOwnerUserId,
  ) async {
    await _firestore.runTransaction((tx) async {
      final group = _groupFromSnapshot(await tx.get(_groupDoc(groupId)));
      ensureGroupIsActive(group);
      ensureCanTransferGroup(group!, newOwnerUserId);
      tx.update(_groupDoc(groupId), {
        'ownerUserId': newOwnerUserId,
        'memberUserIds': TripGroup.computeMemberUserIds(
          ownerUserId: newOwnerUserId,
          parties: group.partyTrips.values,
        ),
        'updatedAt': DateTime.now().toIso8601String(),
      });
    });
  }

  /// Drops the party entry and the trip's group fields together.
  Future<void> _unlinkParty(String groupId, String tripId) async {
    await _firestore.runTransaction((tx) async {
      final group = _groupFromSnapshot(await tx.get(_groupDoc(groupId)));
      final trip = _tripFromSnapshot(await tx.get(_tripDoc(tripId)));
      final now = DateTime.now();
      if (group != null && group.partyTrips.containsKey(tripId)) {
        final updatedGroup = group
            .withParties({...group.partyTrips}..remove(tripId))
            .copyWith(updatedAt: now);
        final leaving = group.memberUserIds
            .where((id) => !updatedGroup.memberUserIds.contains(id))
            .toList();
        tx.update(_groupDoc(groupId), {
          FieldPath(['partyTrips', tripId]): FieldValue.delete(),
          // Not the whole list, as in linkTripToGroup.
          if (leaving.isNotEmpty)
            'memberUserIds': FieldValue.arrayRemove(leaving),
          'updatedAt': now.toIso8601String(),
        });
        if (!group.isDissolved) _setInvitePreview(tx, updatedGroup);
      }
      if (trip != null && trip.groupId == groupId) {
        tx.update(_tripDoc(tripId), {
          ..._clearedGroupFields,
          'updatedAt': now.toIso8601String(),
        });
      }
    });
  }

  @override
  Future<void> deleteOrDissolveTripGroup(String groupId) async {
    final group = await getTripGroup(groupId);
    if (group == null) return;

    if (!group.isDissolved) {
      final invite = await _inviteDoc(group).get();
      final itemSnaps = await Future.wait([
        for (final type in GroupItemType.values)
          _groupSubcollection(groupId, type).limit(1).get(),
      ]);
      final hasItems = itemSnaps.any((snap) => snap.docs.isNotEmpty);
      final albums = await _groupPhotoAlbums(groupId).get();

      final deleted = await _firestore.runTransaction((tx) async {
        // Re-read so a party that joined meanwhile is dissolved, not orphaned.
        final latest = _groupFromSnapshot(await tx.get(_groupDoc(groupId)));
        if (latest == null) return true;
        if (invite.exists) tx.delete(invite.reference);
        if (latest.partyTrips.isEmpty && !hasItems) {
          // No party is left to own these.
          for (final album in albums.docs) {
            tx.delete(album.reference);
          }
          tx.delete(_groupDoc(groupId));
          return true;
        }
        tx.update(_groupDoc(groupId), {
          'status': TripGroupStatus.dissolved.toJson(),
          'updatedAt': DateTime.now().toIso8601String(),
        });
        return false;
      });
      if (deleted) return;
    }

    final dissolved = await getTripGroup(groupId);
    if (dissolved == null) return;
    final ownerId = dissolved.effectiveOwnerUserId;
    for (final tripId in dissolved.partyTrips.keys) {
      final Trip? trip;
      try {
        trip = await getTripById(tripId);
      } on FirebaseException catch (e) {
        // Another party's trip. They clean up when they open the app.
        if (_isRefused(e)) continue;
        rethrow;
      }
      if (trip == null) {
        // That party deleted its trip, so nobody else can ever clean it up.
        await _unlinkParty(groupId, tripId);
      } else if (trip.getRole(ownerId)?.canEdit ?? false) {
        await cleanupDissolvedGroupForTrip(groupId: groupId, tripId: tripId);
      }
    }

    // What is left belongs to parties whose trips were deleted.
    final albums = await _groupPhotoAlbums(groupId).get();
    await _firestore.runTransaction((tx) async {
      final latest = _groupFromSnapshot(await tx.get(_groupDoc(groupId)));
      if (latest != null && latest.partyTrips.isEmpty) {
        for (final album in albums.docs) {
          tx.delete(album.reference);
        }
        tx.delete(_groupDoc(groupId));
      }
    });
  }

  @override
  Future<bool> cleanupDissolvedGroupForTrip({
    required String groupId,
    required String tripId,
  }) async {
    final TripGroup? group;
    try {
      group = _groupFromSnapshot(await _groupDoc(groupId).get());
    } on FirebaseException catch (e) {
      if (!_isRefused(e)) rethrow;
      // The group still exists, but this user is not in it: either this trip
      // was already cleaned up, or there is nothing they may do.
      final trip = await getTripById(tripId);
      return trip != null && trip.groupId != groupId;
    }
    if (group != null && !group.isDissolved) return false;
    // The party entry goes last, so without it the items are already done, and
    // a party that left can no longer read them.
    if (group != null && group.partyTrips.containsKey(tripId)) {
      await _restoreOwnedGroupItems(group, tripId);
      await _takeBackPhotoAlbums(groupId, tripId);
      await _deleteOwnPartyDetails(groupId, tripId);
    }
    await _unlinkParty(groupId, tripId);
    return true;
  }

  /// Moves each Group Item [tripId] owns into its personal collection. Each
  /// move is one atomic batch that keeps the item's id, so a rerun after a
  /// failure picks up what is left and never duplicates an item.
  Future<void> _restoreOwnedGroupItems(TripGroup group, String tripId) async {
    Future<List<DocumentSnapshot<Map<String, dynamic>>>> owned(
      GroupItemType type,
    ) async {
      final snap = await _groupSubcollection(group.id, type)
          .where('ownerTripId', isEqualTo: tripId)
          .get();
      return snap.docs;
    }

    Future<void> restore(
      GroupItemType type,
      DocumentReference<Map<String, dynamic>> personalDoc,
      Map<String, dynamic> personalData, {
      required List<String>? participants,
      required List<String> excluded,
    }) async {
      final itemId = personalDoc.id;
      await _deletePartyOverlays(group.id, type, itemId, {
        tripId,
        ...group.partyTrips.keys,
        ...?participants,
        ...excluded,
      });
      final batch = _firestore.batch();
      batch.set(personalDoc, _cleanMap(personalData));
      batch.delete(_groupSubcollection(group.id, type).doc(itemId));
      await batch.commit();
    }

    final now = DateTime.now();
    for (final doc in await owned(GroupItemType.activity)) {
      final item = _activityFromSnapshot(doc);
      if (item == null) continue;
      await restore(
        GroupItemType.activity,
        _activityDoc(tripId, doc.id),
        item
            .copyWith(
              tripId: tripId,
              isVisibleToGroup: true,
              clearGroupItemFields: true,
              lastModifiedAt: now,
              lastModifiedSource: 'ui',
            )
            .toMap(),
        participants: item.participantTripIds,
        excluded: item.excludedTripIds,
      );
    }
    for (final doc in await owned(GroupItemType.stay)) {
      final item = _stayFromSnapshot(doc);
      if (item == null) continue;
      await restore(
        GroupItemType.stay,
        _stayDoc(tripId, doc.id),
        item
            .copyWith(
              tripId: tripId,
              isVisibleToGroup: true,
              clearGroupItemFields: true,
              lastModifiedAt: now,
              lastModifiedSource: 'ui',
            )
            .toMap(),
        participants: item.participantTripIds,
        excluded: item.excludedTripIds,
      );
    }
    for (final doc in await owned(GroupItemType.flight)) {
      final item = _flightFromSnapshot(doc);
      if (item == null) continue;
      await restore(
        GroupItemType.flight,
        _flightDoc(tripId, doc.id),
        item
            .copyWith(
              tripId: tripId,
              isVisibleToGroup: true,
              clearGroupItemFields: true,
              lastModifiedAt: now,
              lastModifiedSource: 'ui',
            )
            .toMap(),
        participants: item.participantTripIds,
        excluded: item.excludedTripIds,
      );
    }
  }

  /// Removes this party's overlays from items other parties still own. Once the
  /// party leaves the group, the item owner no longer knows to delete them.
  Future<void> _deleteOwnPartyDetails(String groupId, String tripId) async {
    for (final type in GroupItemType.values) {
      final items = await _groupSubcollection(groupId, type).get();
      await Future.wait([
        for (final item in items.docs)
          _partyDetailsCollection(groupId, type, item.id).doc(tripId).delete(),
      ]);
    }
  }

  @override
  Future<void> updatePartyGroupSettings({
    required String groupId,
    required String tripId,
    String? displayName,
    String? colorHex,
    GroupVisibilityDefault? defaultVisibility,
  }) async {
    final group = await getTripGroup(groupId);
    if (group == null || group.isDissolved) return;
    final party = group.partyTrips[tripId];
    if (party == null) return;

    final now = DateTime.now();
    final updatedParty = party.copyWith(
      displayName: displayName ?? party.displayName,
      colorHex: colorHex ?? party.colorHex,
      defaultVisibility: defaultVisibility ?? party.defaultVisibility,
    );
    final updatedParties = Map<String, GroupPartySummary>.from(group.partyTrips)
      ..[tripId] = updatedParty;
    final updatedGroup = group.copyWith(
      partyTrips: updatedParties,
      updatedAt: now,
    );

    final batch = _firestore.batch();
    batch.set(
      _groupDoc(groupId),
      _cleanMap(updatedGroup.toMap()),
      SetOptions(merge: true),
    );
    batch.set(
      _groupInvitesCollection.doc(updatedGroup.inviteCode.toUpperCase()),
      _cleanMap(updatedGroup.toInvitePreview().toMap()),
      SetOptions(merge: true),
    );
    batch.update(_tripDoc(tripId), {
      'groupPartyName': updatedParty.displayName,
      'groupPartyColor': updatedParty.colorHex,
      'groupDefaultVisibility': updatedParty.defaultVisibility.toJson(),
      'updatedAt': now.toIso8601String(),
    });
    await batch.commit();
  }

  @override
  Future<List<OwnedGroupItemRef>> getOwnedGroupItems(
    String groupId,
    String partyTripId,
  ) async {
    final results = await Future.wait([
      _groupSubcollection(groupId, GroupItemType.activity)
          .where('ownerTripId', isEqualTo: partyTripId)
          .get(),
      _groupSubcollection(groupId, GroupItemType.stay)
          .where('ownerTripId', isEqualTo: partyTripId)
          .get(),
      _groupSubcollection(groupId, GroupItemType.flight)
          .where('ownerTripId', isEqualTo: partyTripId)
          .get(),
    ]);

    final refs = <OwnedGroupItemRef>[];
    for (final doc in results[0].docs) {
      final a = _activityFromSnapshot(doc);
      if (a != null) {
        refs.add(OwnedGroupItemRef(
          itemType: GroupItemType.activity,
          itemId: a.id,
          title: a.title,
        ));
      }
    }
    for (final doc in results[1].docs) {
      final s = _stayFromSnapshot(doc);
      if (s != null) {
        refs.add(OwnedGroupItemRef(
          itemType: GroupItemType.stay,
          itemId: s.id,
          title: s.name,
        ));
      }
    }
    for (final doc in results[2].docs) {
      final f = _flightFromSnapshot(doc);
      if (f != null) {
        refs.add(OwnedGroupItemRef(
          itemType: GroupItemType.flight,
          itemId: f.id,
          title: '${f.airline} ${f.flightNumber}'.trim(),
        ));
      }
    }
    return refs;
  }

  @override
  Future<void> leaveTripGroup({
    required String groupId,
    required String tripId,
  }) async {
    final group = await getTripGroup(groupId);
    if (group == null || group.isDissolved) {
      await cleanupDissolvedGroupForTrip(groupId: groupId, tripId: tripId);
      return;
    }
    final owned = await getOwnedGroupItems(groupId, tripId);
    if (owned.isNotEmpty) {
      throw StateError(
        'Cannot leave group while owning ${owned.length} Group Item(s). Transfer or downgrade them first.',
      );
    }
    await _takeBackPhotoAlbums(groupId, tripId);
    await _unlinkParty(groupId, tripId);
  }

  @override
  Stream<List<Activity>> watchPeerVisibleActivities(String tripId) {
    return _activitiesCollection(tripId)
        .where('isVisibleToGroup', isEqualTo: true)
        .snapshots()
        .map((snap) => snap.docs.map(_activityFromSnapshot).whereType<Activity>().toList());
  }

  @override
  Stream<List<Stay>> watchPeerVisibleStays(String tripId) {
    return _staysCollection(tripId)
        .where('isVisibleToGroup', isEqualTo: true)
        .snapshots()
        .map((snap) => snap.docs.map(_stayFromSnapshot).whereType<Stay>().toList());
  }

  @override
  Stream<List<Flight>> watchPeerVisibleFlights(String tripId) {
    return _flightsCollection(tripId)
        .where('isVisibleToGroup', isEqualTo: true)
        .snapshots()
        .map((snap) => snap.docs.map(_flightFromSnapshot).whereType<Flight>().toList());
  }

  @override
  Future<List<Activity>> getPeerVisibleActivities(String tripId) async {
    final snap = await _activitiesCollection(tripId)
        .where('isVisibleToGroup', isEqualTo: true)
        .get();
    return snap.docs.map(_activityFromSnapshot).whereType<Activity>().toList();
  }

  @override
  Future<List<Stay>> getPeerVisibleStays(String tripId) async {
    final snap = await _staysCollection(tripId)
        .where('isVisibleToGroup', isEqualTo: true)
        .get();
    return snap.docs.map(_stayFromSnapshot).whereType<Stay>().toList();
  }

  @override
  Future<List<Flight>> getPeerVisibleFlights(String tripId) async {
    final snap = await _flightsCollection(tripId)
        .where('isVisibleToGroup', isEqualTo: true)
        .get();
    return snap.docs.map(_flightFromSnapshot).whereType<Flight>().toList();
  }

  @override
  Stream<List<Activity>> watchGroupActivities(String groupId) {
    return _groupSubcollection(groupId, GroupItemType.activity)
        .snapshots()
        .map((snap) => snap.docs.map(_activityFromSnapshot).whereType<Activity>().toList());
  }

  @override
  Future<List<Activity>> getGroupActivities(String groupId) async {
    final snap = await _groupSubcollection(groupId, GroupItemType.activity).get();
    return snap.docs.map(_activityFromSnapshot).whereType<Activity>().toList();
  }

  @override
  Stream<List<Stay>> watchGroupStays(String groupId) {
    return _groupSubcollection(groupId, GroupItemType.stay)
        .snapshots()
        .map((snap) => snap.docs.map(_stayFromSnapshot).whereType<Stay>().toList());
  }

  @override
  Future<List<Stay>> getGroupStays(String groupId) async {
    final snap = await _groupSubcollection(groupId, GroupItemType.stay).get();
    return snap.docs.map(_stayFromSnapshot).whereType<Stay>().toList();
  }

  @override
  Stream<List<Flight>> watchGroupFlights(String groupId) {
    return _groupSubcollection(groupId, GroupItemType.flight)
        .snapshots()
        .map((snap) => snap.docs.map(_flightFromSnapshot).whereType<Flight>().toList());
  }

  @override
  Future<List<Flight>> getGroupFlights(String groupId) async {
    final snap = await _groupSubcollection(groupId, GroupItemType.flight).get();
    return snap.docs.map(_flightFromSnapshot).whereType<Flight>().toList();
  }

  @override
  Future<Activity> upgradeActivityToGroup({
    required String groupId,
    required Activity activity,
    required String ownerPartyName,
    List<String>? participantTripIds,
  }) async {
    final now = DateTime.now();
    final promoted = activity.copyWith(
      isVisibleToGroup: true,
      groupId: groupId,
      ownerTripId: activity.tripId,
      ownerPartyName: ownerPartyName,
      participantTripIds: participantTripIds,
      excludedTripIds: const [],
      promotedAt: now,
      lastModifiedAt: now,
      lastModifiedSource: 'ui',
    );
    final batch = _firestore.batch();
    batch.set(
      _groupSubcollection(groupId, GroupItemType.activity).doc(promoted.id),
      _cleanMap(promoted.toMap()),
    );
    batch.delete(_activityDoc(activity.tripId, activity.id));
    await batch.commit();
    return promoted;
  }

  @override
  Future<Stay> upgradeStayToGroup({
    required String groupId,
    required Stay stay,
    required String ownerPartyName,
    List<String>? participantTripIds,
  }) async {
    final now = DateTime.now();
    final promoted = stay.copyWith(
      isVisibleToGroup: true,
      groupId: groupId,
      ownerTripId: stay.tripId,
      ownerPartyName: ownerPartyName,
      participantTripIds: participantTripIds,
      excludedTripIds: const [],
      promotedAt: now,
      lastModifiedAt: now,
      lastModifiedSource: 'ui',
    );
    final batch = _firestore.batch();
    batch.set(
      _groupSubcollection(groupId, GroupItemType.stay).doc(promoted.id),
      _cleanMap(promoted.toMap()),
    );
    batch.delete(_stayDoc(stay.tripId, stay.id));
    await batch.commit();
    return promoted;
  }

  @override
  Future<Flight> upgradeFlightToGroup({
    required String groupId,
    required Flight flight,
    required String ownerPartyName,
    List<String>? participantTripIds,
  }) async {
    final now = DateTime.now();
    final promoted = flight.copyWith(
      isVisibleToGroup: true,
      groupId: groupId,
      ownerTripId: flight.tripId,
      ownerPartyName: ownerPartyName,
      participantTripIds: participantTripIds,
      excludedTripIds: const [],
      promotedAt: now,
      lastModifiedAt: now,
      lastModifiedSource: 'ui',
    );
    final batch = _firestore.batch();
    batch.set(
      _groupSubcollection(groupId, GroupItemType.flight).doc(promoted.id),
      _cleanMap(promoted.toMap()),
    );
    batch.delete(_flightDoc(flight.tripId, flight.id));
    await batch.commit();
    return promoted;
  }

  Future<void> _deleteGroupItem(
    String groupId,
    GroupItemType type,
    String itemId,
  ) async {
    final itemRef = _groupSubcollection(groupId, type).doc(itemId);
    final group = await getTripGroup(groupId);
    final item = (await itemRef.get()).data();
    await _deletePartyOverlays(groupId, type, itemId, {
      ...?group?.partyTrips.keys,
      for (final field in ['participantTripIds', 'excludedTripIds'])
        ...?(item?[field] as List<dynamic>?)?.cast<String>(),
    });
    await itemRef.delete();
  }

  /// Other parties' private overlays cannot be listed, so this deletes by path.
  /// Single writes: one batch of them could exceed the number of documents
  /// security rules may read per batch.
  Future<void> _deletePartyOverlays(
    String groupId,
    GroupItemType type,
    String itemId,
    Set<String> partyTripIds,
  ) async {
    await Future.wait([
      for (final id in partyTripIds)
        _partyDetailsCollection(groupId, type, itemId).doc(id).delete(),
    ]);
  }

  @override
  Future<void> updateGroupActivity(Activity activity) async {
    final groupId = activity.groupId;
    if (groupId == null) return;
    final stamped = activity.copyWith(
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: activity.lastModifiedSource ?? 'ui',
    );
    await _groupSubcollection(groupId, GroupItemType.activity)
        .doc(stamped.id)
        .set(_cleanMap(stamped.toMap()), SetOptions(merge: true));
  }

  @override
  Future<void> deleteGroupActivity(String groupId, String activityId) =>
      _deleteGroupItem(groupId, GroupItemType.activity, activityId);

  @override
  Future<void> updateGroupStay(Stay stay) async {
    final groupId = stay.groupId;
    if (groupId == null) return;
    final stamped = stay.copyWith(
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: stay.lastModifiedSource ?? 'ui',
    );
    await _groupSubcollection(groupId, GroupItemType.stay)
        .doc(stamped.id)
        .set(_cleanMap(stamped.toMap()), SetOptions(merge: true));
  }

  @override
  Future<void> deleteGroupStay(String groupId, String stayId) =>
      _deleteGroupItem(groupId, GroupItemType.stay, stayId);

  @override
  Future<void> updateGroupFlight(Flight flight) async {
    final groupId = flight.groupId;
    if (groupId == null) return;
    final stamped = flight.copyWith(
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: flight.lastModifiedSource ?? 'ui',
    );
    await _groupSubcollection(groupId, GroupItemType.flight)
        .doc(stamped.id)
        .set(_cleanMap(stamped.toMap()), SetOptions(merge: true));
  }

  @override
  Future<void> deleteGroupFlight(String groupId, String flightId) =>
      _deleteGroupItem(groupId, GroupItemType.flight, flightId);

  @override
  Future<Activity> downgradeGroupActivity({
    required String groupId,
    required Activity groupActivity,
    required String targetTripId,
  }) async {
    final demoted = groupActivity.copyWith(
      tripId: targetTripId,
      isVisibleToGroup: true,
      clearGroupItemFields: true,
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'ui',
    );
    final batch = _firestore.batch();
    batch.set(_activityDoc(targetTripId, demoted.id), _cleanMap(demoted.toMap()));
    batch.delete(
      _groupSubcollection(groupId, GroupItemType.activity).doc(groupActivity.id),
    );
    await batch.commit();
    return demoted;
  }

  @override
  Future<Stay> downgradeGroupStay({
    required String groupId,
    required Stay groupStay,
    required String targetTripId,
  }) async {
    final demoted = groupStay.copyWith(
      tripId: targetTripId,
      isVisibleToGroup: true,
      clearGroupItemFields: true,
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'ui',
    );
    final batch = _firestore.batch();
    batch.set(_stayDoc(targetTripId, demoted.id), _cleanMap(demoted.toMap()));
    batch.delete(
      _groupSubcollection(groupId, GroupItemType.stay).doc(groupStay.id),
    );
    await batch.commit();
    return demoted;
  }

  @override
  Future<Flight> downgradeGroupFlight({
    required String groupId,
    required Flight groupFlight,
    required String targetTripId,
  }) async {
    final demoted = groupFlight.copyWith(
      tripId: targetTripId,
      isVisibleToGroup: true,
      clearGroupItemFields: true,
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'ui',
    );
    final batch = _firestore.batch();
    batch.set(_flightDoc(targetTripId, demoted.id), _cleanMap(demoted.toMap()));
    batch.delete(
      _groupSubcollection(groupId, GroupItemType.flight).doc(groupFlight.id),
    );
    await batch.commit();
    return demoted;
  }

  @override
  Future<void> transferGroupItemOwnership({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String newOwnerTripId,
    required String newOwnerPartyName,
  }) async {
    await _groupSubcollection(groupId, itemType).doc(itemId).update({
      'tripId': newOwnerTripId,
      'ownerTripId': newOwnerTripId,
      'ownerPartyName': newOwnerPartyName,
      'lastModifiedAt': DateTime.now().toIso8601String(),
      'lastModifiedSource': 'ui',
    });
  }

  @override
  Future<void> setGroupItemParticipation({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String partyTripId,
    required bool isParticipating,
  }) async {
    await _groupSubcollection(groupId, itemType).doc(itemId).update({
      'excludedTripIds': isParticipating
          ? FieldValue.arrayRemove([partyTripId])
          : FieldValue.arrayUnion([partyTripId]),
      'lastModifiedAt': DateTime.now().toIso8601String(),
      'lastModifiedSource': 'ui',
    });
  }

  @override
  Stream<GroupPartyDetails?> watchMyGroupPartyDetails({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String partyTripId,
  }) {
    return _partyDetailsCollection(groupId, itemType, itemId)
        .doc(partyTripId)
        .snapshots()
        .map(_partyDetailsFromSnapshot);
  }

  @override
  Stream<List<GroupPartyDetails>> watchSharedGroupPartyDetails({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
  }) {
    return _partyDetailsCollection(groupId, itemType, itemId)
        .where('isSharedWithGroup', isEqualTo: true)
        .snapshots()
        .map((snap) =>
            snap.docs.map(_partyDetailsFromSnapshot).whereType<GroupPartyDetails>().toList());
  }

  @override
  Future<List<GroupPartyDetails>> getAccessibleGroupPartyDetails({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String myPartyTripId,
  }) async {
    final results = await Future.wait([
      _partyDetailsCollection(groupId, itemType, itemId).doc(myPartyTripId).get(),
      _partyDetailsCollection(groupId, itemType, itemId)
          .where('isSharedWithGroup', isEqualTo: true)
          .get(),
    ]);
    final map = <String, GroupPartyDetails>{};
    final mine = _partyDetailsFromSnapshot(
      results[0] as DocumentSnapshot<Map<String, dynamic>>,
    );
    if (mine != null) map[mine.partyTripId] = mine;
    final sharedSnap = results[1] as QuerySnapshot<Map<String, dynamic>>;
    for (final doc in sharedSnap.docs) {
      final d = _partyDetailsFromSnapshot(doc);
      if (d != null) map[d.partyTripId] = d;
    }
    return map.values.toList();
  }

  @override
  Future<void> saveGroupPartyDetails(GroupPartyDetails details) async {
    final stamped = details.copyWith(updatedAt: DateTime.now());
    await _partyDetailsCollection(
      stamped.groupId,
      stamped.itemType,
      stamped.itemId,
    ).doc(stamped.partyTripId).set(_cleanMap(stamped.toMap()));
  }

  @override
  Future<void> deleteGroupPartyDetails({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String partyTripId,
  }) async {
    await _partyDetailsCollection(groupId, itemType, itemId)
        .doc(partyTripId)
        .delete();
  }
}
