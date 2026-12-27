import 'group_trip.dart';
import 'member_role.dart';
import 'trip.dart';

/// Who plans the trips of a group.
enum GroupMode {
  /// Each traveler plans their own.
  self,

  /// The coordinators plan them for the travelers.
  coordinated;

  static GroupMode fromString(String? value) =>
      value == 'coordinated' ? coordinated : self;
}

/// Someone a trip is for. They need no account; [Trip.travelerUserIds] says
/// who joined as whom.
class Traveler {
  final String id;
  final String name;
  const Traveler({required this.id, required this.name});

  Map<String, dynamic> toMap() => {'id': id, 'name': name};

  static List<Traveler> listFrom(Object? value) => [
        for (final entry in value is List ? value : const [])
          if (entry is Map && '${entry['name'] ?? ''}'.trim().isNotEmpty)
            Traveler(id: '${entry['id'] ?? ''}', name: '${entry['name']}'),
      ];

  @override
  bool operator ==(Object other) =>
      other is Traveler && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);
}

/// The owner of a coordinated group, or one of the co-managers.
class GroupCoordinator {
  final String name;
  final DateTime joinedAt;
  const GroupCoordinator({required this.name, required this.joinedAt});

  Map<String, dynamic> toMap() =>
      {'name': name, 'joinedAt': joinedAt.toIso8601String()};

  static Map<String, GroupCoordinator> mapFrom(Object? value) => {
        for (final MapEntry(:key, :value) in (value is Map ? value : {}).entries)
          if (value is Map)
            '$key': GroupCoordinator(
              name: '${value['name'] ?? ''}',
              joinedAt: DateTime.tryParse('${value['joinedAt']}') ??
                  DateTime.fromMillisecondsSinceEpoch(0),
            ),
      };
}

/// Who a shared plan of the coordinators is by
const coordinatorsPartyName = 'Trip Coordinator';

const maxTravelersPerTrip = 20;
const maxCoordinators = 10;
const maxTripsPerGroup = 50;

/// An invitation for one person. It works once, and only as long as whoever
/// made it may still invite.
class PersonalInvite {
  static const tripLifetime = Duration(days: 30);
  static const coordinatorLifetime = Duration(days: 14);

  final String code;

  /// Set when it leads to a trip, for one of its travelers
  final String? tripId;
  final String? travelerId;
  final String travelerName;
  final MemberRole role;
  final DateTime? startDate;
  final DateTime? endDate;

  /// Of the trip, or of the group for a co-manager
  final String title;
  final String? groupId;
  final String createdBy;
  final List<String> coordinatorNames;
  final DateTime createdAt;
  final String? usedBy;

  const PersonalInvite({
    required this.code,
    this.tripId,
    this.travelerId,
    this.travelerName = '',
    this.role = MemberRole.editor,
    this.startDate,
    this.endDate,
    required this.title,
    this.groupId,
    required this.createdBy,
    this.coordinatorNames = const [],
    required this.createdAt,
    this.usedBy,
  });

  bool get isForCoordinator => tripId == null;

  bool isExpired(DateTime now) => !now.isBefore(
      createdAt.add(isForCoordinator ? coordinatorLifetime : tripLifetime));

  bool isUsable(DateTime now) => usedBy == null && !isExpired(now);

  /// Without [createdAt], which the server sets
  Map<String, dynamic> toMap() => {
        'tripId': ?tripId,
        'travelerId': ?travelerId,
        if (!isForCoordinator) 'travelerName': travelerName,
        if (!isForCoordinator) 'role': role.toJson(),
        'startDate': ?startDate?.toIso8601String(),
        'endDate': ?endDate?.toIso8601String(),
        'title': title,
        'groupId': ?groupId,
        'createdBy': createdBy,
        'coordinatorNames': coordinatorNames,
      };

