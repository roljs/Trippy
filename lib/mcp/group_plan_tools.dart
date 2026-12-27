import '../core/logistics/group_documents.dart';
import '../core/logistics/group_logistics.dart';
import '../core/utils/plan_text.dart';
import '../models/models.dart';
import 'document_tools.dart';
import 'firestore_rest_client.dart';
import 'group_store.dart';

/// Where flights, stays and activities are kept
const planCollections = {
  'flight': 'flights',
  'stay': 'stays',
  'activity': 'activities',
};

/// The tools for the plans of several travelers
class GroupPlanTools {
  final GroupStore store;
  GroupPlanTools(this.store);

  FirestoreRestClient get _db => store.db;
  String get _me => store.userId;

  static Object _read(String type, Map<String, dynamic> data) => switch (type) {
        'flight' => Flight.fromMap(data),
        'stay' => Stay.fromMap(data),
        _ => Activity.fromMap(data),
      };

  static Map<String, Object?> _data(Object item) => switch (item) {
        final Flight f => f.toMap(),
        final Stay s => s.toMap(),
        final Activity a => a.toMap(),
        _ => throw ArgumentError.value(item),
      };

  static String _name(Object item) => switch (item) {
        final Flight f => flightName(f),
        final Stay s => s.name,
        final Activity a => a.title,
        _ => '',
      };

  static String typeOf(Object item) => switch (item) {
        Flight() => 'flight',
        Stay() => 'stay',
        _ => 'activity',
      };

  static String idOf(Object item) => switch (item) {
        final Flight f => f.id,
        final Stay s => s.id,
        final Activity a => a.id,
        _ => throw ArgumentError.value(item),
      };

  String _typeIn(Map<String, dynamic> args) {
    final type = args['type'];
    if (planCollections.containsKey(type)) return type as String;
    throw const ToolProblem('"type" must be "flight", "stay" or "activity".');
  }

  Map<String, Object?> _stamp() => {
        'lastModifiedAt': store.now().toIso8601String(),
        'lastModifiedSource': 'mcp',
      };

  // --- Loading ---

  /// The trips of [group] with their plans, as Logistics in the app has them
  Future<List<PartyPlans>> parties(TripGroup group, {List<String>? only}) async {
    final shared = await _sharedPlans(group);
    final wanted = [
      for (final p in group.sortedParties)
        if (only == null || only.contains(p.tripId)) p,
    ];
    final loaded = <PartyPlans>[];
    // Not all at once, for the sake of large groups
    for (var i = 0; i < wanted.length; i += 10) {
      loaded.addAll(await Future.wait(
          [for (final p in wanted.skip(i).take(10)) _party(p, shared)]));
    }
    return loaded;
  }

  Future<Map<String, List<Object>>> _sharedPlans(TripGroup group) async => {
        for (final MapEntry(key: type, value: collection)
            in planCollections.entries)
          type: [
            for (final doc in await _db
                .listDocuments('trip_groups/${group.id}/$collection'))
              _read(type, {'groupId': group.id, 'tripId': '', ...doc.data}),
          ],
      };

  /// The plans of one trip that the user is on, with the shared ones of its
  /// [group]
  Future<PartyPlans> plansOf(Trip trip, TripGroup? group) async {
    final isLive = group != null && !group.isDissolved && group.hasMember(_me);
    final plans = await _party(
      group?.partyTrips[trip.id] ??
          GroupPartySummary(
              tripId: trip.id,
              displayName: '',
              colorHex: '',
              memberIds: const [],
              joinedAt: trip.createdAt),
      isLive ? await _sharedPlans(group) : const {},
    );
    if (plans.hasFailed) throw StoreUnavailable();
    return plans;
  }

