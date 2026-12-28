import '../core/utils/code_generator.dart';
import '../core/utils/invite_text.dart';
import '../core/utils/traveler_list.dart';
import '../data/repositories/trip_group_link.dart';
import '../models/models.dart';
import 'access_requests.dart';
import 'firestore_rest_client.dart';
import 'group_store.dart';

/// The tools for groups, their travelers, and who may do what
class GroupTools {
  final GroupStore store;
  GroupTools(this.store);

  FirestoreRestClient get _db => store.db;
  String get _me => store.userId;

  // --- Reading ---

  String _roleIn(TripGroup group) => group.isOwnedBy(_me)
      ? 'owner'
      : group.isCoordinator(_me)
          ? 'co-manager'
          : 'member';

  Map<String, Object?> _summary(TripGroup group) => {
        'groupId': group.id,
        'title': group.title,
        'destination': group.destination,
        'startDate': dayText(group.startDate),
        'endDate': dayText(group.endDate),
        'mode': group.mode.name,
        'userRole': _roleIn(group),
        'tripsCount': group.partyTrips.length,
      };

  Future<Map<String, Object?>> list() async => {
        'groups': [for (final g in await store.groupsOfUser()) _summary(g)],
      };

  Future<Map<String, Object?>> get(Map<String, dynamic> args) async =>
      describe((await store.groupIn(args)).value);

  Future<Map<String, Object?>> describe(TripGroup group) async {
    final coordinates = group.isCoordinator(_me);
    final emails = {
      if (coordinates)
        for (final doc
            in await _db.listDocuments('trip_groups/${group.id}/private_contacts'))
          doc.path.split('/').last: doc.data['emails'] as Map? ?? const {},
    };
    final trips = await Future.wait([
      for (final party in group.sortedParties)
        _describeParty(party, emails[party.tripId] ?? const {}),
    ]);
    final (activities, stays, flights) = await (
      _db.listDocuments('trip_groups/${group.id}/activities'),
      _db.listDocuments('trip_groups/${group.id}/stays'),
      _db.listDocuments('trip_groups/${group.id}/flights'),
    ).wait;
    Map<String, Object?> plan(String type, Map<String, dynamic> d, String name,
            Object? date) =>
        {
          'type': type,
          'id': d['id'],
          'name': name,
          'date': '$date'.split('T').first,
          'by': d['ownerPartyName'],
          'ownedByCoordinators': d['ownedByCoordinators'] == true,
          // Null means everybody
          'participantTripIds': d['participantTripIds'],
          if (d['excludedTripIds'] case final List out when out.isNotEmpty)
            'withoutTripIds': out,
        };
    return {
      ..._summary(group),
      'coordinators': [
        for (final id in group.coordinatorUserIds)
          {
            'userId': id,
            'name': group.coordinatorName(id),
            'role': group.isOwnedBy(id) ? 'owner' : 'co-manager',
          },
      ],
      'trips': trips,
      'sharedPlans': [
        for (final d in flights)
          plan('flight', d.data, '${d.data['airline']} ${d.data['flightNumber']}',
              d.data['departureTime']),
        for (final d in stays)
          plan('stay', d.data, '${d.data['name']}', d.data['checkInDate']),
        for (final d in activities)
          plan('activity', d.data, '${d.data['title']}', d.data['date']),
      ],
    };
  }

  Future<Map<String, Object?>> _describeParty(
      GroupPartySummary party, Map<Object?, Object?> emails) async {
    // Only the group's own entry about trips the user is not on
    final trip = party.memberIds.contains(_me)
        ? (await store.trip(party.tripId))?.value
        : null;
    final isOnIt = trip?.getRole(_me) != null;
    final coordinates = isOnIt && trip!.isCoordinatedBy(_me);
    final open = !coordinates
        ? const <String, OpenInvite>{}
        : {
            for (final doc
                in await _db.listDocuments('trips/${party.tripId}/open_invites'))
              doc.path.split('/').last: OpenInvite(
                code: '${doc.data['code']}',
                createdAt: DateTime.tryParse('${doc.data['createdAt']}') ??
                    DateTime(2000),
              ),
          };
    final start = trip?.startDate ?? party.tripStartDate;
    final end = trip?.endDate ?? party.tripEndDate;
    return {
      'tripId': party.tripId,
      'name': party.displayName,
      'color': party.colorHex,
      'startDate': ?(start == null ? null : dayText(start)),
      'endDate': ?(end == null ? null : dayText(end)),
      'isCoordinated': party.isCoordinated,
      'coordinatedByYou': coordinates,
      'canEdit': isOnIt && trip!.canUserEdit(_me),
      if (isOnIt)
        'travelers': [
          for (final t in trip!.travelers)
            {
              'travelerId': t.id,
              'name': t.name,
              if (coordinates)
                'status': trip.statusOf(t.id, open[t.id], store.now()).name,
              if (coordinates) 'email': ?emails[t.id],
            },
        ],
    };
  }

