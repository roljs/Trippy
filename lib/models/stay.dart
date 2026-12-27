import 'attachment_meta.dart';
import 'flight.dart';

enum StayType {
  hotel,
  rental,
  overnightFlight,
  nightTrain;

  String get displayName {
    switch (this) {
      case StayType.hotel:
        return 'Hotel';
      case StayType.rental:
        return 'Vacation Rental';
      case StayType.overnightFlight:
        return 'Overnight Flight';
      case StayType.nightTrain:
        return 'Night Train / Sleeper';
    }
  }

  static StayType fromString(String? type) {
    switch (type?.toLowerCase()) {
      case 'rental':
        return StayType.rental;
      case 'overnightflight':
      case 'overnight_flight':
        return StayType.overnightFlight;
      case 'nighttrain':
      case 'night_train':
        return StayType.nightTrain;
      case 'hotel':
      default:
        return StayType.hotel;
    }
  }

  String toJson() => name;
}

class Stay {
  final String id;
  final String tripId;
  final StayType type;
  final String name;
  final String? address;
  final DateTime checkInDate;
  final String? checkInTime; // e.g. "15:00"
  final DateTime checkOutDate;
  final String? checkOutTime; // e.g. "11:00"
  final String? confirmationCode;
  final String? notes;
  final List<String> links;
  final List<String> attachments;
  final Map<String, AttachmentMeta> attachmentMeta;
  final Flight? overnightFlight;
  final List<String> linkedActivityIds;
  final bool isVisibleToGroup;
  final String? groupId;
  final String? ownerTripId;
  final String? ownerPartyName;

  /// A plan of the group's coordinators, with no [ownerTripId]
  final bool ownedByCoordinators;
  final List<String>? participantTripIds;
  final List<String> excludedTripIds;
  final DateTime? promotedAt;
  final DateTime? lastModifiedAt;
  final String? lastModifiedSource; // 'ui' or 'mcp'

  const Stay({
    required this.id,
    required this.tripId,
    required this.type,
    required this.name,
    this.address,
    required this.checkInDate,
    this.checkInTime,
    required this.checkOutDate,
    this.checkOutTime,
    this.confirmationCode,
    this.notes,
    this.links = const [],
    this.attachments = const [],
    this.attachmentMeta = const {},
    this.overnightFlight,
    this.linkedActivityIds = const [],
    this.isVisibleToGroup = true,
    this.groupId,
    this.ownerTripId,
    this.ownerPartyName,
    this.ownedByCoordinators = false,
    this.participantTripIds,
    this.excludedTripIds = const [],
    this.promotedAt,
    this.lastModifiedAt,
    this.lastModifiedSource,
  });

  bool get isGroupItem => groupId != null && groupId!.isNotEmpty;

  bool appliesToParty(String partyTripId) {
    if (excludedTripIds.contains(partyTripId)) return false;
    if (participantTripIds != null && !participantTripIds!.contains(partyTripId)) {
      return false;
    }
    return true;
  }

  /// Files and links together, as in the tab Docs & Links
  int get documentCount => attachments.length + links.length;

  bool get isModifiedByMcp => lastModifiedSource?.toLowerCase() == 'mcp';
  bool get isModifiedByUi => lastModifiedSource == null || lastModifiedSource?.toLowerCase() == 'ui';

  /// Calculates number of nights of this stay
  int get nights {
    final inUtc =
        DateTime.utc(checkInDate.year, checkInDate.month, checkInDate.day);
    final outUtc =
        DateTime.utc(checkOutDate.year, checkOutDate.month, checkOutDate.day);
    final diff = outUtc.difference(inUtc).inDays;
    return diff > 0 ? diff : 1;
  }

  /// Checks if this stay covers the night transition between [day1] and [day2]
  bool coversTransition(DateTime day1, DateTime day2) {
    final d1 = DateTime(day1.year, day1.month, day1.day);
    final inD = DateTime(checkInDate.year, checkInDate.month, checkInDate.day);
    final outD = DateTime(checkOutDate.year, checkOutDate.month, checkOutDate.day);

    // Stay begins on or before day1, and check-out is on or after day2
    return !d1.isBefore(inD) && d1.isBefore(outD);
  }