  Future<PartyPlans> _party(
      GroupPartySummary party, Map<String, List<Object>> shared) async {
    final id = party.tripId;
    Trip? trip;
    var hasFailed = false;
    final own = <String, List<Object>>{};
    try {
      trip = (await store.trip(id))?.value;
      if (trip?.getRole(_me) == null) trip = null;
      final docs = await Future.wait([
        for (final collection in planCollections.values)
          _db.listDocuments('trips/$id/$collection'),
      ]);
      for (final (i, type) in planCollections.keys.indexed) {
        own[type] = [
          for (final doc in docs[i])
            // Private plans are only for those on the trip
            if (trip != null || doc.data['isVisibleToGroup'] == true)
              _read(type, {...doc.data, 'tripId': id}),
        ];
      }
    } on StoreUnavailable {
      hasFailed = true;
    }
    List<T> all<T>(String type, bool Function(T) applies) => [
          ...?own[type]?.cast<T>(),
          ...?shared[type]?.cast<T>().where(applies),
        ];
    return PartyPlans(
      tripId: id,
      name: party.displayName,
      colorHex: party.colorHex,
      start: trip?.startDate ?? party.tripStartDate,
      end: trip?.endDate ?? party.tripEndDate,
      journeyNotNeeded: trip?.journeyNotNeeded ?? const [],
      flights: all<Flight>('flight', (f) => f.appliesToParty(id)),
      stays: all<Stay>('stay', (s) => s.appliesToParty(id)),
      activities: all<Activity>('activity', (a) => a.appliesToParty(id)),
      seesAll: trip != null,
      canEdit: trip?.canUserEdit(_me) ?? false,
      hasFailed: hasFailed,
    );
  }

  List<String>? _tripsIn(Map<String, dynamic> args, String key, TripGroup group) {
    final ids = store.idsIn(args, key);
    if (ids == null) return null;
    final unknown = ids.where((id) => !group.partyTrips.containsKey(id));
    if (unknown.isNotEmpty) {
      throw ToolProblem('Not in this group: ${unknown.join(', ')}.');
    }
    return ids;
  }

  // --- One plan for several trips ---

  /// [plan] is a new one. Without it, [args] name one that is there.
  Future<Map<String, Object?>> addToTrips(
      Map<String, dynamic> args, Object? plan) async {
    final group =
        (await store.groupIn(args, GroupAction.manageCoordinatorPlans)).value;
    final asCopies = switch (args['as']) {
      'copies' => true,
      'shared' => false,
      _ => throw const ToolProblem(
          '"as" must be "copies", so that each trip has its own, or "shared", '
          'for one plan that is changed once for everybody.'),
    };
    final requestId = store.textIn(args, 'requestId', most: 100);
    final chosen = _tripsIn(args, 'tripIds', group);
    if (chosen != null && chosen.isEmpty) {
      throw const ToolProblem('"tripIds" is empty.');
    }

    String? source;
    ({Map<String, dynamic> data, String version})? stored;
    if (plan == null) {
      final type = _typeIn(args);
      source = store.idIn(args, 'fromTripId');
      final itemId = store.idIn(args, 'itemId');
      if (source == null || itemId == null) {
        throw const ToolProblem('Give a new "plan", or "fromTripId" and '
            '"itemId" of one that is there.');
      }
      final trip = await store.tripIn({'tripId': source}, TripAction.editPlans);
      if (trip.value.groupId != group.id) {
        throw const ToolProblem('That trip is not in this group.');
      }
      stored = await _db
          .readDocument('trips/$source/${planCollections[type]}/$itemId');
      if (stored == null) {
        // The answer of the same request got lost
        final done = asCopies
            ? null
            : await _db.readDocument(
                'trip_groups/${group.id}/${planCollections[type]}/$itemId');
        throw ToolProblem(done == null
            ? 'This plan was not found in that trip.'
            : 'This plan is shared already. Change who takes part with '
                'trippy_set_group_sharing.');
      }
      plan = _read(type, {...stored.data, 'tripId': source});
    }

    final everyone = await parties(group);
    final taking = [
      for (final p in everyone)
        if (chosen == null
            ? !asCopies || p.canEdit && p.seesAll
            : chosen.contains(p.tripId) || !asCopies && p.tripId == source)
          p,
    ];
    final clashes = [
      for (final p in taking)
        if (p.tripId != source)
          if (clashOf(p, plan) case final other?)
            {'tripId': p.tripId, 'name': p.name, 'reason': other},
    ];
    final result = asCopies
        ? await _copies(plan, taking, source, requestId)
        : await _share(group, plan, taking.length == everyone.length ? null : taking,
            source, stored?.version, requestId);
    return {
      ...result,
      if (clashes.isNotEmpty) 'haveOtherPlansThen': clashes,
      if (everyone.any((p) => p.hasFailed))
        'notChecked': [
          for (final p in everyone)
            if (p.hasFailed) p.name,
        ],
    };
  }