  // --- Creating ---

  Future<String> _ownName(
      Map<String, dynamic> args, GroupMode mode) async {
    final account = await _db.accountOf(_me);
    // Others will depend on it, and a guest can lose access at any time
    if (mode == GroupMode.coordinated) {
      if (account == null) throw StoreUnavailable();
      if (account.isGuest) {
        throw const ToolProblem('Planning trips for others needs an account. '
            'Ask the user to sign in to Trippy first.');
      }
    }
    final name = store.textIn(args, 'yourName', most: 60);
    if (name != null && name.isNotEmpty) return name;
    return account?.name ??
        (throw const ToolProblem(
            'Ask the user which name travelers should see as their '
            'coordinator, and send it as "yourName".'));
  }

  static GroupMode _modeIn(Map<String, dynamic> args) =>
      switch (args['mode']) {
        'coordinated' => GroupMode.coordinated,
        'self' => GroupMode.self,
        _ => throw const ToolProblem(
            '"mode" must be "coordinated" if the user plans the trips for the '
            'travelers, or "self" if each traveler plans their own.'),
      };

  Future<Map<String, Object?>> create(Map<String, dynamic> args) async {
    final mode = _modeIn(args);
    final title = store.textIn(args, 'title') ?? '';
    final destination = store.textIn(args, 'destination') ?? '';
    final start = store.dayIn(args, 'startDate');
    final end = store.dayIn(args, 'endDate');
    if (title.isEmpty || destination.isEmpty || start == null || end == null) {
      throw const ToolProblem(
          '"title", "destination", "startDate" and "endDate" are needed.');
    }
    _checkDates(start, end);
    final drafts = _draftsIn(args, isNeeded: false);
    final ownTripId = store.idIn(args, 'tripId');
    final newOwnTrip = args['newTripForUser'] == true;
    if (newOwnTrip && ownTripId != null) {
      throw const ToolProblem(
          'Send either "tripId", for a trip the user has already, or '
          '"newTripForUser".');
    }
    if (mode == GroupMode.self && drafts.isNotEmpty) {
      throw const ToolProblem(
          'In a group where each traveler plans their own trip, people join '
          'with the code of trippy_get_invitation. Use "mode": "coordinated" '
          'to create their trips.');
    }
    final requestId = store.textIn(args, 'requestId', most: 100);
    final now = store.now();

    var group = await _createdBefore(requestId, mode, title, start, end, now);
    final isNew = group == null;
    if (group == null) {
      final own = ownTripId == null
          ? null
          : await store.tripIn({'tripId': ownTripId}, TripAction.editPlans);
      final name = mode == GroupMode.coordinated || own != null || newOwnTrip
          ? await _ownName(args, mode)
          : '';
      final empty = TripGroup(
        id: store.newId('', requestId, ['group']),
        title: title,
        destination: destination,
        startDate: start,
        endDate: end,
        inviteCode: CodeGenerator.generateInviteCode(prefix: 'GRP'),
        createdByUserId: _me,
        ownerUserId: _me,
        memberUserIds: [_me],
        partyTrips: const {},
        mode: mode,
        coordinators: mode == GroupMode.self
            ? const {}
            : {_me: GroupCoordinator(name: name, joinedAt: now)},
        createdAt: now,
        updatedAt: now,
      );
      final link = own == null && !newOwnTrip
          ? null
          : _orProblem(() => TripGroupLink.build(
                group: empty,
                trip: own?.value ??
                    Trip(
                      id: store.newId('', requestId, ['own']),
                      title: title,
                      destination: destination,
                      startDate: start,
                      endDate: end,
                      ownerId: _me,
                      inviteCode: CodeGenerator.generateInviteCode(prefix: 'TRP'),
                      members: {_me: MemberRole.owner},
                      createdAt: now,
                      updatedAt: now,
                    ),
                partyDisplayName: name,
                partyColorHex: kGroupPartyColorPalette.first,
                defaultVisibility: GroupVisibilityDefault.shared,
                now: now,
              ));
      group = link?.group ?? empty;
      if (!await _db.commitAll([
        StoreWrite.create('trip_groups/${group.id}', group.toMap()),
        StoreWrite.set('group_invites/${group.inviteCode}',
            group.toInvitePreview().toMap()),
        if (link != null)
          own != null
              ? store.saveTrip(own, link.trip)
              : StoreWrite.create(
                  'trips/${link.trip.id}',
                  GroupStore.tripData(
                      link.trip.copyWith(lastModifiedSource: 'mcp'))),
      ])) {
        throw const ToolProblem(
            'The group could not be created, and nothing was changed. Try '
            'again with the same "requestId".');
      }
    }
    final added = await _addTrips(group, drafts, requestId);
    final now2 = (await store.group(group.id))?.value ?? group;
    return {
      'message': isNew
          ? 'Group "$title" was created. Nobody was contacted.'
          : 'The group "$title" exists already from the same request, so no '
              'second one was created. Nobody was contacted.',
      ..._summary(now2),
      ...added,
    };
  }

