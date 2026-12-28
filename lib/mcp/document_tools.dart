import 'dart:io';
import 'dart:typed_data';

import '../core/logistics/document_checks.dart';
import '../core/logistics/group_documents.dart';
import '../core/logistics/group_logistics.dart';
import '../core/logistics/trip_countries.dart';
import '../core/utils/countries.dart';
import '../models/models.dart';
import 'access_requests.dart';
import 'firestore_rest_client.dart';
import 'group_plan_tools.dart';
import 'group_store.dart';
import 'travel_document_store.dart';

/// The tools for passports, visas and other travel documents.
///
/// An assistant can add numbers, birth dates and files, but never gets them
/// back: whatever it knows can end up where somebody else reads it.
/// [describe] is the only place that decides what it is told.
class DocumentTools {
  final GroupStore store;
  final TravelDocumentStore documents;
  final GroupPlanTools plans;

  DocumentTools(this.store, {bool isGuest = false})
      : documents =
            TravelDocumentStore(store, isGuest: isGuest, isAssistant: true),
        plans = GroupPlanTools(store);

  FirestoreRestClient get _db => store.db;
  String get _me => store.userId;

  // --- What assistants are told ---

  Map<String, Object?> describe(TravelDocument d) => {
        'documentId': d.id,
        'kind': d.kind.id,
        'name': d.name,
        if (d.tripId != null) 'travelerId': d.travelerId,
        if (d.tripId == null && d.personName.isNotEmpty) 'for': d.personName,
        if (d.tripId != null)
          'countries': d.isForWholeTrip
              ? 'whole trip'
              : [for (final c in d.countries) Country.nameOf(c)],
        'nationality': ?d.nationality,
        'validUntil': ?TravelDocument.dateText(d.validUntil),
        if (d.isPassport) 'hasNumber': d.hasNumber,
        if (d.isPassport) 'hasBirthDate': d.hasBirthDate,
        'hasFile': d.hasFile,
        if (d.sourceUserId == _me) 'fromPassportId': ?d.sourcePassportId,
      };

  static Map<String, Object?> _country(CountryDocuments c) => {
        'country': c.visit.name,
        'code': c.visit.code,
        'dates': [
          for (final p in c.visit.periods)
            {'from': dayText(p.from), 'until': dayText(p.until)},
        ],
        'missing': c.open,
        'documents': [
          for (final check in c.checks)
            {
              'name': check.title,
              'kind': check.kind.id,
              'status': check.status.name,
              if (check.detail.isNotEmpty) 'detail': check.detail,
              'documentId': ?check.document?.id,
            },
        ],
      };

  static Map<String, Object?> _rule(EntryRule rule) => {
        'country': Country.nameOf(rule.country),
        'visaNeeded': rule.visa,
        if (rule.visaOfTraveler.isNotEmpty)
          'visaNeededOfTravelers': rule.visaOfTraveler,
        'passportValidMonths': ?rule.validMonths,
        'otherDocuments': ?rule.otherDocuments,
        // What people did not confirm yet, with its source
        if (rule.toCheck.isNotEmpty) 'toConfirm': rule.toCheck,
      };

  // --- Reading ---

  Future<Map<String, EntryRule>> _rules(String path) async => {
        for (final doc in await _db.listDocuments('$path/entry_rules'))
          doc.path.split('/').last:
              EntryRule.fromMap(doc.path.split('/').last, doc.data),
      };

