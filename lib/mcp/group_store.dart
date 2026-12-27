import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../data/repositories/trip_group_link.dart';
import '../models/models.dart';
import 'firestore_rest_client.dart';

/// Why something is not possible, in words for the user
class ToolProblem implements Exception {
  final String text;
  const ToolProblem(this.text);
}

typedef Stored<T> = ({T value, String version});

/// Reads and changes groups and their trips for one user.
///
/// The database lets this server do everything, so each method checks what the
/// user may do. It does so on data it just read, and saves only if nobody
/// changed that in between.
class GroupStore {
  final FirestoreRestClient db;
  final String userId;
  final DateTime Function() now;

  GroupStore(this.db, {required this.userId, DateTime Function()? now})
      : now = now ?? DateTime.now;

  // --- What a request says ---

  /// Only what can be the ID of a document, and not a path to another one
  static final _isId = RegExp(r'^[\w\-]{1,100}$');

  String? idIn(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null || value == '') return null;
    if (value is! String || !_isId.hasMatch(value)) {
      throw ToolProblem('"$key" is not a valid ID.');
    }
    return value;
  }

  List<String>? idsIn(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null) return null;
    if (value is! List || value.any((v) => v is! String || !_isId.hasMatch(v))) {
      throw ToolProblem('"$key" must be a list of IDs.');
    }
    return value.cast<String>().toSet().toList();
  }

  String? textIn(Map<String, dynamic> args, String key, {int most = 200}) {
    final value = args[key];
    if (value == null) return null;
    final text = value is String ? value.trim() : '$value';
    if (text.length > most) {
      throw ToolProblem('"$key" can have up to $most characters.');
    }
    return text;
  }

  DateTime? dayIn(Map<String, dynamic> args, String key) {
    final value = args[key];
    if (value == null || value == '') return null;
    final day = value is String ? DateTime.tryParse(value) : null;
    if (day == null) throw ToolProblem('"$key" must be a date as YYYY-MM-DD.');
    return DateTime(day.year, day.month, day.day);
  }

  // --- IDs that stay the same when a request is repeated ---

  String newId(String prefix, String? requestId, [List<String> of = const []]) {
    if (requestId == null) return '$prefix${const Uuid().v4()}';
    final hash = sha256.convert(utf8.encode(jsonEncode([userId, requestId, ...of])));
    return '$prefix${hash.toString().substring(0, 32)}';
  }

  // --- Reading ---

  Future<Stored<Trip>?> trip(String id) async {
    final doc = await db.readDocument('trips/$id');
    return doc == null
        ? null
        : (value: Trip.fromMap({...doc.data, 'id': id}), version: doc.version);
  }

  Future<Stored<TripGroup>?> group(String id) async {
    final doc = await db.readDocument('trip_groups/$id');
    return doc == null
        ? null
        : (
            value: TripGroup.fromMap({...doc.data, 'id': id}),
            version: doc.version
          );
  }

  Future<List<TripGroup>> groupsOfUser() async => sortGroupTrips([
        for (final doc
            in await db.findDocuments('trip_groups', 'memberUserIds', userId))
          if (TripGroup.fromMap({...doc.data, 'id': doc.path.split('/').last})
              case final group when !group.isDissolved)
            group,
      ]);

  void checkGroup(TripGroup? group, [GroupAction? action]) {
    if (group == null || !group.hasMember(userId)) {
      throw const ToolProblem(
          'This group was not found. trippy_list_groups lists the groups of the user.');
    }
    if (group.isDissolved) throw const ToolProblem('This group was deleted.');
    if (action == null || group.can(userId, action)) return;
    final owner = group.coordinatorName(group.effectiveOwnerUserId);
    throw ToolProblem(switch (action) {
      GroupAction.seeLogistics ||
      GroupAction.addTravelers ||
      GroupAction.manageCoordinatorPlans =>
        'Permission denied: only the coordinators of "${group.title}" can do '
            'this: ${group.coordinatorNames.join(', ')}.',
      _ => 'Permission denied: only $owner, who owns "${group.title}", can do '
          'this.',
    });
  }

  /// The group that [args] name, which the user must be allowed to [action]
  Future<Stored<TripGroup>> groupIn(Map<String, dynamic> args,
      [GroupAction? action]) async {
    final id = idIn(args, 'groupId');
    if (id == null) throw const ToolProblem('"groupId" is needed.');
    final found = await group(id);
    checkGroup(found?.value, action);
    return found!;
  }

  void checkTrip(Trip? trip, [TripAction? action]) {
    if (trip == null || trip.getRole(userId) == null) {
      throw const ToolProblem('This trip was not found, or the user is not on '
          'it. A coordinator cannot open trips that did not opt in.');
    }
    if (action == null || trip.can(userId, action)) return;
    final title = trip.titleFor(userId);
    throw ToolProblem(switch (action) {
      TripAction.editPlans =>
        'Permission denied: the user is a Viewer of "$title" and cannot change '
            'it.',
      TripAction.invite || TripAction.removeTraveler =>
        'Permission denied: only the owner and the coordinators of "$title" '
            'can do this.',
      TripAction.takeOutOfGroup =>
        'Permission denied: the user cannot take "$title" out of its group.',
      TripAction.allowCoordination when trip.isCoordinated =>
        '"$title" is coordinated already.',
      TripAction.allowCoordination when !trip.isInGroup =>
        '"$title" is not in a group.',
      TripAction.endCoordination when !trip.isCoordinated =>
        '"$title" is not coordinated.',
      TripAction.makeTravelerOwner when trip.ownerId == userId =>
        'No traveler has joined "$title" yet, so nobody else can own it.',
      _ => 'Permission denied: only the owner of "$title" can do this.',
    });
  }

  Future<Stored<Trip>> tripIn(Map<String, dynamic> args,
      [TripAction? action]) async {
    final id = idIn(args, 'tripId');
    if (id == null) {
      throw const ToolProblem(
          '"tripId" is needed. trippy_get_group lists the trips of a group.');
    }
    final found = await trip(id);
    checkTrip(found?.value, action);
    return found!;
  }

  // --- Changing ---

  /// Repeats [attempt] while it returns null, because what it read was changed
  /// before it could save.
  Future<T> retry<T extends Object>(Future<T?> Function() attempt) async {
    for (var tries = 0; tries < 6; tries++) {
      final done = await attempt();
      if (done != null) return done;
      await Future<void>.delayed(Duration(milliseconds: 40 * tries));
    }
    throw StoreUnavailable();
  }

  static Map<String, Object?> tripData(Trip trip) => {
        ...trip.toMap(),
        'memberIds': <String>{trip.ownerId, ...trip.members.keys}.toList(),
      };

  /// What the tools for groups change about a trip. Its plans, title and dates
  /// are not among it, so nobody's work on them is lost.
  static const _groupFields = [
    'ownerId', 'members', 'memberIds', 'travelers', 'travelerUserIds', //
    'isCoordinated', 'coordinatorIds', 'journeyNotNeeded', 'groupId',
    'groupPartyName', 'groupPartyColor', 'groupDefaultVisibility',
    'groupMemberUserIds',
  ];

  StoreWrite saveTrip(Stored<Trip> before, Trip after) {
    final data = tripData(after);
    return StoreWrite.update(
      'trips/${after.id}',
      {
        for (final field in _groupFields) field: data[field],
        'updatedAt': now().toIso8601String(),
        'lastModifiedAt': now().toIso8601String(),
        'lastModifiedSource': 'mcp',
      },
      version: before.version,
    );
  }

  List<StoreWrite> saveGroup(Stored<TripGroup> before, TripGroup after) {
    final data = after.copyWith(updatedAt: now()).toMap();
    const fields = [
      'title', 'destination', 'startDate', 'endDate', 'inviteCode', //
      'ownerUserId', 'memberUserIds', 'partyTrips', 'coordinators', 'updatedAt',
    ];
    final code = after.inviteCode.trim().toUpperCase();
    final oldCode = before.value.inviteCode.trim().toUpperCase();
    return [
      StoreWrite.update(
        'trip_groups/${after.id}',
        {for (final field in fields) field: data[field]},
        version: before.version,
      ),
      if (oldCode != code) StoreWrite.delete('group_invites/$oldCode'),
      StoreWrite.set('group_invites/$code',
          after.copyWith(updatedAt: now()).toInvitePreview().toMap()),
    ];
  }

  /// Changes a trip, and what its group knows about it, both as they are now.
  /// [change] must check what the user may do.
  Future<Trip> changeTrip(
    String tripId,
    Trip Function(Trip trip, TripGroup? group) change, {
    List<StoreWrite> Function(Trip after)? also,
  }) =>
      retry(() async {
        final before = await trip(tripId);
        checkTrip(before?.value);
        final groupId = before!.value.groupId;
        final of = groupId == null || groupId.isEmpty ? null : await group(groupId);
        final after = change(before.value, of?.value);
        final parties = {...?of?.value.partyTrips};
        final party = parties[tripId];
        if (party != null) {
          if (after.isInGroup) {
            parties[tripId] = party.describing(after).copyWith(
                  displayName: after.groupPartyName,
                  colorHex: after.groupPartyColor,
                );
          } else {
            parties.remove(tripId);
          }
        }
        final saved = await db.commitAll([
          saveTrip(before, after),
          if (party != null)
            ...saveGroup(of!, of.value.withParties(parties)),
          ...?also?.call(after),
        ]);
        return saved ? after : null;
      });

  /// Deletes the invitations of a trip that nobody used
  Future<void> cancelInvites(String tripId, {String? travelerId}) async {
    final writes = [
      for (final open in await db.listDocuments('trips/$tripId/open_invites'))
        if (travelerId == null || open.path.endsWith('/$travelerId')) ...[
          StoreWrite.delete('traveler_invites/${open.data['code']}'),
          StoreWrite.delete(open.path),
        ],
    ];
    if (writes.isNotEmpty && !await db.commitAll(writes)) {
      throw StoreUnavailable();
    }
  }
}

String dayText(DateTime d) => d.toIso8601String().split('T').first;