  static void _checkDates(DateTime start, DateTime end) {
    if (end.isBefore(start)) {
      throw const ToolProblem('The end date is before the start date.');
    }
  }

  static T _orProblem<T>(T Function() build) {
    try {
      return build();
    } on StateError catch (e) {
      throw ToolProblem(e.message);
    }
  }

  Future<TripGroup?> _createdBefore(String? requestId, GroupMode mode,
      String title, DateTime start, DateTime end, DateTime now) async {
    if (requestId != null) {
      final found = (await store.group(store.newId('', requestId, ['group'])))?.value;
      if (found == null) return null;
      store.checkGroup(found, GroupAction.addTravelers);
      return found;
    }
    // Asked again because the answer got lost
    return (await store.groupsOfUser())
        .where((g) =>
            g.createdByUserId == _me &&
            g.mode == mode &&
            g.title == title &&
            g.startDate == start &&
            g.endDate == end &&
            now.difference(g.createdAt).inMinutes < 10)
        .firstOrNull;
  }

  // --- Travelers ---

  /// One draft for each trip
  List<_Draft> _draftsIn(Map<String, dynamic> args, {required bool isNeeded}) {
    final raw = args['trips'];
    if (raw == null && !isNeeded) return const [];
    if (raw is! List || raw.isEmpty) {
      throw const ToolProblem(
          '"trips" must list who travels, with one entry for each trip, such '
          'as {"travelers": [{"name": "Kim"}, {"name": "Jo"}]}.');
    }
    if (raw.length > maxTripsPerGroup) {
      throw const ToolProblem(
          'A group can have up to $maxTripsPerGroup trips.');
    }
    return [
      for (final entry in raw)
        if (entry is Map)
          _Draft(
            _peopleIn(entry['travelers'] ?? entry['name']),
            store.dayIn(entry.cast(), 'startDate'),
            store.dayIn(entry.cast(), 'endDate'),
          )
        else
          _Draft(_peopleIn(entry), null, null),
    ];
  }

  List<Person> _peopleIn(Object? raw) {
    final people = <Person>[
      if (raw is String)
        ...?peopleIn(raw)
      else if (raw is List)
        for (final one in raw)
          if (one is String)
            (name: one.trim(), email: null)
          else if (one is Map)
            (
              name: '${one['name'] ?? ''}'.trim(),
              email: switch ('${one['email'] ?? ''}'.trim()) {
                '' => null,
                final email => email,
              }
            ),
    ];
    if (people.isEmpty || people.any((p) => p.name.isEmpty)) {
      throw const ToolProblem('Each trip needs at least one name.');
    }
    if (people.length > maxTravelersPerTrip) {
      throw const ToolProblem(
          'A trip can have up to $maxTravelersPerTrip travelers.');
    }
    for (final p in people) {
      _checkPerson(p.name, p.email);
    }
    return people;
  }

  static void _checkPerson(String name, String? email) {
    if (name.isEmpty || name.length > 60) {
      throw const ToolProblem('A name must have 1 to 60 characters.');
    }
    if (email != null && email.isNotEmpty && !isEmail(email)) {
      throw ToolProblem('"$email" is not an email address.');
    }
  }

  Future<Map<String, Object?>> addTravelers(Map<String, dynamic> args) async {
    final drafts = _draftsIn(args, isNeeded: true);
    if (args['tripId'] != null) return _addToTrip(args, drafts);
    final group = (await store.groupIn(args, GroupAction.addTravelers)).value;
    final added = await _addTrips(
        group, drafts, store.textIn(args, 'requestId', most: 100));
    return {
      'message': 'Nobody was contacted. trippy_get_invitation prepares '
          'invitations.',
      'groupId': group.id,
      ...added,
    };
  }

