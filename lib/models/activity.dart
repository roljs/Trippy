import 'attachment_meta.dart';

enum ActivityCategory {
  attraction,
  dining,
  transport,
  entertainment,
  stay,
  custom;

  String get displayName {
    switch (this) {
      case ActivityCategory.attraction:
        return 'Attraction';
      case ActivityCategory.dining:
        return 'Food & Dining';
      case ActivityCategory.transport:
        return 'Transport';
      case ActivityCategory.entertainment:
        return 'Entertainment';
      case ActivityCategory.stay:
        return 'Hotel & Stay';
      case ActivityCategory.custom:
        return 'Other';
    }
  }

  static ActivityCategory fromString(String? cat) {
    switch (cat?.toLowerCase()) {
      case 'dining':
        return ActivityCategory.dining;
      case 'flight':
      case 'transport':
        return ActivityCategory.transport;
      case 'entertainment':
        return ActivityCategory.entertainment;
      case 'stay':
      case 'hotel':
      case 'lodging':
        return ActivityCategory.stay;
      case 'custom':
        return ActivityCategory.custom;
      case 'attraction':
      default:
        return ActivityCategory.attraction;
    }
  }

  String toJson() => name;
}

enum BookingStatus {
  planned,
  booked,
  ticketed;

  String get displayName {
    switch (this) {
      case BookingStatus.planned:
        return 'Planned';
      case BookingStatus.booked:
        return 'Booked';
      case BookingStatus.ticketed:
        return 'Ticketed';
    }
  }

  static BookingStatus fromString(String? status) {
    switch (status?.toLowerCase()) {
      case 'booked':
      case 'confirmed':
      case 'reserved':
        return BookingStatus.booked;
      case 'ticketed':
        return BookingStatus.ticketed;
      case 'planned':
      default:
        return BookingStatus.planned;
    }
  }

  String toJson() => name;
}

class Activity {
  final String id;
  final String tripId;
  final DateTime date;
  final String startTime; // "HH:mm" (24-hour format)
  final String? endTime; // "HH:mm"
  final String title;
  final ActivityCategory category;
  final String? location;
  final List<String> locations;
  final BookingStatus bookingStatus;
  final String? confirmationRef;
  final String? ticketUrl;
  final String? notes;
  final List<String> links;
  final List<String> attachments;
  final Map<String, AttachmentMeta> attachmentMeta;
  final double? cost;
  final bool isCompleted;
  final String? stayId; // Optional link to a Stay
  final String? flightId; // Optional link to a Flight
  final String? mealType; // Optional tag: 'breakfast', 'lunch', 'dinner'
  final String? fromLocation; // For transport: departure place/address
  final String? toLocation; // For transport: destination place/address
  final String? transportDirection; // 'to_airport' or 'from_airport'
  final String? fromStayId; // If from is a linked stay
  final String? toStayId; // If to is a linked stay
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

  const Activity({
    required this.id,
    required this.tripId,
    required this.date,
    required this.startTime,
    this.endTime,
    required this.title,
    this.category = ActivityCategory.attraction,
    this.location,
    this.locations = const [],
    this.bookingStatus = BookingStatus.planned,
    this.confirmationRef,
    this.ticketUrl,
    this.notes,
    this.links = const [],
    this.attachments = const [],
    this.attachmentMeta = const {},
    this.cost,
    this.isCompleted = false,
    this.stayId,
    this.flightId,
    this.mealType,
    this.fromLocation,
    this.toLocation,
    this.transportDirection,
    this.fromStayId,
    this.toStayId,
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
  });

  bool get isGroupItem => groupId != null && groupId!.isNotEmpty;

  bool appliesToParty(String partyTripId) {
    if (excludedTripIds.contains(partyTripId)) return false;
    if (participantTripIds != null && !participantTripIds!.contains(partyTripId)) {
      return false;
    }
    return true;
  }

  /// All locations associated with this activity
  List<String> get allLocations {
    if (locations.isNotEmpty) return locations;
    if (location != null && location!.trim().isNotEmpty) return [location!.trim()];
    return const [];
  }

  /// Primary location (first location if multiple)
  String? get primaryLocation {
    if (location != null && location!.trim().isNotEmpty) return location;
    if (locations.isNotEmpty) return locations.first;
    return null;
  }

  /// Files and links together, as in the tab Docs & Links
  int get documentCount => attachments.length + links.length;

  bool get isModifiedByMcp => lastModifiedSource?.toLowerCase() == 'mcp';
  bool get isModifiedByUi => lastModifiedSource == null || lastModifiedSource?.toLowerCase() == 'ui';

  /// Combines date and startTime for accurate chronological sorting
  DateTime get startDateTime {
    final parts = startTime.split(':');
    final hour = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 0 : 0;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return DateTime(date.year, date.month, date.day, hour, minute);
  }

  /// True if this transport activity is directed to the airport
  bool get isToAirport =>
      transportDirection == 'to_airport' ||
      (transportDirection == null &&
          flightId != null &&
          (id.contains('dep_xfer') ||
              title.toLowerCase().contains('to airport') ||
              (notes?.toLowerCase().contains('to airport') ?? false)));

  /// True if this transport activity is directed from the airport
  bool get isFromAirport =>
      transportDirection == 'from_airport' ||
      (transportDirection == null &&
          flightId != null &&
          (id.contains('arr_xfer') ||
              title.toLowerCase().contains('from airport') ||
              (notes?.toLowerCase().contains('from airport') ?? false)));