  Future<Map<String, Object?>> _copies(Object plan, List<PartyPlans> to,
      String? source, String? requestId) async {
    final type = typeOf(plan);
    final added = <Map<String, Object?>>[];
    final failed = <Map<String, Object?>>[];
    for (final party in to) {
      if (party.tripId == source) continue;
      if (!party.canEdit || !party.seesAll) {
        failed.add({
          'tripId': party.tripId,
          'name': party.name,
          'reason': party.hasFailed
              ? 'The trip could not be read. Send the same request again.'
              : 'The user cannot change this trip.',
        });
        continue;
      }
      final id = store.newId('${type}_', requestId, [
        party.tripId,
        // The same number for another plan must not count as a repeat
        _name(plan),
      ]);
      final copy = copyFor(plan, party.tripId, id, personal: source != null);
      final path = 'trips/${party.tripId}/${planCollections[type]}/$id';
      try {
        // Not saved if it is there already, from the same request before
        final isSaved = await _db.commitAll([
              StoreWrite.create(path, {..._data(copy), ..._stamp()}),
            ]) ||
            await _db.readDocument(path) != null;
        if (!isSaved) throw StoreUnavailable();
        added.add({'tripId': party.tripId, 'name': party.name, 'itemId': id});
      } on StoreUnavailable {
        failed.add({
          'tripId': party.tripId,
          'name': party.name,
          'reason': 'Trippy did not answer. Send the same request again.',
        });
      }
    }
    return {
      'message': '"${_name(plan)}" was added to ${added.length} '
          '${added.length == 1 ? 'trip' : 'trips'}, each with its own copy.',
      'type': type,
      'added': added,
      if (failed.isNotEmpty) 'failed': failed,
    };
  }

  Future<Map<String, Object?>> _share(
      TripGroup group,
      Object plan,
      List<PartyPlans>? taking,
      String? source,
      String? version,
      String? requestId) async {
    final type = typeOf(plan);
    final collection = planCollections[type]!;
    final data = _data(plan);
    final id = source != null
        ? data['id'] as String
        : store.newId('${type}_', requestId, [group.id, _name(plan)]);
    final path = 'trip_groups/${group.id}/$collection/$id';
    final saved = await _db.commitAll([
      StoreWrite.create(path, {
        ...data,
        ..._shared(group, participants: taking?.map((p) => p.tripId).toList()),
        'id': id,
        'tripId': group.id,
        'ownedByCoordinators': true,
        'ownerPartyName': coordinatorsPartyName,
      }),
      if (source != null) ...[
        // Only if nobody changed or moved it since it was read
        StoreWrite.delete('trips/$source/$collection/$id', version: version),
      ],
    ]);
    if (!saved && (source != null || await _db.readDocument(path) == null)) {
      throw const ToolProblem(
          'The plan was changed at the same moment. Read it again and retry.');
    }
    return {
      'message': '"${_name(plan)}" is one shared plan of the coordinators for '
          '${taking == null ? 'everybody' : namesOf(taking)}.',
      'type': type,
      'itemId': id,
      'groupId': group.id,
      'participantTripIds': taking?.map((p) => p.tripId).toList(),
    };
  }

  Map<String, Object?> _shared(TripGroup group, {List<String>? participants}) => {
        'groupId': group.id,
        'isVisibleToGroup': true,
        'participantTripIds': participants,
        'excludedTripIds': const <String>[],
        'promotedAt': store.now().toIso8601String(),
        ..._stamp(),
      };

  // --- Private, visible or shared ---

  static const _sharedFields = [
    'groupId', 'ownerTripId', 'ownerPartyName', 'ownedByCoordinators', //
    'participantTripIds', 'excludedTripIds', 'promotedAt',
  ];

  Future<Map<String, Object?>> setSharing(Map<String, dynamic> args) =>
      store.retry(() => _setSharing(args));