  /// More people on a trip that is there already
  Future<Map<String, Object?>> _addToTrip(
      Map<String, dynamic> args, List<_Draft> drafts) async {
    final people = [for (final d in drafts) ...d.people];
    final requestId = store.textIn(args, 'requestId', most: 100);
    final tripId = store.idIn(args, 'tripId')!;
    final trip = await store.changeTrip(tripId, (trip, group) {
      store.checkTrip(trip, TripAction.invite);
      final added = [
        for (final (i, p) in people.indexed)
          Traveler(
              id: store.newId('p_', requestId, [tripId, p.name, '$i']),
              name: p.name),
      ].where((t) => !trip.travelers.any((had) =>
          had.id == t.id || requestId == null && had.name == t.name));
      final travelers = [...trip.travelers, ...added];
      if (travelers.length > maxTravelersPerTrip) {
        throw const ToolProblem(
            'A trip can have up to $maxTravelersPerTrip travelers.');
      }
      return _withTravelers(trip, travelers);
    });
    await _saveEmails(trip, {
      for (final p in people)
        if (p.email != null)
          trip.travelers.lastWhere((t) => t.name == p.name).id: p.email!,
    });
    return {
      'message': 'The trip is now for ${trip.travelerNames}. Nobody was '
          'contacted.',
      'tripId': trip.id,
      'travelers': _travelers(trip),
    };
  }

  static List<Map<String, Object?>> _travelers(Trip trip) => [
        for (final t in trip.travelers) {'travelerId': t.id, 'name': t.name},
      ];

  static Trip _withTravelers(Trip trip, List<Traveler> travelers) =>
      trip.copyWith(
        travelers: travelers,
        groupPartyName: !trip.isInGroup || travelers.isEmpty
            ? null
            : joinNames([for (final t in travelers) t.name]),
      );

  /// Creates the trips one after the other, as each changes the group. One
  /// that fails does not stop the others.
  Future<Map<String, Object?>> _addTrips(
      TripGroup group, List<_Draft> drafts, String? requestId) async {
    final created = <Map<String, Object?>>[];
    final failed = <Map<String, Object?>>[];
    // Of a request before, or of this one
    final taken = <String>{};
    final before = {...group.partyTrips.keys};
    final names = <String, int>{};
    for (final draft in drafts) {
      final nth = names[draft.name] = (names[draft.name] ?? 0) + 1;
      try {
        final done = await store.retry(() => _addTrip(group.id, draft,
            store.newId('', requestId, [group.id, draft.name, '$nth']),
            wasAsked: requestId != null, taken: taken));
        final trip = done.trip;
        taken.add(trip.id);
        created.add({
          'tripId': trip.id,
          'name': trip.travelerNames,
          'travelers': _travelers(trip),
          if (before.contains(trip.id)) 'existedAlready': true,
        });
      } on ToolProblem catch (e) {
        failed.add({'name': draft.name, 'reason': e.text});
      } on StoreUnavailable {
        failed.add({
          'name': draft.name,
          'reason': 'Trippy did not answer. Send the same request again.',
        });
      }
    }
    return {'trips': created, if (failed.isNotEmpty) 'failed': failed};
  }