  /// Effective from location with fallback if stored in location
  String? get effectiveFromLocation {
    if (fromLocation != null && fromLocation!.isNotEmpty) return fromLocation;
    if (category == ActivityCategory.transport && location != null && location!.contains(' → ')) {
      return location!.split(' → ').first.trim();
    }
    return fromLocation;
  }

  /// Effective to location with fallback if stored in location
  String? get effectiveToLocation {
    if (toLocation != null && toLocation!.isNotEmpty) return toLocation;
    if (category == ActivityCategory.transport && location != null && location!.contains(' → ')) {
      return location!.split(' → ').last.trim();
    }
    return toLocation;
  }

  Activity copyWith({
    String? id,
    String? tripId,
    DateTime? date,
    String? startTime,
    String? endTime,
    String? title,
    ActivityCategory? category,
    String? location,
    List<String>? locations,
    BookingStatus? bookingStatus,
    String? confirmationRef,
    String? ticketUrl,
    String? notes,
    List<String>? links,
    List<String>? attachments,
    Map<String, AttachmentMeta>? attachmentMeta,
    double? cost,
    bool? isCompleted,
    String? stayId,
    bool clearStayId = false,
    String? flightId,
    bool clearFlightId = false,
    String? mealType,
    bool clearMealType = false,
    String? fromLocation,
    String? toLocation,
    String? transportDirection,
    String? fromStayId,
    bool clearFromStayId = false,
    String? toStayId,
    bool clearToStayId = false,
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
    final effectiveLocations = locations ?? this.locations;
    final effectiveLocation = location ??
        (locations != null && locations.isNotEmpty
            ? locations.first
            : this.location);

    return Activity(
      id: id ?? this.id,
      tripId: tripId ?? this.tripId,
      date: date ?? this.date,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      title: title ?? this.title,
      category: category ?? this.category,
      location: effectiveLocation,
      locations: effectiveLocations,
      bookingStatus: bookingStatus ?? this.bookingStatus,
      confirmationRef: confirmationRef ?? this.confirmationRef,
      ticketUrl: ticketUrl ?? this.ticketUrl,
      notes: notes ?? this.notes,
      links: links ?? this.links,
      attachments: attachments ?? this.attachments,
      attachmentMeta: attachmentMeta ?? this.attachmentMeta,
      cost: cost ?? this.cost,
      isCompleted: isCompleted ?? this.isCompleted,
      stayId: clearStayId ? null : (stayId ?? this.stayId),
      flightId: clearFlightId ? null : (flightId ?? this.flightId),
      mealType: clearMealType ? null : (mealType ?? this.mealType),
      fromLocation: fromLocation ?? this.fromLocation,
      toLocation: toLocation ?? this.toLocation,
      transportDirection: transportDirection ?? this.transportDirection,
      fromStayId: clearFromStayId ? null : (fromStayId ?? this.fromStayId),
      toStayId: clearToStayId ? null : (toStayId ?? this.toStayId),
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
      'date': date.toIso8601String(),
      'startTime': startTime,
      'endTime': endTime,
      'title': title,
      'category': category.toJson(),
      'location': location,
      if (locations.isNotEmpty) 'locations': locations,
      'bookingStatus': bookingStatus.toJson(),
      'confirmationRef': confirmationRef,
      'ticketUrl': ticketUrl,
      'notes': notes,
      'links': links,
      'attachments': attachments,
      if (attachmentMeta.isNotEmpty)
        'attachmentMeta': AttachmentMeta.mapToJson(attachmentMeta),
      'cost': cost,
      'isCompleted': isCompleted,
      if (stayId != null) 'stayId': stayId,
      if (flightId != null) 'flightId': flightId,
      if (mealType != null) 'mealType': mealType,
      if (fromLocation != null) 'fromLocation': fromLocation,
      if (toLocation != null) 'toLocation': toLocation,
      if (transportDirection != null) 'transportDirection': transportDirection,
      if (fromStayId != null) 'fromStayId': fromStayId,
      if (toStayId != null) 'toStayId': toStayId,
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

  factory Activity.fromMap(Map<String, dynamic> map) {
    final rawLocations = (map['locations'] as List<dynamic>?)
        ?.map((e) => e.toString())
        .toList();
    final singleLoc = map['location'] as String?;
    final resolvedLocations = rawLocations ??
        (singleLoc != null && singleLoc.isNotEmpty ? [singleLoc] : const <String>[]);
    final resolvedLocation = singleLoc ??
        (resolvedLocations.isNotEmpty ? resolvedLocations.first : null);

    return Activity(
      id: map['id'] as String? ?? '',
      tripId: map['tripId'] as String? ?? '',
      date: DateTime.parse(map['date'] as String),
      startTime: map['startTime'] as String? ?? '09:00',
      endTime: map['endTime'] as String?,
      title: map['title'] as String? ?? '',
      category: ActivityCategory.fromString(map['category'] as String?),
      location: resolvedLocation,
      locations: resolvedLocations,
      bookingStatus: BookingStatus.fromString(map['bookingStatus'] as String?),
      confirmationRef: map['confirmationRef'] as String?,
      ticketUrl: map['ticketUrl'] as String?,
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
      cost: (map['cost'] as num?)?.toDouble(),
      isCompleted: map['isCompleted'] as bool? ?? false,
      stayId: map['stayId'] as String?,
      flightId: map['flightId'] as String?,
      mealType: map['mealType'] as String?,
      fromLocation: map['fromLocation'] as String?,
      toLocation: map['toLocation'] as String?,
      transportDirection: map['transportDirection'] as String?,
      fromStayId: map['fromStayId'] as String?,
      toStayId: map['toStayId'] as String?,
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