  Future<Map<String, Object?>> list(Map<String, dynamic> args) async {
    if (args['tripId'] == null) {
      final all = await documents.passports();
      return {
        'passports': [for (final p in all) describe(p)],
        if (documents.isGuest)
          'note': 'The user is a guest. Passports need an account.',
      };
    }
    final trip = (await store.tripIn(args)).value;
    final manages = await documents.mayManage(trip);
    final mine = trip.travelerIdOf(_me);
    if (!manages && mine == null) {
      throw const ToolProblem('Permission denied: only the Owner, Editors and '
          'the traveler can see travel documents.');
    }
    final groupId = trip.isInGroup ? trip.groupId : null;
    final group = groupId == null ? null : (await store.group(groupId))?.value;
    final (party, found, own, ofGroup) = await (
      plans.plansOf(trip, group),
      documents.ofTrip(trip),
      _rules('trips/${trip.id}'),
      groupId == null
          ? Future.value(const <String, EntryRule>{})
          : _rules('trip_groups/$groupId'),
    ).wait;
    final rules = mergeRules(own, ofGroup);
    return {
      'tripId': trip.id,
      'title': trip.titleFor(_me),
      'travelers': [
        for (final t in _travelers(trip, party, found, rules))
          if (manages || t.traveler.id == mine)
            {
              'travelerId': t.traveler.id,
              'name': t.name,
              'canOpen': _names(trip, group, trip.documentReaders(t.traveler.id)),
              'countries': [for (final c in t.countries) _country(c)],
              'documents': [for (final d in t.documents) describe(d)],
            },
      ],
      'countryNeeds': [for (final rule in rules.values) _rule(rule)],
    };
  }

  static List<TravelerDocuments> _travelers(Trip trip, PartyPlans party,
      List<TravelDocument> found, Map<String, EntryRule> rules) {
    final visits = visitsOf(countriesByDay(trip,
        stays: party.stays,
        flights: party.flights,
        activities: party.activities));
    return [
      for (final t in trip.documentTravelers)
        TravelerDocuments(
          party: party,
          traveler: t,
          countries: checkCountries(visits, t.id, found, rules),
          documents: [
            for (final d in found)
              if (d.travelerId == t.id) d,
          ],
        ),
    ];
  }

  /// Who can open documents, the user as "you"
  static const _you = 'the user';
  List<String> _names(Trip trip, TripGroup? group, Iterable<String> userIds) => [
        if (userIds.contains(_me)) _you,
        ...trip.namesOf(userIds.where((id) => id != _me), group),
      ];

  // --- Logistics ---

  /// Everybody in [parties] whose documents the user may see, with who is
  /// left out. The same as Countries and Documents in the app.
  Future<
      ({
        List<TravelerDocuments> travelers,
        List<PartyPlans> hidden,
        List<PartyPlans> failed,
        bool isUsed,
      })> ofGroup(TripGroup group, List<PartyPlans> parties) async {
    final ofGroup = await _rules('trip_groups/${group.id}');
    final travelers = <TravelerDocuments>[];
    final hidden = <PartyPlans>[], failed = <PartyPlans>[];
    var isUsed = ofGroup.isNotEmpty;

    Future<List<TravelerDocuments>?> read(PartyPlans party) async {
      if (party.hasFailed) return null;
      if (!party.canEdit) return const [];
      try {
        final trip = await documents.tripOf(party.tripId);
        final (found, own) = await (
          documents.ofTrip(trip),
          _rules('trips/${trip.id}'),
        ).wait;
        isUsed |= found.isNotEmpty || own.isNotEmpty;
        return _travelers(trip, party, found, mergeRules(own, ofGroup));
      } on ParallelWaitError catch (_) {
        return null;
      } on StoreUnavailable {
        return null;
      } on ToolProblem {
        // Not on it any more
        return const [];
      }
    }

    // Not all at once, for the sake of large groups
    for (var i = 0; i < parties.length; i += 10) {
      final some = parties.skip(i).take(10).toList();
      final read10 = await Future.wait([for (final p in some) read(p)]);
      for (final (j, found) in read10.indexed) {
        if (found == null) {
          failed.add(some[j]);
        } else if (found.isEmpty) {
          hidden.add(some[j]);
        } else {
          travelers.addAll(found);
        }
      }
    }
    return (
      travelers: travelers,
      hidden: hidden,
      failed: failed,
      isUsed: isUsed,
    );
  }