  Future<({Trip trip})?> _addTrip(String groupId, _Draft draft, String tripId,
      {required bool wasAsked, required Set<String> taken}) async {
    final before = await store.group(groupId);
    store.checkGroup(before?.value, GroupAction.addTravelers);
    final group = before!.value;
    final now = store.now();
    // The same request again, of an app that does not number its requests
    final same = wasAsked
        ? tripId
        : group.partyTrips.values
            .where((p) =>
                p.isCoordinated &&
                p.displayName == draft.name &&
                !taken.contains(p.tripId) &&
                now.difference(p.joinedAt).inMinutes < 10)
            .firstOrNull
            ?.tripId;
    final had = same == null ? null : (await store.trip(same))?.value;
    if (had != null) {
      store.checkTrip(had);
      return (trip: had);
    }

    final start = draft.start ?? group.startDate;
    final end = draft.end ?? group.endDate;
    _checkDates(start, end);
    final travelers = [
      for (final (i, p) in draft.people.indexed)
        Traveler(id: store.newId('p_', tripId, ['$i']), name: p.name),
    ];
    final link = _orProblem(() => buildCoordinatedTrip(
          group: group,
          trip: Trip(
            id: tripId,
            title: group.title,
            destination: group.destination,
            startDate: start,
            endDate: end,
            ownerId: group.effectiveOwnerUserId,
            inviteCode: CodeGenerator.generateInviteCode(prefix: 'TRP'),
            members: {group.effectiveOwnerUserId: MemberRole.owner},
            travelers: travelers,
            createdAt: now,
            updatedAt: now,
          ),
          partyName: draft.name,
          partyColorHex: kGroupPartyColorPalette[
              group.partyTrips.length % kGroupPartyColorPalette.length],
          now: now,
        ));
    final trip = link.trip.copyWith(lastModifiedSource: 'mcp');
    final emails = {
      for (final (i, p) in draft.people.indexed) travelers[i].id: ?p.email,
    };
    final saved = await _db.commitAll([
      ...store.saveGroup(before, link.group),
      StoreWrite.create('trips/$tripId', GroupStore.tripData(trip)),
      if (emails.isNotEmpty)
        StoreWrite.set('trip_groups/$groupId/private_contacts/$tripId',
            {'emails': emails}),
    ]);
    return saved ? (trip: trip) : null;
  }

  /// [emails] by traveler. An empty one is removed; others stay.
  Future<void> _saveEmails(Trip trip, Map<String, String> emails) async {
    if (emails.isEmpty || !trip.isInGroup) return;
    final path = 'trip_groups/${trip.groupId}/private_contacts/${trip.id}';
    await store.retry(() async {
      final had = await _db.readDocument(path);
      final all = {
        ...?(had?.data['emails'] as Map?)?.cast<String, Object?>(),
        ...emails,
      }..removeWhere((_, email) => '$email'.isEmpty);
      final data = {'emails': all};
      final saved = await _db.commitAll([
        had == null
            ? StoreWrite.create(path, data)
            : StoreWrite.update(path, data, version: had.version),
      ]);
      return saved ? true : null;
    });
  }

  Future<Map<String, Object?>> updateTraveler(Map<String, dynamic> args) async {
    final tripId = store.idIn(args, 'tripId') ??
        (throw const ToolProblem('"tripId" is needed.'));
    final travelerId = store.idIn(args, 'travelerId');
    final name = store.textIn(args, 'name', most: 100);
    final email = store.textIn(args, 'email');
    final color = store.textIn(args, 'color', most: 7)?.toUpperCase();
    if (name == null && email == null && color == null) {
      throw const ToolProblem('Give a new "name", "email" or "color".');
    }
    if (color != null && !RegExp(r'^#[0-9A-F]{6}$').hasMatch(color)) {
      throw const ToolProblem('"color" must be like "#2563EB".');
    }
    if (email != null && email.isNotEmpty && !isEmail(email)) {
      throw ToolProblem('"$email" is not an email address.');
    }
    late Traveler? person;
    final trip = await store.changeTrip(tripId, (trip, group) {
      if (group == null) throw const ToolProblem('This trip is in no group.');
      store.checkTrip(trip,
          trip.isCoordinated ? TripAction.invite : TripAction.editPlans);
      if (email != null) store.checkGroup(group, GroupAction.addTravelers);
      person = travelerId == null && trip.travelers.length == 1
          ? trip.travelers.single
          : trip.travelers.where((t) => t.id == travelerId).firstOrNull;
      var after = trip.copyWith(groupPartyColor: color);
      if (person == null) {
        if (trip.travelers.isNotEmpty && (name != null || email != null)) {
          throw ToolProblem('Say which "travelerId" you mean: '
              '${trip.travelers.map((t) => '${t.name} (${t.id})').join(', ')}');
        }
        if (email != null) {
          throw const ToolProblem('This trip has no named travelers yet.');
        }
        if (name != null) {
          _checkPerson(name, null);
          after = after.copyWith(groupPartyName: name);
        }
      } else if (name != null) {
        _checkPerson(name, null);
        after = _withTravelers(after, [
          for (final t in trip.travelers)
            t.id == person!.id ? Traveler(id: t.id, name: name) : t,
        ]);
      }
      return after;
    });
    if (email != null) await _saveEmails(trip, {person!.id: email});
    return {
      'message': 'Saved for ${trip.travelers.isEmpty ? trip.groupPartyName : trip.travelerNames}.',
      'tripId': trip.id,
      'travelers': _travelers(trip),
    };
  }