  /// Null if something changed meanwhile
  Future<Map<String, Object?>?> _setSharing(Map<String, dynamic> args) async {
    final type = _typeIn(args);
    final collection = planCollections[type]!;
    final itemId = store.idIn(args, 'itemId') ??
        (throw const ToolProblem('"itemId" is needed.'));
    final sharing = args['sharing'];
    if (sharing != null && !['private', 'visible', 'shared'].contains(sharing)) {
      throw const ToolProblem(
          '"sharing" must be "private", "visible" or "shared".');
    }
    final trip = (await store.tripIn(args, TripAction.editPlans)).value;
    final group =
        trip.isInGroup ? (await store.group(trip.groupId!))?.value : null;
    if (group == null) throw const ToolProblem('This trip is in no group.');
    store.checkGroup(group);

    final own = await _db.readDocument('trips/${trip.id}/$collection/$itemId');
    if (own != null) return _shareOwn(args, trip, group, type, own, sharing);
    final path = 'trip_groups/${group.id}/$collection/$itemId';
    final shared = await _db.readDocument(path);
    if (shared == null) throw const ToolProblem('This plan was not found.');
    return _changeShared(args, trip, group, type, path, shared, sharing);
  }

  Future<Map<String, Object?>?> _shareOwn(
      Map<String, dynamic> args,
      Trip trip,
      TripGroup group,
      String type,
      ({Map<String, dynamic> data, String version}) own,
      Object? sharing) async {
    final id = own.data['id'] as String? ?? store.idIn(args, 'itemId')!;
    final path = 'trips/${trip.id}/${planCollections[type]}/$id';
    final name = _name(_read(type, {...own.data, 'tripId': trip.id}));
    if (sharing != 'shared') {
      if (sharing == null) {
        throw const ToolProblem(
            'This plan is only in one trip. Set "sharing" to "shared" to give '
            'it to others.');
      }
      final isVisible = sharing == 'visible';
      return await _db.commitAll([
        StoreWrite.update(path, {'isVisibleToGroup': isVisible, ..._stamp()},
            version: own.version),
      ])
          ? {
              'message': isVisible
                  ? 'The group can see "$name".'
                  : '"$name" is private to the trip.',
              'itemId': id,
              'tripId': trip.id,
            }
          : null;
    }
    final owner = _ownerIn(args, trip, group) ?? trip.id;
    final byCoordinators = owner == 'coordinators';
    final participants = _tripsIn(args, 'participantTripIds', group);
    final saved = await _db.commitAll([
      StoreWrite.create('trip_groups/${group.id}/${planCollections[type]}/$id', {
        ...own.data,
        ..._shared(group, participants: participants),
        'id': id,
        ..._ownedBy(group, owner),
      }),
      StoreWrite.delete(path, version: own.version),
    ]);
    return saved
        ? {
            'message': '"$name" is now a shared plan of '
                '${byCoordinators ? 'the coordinators' : group.partyTrips[owner]?.displayName}, for '
                '${_whom(group, participants)}.',
            'itemId': id,
            'groupId': group.id,
          }
        : null;
  }

  /// `coordinators` or the ID of a trip in the group
  String? _ownerIn(Map<String, dynamic> args, Trip trip, TripGroup group) {
    final owner = args['owner'];
    if (owner == null) return null;
    if (owner == 'coordinators') {
      store.checkGroup(group, GroupAction.manageCoordinatorPlans);
      return 'coordinators';
    }
    if (owner is String && group.partyTrips.containsKey(owner)) return owner;
    throw const ToolProblem(
        '"owner" must be "coordinators" or the ID of a trip in the group.');
  }

  static Map<String, Object?> _ownedBy(TripGroup group, String owner) =>
      owner == 'coordinators'
          ? {
              'tripId': group.id,
              'ownerTripId': null,
              'ownedByCoordinators': true,
              'ownerPartyName': coordinatorsPartyName,
            }
          : {
              'tripId': owner,
              'ownerTripId': owner,
              'ownedByCoordinators': null,
              'ownerPartyName': group.partyTrips[owner]!.displayName,
            };

  static String _whom(TripGroup group, List<String>? tripIds) => tripIds == null
      ? 'everybody'
      : joinNames([for (final id in tripIds) group.partyTrips[id]!.displayName]);