  static Map<String, Object?> _who(TravelerDocuments t) => {
        'tripId': t.party.tripId,
        'travelerId': t.traveler.id,
        'name': t.name,
      };

  static List<Map<String, Object?>> countryRows(List<TravelerDocuments> all) => [
        for (final visit in visitsOfAll(all))
          {
            'country': visit.name,
            'code': visit.code,
            'travelers': [
              for (final t in all)
                if (t.inCountry(visit.code) case final there?)
                  {..._who(t), ..._country(there)..remove('country')..remove('code')},
            ],
          },
      ];

  static List<Map<String, Object?>> documentRows(
          List<TravelerDocuments> all, DateTime today) =>
      [
        for (final t in all)
          {
            ..._who(t),
            for (final row in DocumentRow.values)
              if (countDocuments(row, t, today: today) case final count
                  when count.isUsed)
                row.name: {
                  'missing': [
                    for (final m in count.missing)
                      {
                        'name': m.name,
                        if (m.detail.isNotEmpty) 'detail': m.detail,
                        'country': ?m.country,
                        if (m.plan case final plan?) ...{
                          'type': GroupPlanTools.typeOf(plan),
                          'itemId': GroupPlanTools.idOf(plan),
                        },
                      },
                  ],
                },
          },
      ];

  // --- Changing ---

  /// Viewers can change their own documents in the app, but not through an
  /// assistant, as with everything else on the trip.
  Future<void> _checkMayChange(Trip trip) async {
    store.checkTrip(trip, TripAction.editPlans);
    // Left the group, which has not reached the trip yet
    if (!await documents.mayManage(trip)) {
      throw const ToolProblem(
          'Permission denied: the user does not coordinate this trip any more.');
    }
  }

  Future<Trip> _tripToChange(Map<String, dynamic> args) async {
    final trip = (await store.tripIn(args)).value;
    await _checkMayChange(trip);
    return trip;
  }

  static const _fields = [
    'title', 'personName', 'fullName', 'nationality', 'issuingCountry', //
    'issuedOn', 'validUntil', 'number', 'birthDate', 'countries',
  ];

  DocumentFields _fieldsIn(Map<String, dynamic> args) => {
        for (final key in _fields)
          if (args.containsKey(key)) key: args[key],
      };

  static TravelDocumentKind _kindIn(Object? kind) =>
      TravelDocumentKind.of(kind) ??
      (throw ToolProblem('"kind" must be one of '
          '${TravelDocumentKind.values.map((k) => k.id).join(', ')}.'));

  static const _addFile = 'Its picture or PDF can be added with '
      'trippy_create_upload_link or trippy_upload_attachment, "targetType": '
      '"travel_document" and the "documentId" as "targetId".';

  Future<Map<String, Object?>> save(Map<String, dynamic> args) async {
    final id = store.idIn(args, 'documentId');
    final fields = _fieldsIn(args);
    if (id != null) return _change(id, args, fields);
    final kind = _kindIn(args['kind']);
    final requestId = store.textIn(args, 'requestId', most: 100);
    final tripId = store.idIn(args, 'tripId');
    String? newId(String traveler) => requestId == null
        ? null
        : store.newId('', requestId, [
            tripId ?? 'account', traveler, kind.id, //
            '${fields['title']}', '${fields['countries']}',
            '${fields['nationality']}', '${fields['personName']}',
          ]);
    if (tripId == null) {
      if (kind != TravelDocumentKind.passport) {
        throw const ToolProblem('Only passports can be in the account. Say '
            'with "tripId" which trip this document is for.');
      }
      final made = await documents.addPassport(fields, id: newId(''));
      return {
        'message': 'The passport is in the account of the user, and nobody '
            'else sees it. trippy_use_passport uses it in a trip. $_addFile',
        'document': describe(made),
      };
    }
    final trip = await _tripToChange(args);
    final made = await _add(trip, kind, fields,
        travelerId: store.idIn(args, 'travelerId'), id: newId);
    final group = await _groupOf(trip);
    return {
      'message': 'The document was added. $_addFile',
      'canOpen': _names(trip, group, trip.documentReaders(made.travelerId)),
      'document': describe(made),
    };
  }