  Future<Map<String, Object?>> updateGroup(Map<String, dynamic> args) async {
    final title = store.textIn(args, 'title');
    final destination = store.textIn(args, 'destination');
    if (title == '' || destination == '') {
      throw const ToolProblem('Title and destination cannot be empty.');
    }
    final group = await store.retry(() async {
      final before = await store.groupIn(args, GroupAction.editDetails);
      final after = before.value.copyWith(
        title: title,
        destination: destination,
        startDate: store.dayIn(args, 'startDate'),
        endDate: store.dayIn(args, 'endDate'),
      );
      _checkDates(after.startDate, after.endDate);
      return await _db.commitAll(store.saveGroup(before, after)) ? after : null;
    });
    return {
      'message': 'The group was changed. The trips in it keep their own title '
          'and dates; change those with trippy_update_trip.',
      ..._summary(group),
    };
  }

  Future<Map<String, Object?>> removeFromGroup(Map<String, dynamic> args) async {
    final trip = (await store.tripIn(args, TripAction.takeOutOfGroup)).value;
    final groupId = trip.groupId;
    if (groupId == null || groupId.isEmpty) {
      throw const ToolProblem('This trip is in no group.');
    }
    final owned = [
      for (final type in ['activities', 'stays', 'flights'])
        for (final doc in await _db.listDocuments('trip_groups/$groupId/$type'))
          if (doc.data['ownerTripId'] == trip.id)
            '${doc.data['title'] ?? doc.data['name'] ?? '${doc.data['airline']} ${doc.data['flightNumber']}'}',
    ];
    if (owned.isNotEmpty) {
      throw ToolProblem(
          'This trip owns shared plans of the group: ${owned.join(', ')}. '
          'First give them to somebody else or make them private with '
          'trippy_set_group_sharing.');
    }
    final name = trip.travelerNames;
    if (trip.isCoordinated) await store.cancelInvites(trip.id);
    final albums = [
      for (final doc
          in await _db.listDocuments('trip_groups/$groupId/photo_albums'))
        if (doc.data['ownerTripId'] == trip.id) ...[
          StoreWrite.set(
              'trips/${trip.id}/photo_albums/${doc.path.split('/').last}',
              PhotoAlbum.fromMap(doc.data, groupId: groupId)
                  .copyWith(
                      clearGroup: true,
                      isPrimary: false,
                      updatedAt: store.now())
                  .toMap()),
          StoreWrite.delete(doc.path),
        ],
    ];
    final after = await store.changeTrip(trip.id, (trip, group) {
      store.checkTrip(trip, TripAction.takeOutOfGroup);
      if (trip.groupId != groupId) {
        throw const ToolProblem('This trip is not in the group any more.');
      }
      return trip.withoutGroup();
    },
        also: (_) => [
              ...albums,
              StoreWrite.delete(
                  'trip_groups/$groupId/private_contacts/${trip.id}'),
            ]);
    return {
      'message': 'The trip${name.isEmpty ? '' : ' of $name'} is not in the '
          'group any more. It still exists'
          '${after.getRole(_me) == null ? ', and the user cannot open it any more.' : '.'}',
      'tripId': trip.id,
    };
  }

  // --- Inviting ---

