import 'trip.dart';
import 'trip_coordination.dart';
import 'attachment_meta.dart';

enum GroupVisibilityDefault {
  shared,
  private;

  String get displayName {
    switch (this) {
      case GroupVisibilityDefault.shared:
        return 'Shared by default';
      case GroupVisibilityDefault.private:
        return 'Private by default';
    }
  }

  bool get defaultItemVisible => this == GroupVisibilityDefault.shared;

  String toJson() => name;

  static GroupVisibilityDefault fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'private':
        return GroupVisibilityDefault.private;
      case 'shared':
      default:
        return GroupVisibilityDefault.shared;
    }
  }
}

/// Lifecycle of a Group Trip. A dissolved group was deleted by its owner while
/// parties were still linked; it is hidden everywhere until they are cleaned up.
enum TripGroupStatus {
  active,
  dissolved;

  String toJson() => name;

  static TripGroupStatus fromString(String? value) =>
      value?.toLowerCase() == 'dissolved'
          ? TripGroupStatus.dissolved
          : TripGroupStatus.active;
}

enum GroupItemType {
  activity,
  stay,
  flight;

  String get collectionName {
    switch (this) {
      case GroupItemType.activity:
        return 'activities';
      case GroupItemType.stay:
        return 'stays';
      case GroupItemType.flight:
        return 'flights';
    }
  }

  String get displayName {
    switch (this) {
      case GroupItemType.activity:
        return 'Activity';
      case GroupItemType.stay:
        return 'Stay';
      case GroupItemType.flight:
        return 'Flight';
    }
  }

  String toJson() => name;

  static GroupItemType fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'stay':
      case 'stays':
        return GroupItemType.stay;
      case 'flight':
      case 'flights':
        return GroupItemType.flight;
      case 'activity':
      case 'activities':
      default:
        return GroupItemType.activity;
    }
  }
}

class GroupPartySummary {
  final String tripId;
  final String displayName;
  final String colorHex;
  final List<String> memberIds;
  final GroupVisibilityDefault defaultVisibility;
  final DateTime joinedAt;

  /// What the rest of the group may know about the trip, which they cannot
  /// read. Null in entries that were last saved by an older version.
  final String? tripTitle;
  final DateTime? tripStartDate;
  final DateTime? tripEndDate;
  final String? tripOwnerId;

  /// See [Trip.isCoordinated]
  final bool isCoordinated;

  const GroupPartySummary({
    required this.tripId,
    required this.displayName,
    required this.colorHex,
    required this.memberIds,
    this.defaultVisibility = GroupVisibilityDefault.shared,
    required this.joinedAt,
    this.tripTitle,
    this.tripStartDate,
    this.tripEndDate,
    this.tripOwnerId,
    this.isCoordinated = false,
  });

  /// The same party, with what [trip] says now
  GroupPartySummary describing(Trip trip) => copyWith(
        memberIds: <String>{trip.ownerId, ...trip.members.keys}.toList(),
        tripTitle: trip.title,
        tripStartDate: trip.startDate,
        tripEndDate: trip.endDate,
        tripOwnerId: trip.ownerId,
        isCoordinated: trip.isCoordinated,
      );

  String get initials {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) return '?';
    final words = trimmed
        .split(RegExp(r'[\s&]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.length >= 2) {
      return '${words[0][0]}${words[1][0]}'.toUpperCase();
    }
    return trimmed.substring(0, trimmed.length >= 2 ? 2 : 1).toUpperCase();
  }