  Future<TripGroup?> _groupOf(Trip trip) async => trip.isInGroup
      ? (await store.group(trip.groupId!))?.value
      : null;

  Future<TravelDocument> _add(
      Trip trip, TravelDocumentKind kind, DocumentFields fields,
      {String? travelerId, String? Function(String travelerId)? id}) async {
    final traveler = documents.travelerOf(trip, travelerId);
    final newId = id?.call(traveler.id);
    if (newId != null) {
      // The same request again, after its answer was lost
      final had = (await documents.ofTrip(trip))
          .where((d) => d.id == newId)
          .firstOrNull;
      if (had != null) return had;
    }
    final checked = await _withCountries(trip, traveler, kind, fields);
    final made = await documents.addToTrip(trip.id, kind, checked,
        travelerId: traveler.id, id: newId);
    final countries = made.countries;
    if (kind != TravelDocumentKind.passport || countries.isEmpty) return made;
    // From here on, only this one counts there
    return documents.use(made.id, trip.id,
        travelerId: traveler.id, countries: countries);
  }

  /// A visa counts for its own countries only, and a second passport needs to
  /// say where it is used.
  Future<DocumentFields> _withCountries(Trip trip, DocumentTraveler traveler,
      TravelDocumentKind kind, DocumentFields fields) async {
    if (fields['countries'] case final List given when given.isNotEmpty) {
      return fields;
    }
    if (kind == TravelDocumentKind.passport) {
      final has = (await documents.ofTrip(trip))
          .where((d) => d.isPassport && d.travelerId == traveler.id);
      if (has.isEmpty) return fields;
      throw ToolProblem('${traveler.name} already has '
          '${joinNames([for (final d in has) '${d.name} (${d.id})'])} in this '
          'trip. Change that one with its "documentId", or say with '
          '"countries" where another passport is used.');
    }
    if (kind != TravelDocumentKind.visa) return fields;
    final party = await plans.plansOf(trip, await _groupOf(trip));
    final visits = visitsOf(countriesByDay(trip,
        stays: party.stays,
        flights: party.flights,
        activities: party.activities));
    if (visits.length == 1) {
      return {
        ...fields,
        'countries': [visits.single.code],
      };
    }
    throw ToolProblem('Say with "countries" what the visa is for.'
        '${visits.isEmpty ? '' : ' The trip goes to '
            '${joinNames([for (final v in visits) v.name])}.'}');
  }

  Future<Map<String, Object?>> _change(
      String id, Map<String, dynamic> args, DocumentFields fields) async {
    final found = await documents.find(id);
    if (found.trip case final trip?) await _checkMayChange(trip);
    if (fields.isEmpty) {
      throw const ToolProblem('Say what to change, such as "validUntil".');
    }
    if (fields.containsKey('countries')) {
      if (found.document.isPassport) {
        throw const ToolProblem(
            'trippy_use_passport says for which countries a passport is.');
      }
      final countries = fields['countries'];
      final isEmpty = countries == null || countries is List && countries.isEmpty;
      if (isEmpty && found.document.kind == TravelDocumentKind.visa) {
        throw const ToolProblem('A visa needs at least one country.');
      }
      fields['countries'] = countries ?? const [];
      fields['isForWholeTrip'] = isEmpty;
    }
    final changed = await documents.change(id, fields,
        inTrips: args['alsoInTrips'] == true);
    return {
      'message': found.trip == null && args['alsoInTrips'] != true
          ? 'The passport was changed in the account. Trips that use it still '
              'have the old details; "alsoInTrips" changes those too.'
          : 'The document was changed.',
      'document': describe(changed),
    };
  }

