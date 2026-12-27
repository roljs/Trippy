import '../core/utils/countries.dart';
import 'group_trip.dart';
import 'trip.dart';
import 'trip_coordination.dart';

/// Kinds of travel documents. The order is that of the app.
enum TravelDocumentKind {
  passport('passport', 'Passport'),
  visa('visa', 'Visa'),

  /// Also entry letters and electronic travel authorizations, by its title
  entryForm('entry_form', 'Entry form'),
  insurance('insurance', 'Insurance'),
  other('other', 'Document');

  final String id;
  final String label;
  const TravelDocumentKind(this.id, this.label);

  static TravelDocumentKind? of(Object? id) =>
      values.where((k) => k.id == id).firstOrNull;
}

/// Names of entry documents that people know by different words
const entryFormTitles = ['Entry form', 'ETA', 'Entry letter'];

/// A passport in somebody's account, or a passport, visa or other document in
/// a trip. Number, birth date and file are not here: only the server has them,
/// and gives them out after checking who asks.
class TravelDocument {
  final String id;

  /// Null in an account
  final String? tripId;
  final TravelDocumentKind kind;

  /// What the user named it. Empty for a passport or visa.
  final String title;

  /// Whom it is for on the trip
  final String travelerId;

  /// Whom it is for in an account. Empty for the user.
  final String personName;

  /// Codes of the countries it counts for
  final List<String> countries;

  /// It counts for every country that has no other passport or document
  final bool isForWholeTrip;

  final String fullName;
  final String? nationality;
  final String? issuingCountry;
  final DateTime? issuedOn;
  final DateTime? validUntil;
  final bool hasNumber;
  final bool hasBirthDate;

  /// Null without a file
  final String? fileName;
  final String? fileType;

  /// The account and passport that this is a copy of
  final String? sourceUserId;
  final String? sourcePassportId;

  /// Whom the traveler knows to be able to open it
  final List<String> knownUserIds;
  final bool isByAssistant;
  final DateTime updatedAt;

  const TravelDocument({
    required this.id,
    this.tripId,
    required this.kind,
    this.title = '',
    this.travelerId = '',
    this.personName = '',
    this.countries = const [],
    this.isForWholeTrip = false,
    this.fullName = '',
    this.nationality,
    this.issuingCountry,
    this.issuedOn,
    this.validUntil,
    this.hasNumber = false,
    this.hasBirthDate = false,
    this.fileName,
    this.fileType,
    this.sourceUserId,
    this.sourcePassportId,
    this.knownUserIds = const [],
    this.isByAssistant = false,
    required this.updatedAt,
  });

  bool get isPassport => kind == TravelDocumentKind.passport;
  bool get hasFile => fileType != null;
  bool get isUsed => isForWholeTrip || countries.isNotEmpty;

  /// `US passport`, `Visa`, or the name the user gave it
  String get name {
    if (title.isNotEmpty) return title;
    final country = nationality;
    return isPassport && country != null
        ? '${_shortNames[country] ?? Country.nameOf(country)} passport'
        : kind.label;
  }

  static const _shortNames = {'US': 'US', 'GB': 'UK', 'AE': 'UAE'};

  TravelDocument copyWith({
    List<String>? countries,
    bool? isForWholeTrip,
    List<String>? knownUserIds,
  }) =>
      TravelDocument.fromMap({
        ...toMap(),
        'countries': countries ?? this.countries,
        'isForWholeTrip': isForWholeTrip ?? this.isForWholeTrip,
        'knownUserIds': knownUserIds ?? this.knownUserIds,
      });

