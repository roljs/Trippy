import 'attachment_meta.dart';
import '../core/utils/airport_timezone_helper.dart';

class Flight {
  final String id;
  final String tripId;
  final String airline;
  final String flightNumber;
  final String departureAirport;
  final String arrivalAirport;
  final DateTime departureTime;
  final DateTime arrivalTime;
  final bool isOvernight;
  final bool isNightStay;
  final bool isMainArrival;
  final bool isMainDeparture;
  final String? terminal;
  final String? gate;
  final String? seat;
  final String? bookingRef;
  final String? notes;
  final List<String> links;
  final List<String> attachments;
  final Map<String, AttachmentMeta> attachmentMeta;
  final List<String> linkedActivityIds;
  final bool isVisibleToGroup;
  final String? groupId;
  /// Where the user put it in the journey: `there`, `between` or `back`.
  /// Null to work it out from the trip.
  final String? journeyPart;
  final String? ownerTripId;
  final String? ownerPartyName;

  /// A plan of the group's coordinators, with no [ownerTripId]
  final bool ownedByCoordinators;
  final List<String>? participantTripIds;
  final List<String> excludedTripIds;
  final DateTime? promotedAt;
  final DateTime? lastModifiedAt;
  final String? lastModifiedSource; // 'ui' or 'mcp'

  const Flight({
    required this.id,
    required this.tripId,
    required this.airline,
    required this.flightNumber,
    required this.departureAirport,
    required this.arrivalAirport,
    required this.departureTime,
    required this.arrivalTime,
    this.isOvernight = false,
    bool isNightStay = false,
    this.isMainArrival = false,
    this.isMainDeparture = false,
    this.terminal,
    this.gate,
    this.seat,
    this.bookingRef,
    this.notes,
    this.links = const [],
    this.attachments = const [],
    this.attachmentMeta = const {},
    this.linkedActivityIds = const [],
    this.isVisibleToGroup = true,
    this.groupId,
    this.journeyPart,
    this.ownerTripId,
    this.ownerPartyName,
    this.ownedByCoordinators = false,
    this.participantTripIds,
    this.excludedTripIds = const [],
    this.promotedAt,
    this.lastModifiedAt,
    this.lastModifiedSource,
  }) : isNightStay = (isMainArrival || isMainDeparture) ? false : isNightStay;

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

  /// True if the flight spans into the next calendar day
  bool get spansAcrossDays {
    return isOvernight ||
        isNightStay ||
        arrivalTime.year != departureTime.year ||
        arrivalTime.month != departureTime.month ||
        arrivalTime.day != departureTime.day;
  }

  Duration get duration => AirportTimezoneHelper.calculateDuration(
        departureTime: departureTime,
        departureAirport: departureAirport,
        arrivalTime: arrivalTime,
        arrivalAirport: arrivalAirport,
      );

  Flight copyWith({
    String? id,
    String? tripId,
    String? airline,
    String? flightNumber,
    String? departureAirport,
    String? arrivalAirport,
    DateTime? departureTime,
    DateTime? arrivalTime,
    bool? isOvernight,
    bool? isNightStay,
    bool? isMainArrival,
    bool? isMainDeparture,
    String? terminal,
    String? gate,
    String? seat,
    String? bookingRef,
    String? notes,
    List<String>? links,
    List<String>? attachments,
    Map<String, AttachmentMeta>? attachmentMeta,
    List<String>? linkedActivityIds,
    bool? isVisibleToGroup,
    String? groupId,
    String? journeyPart,
    bool clearJourneyPart = false,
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
    final bool explicitNightStay = isNightStay == true;
    final bool newArrival = explicitNightStay ? false : (isMainArrival ?? this.isMainArrival);
    final bool newDeparture = explicitNightStay ? false : (isMainDeparture ?? this.isMainDeparture);
    final bool newNightStay = (newArrival || newDeparture) ? false : (isNightStay ?? this.isNightStay);

    return Flight(
      id: id ?? this.id,
      tripId: tripId ?? this.tripId,
      airline: airline ?? this.airline,
      flightNumber: flightNumber ?? this.flightNumber,
      departureAirport: departureAirport ?? this.departureAirport,
      arrivalAirport: arrivalAirport ?? this.arrivalAirport,
      departureTime: departureTime ?? this.departureTime,
      arrivalTime: arrivalTime ?? this.arrivalTime,
      isOvernight: isOvernight ?? this.isOvernight,
      isNightStay: newNightStay,
      isMainArrival: newArrival,
      isMainDeparture: newDeparture,
      terminal: terminal ?? this.terminal,
      gate: gate ?? this.gate,
      seat: seat ?? this.seat,
      bookingRef: bookingRef ?? this.bookingRef,
      notes: notes ?? this.notes,
      links: links ?? this.links,
      attachments: attachments ?? this.attachments,
      attachmentMeta: attachmentMeta ?? this.attachmentMeta,
      linkedActivityIds: linkedActivityIds ?? this.linkedActivityIds,
      isVisibleToGroup: isVisibleToGroup ?? this.isVisibleToGroup,
      groupId: clearGroupItemFields ? null : (groupId ?? this.groupId),
      journeyPart: clearJourneyPart ? null : (journeyPart ?? this.journeyPart),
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
      'airline': airline,
      'flightNumber': flightNumber,
      'departureAirport': departureAirport,
      'arrivalAirport': arrivalAirport,
      'departureTime': departureTime.toIso8601String(),
      'arrivalTime': arrivalTime.toIso8601String(),
      'isOvernight': isOvernight,
      'isNightStay': isNightStay,
      'isMainArrival': isMainArrival,
      'isMainDeparture': isMainDeparture,
      'terminal': terminal,
      'gate': gate,
      'seat': seat,
      'bookingRef': bookingRef,
      'notes': notes,
      'links': links,
      'attachments': attachments,
      if (attachmentMeta.isNotEmpty)
        'attachmentMeta': AttachmentMeta.mapToJson(attachmentMeta),
      'linkedActivityIds': linkedActivityIds,
      'isVisibleToGroup': isVisibleToGroup,
      if (groupId != null) 'groupId': groupId,
      if (journeyPart != null) 'journeyPart': journeyPart,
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

  factory Flight.fromMap(Map<String, dynamic> map) {
    return Flight(
      id: map['id'] as String? ?? '',
      tripId: map['tripId'] as String? ?? '',
      airline: map['airline'] as String? ?? '',
      flightNumber: map['flightNumber'] as String? ?? '',
      departureAirport: map['departureAirport'] as String? ?? '',
      arrivalAirport: map['arrivalAirport'] as String? ?? '',
      departureTime: DateTime.parse(map['departureTime'] as String),
      arrivalTime: DateTime.parse(map['arrivalTime'] as String),
      isOvernight: map['isOvernight'] as bool? ?? false,
      isNightStay: map['isNightStay'] as bool? ?? false,
      isMainArrival: map['isMainArrival'] as bool? ?? false,
      isMainDeparture: map['isMainDeparture'] as bool? ?? false,
      terminal: map['terminal'] as String?,
      gate: map['gate'] as String?,
      seat: map['seat'] as String?,
      bookingRef: map['bookingRef'] as String?,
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
      linkedActivityIds: (map['linkedActivityIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      isVisibleToGroup: map['isVisibleToGroup'] as bool? ?? true,
      groupId: map['groupId'] as String?,
      journeyPart: map['journeyPart'] as String?,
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