  Future<Map<String, Object?>> delete(Map<String, dynamic> args) async {
    final id = store.idIn(args, 'documentId');
    if (id == null) throw const ToolProblem('"documentId" is needed.');
    final found = await documents.find(id);
    if (found.trip case final trip?) await _checkMayChange(trip);
    final also = args['alsoInTrips'] == true;
    final uses = found.trip == null
        ? await documents.usesOf(id)
        : const <({Trip trip, TravelDocument document})>[];
    await documents.delete(id, inTrips: also);
    return {
      'message': '"${found.document.name}" was deleted.',
      if (uses.isNotEmpty)
        also ? 'alsoDeletedFrom' : 'stillIn': [
          for (final use in uses)
            {'tripId': use.trip.id, 'title': use.trip.titleFor(_me)},
        ],
    };
  }

  /// Uses a passport in a trip. If others can then open it, only the user can
  /// do that, in the app.
  Future<Map<String, Object?>> usePassport(Map<String, dynamic> args) async {
    final id = store.idIn(args, 'documentId');
    if (id == null) {
      throw const ToolProblem('"documentId" is needed. trippy_list_travel_documents '
          'lists the passports in the account of the user, or, with a '
          '"tripId", those already used there.');
    }
    final trip = await _tripToChange(args);
    final found = await documents.find(id);
    if (!found.document.isPassport) {
      throw const ToolProblem('This document is not a passport.');
    }
    final traveler =
        documents.travelerOf(trip, store.idIn(args, 'travelerId'));
    final countries = args['countries'] == null
        ? null
        : TravelDocumentStore.countriesIn(args['countries']);
    if (countries != null && countries.isEmpty) {
      throw const ToolProblem('Choose at least one country, or leave out '
          '"countries" for the whole trip.');
    }
    final group = await _groupOf(trip);
    final readers = trip.documentReaders(traveler.id);
    final others = readers.where((r) => r != _me).toList();
    final isThere = found.trip != null ||
        (await documents.ofTrip(trip)).any((d) =>
            d.sourcePassportId == id && d.travelerId == traveler.id);
    final where = countries == null
        ? 'the whole trip'
        : joinNames([for (final c in countries) Country.nameOf(c)]);
    if (!isThere && others.isNotEmpty) {
      final link = await AccessRequests(_db, now: store.now).prepare(
          _me,
          AccessRequest(
            AccessAction.usePassport,
            tripId: trip.id,
            groupId: trip.isInGroup ? trip.groupId : null,
            documentId: id,
            travelerId: traveler.id,
            countries: countries,
          ));
      return {
        'message': 'Nothing was changed yet, as others will be able to open '
            'this passport: ${joinNames(trip.namesOf(others, group))}. Give '
            'the user this link: it opens the confirmation in Trippy, works '
            'for one hour, and only for them.',
        'link': link,
        'isDone': false,
        'canOpen': _names(trip, group, readers),
      };
    }
    final used = await documents.use(id, trip.id,
        travelerId: traveler.id, countries: countries);
    return {
      'message': '${traveler.name} uses "${used.name}" for $where.',
      'isDone': true,
      'canOpen': _names(trip, group, readers),
      'document': describe(used),
    };
  }

  // --- What a country needs ---