  Future<Map<String, Object?>?> _changeShared(
      Map<String, dynamic> args,
      Trip trip,
      TripGroup group,
      String type,
      String path,
      ({Map<String, dynamic> data, String version}) shared,
      Object? sharing) async {
    final data = shared.data;
    final id = path.split('/').last;
    final name = _name(_read(type, {'tripId': '', ...data}));
    final byCoordinators = data['ownedByCoordinators'] == true;
    final ownerTripId = data['ownerTripId'] as String?;
    var mayChange = byCoordinators
        ? group.can(_me, GroupAction.manageCoordinatorPlans)
        : ownerTripId == trip.id;
    if (!mayChange && ownerTripId != null) {
      final owner = (await store.trip(ownerTripId))?.value;
      mayChange = owner?.canUserEdit(_me) ?? false;
    }

    final takeOut = _tripsIn(args, 'removeTripIds', group) ?? const [];
    final putIn = _tripsIn(args, 'addTripIds', group) ?? const [];
    final all = args['participantTripIds'] == 'all';
    final only = all ? null : _tripsIn(args, 'participantTripIds', group);
    final owner = _ownerIn(args, trip, group);
    final needsOwner =
        sharing != null && sharing != 'shared' || all || only != null || owner != null;
    if (!mayChange) {
      // Each trip may still take part or not
      for (final other in {...takeOut, ...putIn}) {
        final own = other == trip.id ? trip : (await store.trip(other))?.value;
        if (needsOwner || !(own?.canUserEdit(_me) ?? false)) {
          throw ToolProblem('Permission denied: "$name" is a shared plan of '
              '${data['ownerPartyName'] ?? 'another party'}, who can change '
              'it. A trip can only leave or join it itself.');
        }
      }
      if (needsOwner) {
        throw ToolProblem('Permission denied: "$name" is a shared plan of '
            '${data['ownerPartyName'] ?? 'another party'}, who can change it.');
      }
    }

    if (sharing == 'private' || sharing == 'visible') {
      final to = byCoordinators ? trip.id : ownerTripId!;
      final own = {...data}..removeWhere((k, _) => _sharedFields.contains(k));
      final details = [
        for (final tripId in group.partyTrips.keys)
          StoreWrite.delete('$path/party_details/$tripId'),
      ];
      return await _db.commitAll([
        StoreWrite.set('trips/$to/${planCollections[type]}/$id', {
          ...own,
          'id': id,
          'tripId': to,
          'isVisibleToGroup': sharing == 'visible',
          ..._stamp(),
        }),
        ...details,
        StoreWrite.delete(path, version: shared.version),
      ])
          ? {
              'message': '"$name" is only in the trip of '
                  '${group.partyTrips[to]?.displayName} now. The others do '
                  'not have it any more.',
              'itemId': id,
              'tripId': to,
            }
          : null;
    }

    List<String>? ids(Object? raw) => raw is List ? [for (final i in raw) '$i'] : null;
    var participants = all ? null : only ?? ids(data['participantTripIds']);
    var excluded = {...?ids(data['excludedTripIds'])};
    if (all || only != null) excluded = {};
    if (participants != null && mayChange) {
      participants = {...participants, ...putIn}.toList();
    }
    excluded
      ..removeAll(putIn)
      ..addAll(takeOut);
    final taking = [
      for (final p in group.sortedParties)
        if ((participants == null || participants.contains(p.tripId)) &&
            !excluded.contains(p.tripId))
          p.displayName,
    ];
    if (mayChange && taking.isEmpty) {
      throw const ToolProblem(
          'Then nobody would take part. Delete the plan instead.');
    }
    final saved = await _db.commitAll([
      StoreWrite.update(
          path,
          {
            'participantTripIds': participants,
            'excludedTripIds': excluded.toList(),
            if (owner != null) ..._ownedBy(group, owner),
            ..._stamp(),
          },
          version: shared.version),
    ]);
    return saved
        ? {
            'message': '"$name" is a shared plan for ${joinNames(taking)}.',
            'itemId': id,
            'groupId': group.id,
          }
        : null;
  }

  // --- Logistics ---

  static const _views = [
    'missing', 'travel', 'stays', 'days', 'countries', 'documents', //
    'arrivals_list', 'rooms_list', 'days_list',
  ];
  static const _pageSize = 60;

