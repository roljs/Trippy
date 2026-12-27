import '../core/utils/countries.dart';
import 'attachment_meta.dart';
import 'group_trip.dart';
import 'member_role.dart';
import 'trip_coordination.dart';

class Trip {
  final String id;
  final String title;
  final String destination;
  final DateTime startDate;
  final DateTime endDate;
  final String? coverImageUrl;
  final String ownerId;
  final String inviteCode; // e.g. "TYO-8821"
  final MemberRole defaultInviteRole; // Role assigned to users joining with inviteCode
  final Map<String, MemberRole> members; // userId -> MemberRole
  final Map<String, List<String>> dayLocations; // "YYYY-MM-DD" -> List of location names

  /// "YYYY-MM-DD" -> codes of countries, the main one first. Days without an
  /// entry follow from the plans; see `countriesByDay`.
  final Map<String, List<String>> dayCountries;
  final String? startLocation; // e.g. "San Francisco" or origin city
  final String? endLocation; // e.g. "San Francisco" or return city
  final String? notes;
  final List<String> links;
  final List<String> attachments;
  final Map<String, AttachmentMeta> attachmentMeta;
  final String? groupId;
  final String? groupPartyName;
  final String? groupPartyColor;
  final GroupVisibilityDefault groupDefaultVisibility;
  final List<String> groupMemberUserIds;

  /// Its owner lets the coordinators of the group manage it
  final bool isCoordinated;

  /// Members who are here as coordinators, not to travel
  final List<String> coordinatorIds;

  /// Whom the trip is for, if somebody else plans it
  final List<Traveler> travelers;

  /// Who joined as which of [travelers]: user ID to the ID of the traveler
  final Map<String, String> travelerUserIds;

  /// Ways that this trip does without: `there` or `back`
  final List<String> journeyNotNeeded;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastModifiedAt;
  final String? lastModifiedSource; // 'ui' or 'mcp'

  const Trip({
    required this.id,
    required this.title,
    required this.destination,
    required this.startDate,
    required this.endDate,
    this.coverImageUrl,
    required this.ownerId,
    required this.inviteCode,
    this.defaultInviteRole = MemberRole.editor,
    required this.members,
    this.dayLocations = const {},
    this.dayCountries = const {},
    this.startLocation,
    this.endLocation,
    this.notes,
    this.links = const [],
    this.attachments = const [],
    this.attachmentMeta = const {},
    this.groupId,
    this.groupPartyName,
    this.groupPartyColor,
    this.groupDefaultVisibility = GroupVisibilityDefault.shared,
    this.groupMemberUserIds = const [],
    this.isCoordinated = false,
    this.coordinatorIds = const [],
    this.travelers = const [],
    this.travelerUserIds = const {},
    this.journeyNotNeeded = const [],
    required this.createdAt,
    required this.updatedAt,
    this.lastModifiedAt,
    this.lastModifiedSource,
  });

  bool get isInGroup => groupId != null && groupId!.isNotEmpty;

  bool get isModifiedByMcp => lastModifiedSource?.toLowerCase() == 'mcp';
  bool get isModifiedByUi => lastModifiedSource == null || lastModifiedSource?.toLowerCase() == 'ui';

  /// Total days in the trip (inclusive of start and end dates)
  int get daysCount {
    final sUtc = DateTime.utc(startDate.year, startDate.month, startDate.day);
    final eUtc = DateTime.utc(endDate.year, endDate.month, endDate.day);
    return eUtc.difference(sUtc).inDays + 1;
  }

  /// Generates a list of all normalized dates (one for each consecutive day)
  List<DateTime> get daysList {
    final list = <DateTime>[];
    for (int i = 0; i < daysCount; i++) {
      list.add(DateTime(startDate.year, startDate.month, startDate.day + i));
    }
    return list;
  }