  Future<Map<String, Object?>> setRules(Map<String, dynamic> args) async {
    final groupId = store.idIn(args, 'groupId');
    if ((groupId == null) == (args['tripId'] == null)) {
      throw const ToolProblem('Give either "groupId", for everybody in the '
          'group, or "tripId", for one trip.');
    }
    final code = TravelDocumentStore.countriesIn([args['country']]).single;
    final source = store.textIn(args, 'source', most: 500);
    if (source == null || source.isEmpty) {
      throw const ToolProblem('Say with "source" where this is from, such as '
          'the address of the official page, or that the user said it.');
    }

    final visa = <String, bool?>{};
    final byNationality = args['visaNeeded'] ?? const {};
    if (byNationality is! Map || byNationality.length > 100) {
      throw const ToolProblem('"visaNeeded" must be like {"US": true}, with '
          'nationalities.');
    }
    for (final MapEntry(:key, :value) in byNationality.entries) {
      visa[TravelDocumentStore.countriesIn([key]).single] = _yesNo(value);
    }

    Trip? trip;
    final ofTravelers = <String, bool?>{};
    final given = args['travelers'];
    if (groupId != null) {
      await store.groupIn(args, GroupAction.seeLogistics);
      if (given != null) {
        throw const ToolProblem('Exceptions for travelers are set with the '
            '"tripId" of their trip, as the whole group can read the others.');
      }
    } else {
      trip = await _tripToChange(args);
      if (given != null && given is! List) {
        throw const ToolProblem('"travelers" must be a list.');
      }
      for (final one in given as List? ?? const []) {
        if (one is! Map) throw const ToolProblem('"travelers" is not valid.');
        final id = documents.travelerOf(trip, one['travelerId'] as String?).id;
        ofTravelers[id] = _yesNo(one['visaNeeded']);
      }
    }

    final setsMonths = args.containsKey('passportValidMonths');
    final months = args['passportValidMonths'];
    if (months != null && (months is! int || months < 0 || months > 24)) {
      throw const ToolProblem('"passportValidMonths" must be 0 to 24.');
    }
    final setsOthers = args.containsKey('otherDocuments');
    final others = args['otherDocuments'];
    if (others != null &&
        (others is! List ||
            others.length > 20 ||
            others.any((o) => o is! String || o.trim().isEmpty || o.length > 100))) {
      throw const ToolProblem('"otherDocuments" must be a list of names.');
    }
    if (visa.isEmpty && ofTravelers.isEmpty && !setsMonths && !setsOthers) {
      throw const ToolProblem('Say what to set: "visaNeeded", "travelers", '
          '"passportValidMonths" or "otherDocuments".');
    }

    final path = '${groupId == null ? 'trips/${trip!.id}' : 'trip_groups/$groupId'}'
        '/entry_rules/$code';
    final rule = await store.retry(() async {
      final doc = await _db.readDocument(path);
      final before = doc == null
          ? EntryRule(country: code)
          : EntryRule.fromMap(code, doc.data);
      final toCheck = {...before.toCheck};
      Map<String, bool> merged(Map<String, bool> had, Map<String, bool?> set) {
        final now = {...had};
        for (final MapEntry(:key, :value) in set.entries) {
          if (value == null) {
            now.remove(key);
            toCheck.remove(key);
          } else if (had[key] != value) {
            now[key] = value;
            toCheck[key] = source;
          }
        }
        return now;
      }

      void mark(String key, Object? had, Object? now) {
        if (now == null) {
          toCheck.remove(key);
        } else if ('$had' != '$now') {
          toCheck[key] = source;
        }
      }

      final names = (others as List?)?.map((o) => '$o'.trim()).toSet().toList();
      if (setsMonths) {
        mark(EntryRule.validMonthsKey, before.validMonths, months);
      }
      if (setsOthers) {
        mark(EntryRule.otherDocumentsKey, before.otherDocuments, names);
      }
      final after = EntryRule(
        country: code,
        visa: merged(before.visa, visa),
        visaOfTraveler: merged(before.visaOfTraveler, ofTravelers),
        validMonths: setsMonths ? months as int? : before.validMonths,
        otherDocuments: setsOthers ? names : before.otherDocuments,
        toCheck: toCheck,
      );
      final saved = await _db.commitAll([
        after.isEmpty
            ? doc == null
                ? StoreWrite.set(path, after.toMap())
                : StoreWrite.delete(path, version: doc.version)
            : doc == null
                ? StoreWrite.create(path, after.toMap())
                : StoreWrite.update(
                    path,
                    {
                      'validMonths': null,
                      'otherDocuments': null,
                      ...after.toMap(),
                    },
                    version: doc.version),
      ]);
      return saved ? after : null;
    });
    return {
      'message': 'This is used for checking from now on. Trippy marks what is '
          'new as set by an assistant until somebody confirms it there, so '
          'ask the user to check it.',
      ..._rule(rule),
    };
  }

