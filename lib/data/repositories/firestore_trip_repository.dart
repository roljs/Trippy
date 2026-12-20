import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/models.dart';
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

  @override
  Future<Trip?> getTripByInviteCode(String inviteCode) async {
    final cleanCode = inviteCode.trim().toUpperCase();
    if (cleanCode.isEmpty) return null;

    final query = await _tripsCollection
        .where('inviteCode', isEqualTo: cleanCode)
        .limit(1)
        .get();

    if (query.docs.isNotEmpty) {
      return _tripFromSnapshot(query.docs.first);
    }

    final fallbackQuery = await _tripsCollection
        .where('inviteCode', isEqualTo: inviteCode.trim())
        .limit(1)
        .get();

    if (fallbackQuery.docs.isNotEmpty) {
      return _tripFromSnapshot(fallbackQuery.docs.first);
    }

    return null;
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
    final data = _tripToFirestore(stamped);
    await _tripDoc(trip.id).set(data, SetOptions(merge: true));
    if (stamped.isInGroup) {
      await _syncTripMembersToGroup(stamped);
    }
  }

  Future<void> _syncTripMembersToGroup(Trip trip) async {
    final groupId = trip.groupId;
    if (groupId == null) return;
    final group = await getTripGroup(groupId);
    if (group == null) return;
    final existingParty = group.partyTrips[trip.id];
    if (existingParty == null) return;
    final newMembers = <String>{trip.ownerId, ...trip.members.keys}.toList();
    final updatedParty = existingParty.copyWith(memberIds: newMembers);
    final updatedParties = Map<String, GroupPartySummary>.from(group.partyTrips)
      ..[trip.id] = updatedParty;
    final allMemberIds = <String>{group.createdByUserId};
    for (final p in updatedParties.values) {
      allMemberIds.addAll(p.memberIds);
    }
    final updatedGroup = group.copyWith(
      partyTrips: updatedParties,
      memberUserIds: allMemberIds.toList(),
      updatedAt: DateTime.now(),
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
    await batch.commit();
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
    await _tripDoc(tripId).delete();
  }

  @override
  Future<bool> joinTripWithCode(String inviteCode, String userId) async {
    final trip = await getTripByInviteCode(inviteCode);
    if (trip == null) return false;

    final updatedMembers = Map<String, MemberRole>.from(trip.members);
    updatedMembers[userId] = trip.defaultInviteRole;

    final updatedTrip = trip.copyWith(
      members: updatedMembers,
      updatedAt: DateTime.now(),
    );
    await updateTrip(updatedTrip);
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

  @override
  Stream<TripGroup?> watchTripGroup(String groupId) {
    if (groupId.isEmpty) return Stream.value(null);
    return _groupDoc(groupId).snapshots().map(_groupFromSnapshot);
  }

  @override
  Future<TripGroup?> getTripGroup(String groupId) async {
    if (groupId.isEmpty) return null;
    final doc = await _groupDoc(groupId).get();
    if (!doc.exists) return null;
    return _groupFromSnapshot(doc);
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
  Future<TripGroup> createTripGroup({
    required TripGroup group,
    required Trip initialPartyTrip,
    required String partyDisplayName,
    required String partyColorHex,
    GroupVisibilityDefault defaultVisibility = GroupVisibilityDefault.shared,
  }) async {
    final now = DateTime.now();
    final partyMembers = <String>{
      initialPartyTrip.ownerId,
      ...initialPartyTrip.members.keys,
    }.toList();
    final summary = GroupPartySummary(
      tripId: initialPartyTrip.id,
      displayName: partyDisplayName.trim().isEmpty ? 'Host' : partyDisplayName.trim(),
      colorHex: partyColorHex,
      memberIds: partyMembers,
      defaultVisibility: defaultVisibility,
      joinedAt: now,
    );
    final cleanCode = group.inviteCode.trim().toUpperCase();
    final updatedGroup = group.copyWith(
      inviteCode: cleanCode,
      memberUserIds: <String>{group.createdByUserId, ...partyMembers}.toList(),
      partyTrips: {initialPartyTrip.id: summary},
      updatedAt: now,
    );
    final linkedTrip = initialPartyTrip.copyWith(
      groupId: updatedGroup.id,
      groupPartyName: summary.displayName,
      groupPartyColor: summary.colorHex,
      groupDefaultVisibility: defaultVisibility,
      groupMemberUserIds: updatedGroup.memberUserIds,
      updatedAt: now,
      lastModifiedAt: now,
      lastModifiedSource: 'ui',
    );

    final batch = _firestore.batch();
    batch.set(_groupDoc(updatedGroup.id), _cleanMap(updatedGroup.toMap()));
    batch.set(
      _groupInvitesCollection.doc(cleanCode),
      _cleanMap(updatedGroup.toInvitePreview().toMap()),
    );
    batch.set(
      _tripDoc(linkedTrip.id),
      _tripToFirestore(linkedTrip),
      SetOptions(merge: true),
    );
    await batch.commit();
    return updatedGroup;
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

    TripGroup? existing;
    final preview = await getGroupInviteByCode(clean);
    if (preview != null) {
      existing = await getTripGroup(preview.groupId);
    }
    if (existing == null) {
      final q = await _groupsCollection
          .where('inviteCode', isEqualTo: clean)
          .limit(1)
          .get();
      if (q.docs.isNotEmpty) {
        existing = _groupFromSnapshot(q.docs.first);
      }
    }
    if (existing == null) return null;

    final now = DateTime.now();
    final partyMembers = <String>{
      partyTrip.ownerId,
      ...partyTrip.members.keys,
    }.toList();
    final summary = GroupPartySummary(
      tripId: partyTrip.id,
      displayName:
          partyDisplayName.trim().isEmpty ? 'Traveler' : partyDisplayName.trim(),
      colorHex: partyColorHex,
      memberIds: partyMembers,
      defaultVisibility: defaultVisibility,
      joinedAt: now,
    );

    final updatedParties = Map<String, GroupPartySummary>.from(existing.partyTrips)
      ..[partyTrip.id] = summary;
    final allUserIds = <String>{
      existing.createdByUserId,
      ...existing.memberUserIds,
      ...partyMembers,
    }.toList();

    final updatedGroup = existing.copyWith(
      partyTrips: updatedParties,
      memberUserIds: allUserIds,
      updatedAt: now,
    );

    final linkedTrip = partyTrip.copyWith(
      groupId: updatedGroup.id,
      groupPartyName: summary.displayName,
      groupPartyColor: summary.colorHex,
      groupDefaultVisibility: defaultVisibility,
      groupMemberUserIds: allUserIds,
      updatedAt: now,
      lastModifiedAt: now,
      lastModifiedSource: 'ui',
    );

    final batch = _firestore.batch();
    batch.set(
      _groupDoc(updatedGroup.id),
      _cleanMap(updatedGroup.toMap()),
      SetOptions(merge: true),
    );
    batch.set(
      _groupInvitesCollection.doc(updatedGroup.inviteCode.toUpperCase()),
      _cleanMap(updatedGroup.toInvitePreview().toMap()),
      SetOptions(merge: true),
    );
    batch.set(
      _tripDoc(linkedTrip.id),
      _tripToFirestore(linkedTrip),
      SetOptions(merge: true),
    );
    await batch.commit();
    return updatedGroup;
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
    if (group == null) return;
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
    final owned = await getOwnedGroupItems(groupId, tripId);
    if (owned.isNotEmpty) {
      throw StateError(
        'Cannot leave group while owning ${owned.length} Group Item(s). Transfer or downgrade them first.',
      );
    }

    final group = await getTripGroup(groupId);
    final now = DateTime.now();
    final batch = _firestore.batch();

    if (group != null) {
      final updatedParties = Map<String, GroupPartySummary>.from(group.partyTrips)
        ..remove(tripId);
      final remainingUserIds = <String>{group.createdByUserId};
      for (final p in updatedParties.values) {
        remainingUserIds.addAll(p.memberIds);
      }
      final updatedGroup = group.copyWith(
        partyTrips: updatedParties,
        memberUserIds: remainingUserIds.toList(),
        updatedAt: now,
      );
      batch.set(_groupDoc(groupId), _cleanMap(updatedGroup.toMap()));
      batch.set(
        _groupInvitesCollection.doc(updatedGroup.inviteCode.toUpperCase()),
        _cleanMap(updatedGroup.toInvitePreview().toMap()),
        SetOptions(merge: true),
      );
    }

    batch.update(_tripDoc(tripId), {
      'groupId': FieldValue.delete(),
      'groupPartyName': FieldValue.delete(),
      'groupPartyColor': FieldValue.delete(),
      'groupDefaultVisibility': FieldValue.delete(),
      'groupMemberUserIds': FieldValue.delete(),
      'updatedAt': now.toIso8601String(),
    });
    await batch.commit();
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
  Future<void> deleteGroupActivity(String groupId, String activityId) async {
    await _deleteSubcollection(
      _partyDetailsCollection(groupId, GroupItemType.activity, activityId),
    );
    await _groupSubcollection(groupId, GroupItemType.activity).doc(activityId).delete();
  }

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
  Future<void> deleteGroupStay(String groupId, String stayId) async {
    await _deleteSubcollection(
      _partyDetailsCollection(groupId, GroupItemType.stay, stayId),
    );
    await _groupSubcollection(groupId, GroupItemType.stay).doc(stayId).delete();
  }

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
  Future<void> deleteGroupFlight(String groupId, String flightId) async {
    await _deleteSubcollection(
      _partyDetailsCollection(groupId, GroupItemType.flight, flightId),
    );
    await _groupSubcollection(groupId, GroupItemType.flight).doc(flightId).delete();
  }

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