  static String dateToKey(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  List<String>? getCustomLocationsForDate(DateTime d) {
    final key = dateToKey(d);
    final locs = dayLocations[key];
    if (locs != null && locs.isNotEmpty) {
      return List<String>.unmodifiable(locs);
    }
    return null;
  }

  /// Those that somebody chose for the day, the main one first
  List<String> countriesOn(DateTime d) =>
      dayCountries[dateToKey(d)] ?? const [];

  MemberRole? getRole(String userId) {
    if (userId == ownerId) return MemberRole.owner;
    return members[userId];
  }

  bool canUserEdit(String userId) {
    final role = getRole(userId);
    return role != null && role.canEdit;
  }

  Trip copyWith({
    String? id,
    String? title,
    String? destination,
    DateTime? startDate,
    DateTime? endDate,
    String? coverImageUrl,
    String? ownerId,
    String? inviteCode,
    MemberRole? defaultInviteRole,
    Map<String, MemberRole>? members,
    Map<String, List<String>>? dayLocations,
    Map<String, List<String>>? dayCountries,
    String? startLocation,
    String? endLocation,
    String? notes,
    List<String>? links,
    List<String>? attachments,
    Map<String, AttachmentMeta>? attachmentMeta,
    String? groupId,
    String? groupPartyName,
    String? groupPartyColor,
    GroupVisibilityDefault? groupDefaultVisibility,
    List<String>? groupMemberUserIds,
    bool clearGroup = false,
    bool? isCoordinated,
    List<String>? coordinatorIds,
    List<Traveler>? travelers,
    Map<String, String>? travelerUserIds,
    List<String>? journeyNotNeeded,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastModifiedAt,
    String? lastModifiedSource,
  }) {
    return Trip(
      id: id ?? this.id,
      title: title ?? this.title,
      destination: destination ?? this.destination,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      coverImageUrl: coverImageUrl ?? this.coverImageUrl,
      ownerId: ownerId ?? this.ownerId,
      inviteCode: inviteCode ?? this.inviteCode,
      defaultInviteRole: defaultInviteRole ?? this.defaultInviteRole,
      members: members ?? this.members,
      dayLocations: dayLocations ?? this.dayLocations,
      dayCountries: dayCountries ?? this.dayCountries,
      startLocation: startLocation ?? this.startLocation,
      endLocation: endLocation ?? this.endLocation,
      notes: notes ?? this.notes,
      links: links ?? this.links,
      attachments: attachments ?? this.attachments,
      attachmentMeta: attachmentMeta ?? this.attachmentMeta,
      groupId: clearGroup ? null : (groupId ?? this.groupId),
      groupPartyName: clearGroup ? null : (groupPartyName ?? this.groupPartyName),
      groupPartyColor: clearGroup ? null : (groupPartyColor ?? this.groupPartyColor),
      groupDefaultVisibility: clearGroup
          ? GroupVisibilityDefault.shared
          : (groupDefaultVisibility ?? this.groupDefaultVisibility),
      groupMemberUserIds: clearGroup
          ? const []
          : (groupMemberUserIds ?? this.groupMemberUserIds),
      isCoordinated: isCoordinated ?? this.isCoordinated,
      coordinatorIds: coordinatorIds ?? this.coordinatorIds,
      travelers: travelers ?? this.travelers,
      travelerUserIds: travelerUserIds ?? this.travelerUserIds,
      journeyNotNeeded: journeyNotNeeded ?? this.journeyNotNeeded,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastModifiedAt: lastModifiedAt ?? this.lastModifiedAt,
      lastModifiedSource: lastModifiedSource ?? this.lastModifiedSource,
    );
  }

  /// Leaves out what is no country, as from a file somebody changed
  static Map<String, List<String>> _countriesFrom(Object? value) {
    final days = <String, List<String>>{};
    for (final MapEntry(:key, :value) in (value is Map ? value : {}).entries) {
      final codes = {
        for (final code in value is List ? value : const [])
          ?Country.byCode('$code')?.code,
      };
      if (codes.isNotEmpty) days['$key'] = codes.toList();
    }
    return days;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'destination': destination,
      'startDate': startDate.toIso8601String(),
      'endDate': endDate.toIso8601String(),
      'coverImageUrl': coverImageUrl,
      'ownerId': ownerId,
      'inviteCode': inviteCode,
      'defaultInviteRole': defaultInviteRole.toJson(),
      'members': members.map((key, value) => MapEntry(key, value.toJson())),
      'memberIds': <String>{ownerId, ...members.keys}.toList(),
      'dayLocations': dayLocations.map((k, v) => MapEntry(k, List<dynamic>.from(v))),
      if (dayCountries.isNotEmpty) 'dayCountries': dayCountries,
      if (startLocation != null) 'startLocation': startLocation,
      if (endLocation != null) 'endLocation': endLocation,
      if (notes != null) 'notes': notes,
      'links': links,
      'attachments': attachments,
      if (attachmentMeta.isNotEmpty)
        'attachmentMeta': AttachmentMeta.mapToJson(attachmentMeta),
      if (groupId != null) 'groupId': groupId,
      if (groupPartyName != null) 'groupPartyName': groupPartyName,
      if (groupPartyColor != null) 'groupPartyColor': groupPartyColor,
      if (groupId != null) 'groupDefaultVisibility': groupDefaultVisibility.toJson(),
      if (groupMemberUserIds.isNotEmpty) 'groupMemberUserIds': groupMemberUserIds,
      if (isCoordinated) 'isCoordinated': true,
      if (coordinatorIds.isNotEmpty) 'coordinatorIds': coordinatorIds,
      if (travelers.isNotEmpty)
        'travelers': [for (final t in travelers) t.toMap()],
      if (travelerUserIds.isNotEmpty) 'travelerUserIds': travelerUserIds,
      if (journeyNotNeeded.isNotEmpty) 'journeyNotNeeded': journeyNotNeeded,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      if (lastModifiedAt != null) 'lastModifiedAt': lastModifiedAt!.toIso8601String(),
      if (lastModifiedSource != null) 'lastModifiedSource': lastModifiedSource,
    };
  }