  Future<Map<String, Object?>> invitation(Map<String, dynamic> args) async {
    const nothingSent = 'Nothing was sent. The user sends this message.';
    if (args['tripId'] == null) {
      final group = (await store.groupIn(args)).value;
      if (group.mode == GroupMode.coordinated) {
        throw const ToolProblem(
            'Travelers of this group are invited to their own trip. Use the '
            '"tripId" and "travelerId" of trippy_get_group.');
      }
      final link = groupInviteLink(group.inviteCode);
      return {
        'message': '$nothingSent It works for everybody who has it.',
        'code': group.inviteCode,
        'link': link,
        'text': 'Join "${group.title}" in Trippy with your trip: $link',
      };
    }
    final trip = (await store.tripIn(args, TripAction.invite)).value;
    final group = trip.isInGroup ? (await store.group(trip.groupId!))?.value : null;
    if (group == null || !trip.isCoordinated) {
      throw const ToolProblem(
          'Personal invitations are for coordinated trips. The user shares '
          'other trips in Trippy.');
    }
    final travelerId = store.idIn(args, 'travelerId');
    final person = travelerId == null && trip.travelers.length == 1
        ? trip.travelers.single
        : trip.travelers.where((t) => t.id == travelerId).firstOrNull;
    if (person == null) {
      throw ToolProblem('Say which "travelerId" you mean: '
          '${trip.travelers.map((t) => '${t.name} (${t.id})').join(', ')}');
    }
    if (trip.hasJoined(person.id)) {
      throw ToolProblem('${person.name} has joined already.');
    }
    final now = store.now();
    final path = 'trips/${trip.id}/open_invites/${person.id}';
    final code = await store.retry(() async {
      final open = await _db.readDocument(path);
      final had = open == null
          ? null
          : OpenInvite(
              code: '${open.data['code']}',
              createdAt: DateTime.tryParse('${open.data['createdAt']}') ??
                  DateTime(2000));
      if (had != null && !had.isExpired(now)) return had.code;
      final code = CodeGenerator.generateInviteCode(prefix: 'TRP');
      final about = {'code': code, 'createdAt': now.toIso8601String()};
      final saved = await _db.commitAll([
        if (had != null) StoreWrite.delete('traveler_invites/${had.code}'),
        StoreWrite.create('traveler_invites/$code', {
          ...PersonalInvite(
            code: code,
            tripId: trip.id,
            travelerId: person.id,
            travelerName: person.name,
            title: trip.title,
            startDate: trip.startDate,
            endDate: trip.endDate,
            groupId: group.id,
            createdBy: _me,
            coordinatorNames: group.coordinatorNames.take(10).toList(),
            createdAt: now,
          ).toMap(),
          'createdAt': FirestoreTime(now),
        }),
        open == null
            ? StoreWrite.create(path, about)
            : StoreWrite.update(path, about, version: open.version),
      ]);
      return saved ? code : null;
    });
    return {
      'message': '$nothingSent It works once, for 30 days, and only for '
          '${person.name}.',
      'traveler': person.name,
      'code': code,
      'link': groupInviteLink(code),
      'text': travelerInviteText(
        traveler: person.name,
        coordinator: group.coordinatorName(
            group.isCoordinator(_me) ? _me : group.effectiveOwnerUserId),
        trip: trip,
        code: code,
        message: store.textIn(args, 'message', most: 1000) ?? '',
      ),
    };
  }

  // --- Who may do what ---

  Future<Map<String, Object?>> manageAccess(Map<String, dynamic> args) async {
    switch (args['action']) {
      case 'remove_co_manager':
        return _removeCoManager(args);
      case 'end_coordination':
        final trip = (await store.tripIn(args, TripAction.endCoordination)).value;
        await store.cancelInvites(trip.id);
        await store.changeTrip(trip.id, (trip, _) {
          store.checkTrip(trip, TripAction.endCoordination);
          return trip.withoutCoordination();
        });
        return {
          'message': 'The coordinators can no longer see or change '
              '"${trip.title}". It stays in the group.',
        };
    }
    final action = AccessAction.of(args['action']);
    if (action == null || action == AccessAction.usePassport) {
      throw ToolProblem('"action" must be one of remove_co_manager, '
          'end_coordination, ${AccessAction.values.where((a) => a != AccessAction.usePassport).map((a) => a.id).join(', ')}.');
    }
    final request = await _prepared(action, args);
    final link = await AccessRequests(_db, now: store.now).prepare(_me, request);
    return {
      'message': 'Nothing was changed yet. Give the user this link: it opens '
          'the confirmation in Trippy, works for one hour, and only for them.',
      'link': link,
      'isDone': false,
    };
  }