  Map<String, Object?> toMap() => {
        'id': id,
        'tripId': ?tripId,
        'kind': kind.id,
        'title': title,
        'travelerId': travelerId,
        'personName': personName,
        'countries': countries,
        'isForWholeTrip': isForWholeTrip,
        'fullName': fullName,
        'nationality': ?nationality,
        'issuingCountry': ?issuingCountry,
        'issuedOn': ?dateText(issuedOn),
        'validUntil': ?dateText(validUntil),
        'hasNumber': hasNumber,
        'hasBirthDate': hasBirthDate,
        'fileName': ?fileName,
        'fileType': ?fileType,
        'sourceUserId': ?sourceUserId,
        'sourcePassportId': ?sourcePassportId,
        'knownUserIds': knownUserIds,
        'isByAssistant': isByAssistant,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory TravelDocument.fromMap(Map<String, dynamic> map) => TravelDocument(
        id: '${map['id']}',
        tripId: map['tripId'] as String?,
        kind: TravelDocumentKind.of(map['kind']) ?? TravelDocumentKind.other,
        title: map['title'] as String? ?? '',
        travelerId: map['travelerId'] as String? ?? '',
        personName: map['personName'] as String? ?? '',
        countries: _texts(map['countries']),
        isForWholeTrip: map['isForWholeTrip'] == true,
        fullName: map['fullName'] as String? ?? '',
        nationality: map['nationality'] as String?,
        issuingCountry: map['issuingCountry'] as String?,
        issuedOn: DateTime.tryParse('${map['issuedOn']}'),
        validUntil: DateTime.tryParse('${map['validUntil']}'),
        hasNumber: map['hasNumber'] == true,
        hasBirthDate: map['hasBirthDate'] == true,
        fileName: map['fileName'] as String?,
        fileType: map['fileType'] as String?,
        sourceUserId: map['sourceUserId'] as String?,
        sourcePassportId: map['sourcePassportId'] as String?,
        knownUserIds: _texts(map['knownUserIds']),
        isByAssistant: map['isByAssistant'] == true,
        updatedAt: DateTime.tryParse('${map['updatedAt']}') ?? DateTime(2000),
      );

  static String? dateText(DateTime? date) =>
      date == null ? null : Trip.dateToKey(date);
}

List<String> _texts(Object? value) =>
    [for (final v in value is List ? value : const []) '$v'];

/// What only the server gives out, one document at a time
typedef PassportSecrets = ({String? number, DateTime? birthDate});

/// What people set that a country asks for. Trippy does not know it itself.
class EntryRule {
  final String country;

  /// Nationality to whether a visa is needed. Not set where it is missing.
  final Map<String, bool> visa;

  /// The same for single travelers. Only on trips, as others read the group's.
  final Map<String, bool> visaOfTraveler;

  /// How long passports must be valid after leaving. Null if not set.
  final int? validMonths;

  /// Names of other documents that are needed. Null if not set.
  final List<String>? otherDocuments;

  /// What an assistant set and nobody confirmed yet, with where it is from:
  /// nationalities, IDs of travelers, [validMonthsKey], [otherDocumentsKey]
  final Map<String, String> toCheck;

  const EntryRule({
    required this.country,
    this.visa = const {},
    this.visaOfTraveler = const {},
    this.validMonths,
    this.otherDocuments,
    this.toCheck = const {},
  });

  static const validMonthsKey = 'validMonths';
  static const otherDocumentsKey = 'otherDocuments';

  bool get isEmpty =>
      visa.isEmpty &&
      visaOfTraveler.isEmpty &&
      validMonths == null &&
      otherDocuments == null;

  EntryRule copyWith({
    Map<String, bool>? visa,
    Map<String, bool>? visaOfTraveler,
    int? validMonths,
    List<String>? otherDocuments,
    Map<String, String>? toCheck,
  }) =>
      EntryRule(
        country: country,
        visa: visa ?? this.visa,
        visaOfTraveler: visaOfTraveler ?? this.visaOfTraveler,
        validMonths: validMonths ?? this.validMonths,
        otherDocuments: otherDocuments ?? this.otherDocuments,
        toCheck: toCheck ?? this.toCheck,
      );