  Future<Map<String, Object?>> logistics(Map<String, dynamic> args) async {
    final group =
        (await store.groupIn(args, GroupAction.seeLogistics)).value;
    final view = args['view'] ?? 'missing';
    if (!_views.contains(view)) {
      throw ToolProblem('"view" must be one of ${_views.join(', ')}.');
    }
    final from = store.dayIn(args, 'from');
    final until = store.dayIn(args, 'to');
    final offset = switch (args['offset']) { final num n when n > 0 => n.toInt(), _ => 0 };
    final all = await parties(group, only: _tripsIn(args, 'tripIds', group));

    final documents =
        const {'missing', 'countries', 'documents'}.contains(view)
            ? await DocumentTools(store).ofGroup(group, all)
            : null;

    bool isIn(DateTime start, [DateTime? end]) =>
        (from == null || !dayOf(end ?? start).isBefore(from)) &&
        (until == null || !dayOf(start).isAfter(until));
    Map<String, Object?> page(String name, List<Map<String, Object?>> rows) => {
          name: rows.skip(offset).take(_pageSize).toList(),
          'total': rows.length,
          if (rows.length > offset + _pageSize) 'nextOffset': offset + _pageSize,
        };
    return {
      'groupId': group.id,
      'title': group.title,
      'view': view,
      // About these nothing can be said, which is not the same as nothing missing
      'notLoaded': [
        for (final p in all)
          if (p.hasFailed) _who(p),
      ],
      'onlySharedPlansKnown': [
        for (final p in all)
          if (!p.seesAll && !p.hasFailed) _who(p),
      ],
      if (documents != null)
        'documentsNotKnown': [
          for (final p in [...documents.hidden, ...documents.failed]) _who(p),
        ],
      ...switch (view) {
        'missing' => page('trips', _missing(all, {
            if (documents!.isUsed)
              for (final p in all)
                p.tripId: ?documentsGap([
                  for (final t in documents.travelers)
                    if (t.party.tripId == p.tripId) t,
                ]),
          })),
        'countries' =>
          page('countries', DocumentTools.countryRows(documents!.travelers)),
        'documents' => page('travelers',
            DocumentTools.documentRows(documents!.travelers, store.now())),
        'travel' => page('travel', _travel(all, isIn)),
        'stays' => page('nights', _nights(all, from, until)),
        'days' => page('activities', _days(all, isIn)),
        'arrivals_list' => {'text': arrivalsText(group.title, all)},
        'rooms_list' => {'text': roomsText(group.title, all)},
        _ => {'text': daysText(group.title, all)},
      },
    };
  }

  static Map<String, Object?> _who(PartyPlans p) =>
      {'tripId': p.tripId, 'name': p.name};

  List<Map<String, Object?>> _missing(
      List<PartyPlans> all, Map<String, LogisticsGap> documents) {
    final known = [
      for (final p in all)
        if (p.isKnown) p,
    ];
    final gaps = {
      for (final p in known) p.tripId: gapsOf(p,
            today: store.now(), documents: documents[p.tripId]),
    };
    return [
      for (final p in byUrgency(known, gaps))
        {
          ..._who(p),
          'missing': [
            for (final g in gaps[p.tripId]!)
              {
                'kind': g.kind.name,
                'title': g.title,
                'detail': g.text,
                if (g.from != null) 'checkInDate': dayText(g.from!),
                if (g.until != null) 'checkOutDate': dayText(g.until!),
                if (g.items.isNotEmpty && g.kind != GapKind.documents)
                  'items': [
                    for (final i in g.items) {'itemId': i.id, 'name': i.name},
                  ],
              },
          ],
        },
    ];
  }

  static List<Map<String, Object?>> _of<T extends Object>(
          PlanEntry<T> entry, String Function(T) idOf) =>
      [
        for (final e in entry.of) {..._who(e.party), 'itemId': idOf(e.item)},
      ];

  List<Map<String, Object?>> _travel(
      List<PartyPlans> all, bool Function(DateTime, [DateTime?]) isIn) {
    final notes = journeyNotes(all);
    return [
      for (final part in JourneyPart.values) ...[
        for (final entry in travelOf(all, part))
          if (isIn(entry.item.departs, entry.item.arrives))
            {
              'part': part.name,
              'type': typeOf(entry.item.item),
              'name': entry.item.name,
              'from': entry.item.from,
              'to': entry.item.to,
              'departs': entry.item.departs.toIso8601String(),
              'arrives': entry.item.arrives.toIso8601String(),
              'travelers': _of(entry, (l) => l.id),
              if (part == JourneyPart.there)
                if ([
                  for (final p in entry.parties)
                    if (notes[p.tripId]?.joins case final town?)
                      '${p.name} joins in $town',
                ]
                    case final joins when joins.isNotEmpty)
                  'notes': joins,
              if (part == JourneyPart.back)
                if ([
                  for (final p in entry.parties)
                    if (notes[p.tripId]?.leavesEarly ?? false)
                      '${p.name} leaves early',
                ]
                    case final early when early.isNotEmpty)
                  'notes': early,
            },
        if (part != JourneyPart.between)
          if (withoutWay(all, part) case final without when without.isNotEmpty)
            {
              'part': part.name,
              'name': 'No travel yet',
              'travelers': [for (final p in without) _who(p)],
            },
      ],
    ];
  }