  Stay copyWith({
    String? id,
    String? tripId,
    StayType? type,
    String? name,
    String? address,
    DateTime? checkInDate,
    String? checkInTime,
    DateTime? checkOutDate,
    String? checkOutTime,
    String? confirmationCode,
    String? notes,
    List<String>? links,
    List<String>? attachments,
    Map<String, AttachmentMeta>? attachmentMeta,
    Flight? overnightFlight,
    List<String>? linkedActivityIds,
    bool? isVisibleToGroup,
    String? groupId,
    String? ownerTripId,
    String? ownerPartyName,
    bool? ownedByCoordinators,
    List<String>? participantTripIds,
    bool clearParticipantTripIds = false,
    List<String>? excludedTripIds,
    DateTime? promotedAt,
    bool clearGroupItemFields = false,
    DateTime? lastModifiedAt,
    String? lastModifiedSource,
  }) {
    return Stay(
      id: id ?? this.id,
      tripId: tripId ?? this.tripId,
      type: type ?? this.type,
      name: name ?? this.name,
      address: address ?? this.address,
      checkInDate: checkInDate ?? this.checkInDate,
      checkInTime: checkInTime ?? this.checkInTime,
      checkOutDate: checkOutDate ?? this.checkOutDate,
      checkOutTime: checkOutTime ?? this.checkOutTime,
      confirmationCode: confirmationCode ?? this.confirmationCode,
      notes: notes ?? this.notes,
      links: links ?? this.links,
      attachments: attachments ?? this.attachments,
      attachmentMeta: attachmentMeta ?? this.attachmentMeta,
      overnightFlight: overnightFlight ?? this.overnightFlight,
      linkedActivityIds: linkedActivityIds ?? this.linkedActivityIds,
      isVisibleToGroup: isVisibleToGroup ?? this.isVisibleToGroup,
      groupId: clearGroupItemFields ? null : (groupId ?? this.groupId),
      ownerTripId: clearGroupItemFields ? null : (ownerTripId ?? this.ownerTripId),
      ownerPartyName:
          clearGroupItemFields ? null : (ownerPartyName ?? this.ownerPartyName),
      ownedByCoordinators: !clearGroupItemFields &&
          (ownedByCoordinators ?? this.ownedByCoordinators),
      participantTripIds: (clearGroupItemFields || clearParticipantTripIds)
          ? null
          : (participantTripIds ?? this.participantTripIds),
      excludedTripIds: clearGroupItemFields
          ? const []
          : (excludedTripIds ?? this.excludedTripIds),
      promotedAt: clearGroupItemFields ? null : (promotedAt ?? this.promotedAt),
      lastModifiedAt: lastModifiedAt ?? this.lastModifiedAt,
      lastModifiedSource: lastModifiedSource ?? this.lastModifiedSource,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'tripId': tripId,
      'type': type.toJson(),
      'name': name,
      'address': address,
      'checkInDate': checkInDate.toIso8601String(),
      'checkInTime': checkInTime,
      'checkOutDate': checkOutDate.toIso8601String(),
      'checkOutTime': checkOutTime,
      'confirmationCode': confirmationCode,
      'notes': notes,
      'links': links,
      'attachments': attachments,
      if (attachmentMeta.isNotEmpty)
        'attachmentMeta': AttachmentMeta.mapToJson(attachmentMeta),
      'overnightFlight': overnightFlight?.toMap(),
      'linkedActivityIds': linkedActivityIds,
      'isVisibleToGroup': isVisibleToGroup,
      if (groupId != null) 'groupId': groupId,
      if (ownerTripId != null) 'ownerTripId': ownerTripId,
      if (ownerPartyName != null) 'ownerPartyName': ownerPartyName,
      if (ownedByCoordinators) 'ownedByCoordinators': true,
      if (participantTripIds != null) 'participantTripIds': participantTripIds,
      if (excludedTripIds.isNotEmpty) 'excludedTripIds': excludedTripIds,
      if (promotedAt != null) 'promotedAt': promotedAt!.toIso8601String(),
      if (lastModifiedAt != null) 'lastModifiedAt': lastModifiedAt!.toIso8601String(),
      if (lastModifiedSource != null) 'lastModifiedSource': lastModifiedSource,
    };
  }

  factory Stay.fromMap(Map<String, dynamic> map) {
    return Stay(
      id: map['id'] as String? ?? '',
      tripId: map['tripId'] as String? ?? '',
      type: StayType.fromString(map['type'] as String?),
      name: map['name'] as String? ?? '',
      address: map['address'] as String?,
      checkInDate: DateTime.parse(map['checkInDate'] as String),
      checkInTime: map['checkInTime'] as String?,
      checkOutDate: DateTime.parse(map['checkOutDate'] as String),
      checkOutTime: map['checkOutTime'] as String?,
      confirmationCode: map['confirmationCode'] as String?,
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
      overnightFlight: map['overnightFlight'] != null
          ? Flight.fromMap(map['overnightFlight'] as Map<String, dynamic>)
          : null,
      linkedActivityIds: (map['linkedActivityIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      isVisibleToGroup: map['isVisibleToGroup'] as bool? ?? true,
      groupId: map['groupId'] as String?,
      ownerTripId: map['ownerTripId'] as String?,
      ownerPartyName: map['ownerPartyName'] as String?,
      ownedByCoordinators: map['ownedByCoordinators'] == true,
      participantTripIds: (map['participantTripIds'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
      excludedTripIds: (map['excludedTripIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      promotedAt: map['promotedAt'] != null
          ? DateTime.tryParse(map['promotedAt'].toString())
          : null,
      lastModifiedAt: map['lastModifiedAt'] != null
          ? DateTime.tryParse(map['lastModifiedAt'].toString())
          : null,
      lastModifiedSource: map['lastModifiedSource'] as String?,
    );
  }
}