  Future<AccessRequest> _prepared(
      AccessAction action, Map<String, dynamic> args) async {
    Future<TripGroup> group(GroupAction needed) async =>
        (await store.groupIn(args, needed)).value;
    Future<Trip> trip(TripAction needed) async =>
        (await store.tripIn(args, needed)).value;
    switch (action) {
      case AccessAction.appointCoManager:
        final g = await group(GroupAction.appointCoordinators);
        if (g.coordinatorUserIds.length >= maxCoordinators) {
          throw const ToolProblem(
              'A group can have up to $maxCoordinators coordinators.');
        }
        return AccessRequest(action, groupId: g.id);
      case AccessAction.handOverGroup:
        final g = await group(GroupAction.transfer);
        final to = _coordinatorIn(args, g);
        _orProblem(() => ensureCanTransferGroup(g, to));
        return AccessRequest(action, groupId: g.id, userId: to);
      case AccessAction.deleteGroup:
        return AccessRequest(action, groupId: (await group(GroupAction.delete)).id);
      case AccessAction.allowCoordination:
        final t = await trip(TripAction.allowCoordination);
        return AccessRequest(action, tripId: t.id, groupId: t.groupId);
      case AccessAction.deleteTrip:
        final t = await trip(TripAction.delete);
        return AccessRequest(action, tripId: t.id, groupId: t.groupId);
      case AccessAction.makeTravelerOwner:
        final t = await trip(TripAction.makeTravelerOwner);
        final travelerId = store.idIn(args, 'travelerId') ??
            (t.travelers.length == 1 ? t.travelers.single.id : null);
        final to = travelerId == null ? null : t.userIdsOf(travelerId).firstOrNull;
        if (to == null) {
          throw ToolProblem('Give the "travelerId" of somebody who joined: '
              '${[
            for (final p in t.travelers)
              if (t.hasJoined(p.id)) '${p.name} (${p.id})',
          ].join(', ')}');
        }
        return AccessRequest(action, tripId: t.id, groupId: t.groupId, userId: to);
      case AccessAction.usePassport:
        throw StateError('prepared by DocumentTools');
    }
  }

  String _coordinatorIn(Map<String, dynamic> args, TripGroup group) {
    final id = store.idIn(args, 'userId');
    final others = group.coordinatorUserIds
        .where((c) => c != group.effectiveOwnerUserId);
    if (id != null && others.contains(id)) return id;
    throw ToolProblem(others.isEmpty
        ? 'The group has no co-manager.'
        : 'Give the "userId" of a co-manager: '
            '${others.map((c) => '${group.coordinatorName(c)} ($c)').join(', ')}');
  }

  Future<Map<String, Object?>> _removeCoManager(
      Map<String, dynamic> args) async {
    var group = (await store.groupIn(args, GroupAction.addTravelers)).value;
    final id = _coordinatorIn(args, group);
    final name = group.coordinatorName(id);
    // Anybody may step down
    if (id != _me) store.checkGroup(group, GroupAction.appointCoordinators);

    // From the group first, with a new code, so they cannot come back
    group = await store.retry(() async {
      final before = await store.group(group.id);
      store.checkGroup(before?.value);
      final g = before!.value;
      if (id != _me) store.checkGroup(g, GroupAction.appointCoordinators);
      final after = g
          .copyWith(
            coordinators: {...g.coordinators}..remove(id),
            inviteCode: id == _me
                ? null
                : CodeGenerator.generateInviteCode(prefix: 'GRP'),
          )
          .withParties(g.partyTrips);
      return await _db.commitAll(store.saveGroup(before, after)) ? after : null;
    });
    final failed = <String>[];
    for (final party in group.partyTrips.values.where((p) => p.isCoordinated)) {
      try {
        // They may know the codes
        if (id != _me) await store.cancelInvites(party.tripId);
        if (party.memberIds.contains(id)) {
          await _dropFrom(party.tripId, id);
        }
      } on StoreUnavailable {
        failed.add(party.displayName);
      }
    }
    if (failed.isNotEmpty) {
      throw ToolProblem('$name is not a co-manager any more, but could not be '
          'taken off these trips: ${failed.join(', ')}. The user must open '
          'the group in Trippy, which finishes it.');
    }
    return {
      'message': id == _me
          ? 'The user does not coordinate "${group.title}" any more.'
          : '$name can no longer see or change the coordinated trips. Open '
              'invitations and the code of the group stopped working.',
    };
  }

  /// Not through [GroupStore.changeTrip], which wants the user to be on the
  /// trip: a co-manager who steps down is not any more afterwards.
  Future<void> _dropFrom(String tripId, String userId) => store.retry(() async {
        final trip = await store.trip(tripId);
        if (trip == null || !trip.value.coordinatorIds.contains(userId)) {
          return true;
        }
        final before = await store.group(trip.value.groupId ?? '-');
        final after =
            tripLeftBy(trip.value, userId, groupOwnerId: before?.value.effectiveOwnerUserId);
        final party = before?.value.partyTrips[tripId];
        final saved = await _db.commitAll([
          store.saveTrip(trip, after),
          if (party != null)
            ...store.saveGroup(
                before!,
                before.value.withParties({
                  ...before.value.partyTrips,
                  tripId: party.describing(after),
                })),
        ]);
        return saved ? true : null;
      });
}

class _Draft {
  final List<Person> people;
  final DateTime? start;
  final DateTime? end;
  const _Draft(this.people, this.start, this.end);

  String get name => joinNames([for (final p in people) p.name]);
}