  List<Map<String, Object?>> _nights(
          List<PartyPlans> all, DateTime? from, DateTime? until) =>
      [
        for (final block in nightsOf(all))
          if ((from == null || block.until.isAfter(from)) &&
              (until == null || !block.from.isAfter(until)))
            {
              'from': dayText(block.from),
              'until': dayText(block.until),
              'nights': block.nights,
              'stays': [
                for (final entry in block.stays)
                  {
                    'name': entry.item.name,
                    'address': ?entry.item.address,
                    'travelers': _of(entry, (s) => s.id),
                  },
              ],
              'onTheWay': [
                for (final entry in block.onTheWay)
                  {
                    'name': entry.item.name,
                    'travelers': _of(entry, (l) => l.id),
                  },
              ],
              'withoutStay': [for (final p in block.without) _who(p)],
            },
      ];

  List<Map<String, Object?>> _days(
          List<PartyPlans> all, bool Function(DateTime, [DateTime?]) isIn) =>
      [
        for (final MapEntry(key: day, value: entries) in daysOf(all).entries)
          if (isIn(day))
            for (final entry in entries)
              {
                'date': dayText(day),
                'startTime': entry.item.startTime,
                'endTime': ?entry.item.endTime,
                'title': entry.item.title,
                'bookingStatus': entry.item.bookingStatus.name,
                'isEverybody': entry.of.length == all.length,
                'travelers': _of(entry, (a) => a.id),
              },
      ];

  // --- Correcting the sorting ---

  Future<Map<String, Object?>> setJourneyPart(Map<String, dynamic> args) async {
    final itemId = store.idIn(args, 'itemId');
    if (itemId == null) return _setNotNeeded(args);
    final part = JourneyPart.of(args['part'] as String?);
    if (part == null) {
      throw const ToolProblem('"part" must be "there", "between" or "back".');
    }
    final trip = (await store.tripIn(args, TripAction.editPlans)).value;
    for (final type in ['flight', 'activity']) {
      final path = 'trips/${trip.id}/${planCollections[type]}/$itemId';
      final found = await _db.readDocument(path);
      if (found == null) continue;
      final item = _read(type, {...found.data, 'tripId': trip.id});
      if (item is Activity && item.category != ActivityCategory.transport) {
        throw ToolProblem('"${item.title}" is not travel.');
      }
      if (!await _db.updateDocument(path, {'journeyPart': part.name, ..._stamp()})) {
        throw StoreUnavailable();
      }
      return {
        'message': '"${_name(item)}" counts as ${switch (part) {
          JourneyPart.there => 'getting there',
          JourneyPart.between => 'travel in between',
          JourneyPart.back => 'going home',
        }} in the trip of ${_whose(trip)}.',
      };
    }
    throw const ToolProblem(
        'This flight or ride was not found in that trip. Shared plans of a '
        'group are sorted by themselves.');
  }

  String _whose(Trip trip) =>
      trip.travelerNames.isEmpty ? '"${trip.title}"' : trip.travelerNames;

  Future<Map<String, Object?>> _setNotNeeded(Map<String, dynamic> args) async {
    final way = args['way'];
    final notNeeded = args['notNeeded'];
    if ((way != 'there' && way != 'back') || notNeeded is! bool) {
      throw const ToolProblem('Give "itemId" and "part" to move a flight or '
          'ride, or "way" ("there" or "back") and "notNeeded".');
    }
    final tripId = store.idIn(args, 'tripId') ??
        (throw const ToolProblem('"tripId" is needed.'));
    final trip = await store.changeTrip(tripId, (trip, _) {
      store.checkTrip(trip, TripAction.editPlans);
      return trip.copyWith(journeyNotNeeded: [
        ...trip.journeyNotNeeded.where((w) => w != way),
        if (notNeeded) '$way',
      ]);
    });
    final what = way == 'there' ? 'travel to the start' : 'travel home';
    return {
      'message': notNeeded
          ? '${_whose(trip)} needs no $what.'
          : '$what of ${_whose(trip)} counts as missing until it is planned.',
    };
  }
}