  factory Trip.fromMap(Map<String, dynamic> map) {
    final rawMembers = map['members'] as Map<String, dynamic>? ?? {};
    final parsedMembers = rawMembers.map(
      (key, value) => MapEntry(
        key,
        MemberRole.fromString(value as String?),
      ),
    );

    final rawDayLocations = map['dayLocations'] as Map<String, dynamic>? ?? {};
    final parsedDayLocations = rawDayLocations.map(
      (key, value) => MapEntry(
        key,
        (value as List<dynamic>?)?.map((e) => e.toString()).toList() ?? <String>[],
      ),
    );

    return Trip(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      destination: map['destination'] as String? ?? '',
      startDate: DateTime.parse(map['startDate'] as String),
      endDate: DateTime.parse(map['endDate'] as String),
      coverImageUrl: map['coverImageUrl'] as String?,
      ownerId: map['ownerId'] as String? ?? '',
      inviteCode: map['inviteCode'] as String? ?? '',
      defaultInviteRole: MemberRole.fromString(map['defaultInviteRole'] as String?),
      members: parsedMembers,
      dayLocations: parsedDayLocations,
      dayCountries: _countriesFrom(map['dayCountries']),
      startLocation: map['startLocation'] as String?,
      endLocation: map['endLocation'] as String?,
      notes: map['notes'] as String?,
      links: (map['links'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
      attachments: (map['attachments'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
      attachmentMeta: AttachmentMeta.mapFrom(map['attachmentMeta']),
      groupId: map['groupId'] as String?,
      groupPartyName: map['groupPartyName'] as String?,
      groupPartyColor: map['groupPartyColor'] as String?,
      groupDefaultVisibility:
          GroupVisibilityDefault.fromString(map['groupDefaultVisibility'] as String?),
      groupMemberUserIds: (map['groupMemberUserIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      isCoordinated: map['isCoordinated'] == true,
      coordinatorIds: [
        for (final id in map['coordinatorIds'] as List? ?? const []) '$id',
      ],
      travelers: Traveler.listFrom(map['travelers']),
      travelerUserIds: {
        for (final e in (map['travelerUserIds'] as Map? ?? const {}).entries)
          '${e.key}': '${e.value}',
      },
      journeyNotNeeded: [
        for (final way in map['journeyNotNeeded'] as List? ?? const []) '$way',
      ],
      createdAt: DateTime.parse(map['createdAt'] as String),
      updatedAt: DateTime.parse(map['updatedAt'] as String),
      lastModifiedAt: map['lastModifiedAt'] != null
          ? DateTime.tryParse(map['lastModifiedAt'].toString())
          : (map['updatedAt'] != null ? DateTime.tryParse(map['updatedAt'].toString()) : null),
      lastModifiedSource: map['lastModifiedSource'] as String?,
    );
  }
}