  factory PersonalInvite.fromMap(String code, Map<String, dynamic> map) =>
      PersonalInvite(
        code: code,
        tripId: map['tripId'] as String?,
        travelerId: map['travelerId'] as String?,
        travelerName: map['travelerName'] as String? ?? '',
        role: MemberRole.fromString(map['role'] as String?),
        startDate: DateTime.tryParse('${map['startDate']}'),
        endDate: DateTime.tryParse('${map['endDate']}'),
        title: map['title'] as String? ?? '',
        groupId: map['groupId'] as String?,
        createdBy: map['createdBy'] as String? ?? '',
        coordinatorNames: [
          for (final name in map['coordinatorNames'] as List? ?? const [])
            '$name',
        ],
        // The server's time is not known for a moment after creating it
        createdAt: DateTime.tryParse('${map['createdAt']}') ?? DateTime.now(),
        usedBy: map['usedBy'] as String?,
      );
}

/// What the coordinators keep about an invitation they made
class OpenInvite {
  final String code;
  final DateTime createdAt;
  const OpenInvite({required this.code, required this.createdAt});

  bool isExpired(DateTime now) =>
      !now.isBefore(createdAt.add(PersonalInvite.tripLifetime));
}

enum TravelerStatus { notInvited, invited, joined }

/// Everything about a group that not every member may do
enum GroupAction {
  seeLogistics,
  addTravelers,
  manageCoordinatorPlans,
  editDetails,
  appointCoordinators,
  transfer,
  delete,
}

/// Everything about a trip in a group that not every member may do
enum TripAction {
  editPlans,
  invite,
  removeTraveler,

  /// Also linking it to another group
  takeOutOfGroup,
  allowCoordination,
  endCoordination,
  makeTravelerOwner,
  delete,
}

/// The one place that says who may do what in a group. The app and the MCP
/// server use it, and the security rules are tested against the same table.
extension GroupPermissions on TripGroup {
  /// The owner always is one, whether or not the group is coordinated
  bool isCoordinator(String userId) =>
      isOwnedBy(userId) || (userId.isNotEmpty && coordinators.containsKey(userId));

  Set<String> get coordinatorUserIds =>
      {effectiveOwnerUserId, ...coordinators.keys};

  bool get hasCoordinatedTrips => partyTrips.values.any((p) => p.isCoordinated);

  bool can(String userId, GroupAction action) => switch (action) {
        GroupAction.seeLogistics ||
        GroupAction.addTravelers ||
        GroupAction.manageCoordinatorPlans =>
          isCoordinator(userId),
        GroupAction.editDetails ||
        GroupAction.appointCoordinators ||
        GroupAction.transfer ||
        GroupAction.delete =>
          isOwnedBy(userId),
      };
}

extension CoordinatorNames on TripGroup {
  /// A group from before there were coordinators only has its parties.
  String coordinatorName(String userId) {
    final name = coordinators[userId]?.name ?? '';
    if (name.isNotEmpty) return name;
    final party =
        sortedParties.where((p) => p.tripOwnerId == userId).firstOrNull;
    return party?.displayName ?? 'The group\'s owner';
  }

  /// The owner first
  List<String> get coordinatorNames => [
        for (final id in coordinatorUserIds) coordinatorName(id),
      ];
}

/// Who takes over a group whose owner deletes their account
String? nextGroupOwner(TripGroup group) {
  if (group.isDissolved) return null;
  final others = [
    for (final e in group.coordinators.entries)
      if (e.key != group.effectiveOwnerUserId) e,
  ]..sort((a, b) => a.value.joinedAt.compareTo(b.value.joinedAt));
  return others.firstOrNull?.key;
}