  static bool? _yesNo(Object? value) => switch (value) {
        null => null,
        final bool yes => yes,
        _ => throw const ToolProblem('"visaNeeded" must be true, false or null.'),
      };

  // --- Files ---

  /// Whether a file for [args] is a travel document, which is never stored
  /// with a link like other attachments
  static bool isForFile(Map<String, dynamic> args) =>
      '${args['targetType']}'.toLowerCase().trim() == 'travel_document' ||
      _kindOf(args) != null;

  static TravelDocumentKind? _kindOf(Map<String, dynamic> args) =>
      switch (AttachmentCategory.tryParse(args['category'])) {
        AttachmentCategory.visa => TravelDocumentKind.visa,
        AttachmentCategory.idPassport => TravelDocumentKind.passport,
        _ => null,
      };

  /// What a file for [args] would be added to. Changes nothing, and is asked
  /// before the file is received.
  Future<({String? id, String name, Trip? trip, DocumentTraveler? traveler})>
      fileTarget(Map<String, dynamic> args) async {
    if ('${args['targetType']}'.toLowerCase().trim() == 'travel_document') {
      final id = store.idIn(args, 'targetId');
      if (id == null) {
        throw const ToolProblem('"targetId" must be the ID of a document from '
            'trippy_list_travel_documents or trippy_save_travel_document.');
      }
      final found = await documents.find(id);
      if (found.trip case final trip?) await _checkMayChange(trip);
      return (id: id, name: found.document.name, trip: null, traveler: null);
    }
    final kind = _kindOf(args)!;
    final trip = await _tripToChange(args);
    final traveler =
        documents.travelerOf(trip, store.idIn(args, 'travelerId'));
    // One whose details are there already
    final waiting = [
      for (final d in await documents.ofTrip(trip))
        if (d.kind == kind && d.travelerId == traveler.id && !d.hasFile) d,
    ];
    if (args['countries'] == null && waiting.length == 1) {
      return (
        id: waiting.single.id,
        name: waiting.single.name,
        trip: null,
        traveler: null,
      );
    }
    await _withCountries(trip, traveler, kind, _fieldsIn(args));
    return (
      id: null,
      name: '${kind.label} of ${traveler.name}',
      trip: trip,
      traveler: traveler,
    );
  }

  Future<Map<String, Object?>> saveFile(
      Map<String, dynamic> args, Uint8List bytes,
      {String? name, bool wasWritten = false}) async {
    final target = await fileTarget(args);
    var id = target.id;
    if (id == null) {
      final made = await _add(
          target.trip!, _kindOf(args)!, {'countries': ?args['countries']},
          travelerId: target.traveler!.id);
      id = made.id;
    }
    final TravelDocument saved;
    try {
      saved = await documents.setFile(id, bytes,
          name: name,
          wasWritten: wasWritten,
          inTrips: args['alsoInTrips'] == true);
    } catch (_) {
      if (target.id == null) await documents.delete(id);
      rethrow;
    }
    return {
      'message': 'The file was added to "${target.name}" with the travel '
          'documents, without a link. The user finds it in Docs.',
      'targetType': 'travel_document',
      'targetId': id,
      'targetName': target.name,
      'sizeBytes': bytes.length,
      'document': describe(saved),
    };
  }

  static void logFailure(String tool, Object error, StackTrace stack) =>
      // Not the error itself, which could quote what was sent
      stderr.writeln('Tool $tool failed: ${error.runtimeType}\n$stack');
}