  GroupPartySummary copyWith({
    String? tripId,
    String? displayName,
    String? colorHex,
    List<String>? memberIds,
    GroupVisibilityDefault? defaultVisibility,
    DateTime? joinedAt,
    String? tripTitle,
    DateTime? tripStartDate,
    DateTime? tripEndDate,
    String? tripOwnerId,
    bool? isCoordinated,
  }) {
    return GroupPartySummary(
      tripId: tripId ?? this.tripId,
      displayName: displayName ?? this.displayName,
      colorHex: colorHex ?? this.colorHex,
      memberIds: memberIds ?? this.memberIds,
      defaultVisibility: defaultVisibility ?? this.defaultVisibility,
      joinedAt: joinedAt ?? this.joinedAt,
      tripTitle: tripTitle ?? this.tripTitle,
      tripStartDate: tripStartDate ?? this.tripStartDate,
      tripEndDate: tripEndDate ?? this.tripEndDate,
      tripOwnerId: tripOwnerId ?? this.tripOwnerId,
      isCoordinated: isCoordinated ?? this.isCoordinated,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'tripId': tripId,
      'displayName': displayName,
      'colorHex': colorHex,
      'memberIds': memberIds,
      'defaultVisibility': defaultVisibility.toJson(),
      'joinedAt': joinedAt.toIso8601String(),
      'tripTitle': ?tripTitle,
      'tripStartDate': ?tripStartDate?.toIso8601String(),
      'tripEndDate': ?tripEndDate?.toIso8601String(),
      'tripOwnerId': ?tripOwnerId,
      if (isCoordinated) 'isCoordinated': true,
    };
  }

  factory GroupPartySummary.fromMap(Map<String, dynamic> map) {
    return GroupPartySummary(
      tripId: map['tripId'] as String? ?? '',
      displayName: map['displayName'] as String? ?? 'Traveler',
      colorHex: map['colorHex'] as String? ?? '#0D9488',
      memberIds: (map['memberIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      defaultVisibility:
          GroupVisibilityDefault.fromString(map['defaultVisibility'] as String?),
      joinedAt: map['joinedAt'] != null
          ? (DateTime.tryParse(map['joinedAt'].toString()) ?? DateTime.now())
          : DateTime.now(),
      tripTitle: map['tripTitle'] as String?,
      tripStartDate: DateTime.tryParse('${map['tripStartDate']}'),
      tripEndDate: DateTime.tryParse('${map['tripEndDate']}'),
      tripOwnerId: map['tripOwnerId'] as String?,
      isCoordinated: map['isCoordinated'] == true,
    );
  }
}

class GroupInvitePreview {
  final String inviteCode;
  final String groupId;
  final String title;
  final String destination;
  final DateTime startDate;
  final DateTime endDate;
  final String hostPartyName;
  final int partyCount;
  final DateTime updatedAt;
  final TripGroupStatus status;

  const GroupInvitePreview({
    required this.inviteCode,
    required this.groupId,
    required this.title,
    required this.destination,
    required this.startDate,
    required this.endDate,
    required this.hostPartyName,
    required this.partyCount,
    required this.updatedAt,
    this.status = TripGroupStatus.active,
  });

  bool get isDissolved => status == TripGroupStatus.dissolved;

  Map<String, dynamic> toMap() {
    return {
      'inviteCode': inviteCode,
      'groupId': groupId,
      'title': title,
      'destination': destination,
      'startDate': startDate.toIso8601String(),
      'endDate': endDate.toIso8601String(),
      'hostPartyName': hostPartyName,
      'partyCount': partyCount,
      'updatedAt': updatedAt.toIso8601String(),
      'status': status.toJson(),
    };
  }

  factory GroupInvitePreview.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now();
    return GroupInvitePreview(
      inviteCode: map['inviteCode'] as String? ?? '',
      groupId: map['groupId'] as String? ?? '',
      title: map['title'] as String? ?? '',
      destination: map['destination'] as String? ?? '',
      startDate: map['startDate'] != null
          ? (DateTime.tryParse(map['startDate'].toString()) ?? now)
          : now,
      endDate: map['endDate'] != null
          ? (DateTime.tryParse(map['endDate'].toString()) ?? now)
          : now,
      hostPartyName: map['hostPartyName'] as String? ?? 'Host',
      partyCount: (map['partyCount'] as num?)?.toInt() ?? 1,
      updatedAt: map['updatedAt'] != null
          ? (DateTime.tryParse(map['updatedAt'].toString()) ?? now)
          : now,
      status: TripGroupStatus.fromString(map['status'] as String?),
    );
  }
}

class TripGroup {
  final String id;
  final String title;
  final String destination;
  final DateTime startDate;
  final DateTime endDate;
  final String inviteCode;
  final String createdByUserId;