extension TripPermissions on Trip {
  bool can(String userId, TripAction action) {
    final isOwner = userId.isNotEmpty && ownerId == userId;
    final coordinates = isCoordinatedBy(userId);
    return switch (action) {
      TripAction.editPlans => canUserEdit(userId),
      // While coordinated, only by personal invitation
      TripAction.invite => isOwner || coordinates,
      TripAction.removeTraveler => isOwner || coordinates,
      TripAction.takeOutOfGroup =>
        isCoordinated ? isOwner || coordinates : canUserEdit(userId),
      TripAction.allowCoordination => isOwner && isInGroup && !isCoordinated,
      TripAction.endCoordination => isOwner && isCoordinated,
      TripAction.makeTravelerOwner =>
        isOwner && isCoordinated && travelerUserIds.isNotEmpty,
      TripAction.delete => isOwner,
    };
  }
}

extension CoordinatedTrip on Trip {
  /// Plans this trip for others, rather than traveling on it
  bool isCoordinatedBy(String userId) =>
      isCoordinated && coordinatorIds.contains(userId) && getRole(userId) != null;

  Iterable<String> userIdsOf(String travelerId) => travelerUserIds.entries
      .where((e) => e.value == travelerId && getRole(e.key) != null)
      .map((e) => e.key);

  bool hasJoined(String travelerId) => userIdsOf(travelerId).isNotEmpty;

  TravelerStatus statusOf(String travelerId, OpenInvite? invite, DateTime now) =>
      hasJoined(travelerId)
          ? TravelerStatus.joined
          : invite == null || invite.isExpired(now)
              ? TravelerStatus.notInvited
              : TravelerStatus.invited;

  /// `Kim & Jo`. The name of the party for a trip without named travelers.
  String get travelerNames => travelers.isEmpty
      ? (groupPartyName ?? '')
      : joinNames([for (final t in travelers) t.name]);

  /// Says whose trip it is to whoever plans it for them
  String titleFor(String userId) =>
      isCoordinatedBy(userId) ? '$travelerNames · $title' : title;

  /// Lets everyone who coordinates [group] manage this trip. Who is on it
  /// already keeps their role.
  Trip coordinatedBy(TripGroup group) {
    final added = group.coordinatorUserIds.where((id) => getRole(id) == null);
    return copyWith(
      isCoordinated: true,
      members: {...members, for (final id in added) id: MemberRole.editor},
      coordinatorIds: {...coordinatorIds, ...added}.toList(),
    );
  }

  /// Nobody coordinates it any more. An owner who did stays its owner.
  Trip withoutCoordination() => withoutPeople(
        coordinatorIds.where((id) => id != ownerId),
      ).copyWith(isCoordinated: false, coordinatorIds: const []);

  Trip withoutPeople(Iterable<String> userIds) {
    final out = userIds.toSet();
    if (out.contains(ownerId)) {
      throw StateError('The owner of a trip cannot be removed from it.');
    }
    return copyWith(
      members: {...members}..removeWhere((id, _) => out.contains(id)),
      coordinatorIds: [
        for (final id in coordinatorIds)
          if (!out.contains(id)) id,
      ],
      travelerUserIds: {...travelerUserIds}
        ..removeWhere((id, _) => out.contains(id)),
    );
  }

  /// Keeps the names of the travelers, but not who coordinates or joined
  Trip forExport() => withoutPeople(coordinatorIds.where((id) => id != ownerId))
      .copyWith(
          isCoordinated: false,
          coordinatorIds: const [],
          travelerUserIds: const {});

  /// Who sees what is private on this trip, for texts that promise it
  String get privateTo => isCoordinated
      ? 'the people on this trip and its coordinators'
      : 'your party';

  /// Makes [userId] the owner; whoever was stays as an Editor.
  Trip ownedBy(String userId) {
    if (getRole(userId) == null) {
      throw StateError('Only someone who joined the trip can own it.');
    }
    return copyWith(
      ownerId: userId,
      members: {
        ...members,
        ownerId: MemberRole.editor,
        userId: MemberRole.owner,
      },
    );
  }

  /// Out of its group, whose coordinators then have no place on it
  Trip withoutGroup() => withoutCoordination().copyWith(clearGroup: true);
}

String joinNames(List<String> names) => names.length < 2
    ? names.join()
    : '${names.take(names.length - 1).join(', ')} & ${names.last}';