  /// This rule of a trip, with that of its group where it says nothing
  EntryRule over(EntryRule? ofGroup) {
    if (ofGroup == null) return this;
    return EntryRule(
      country: country,
      visa: {...ofGroup.visa, ...visa},
      visaOfTraveler: visaOfTraveler,
      validMonths: validMonths ?? ofGroup.validMonths,
      otherDocuments: otherDocuments ?? ofGroup.otherDocuments,
      toCheck: {
        for (final MapEntry(:key, :value) in ofGroup.toCheck.entries)
          if (switch (key) {
            validMonthsKey => validMonths == null,
            otherDocumentsKey => otherDocuments == null,
            _ => !visa.containsKey(key),
          })
            key: value,
        ...toCheck,
      },
    );
  }

  Map<String, Object?> toMap() => {
        'country': country,
        'visa': visa,
        'visaOfTraveler': visaOfTraveler,
        'validMonths': ?validMonths,
        'otherDocuments': ?otherDocuments,
        'toCheck': toCheck,
      };

  factory EntryRule.fromMap(String country, Map<String, dynamic> map) {
    Map<String, bool> yesNo(Object? value) => {
          for (final e in (value is Map ? value : const {}).entries)
            if (e.value is bool) '${e.key}': e.value as bool,
        };
    return EntryRule(
      country: country,
      visa: yesNo(map['visa']),
      visaOfTraveler: yesNo(map['visaOfTraveler']),
      validMonths: map['validMonths'] as int?,
      otherDocuments:
          map['otherDocuments'] == null ? null : _texts(map['otherDocuments']),
      toCheck: {
        for (final e
            in (map['toCheck'] is Map ? map['toCheck'] as Map : const {})
                .entries)
          '${e.key}': '${e.value}',
      },
    );
  }
}

/// Rules by country, those of the trip before those of its group
Map<String, EntryRule> mergeRules(
        Map<String, EntryRule> ofTrip, Map<String, EntryRule> ofGroup) =>
    {
      ...ofGroup,
      for (final e in ofTrip.entries) e.key: e.value.over(ofGroup[e.key]),
    };

/// Somebody a trip needs documents for
typedef DocumentTraveler = ({String id, String name, String? userId});

extension DocumentAccess on Trip {
  /// The named travelers. A trip without names has one for each member who is
  /// not only there to coordinate it, with the ID of the user.
  List<DocumentTraveler> get documentTravelers {
    if (travelers.isNotEmpty) {
      return [
        for (final t in travelers)
          (id: t.id, name: t.name, userId: userIdsOf(t.id).firstOrNull),
      ];
    }
    final ids = {ownerId, ...members.keys}
        .where((id) => id == ownerId || !coordinatorIds.contains(id))
        .toList();
    return [
      for (final (i, id) in ids.indexed)
        (
          id: id,
          name: ids.length == 1 && (groupPartyName ?? '').isNotEmpty
              ? groupPartyName!
              : 'Traveler ${i + 1}',
          userId: id
        ),
    ];
  }

  /// Whom [userId] is on this trip. Null for its coordinators.
  String? travelerIdOf(String userId) {
    if (getRole(userId) == null) return null;
    if (travelers.isEmpty) {
      return isCoordinatedBy(userId) && userId != ownerId ? null : userId;
    }
    return travelerUserIds[userId];
  }

  /// Everyone who can open the documents of [travelerId]: Owner, Editors with
  /// the coordinators, and the traveler
  Set<String> documentReaders(String travelerId) => {
        for (final id in {ownerId, ...members.keys})
          if (canUserEdit(id) || travelerIdOf(id) == travelerId) id,
      };

  /// [userIds] in words, such as `Sam, Ana and 1 other Editor`
  List<String> namesOf(Iterable<String> userIds, TripGroup? group) {
    final names = <String>[];
    var others = 0;
    for (final id in userIds) {
      final traveler =
          travelers.where((t) => t.id == travelerUserIds[id]).firstOrNull;
      if (traveler != null) {
        names.add(traveler.name);
      } else if (group != null && group.isCoordinator(id)) {
        names.add(group.coordinatorName(id));
      } else {
        others++;
      }
    }
    return [
      ...names,
      if (others > 0)
        names.isEmpty
            ? (others == 1 ? '1 person on this trip' : '$others people on this trip')
            : (others == 1 ? '1 other person' : '$others other people'),
    ];
  }
}