  /// Who manages the group. Null on groups created before ownership could be
  /// transferred; use [effectiveOwnerUserId] to read it.
  final String? ownerUserId;
  final TripGroupStatus status;
  final List<String> memberUserIds;
  final Map<String, GroupPartySummary> partyTrips;
  final GroupMode mode;

  /// The co-managers, and the owner once the group is coordinated. Members
  /// even without a trip of their own.
  final Map<String, GroupCoordinator> coordinators;
  final DateTime createdAt;
  final DateTime updatedAt;

  const TripGroup({
    required this.id,
    required this.title,
    required this.destination,
    required this.startDate,
    required this.endDate,
    required this.inviteCode,
    required this.createdByUserId,
    this.ownerUserId,
    this.status = TripGroupStatus.active,
    required this.memberUserIds,
    required this.partyTrips,
    this.mode = GroupMode.self,
    this.coordinators = const {},
    required this.createdAt,
    required this.updatedAt,
  });

  String get effectiveOwnerUserId {
    final owner = ownerUserId;
    return (owner == null || owner.isEmpty) ? createdByUserId : owner;
  }

  bool get isDissolved => status == TripGroupStatus.dissolved;

  bool isOwnedBy(String userId) =>
      userId.isNotEmpty && userId == effectiveOwnerUserId;

  bool hasMember(String userId) =>
      isOwnedBy(userId) || memberUserIds.contains(userId);

  /// The only users who belong in a group: its owner and co-managers (always,
  /// even with no linked trip) plus everyone in a linked party.
  static List<String> computeMemberUserIds({
    required String ownerUserId,
    required Iterable<GroupPartySummary> parties,
    Iterable<String> coordinatorUserIds = const [],
  }) =>
      <String>{
        ownerUserId,
        ...coordinatorUserIds,
        for (final party in parties) ...party.memberIds,
      }.where((id) => id.isNotEmpty).toList();

  /// Copy with new parties and [memberUserIds] recomputed to match.
  TripGroup withParties(Map<String, GroupPartySummary> parties) => copyWith(
        partyTrips: parties,
        memberUserIds: computeMemberUserIds(
          ownerUserId: effectiveOwnerUserId,
          parties: parties.values,
          coordinatorUserIds: coordinators.keys,
        ),
      );

  GroupPartySummary? partyForTrip(String tripId) => partyTrips[tripId];

  List<GroupPartySummary> get sortedParties {
    final list = partyTrips.values.toList();
    list.sort((a, b) => a.joinedAt.compareTo(b.joinedAt));
    return list;
  }

  GroupInvitePreview toInvitePreview() {
    final parties = sortedParties;
    final hostName = parties.isNotEmpty ? parties.first.displayName : 'Group Host';
    return GroupInvitePreview(
      inviteCode: inviteCode,
      groupId: id,
      title: title,
      destination: destination,
      startDate: startDate,
      endDate: endDate,
      hostPartyName: hostName,
      partyCount: partyTrips.length,
      updatedAt: updatedAt,
      status: status,
    );
  }

  TripGroup copyWith({
    String? id,
    String? title,
    String? destination,
    DateTime? startDate,
    DateTime? endDate,
    String? inviteCode,
    String? createdByUserId,
    String? ownerUserId,
    TripGroupStatus? status,
    List<String>? memberUserIds,
    Map<String, GroupPartySummary>? partyTrips,
    GroupMode? mode,
    Map<String, GroupCoordinator>? coordinators,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return TripGroup(
      id: id ?? this.id,
      title: title ?? this.title,
      destination: destination ?? this.destination,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      inviteCode: inviteCode ?? this.inviteCode,
      createdByUserId: createdByUserId ?? this.createdByUserId,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      status: status ?? this.status,
      memberUserIds: memberUserIds ?? this.memberUserIds,
      partyTrips: partyTrips ?? this.partyTrips,
      mode: mode ?? this.mode,
      coordinators: coordinators ?? this.coordinators,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    final allUserIds = <String>{
      effectiveOwnerUserId,
      ...coordinators.keys,
      ...memberUserIds,
    };
    for (final party in partyTrips.values) {
      allUserIds.addAll(party.memberIds);
    }
    return {
      'id': id,
      'title': title,
      'destination': destination,
      'startDate': startDate.toIso8601String(),
      'endDate': endDate.toIso8601String(),
      'inviteCode': inviteCode,
      'createdByUserId': createdByUserId,
      'ownerUserId': effectiveOwnerUserId,
      'status': status.toJson(),
      'memberUserIds': allUserIds.where((id) => id.isNotEmpty).toList(),
      'partyTrips': partyTrips.map((k, v) => MapEntry(k, v.toMap())),
      if (mode != GroupMode.self) 'mode': mode.name,
      if (coordinators.isNotEmpty)
        'coordinators': coordinators.map((k, v) => MapEntry(k, v.toMap())),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory TripGroup.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now();
    final rawParties = map['partyTrips'] as Map<String, dynamic>? ?? const {};
    final parsedParties = <String, GroupPartySummary>{};
    for (final entry in rawParties.entries) {
      if (entry.value is Map) {
        final partyMap = Map<String, dynamic>.from(entry.value as Map);
        if ((partyMap['tripId'] as String?)?.isEmpty ?? true) {
          partyMap['tripId'] = entry.key;
        }
        parsedParties[entry.key] = GroupPartySummary.fromMap(partyMap);
      }
    }

    return TripGroup(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      destination: map['destination'] as String? ?? '',
      startDate: map['startDate'] != null
          ? (DateTime.tryParse(map['startDate'].toString()) ?? now)
          : now,
      endDate: map['endDate'] != null
          ? (DateTime.tryParse(map['endDate'].toString()) ?? now)
          : now,
      inviteCode: map['inviteCode'] as String? ?? '',
      createdByUserId: map['createdByUserId'] as String? ?? '',
      ownerUserId: map['ownerUserId'] as String?,
      status: TripGroupStatus.fromString(map['status'] as String?),
      memberUserIds: (map['memberUserIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      partyTrips: parsedParties,
      mode: GroupMode.fromString(map['mode'] as String?),
      coordinators: GroupCoordinator.mapFrom(map['coordinators']),
      createdAt: map['createdAt'] != null
          ? (DateTime.tryParse(map['createdAt'].toString()) ?? now)
          : now,
      updatedAt: map['updatedAt'] != null
          ? (DateTime.tryParse(map['updatedAt'].toString()) ?? now)
          : now,
    );
  }
}

class GroupPartyDetails {
  final String partyTripId;
  final String partyDisplayName;
  final String groupId;
  final GroupItemType itemType;
  final String itemId;
  final bool isSharedWithGroup;
  final String? seat;
  final String? confirmationRef;
  final String? notes;
  final List<String> links;
  final List<String> attachments;
  final Map<String, AttachmentMeta> attachmentMeta;
  final DateTime updatedAt;

  const GroupPartyDetails({
    required this.partyTripId,
    required this.partyDisplayName,
    required this.groupId,
    required this.itemType,
    required this.itemId,
    this.isSharedWithGroup = false,
    this.seat,
    this.confirmationRef,
    this.notes,
    this.links = const [],
    this.attachments = const [],
    this.attachmentMeta = const {},
    required this.updatedAt,
  });

  bool get hasAnyContent =>
      (seat != null && seat!.trim().isNotEmpty) ||
      (confirmationRef != null && confirmationRef!.trim().isNotEmpty) ||
      (notes != null && notes!.trim().isNotEmpty) ||
      links.isNotEmpty ||
      attachments.isNotEmpty;

  String get summaryHint {
    final parts = <String>[];
    if (seat != null && seat!.trim().isNotEmpty) {
      parts.add('Seat ${seat!.trim()}');
    }
    if (attachments.isNotEmpty) {
      parts.add(
        '${attachments.length} ${attachments.length == 1 ? 'file' : 'files'}',
      );
    }
    if (parts.isEmpty && confirmationRef != null && confirmationRef!.trim().isNotEmpty) {
      parts.add('Ref ${confirmationRef!.trim()}');
    }
    if (parts.isEmpty && links.isNotEmpty) {
      parts.add('${links.length} ${links.length == 1 ? 'link' : 'links'}');
    }
    if (parts.isEmpty && notes != null && notes!.trim().isNotEmpty) {
      parts.add('Notes');
    }
    return parts.join(' • ');
  }

  GroupPartyDetails copyWith({
    String? partyTripId,
    String? partyDisplayName,
    String? groupId,
    GroupItemType? itemType,
    String? itemId,
    bool? isSharedWithGroup,
    String? seat,
    bool clearSeat = false,
    String? confirmationRef,
    bool clearConfirmationRef = false,
    String? notes,
    bool clearNotes = false,
    List<String>? links,
    List<String>? attachments,
    Map<String, AttachmentMeta>? attachmentMeta,
    DateTime? updatedAt,
  }) {
    return GroupPartyDetails(
      partyTripId: partyTripId ?? this.partyTripId,
      partyDisplayName: partyDisplayName ?? this.partyDisplayName,
      groupId: groupId ?? this.groupId,
      itemType: itemType ?? this.itemType,
      itemId: itemId ?? this.itemId,
      isSharedWithGroup: isSharedWithGroup ?? this.isSharedWithGroup,
      seat: clearSeat ? null : (seat ?? this.seat),
      confirmationRef:
          clearConfirmationRef ? null : (confirmationRef ?? this.confirmationRef),
      notes: clearNotes ? null : (notes ?? this.notes),
      links: links ?? this.links,
      attachments: attachments ?? this.attachments,
      attachmentMeta: attachmentMeta ?? this.attachmentMeta,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'partyTripId': partyTripId,
      'partyDisplayName': partyDisplayName,
      'groupId': groupId,
      'itemType': itemType.toJson(),
      'itemId': itemId,
      'isSharedWithGroup': isSharedWithGroup,
      if (seat != null && seat!.isNotEmpty) 'seat': seat,
      if (confirmationRef != null && confirmationRef!.isNotEmpty)
        'confirmationRef': confirmationRef,
      if (notes != null && notes!.isNotEmpty) 'notes': notes,
      'links': links,
      'attachments': attachments,
      if (attachmentMeta.isNotEmpty)
        'attachmentMeta': AttachmentMeta.mapToJson(attachmentMeta),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory GroupPartyDetails.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now();
    return GroupPartyDetails(
      partyTripId: map['partyTripId'] as String? ?? '',
      partyDisplayName: map['partyDisplayName'] as String? ?? 'Traveler',
      groupId: map['groupId'] as String? ?? '',
      itemType: GroupItemType.fromString(map['itemType'] as String?),
      itemId: map['itemId'] as String? ?? '',
      isSharedWithGroup: map['isSharedWithGroup'] as bool? ?? false,
      seat: map['seat'] as String?,
      confirmationRef: map['confirmationRef'] as String?,
      notes: map['notes'] as String?,
      links: (map['links'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      attachments: (map['attachments'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      attachmentMeta: AttachmentMeta.mapFrom(map['attachmentMeta']),
      updatedAt: map['updatedAt'] != null
          ? (DateTime.tryParse(map['updatedAt'].toString()) ?? now)
          : now,
    );
  }
}

/// Reference to a Group Item owned by a Party Trip (used for leave-group safeguards)
class OwnedGroupItemRef {
  final GroupItemType itemType;
  final String itemId;
  final String title;

  const OwnedGroupItemRef({
    required this.itemType,
    required this.itemId,
    required this.title,
  });
}

/// Curated palette for Group Trip party pills
const List<String> kGroupPartyColorPalette = [
  '#0D9488', // Teal
  '#2563EB', // Blue
  '#D97706', // Amber
  '#DB2777', // Pink
  '#7C3AED', // Violet
  '#059669', // Emerald
  '#DC2626', // Red
  '#4F46E5', // Indigo
];
