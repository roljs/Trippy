import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_test/flutter_test.dart' as t show group;
import 'package:trippy/mcp/access_requests.dart';
import 'package:trippy/mcp/firestore_rest_client.dart';
import 'package:trippy/mcp/trippy_mcp_models.dart';
import 'package:trippy/mcp/trippy_mcp_server.dart';
import 'package:trippy/mcp/trippy_mcp_service.dart';
import 'package:trippy/models/models.dart';

import '../helpers/memory_firestore.dart';

const describe = t.group;

void main() {
  late MemoryFirestore db;

  setUp(() {
    db = MemoryFirestore()
      ..accounts.addAll({
        'maya': (name: 'Maya', isGuest: false),
        'ben': (name: 'Ben', isGuest: false),
        'leo': (name: 'Leo', isGuest: false),
        'zoe': (name: 'Zoe', isGuest: false),
        'guest': (name: null, isGuest: true),
      });
  });

  /// Like one request over HTTP
  Future<Map<String, dynamic>> raw(
      String user, String tool, Map<String, dynamic> args,
      {bool canChange = true}) {
    final service = TrippyMcpService(firestore: db, isHttpMode: true)
      ..signInAssistant(user, canChange: canChange);
    return service.executeTool('trippy_$tool', args);
  }

  Future<Map<String, dynamic>> call(
      String user, String tool, Map<String, dynamic> args) async {
    final result = await raw(user, tool, args);
    expect(result['isError'], isNot(true), reason: '${result['content']}');
    return result['data'] as Map<String, dynamic>;
  }

  Future<String> refused(
      String user, String tool, Map<String, dynamic> args) async {
    final before = {for (final d in db.docs.entries) d.key: d.value.version};
    final result = await raw(user, tool, args);
    expect(result['isError'], true, reason: '$user $tool ${result['data']}');
    expect({for (final d in db.docs.entries) d.key: d.value.version}, before,
        reason: 'a refused call must change nothing');
    return ((result['content'] as List).single as Map)['text'] as String;
  }

  Trip trip(String id) => Trip.fromMap(db.docs['trips/$id']!.data);
  TripGroup group(String id) =>
      TripGroup.fromMap(db.docs['trip_groups/$id']!.data);

  Future<Map<String, dynamic>> lisbon({List<Object>? trips}) =>
      call('maya', 'create_group', {
        'title': 'Lisbon offsite',
        'destination': 'Lisbon',
        'startDate': '2027-05-13',
        'endDate': '2027-05-17',
        'mode': 'coordinated',
        'requestId': 'first',
        'trips': trips ??
            [
              {
                'travelers': [
                  {'name': 'Leo', 'email': 'leo@example.com'},
                ],
              },
              {
                'travelers': [
                  {'name': 'Kim'},
                  {'name': 'Jo'},
                ],
                'endDate': '2027-05-16',
              },
            ],
      });

  String idOf(Map<String, dynamic> made, int i) =>
      ((made['trips'] as List)[i] as Map)['tripId'] as String;

  /// Leo on their trip as an Editor, as after accepting an invitation
  void join(String tripId, String user, {String role = 'editor'}) {
    final t = trip(tripId);
    db.put('trips/$tripId', {
      ...db.docs['trips/$tripId']!.data,
      'members': {...t.members.map((k, v) => MapEntry(k, v.name)), user: role},
      'memberIds': [...t.members.keys, user],
      'travelerUserIds': {...t.travelerUserIds, user: t.travelers.first.id},
    });
    final g = db.docs['trip_groups/${t.groupId}']!.data;
    final parties = {...g['partyTrips'] as Map<String, dynamic>};
    parties[tripId] = {
      ...parties[tripId] as Map<String, dynamic>,
      'memberIds': [...t.members.keys, user],
    };
    db.put('trip_groups/${t.groupId}', {
      ...g,
      'partyTrips': parties,
      'memberUserIds': [...g['memberUserIds'] as List, user],
    });
  }

  /// Ben as a co-manager, as after accepting
  void appoint(String groupId, String user) {
    final g = db.docs['trip_groups/$groupId']!.data;
    final parties = {
      for (final MapEntry(:key, :value) in (g['partyTrips'] as Map).entries)
        '$key': {
          ...value as Map<String, dynamic>,
          'memberIds': [...value['memberIds'] as List, user],
        },
    };
    db.put('trip_groups/$groupId', {
      ...g,
      'partyTrips': parties,
      'coordinators': {
        ...g['coordinators'] as Map<String, dynamic>,
        user: {'name': 'Ben', 'joinedAt': '2027-01-01T00:00:00.000'},
      },
      'memberUserIds': [...g['memberUserIds'] as List, user],
    });
    for (final id in parties.keys) {
      final t = db.docs['trips/$id']!.data;
      db.put('trips/$id', {
        ...t,
        'members': {...t['members'] as Map<String, dynamic>, user: 'editor'},
        'memberIds': [...t['memberIds'] as List, user],
        'coordinatorIds': [...t['coordinatorIds'] as List, user],
      });
    }
  }

  Map<String, dynamic> flightPlan(
          [String number = 'TP204', String day = '2027-05-13']) =>
      {
        'airline': 'TAP',
        'flightNumber': number,
        'departureAirport': 'EWR',
        'arrivalAirport': 'LIS',
        'departureTime': '${day}T08:00:00',
        'arrivalTime': '${day}T19:35:00',
      };

  describe('creating', () {
    test('a coordinated group with its trips', () async {
      final made = await lisbon();
      final g = group(made['groupId'] as String);
      expect(g.mode, GroupMode.coordinated);
      expect(g.coordinatorName('maya'), 'Maya');
      expect(g.partyTrips, hasLength(2));
      expect(db.docs['group_invites/${g.inviteCode}'], isNotNull);

      final leo = trip(idOf(made, 0));
      expect(leo.isCoordinatedBy('maya'), true);
      expect(leo.ownerId, 'maya');
      expect(leo.groupId, g.id);
      expect(leo.travelerNames, 'Leo');
      expect(trip(idOf(made, 1)).travelerNames, 'Kim & Jo');
      expect(trip(idOf(made, 1)).endDate, DateTime(2027, 5, 16));
      expect(db.docs['trips/${leo.id}']!.data['memberIds'], ['maya']);
      expect(
          db.docs['trip_groups/${g.id}/private_contacts/${leo.id}']!
              .data['emails'],
          {leo.travelers.single.id: 'leo@example.com'});
      expect(db.docs['trip_groups/${g.id}']!.data.toString(),
          isNot(contains('@example.com')));
    });

    test('the same request twice adds nothing', () async {
      final made = await lisbon();
      final count = db.docs.length;
      final again = await lisbon();
      expect(db.docs, hasLength(count));
      expect(idOf(again, 0), idOf(made, 0));
      expect(((again['trips'] as List).first as Map)['existedAlready'], true);
    });

    test('without a number, a repeat right away adds nothing', () async {
      final args = {
        'title': 'Oslo', 'destination': 'Oslo', 'mode': 'coordinated', //
        'startDate': '2027-05-13', 'endDate': '2027-05-17',
        'trips': [
          {'travelers': ['Leo']},
          {'travelers': ['Leo']},
        ],
      };
      await call('maya', 'create_group', args);
      final count = db.docs.length;
      await call('maya', 'create_group', args);
      expect(db.docs, hasLength(count));
      expect(db.docs.keys.where((k) => RegExp(r'^trips/[^/]+$').hasMatch(k)),
          hasLength(2));
    });

    test('one failure does not stop the other trips', () async {
      final made = await lisbon(trips: [
        {'travelers': ['Leo'], 'startDate': '2027-05-20'},
        {'travelers': ['Kim']},
      ]);
      expect((made['trips'] as List).single, containsPair('name', 'Kim'));
      expect((made['failed'] as List).single, containsPair('name', 'Leo'));
    });

    test('a change by someone else in between is kept', () async {
      final made = await lisbon();
      final id = made['groupId'];
      db.before = () => db.put('trip_groups/$id',
          {...db.docs['trip_groups/$id']!.data, 'title': 'Porto offsite'});
      await call('maya', 'add_travelers', {
        'groupId': id,
        'trips': [
          {'travelers': [{'name': 'Mia'}]},
        ],
      });
      expect(group('$id').title, 'Porto offsite');
      expect(group('$id').partyTrips, hasLength(3));
    });

    test('the user travels too, on a new trip of their own', () async {
      final args = {
        'title': 'Oslo', 'destination': 'Oslo', 'mode': 'coordinated', //
        'startDate': '2027-05-13', 'endDate': '2027-05-17',
        'newTripForUser': true, 'requestId': 'oslo',
        'trips': [
          {'travelers': ['Leo']},
        ],
      };
      final made = await call('maya', 'create_group', args);
      final count = db.docs.length;
      await call('maya', 'create_group', args);
      expect(db.docs, hasLength(count));

      final g = group('${made['groupId']}');
      expect(g.partyTrips, hasLength(2));
      final own =
          g.partyTrips.values.singleWhere((p) => p.displayName == 'Maya');
      final mine = trip(own.tripId);
      expect(mine.ownerId, 'maya');
      expect(mine.isCoordinated, isFalse);
      expect(mine.groupId, g.id);
      expect(mine.title, 'Oslo');
    });

    test('a new trip and an existing one cannot both be asked for', () async {
      final why = await refused('maya', 'create_group', {
        'title': 'Oslo', 'destination': 'Oslo', 'mode': 'coordinated', //
        'startDate': '2027-05-13', 'endDate': '2027-05-17',
        'newTripForUser': true, 'tripId': 'any',
      });
      expect(why, contains('either'));
    });

    test('guests cannot plan for others', () async {
      final why = await refused('guest', 'create_group', {
        'title': 'A', 'destination': 'B', 'mode': 'coordinated', //
        'startDate': '2027-05-13', 'endDate': '2027-05-17', 'yourName': 'G',
      });
      expect(why, contains('sign in'));
    });

    test('a group where everybody plans their own trip', () async {
      final own = await call('zoe', 'create_trip', {
        'title': 'My Lisbon', 'destination': 'Lisbon', //
        'startDate': '2027-05-13', 'endDate': '2027-05-17',
      });
      final tripId = (own['trip'] as Map)['id'];
      final made = await call('zoe', 'create_group', {
        'title': 'Friends', 'destination': 'Lisbon', 'mode': 'self', //
        'startDate': '2027-05-13', 'endDate': '2027-05-17', 'tripId': tripId,
      });
      expect(trip('$tripId').groupId, made['groupId']);
      final invite = await call(
          'zoe', 'get_invitation', {'groupId': made['groupId']});
      expect(invite['text'],
          contains(group('${made['groupId']}').inviteCode));
      // Whoever owns the group keeps an eye on it
      final seen =
          await call('zoe', 'get_logistics', {'groupId': made['groupId']});
      expect((seen['trips'] as List).single, containsPair('name', 'Zoe'));
    });
  });

  describe('who may do what', () {
    late String g, leo, kim;
    setUp(() async {
      final made = await lisbon();
      g = '${made['groupId']}';
      leo = idOf(made, 0);
      kim = idOf(made, 1);
      join(leo, 'leo');
      appoint(g, 'ben');
    });

    test('strangers learn nothing', () async {
      for (final (tool, args) in <(String, Map<String, dynamic>)>[
        ('get_group', {'groupId': g}),
        ('get_logistics', {'groupId': g}),
        ('update_group', {'groupId': g, 'title': 'X'}),
        ('add_travelers', {'groupId': g, 'trips': [{'travelers': ['X']}]}),
        ('add_travelers', {'tripId': leo, 'trips': [{'travelers': ['X']}]}),
        ('update_traveler', {'tripId': leo, 'name': 'X'}),
        ('remove_from_group', {'tripId': leo}),
        ('get_invitation', {'tripId': kim}),
        ('get_invitation', {'groupId': g}),
        ('set_journey_part', {'tripId': leo, 'way': 'back', 'notNeeded': true}),
        ('manage_access', {'action': 'delete_group', 'groupId': g}),
        ('manage_access', {'action': 'end_coordination', 'tripId': leo}),
        ('add_to_trips', {
          'groupId': g, 'type': 'flight', 'as': 'copies', 'plan': flightPlan(), //
        }),
      ]) {
        final why = await refused('zoe', tool, args);
        expect(why, contains('not found'), reason: tool);
        expect(why, isNot(contains('Lisbon offsite')), reason: tool);
      }
      expect((await call('zoe', 'list_groups', {}))['groups'], isEmpty);
    });

    test('a traveler sees the group, not the others', () async {
      final seen = await call('leo', 'get_group', {'groupId': g});
      expect(seen['userRole'], 'member');
      expect('$seen', isNot(contains('@example.com')));
      final trips = (seen['trips'] as List).cast<Map>();
      final own = trips.firstWhere((t) => t['tripId'] == leo);
      final others = trips.firstWhere((t) => t['tripId'] == kim);
      expect(own['canEdit'], true);
      expect(own['coordinatedByYou'], false);
      expect(others.containsKey('travelers'), false);
      expect(others['canEdit'], false);

      await refused('leo', 'get_logistics', {'groupId': g});
      await refused('leo', 'update_group', {'groupId': g, 'title': 'X'});
      await refused('leo', 'add_travelers',
          {'groupId': g, 'trips': [{'travelers': ['X']}]});
      await refused('leo', 'get_invitation', {'tripId': leo});
      await refused('leo', 'update_traveler', {'tripId': leo, 'name': 'X'});
      await refused('leo', 'manage_access',
          {'action': 'remove_co_manager', 'groupId': g, 'userId': 'ben'});
      await refused('leo', 'manage_access',
          {'action': 'make_traveler_owner', 'tripId': leo});
    });

    test('a co-manager plans, but does not decide', () async {
      final seen = await call('ben', 'get_group', {'groupId': g});
      expect(seen['userRole'], 'co-manager');
      expect('$seen', contains('leo@example.com'));
      await call('ben', 'get_logistics', {'groupId': g});
      await call('ben', 'get_invitation',
          {'tripId': kim, 'travelerId': trip(kim).travelers.first.id});
      await call('ben', 'add_travelers',
          {'groupId': g, 'trips': [{'travelers': ['Mia']}]});
      for (final action in [
        'appoint_co_manager', 'hand_over_group', 'delete_group', //
      ]) {
        await refused('ben', 'manage_access',
            {'action': action, 'groupId': g, 'userId': 'maya'});
      }
      await refused(
          'ben', 'manage_access', {'action': 'delete_trip', 'tripId': leo});
      // The trip of a new traveler belongs to the owner of the group
      expect(trip(group(g).partyTrips.keys.last).ownerId, 'maya');
    });

    test('a co-manager who was removed is out everywhere', () async {
      final person = trip(kim).travelers.first.id;
      final invite = await call(
          'ben', 'get_invitation', {'tripId': kim, 'travelerId': person});
      final oldCode = group(g).inviteCode;
      await call('maya', 'manage_access',
          {'action': 'remove_co_manager', 'groupId': g, 'userId': 'ben'});
      expect(group(g).coordinatorUserIds, ['maya']);
      expect(group(g).memberUserIds, isNot(contains('ben')));
      expect(group(g).inviteCode, isNot(oldCode));
      expect(db.docs['group_invites/$oldCode'], isNull);
      expect(db.docs['traveler_invites/${invite['code']}'], isNull);
      for (final id in [leo, kim]) {
        expect(trip(id).getRole('ben'), isNull);
        expect(trip(id).coordinatorIds, ['maya']);
      }
      await refused('ben', 'get_group', {'groupId': g});
      await refused('ben', 'get_trip_details', {'tripId': leo});
    });

    test('a co-manager can step down', () async {
      final code = group(g).inviteCode;
      await call('ben', 'manage_access',
          {'action': 'remove_co_manager', 'groupId': g, 'userId': 'ben'});
      expect(trip(leo).getRole('ben'), isNull);
      expect(group(g).inviteCode, code);
    });

    test('a connection that only reads cannot change anything', () async {
      for (final tool in TrippyMcpToolDefinitions.forGroups) {
        if (TrippyMcpToolDefinitions.onlyRead.contains(tool)) continue;
        final result = await raw('maya', tool.replaceFirst('trippy_', ''),
            {'groupId': g, 'tripId': leo},
            canChange: false);
        expect(result['isError'], true, reason: tool);
        expect('${result['content']}', contains('see trips'), reason: tool);
      }
      final seen =
          await raw('maya', 'get_group', {'groupId': g}, canChange: false);
      expect(seen['isError'], isNot(true));
    });

    test('a Viewer changes nothing', () async {
      join(kim, 'zoe', role: 'viewer');
      await refused('zoe', 'set_journey_part',
          {'tripId': kim, 'way': 'back', 'notNeeded': true});
      await refused('zoe', 'set_group_sharing',
          {'tripId': kim, 'type': 'flight', 'itemId': 'x', 'sharing': 'shared'});
    });

    test('IDs cannot lead to other documents', () async {
      expect(await refused('maya', 'get_group', {'groupId': '../trips/$leo'}),
          contains('not a valid ID'));
      await refused('maya', 'set_group_sharing', {
        'tripId': leo, 'type': 'flight', 'itemId': 'x/y/z', 'sharing': 'shared', //
      });
      await refused('maya', 'get_logistics',
          {'groupId': g, 'tripIds': ['../x']});
    });
  });

  describe('travelers and invitations', () {
    late String g, leo, kim;
    setUp(() async {
      final made = await lisbon();
      g = '${made['groupId']}';
      leo = idOf(made, 0);
      kim = idOf(made, 1);
    });

    test('an invitation works once and is not made twice', () async {
      final first = await call('maya', 'get_invitation', {'tripId': leo});
      final code = first['code'];
      expect(first['text'], contains('/join/$code'));
      expect(first['message'], contains('Nothing was sent'));
      final invite = db.docs['traveler_invites/$code']!.data;
      expect(invite['tripId'], leo);
      expect(invite['role'], 'editor');
      expect(invite['createdBy'], 'maya');
      expect(
          db.docs['trips/$leo/open_invites/${trip(leo).travelers.single.id}']!
              .data['code'],
          code);
      final again = await call('maya', 'get_invitation', {'tripId': leo});
      expect(again['code'], code);

      final seen = await call('maya', 'get_group', {'groupId': g});
      final of = (seen['trips'] as List)
          .cast<Map>()
          .firstWhere((t) => t['tripId'] == leo);
      expect((of['travelers'] as List).single, containsPair('status', 'invited'));

      join(leo, 'leo');
      expect(await refused('maya', 'get_invitation', {'tripId': leo}),
          contains('joined already'));
      // Two people share this trip
      expect(await refused('maya', 'get_invitation', {'tripId': kim}),
          allOf(contains('Kim'), contains('Jo')));
    });

    test('changing a traveler', () async {
      final person = trip(leo).travelers.single.id;
      await call('maya', 'update_traveler',
          {'tripId': leo, 'name': 'Leonard', 'color': '#2563eb'});
      expect(trip(leo).travelers.single.name, 'Leonard');
      expect(trip(leo).travelers.single.id, person);
      expect(group(g).partyTrips[leo]!.displayName, 'Leonard');
      expect(group(g).partyTrips[leo]!.colorHex, '#2563EB');
      await call('maya', 'update_traveler', {'tripId': leo, 'email': ''});
      expect(
          db.docs['trip_groups/$g/private_contacts/$leo']!.data['emails'], {});
      await refused(
          'maya', 'update_traveler', {'tripId': leo, 'email': 'nonsense'});
    });

    test('adding somebody to a trip', () async {
      final args = {
        'tripId': leo, 'requestId': 'r1', //
        'trips': [
          {'travelers': [{'name': 'Mia', 'email': 'mia@example.com'}]},
        ],
      };
      await call('maya', 'add_travelers', args);
      await call('maya', 'add_travelers', args);
      expect(trip(leo).travelerNames, 'Leo & Mia');
      expect(group(g).partyTrips[leo]!.displayName, 'Leo & Mia');
      expect(
          (db.docs['trip_groups/$g/private_contacts/$leo']!.data['emails']
                  as Map)
              .values,
          unorderedEquals(['leo@example.com', 'mia@example.com']));
    });

    test('taking a trip out of the group', () async {
      final invite = await call('maya', 'get_invitation', {'tripId': leo});
      await call('maya', 'remove_from_group', {'tripId': leo});
      expect(trip(leo).isInGroup, false);
      expect(trip(leo).isCoordinated, false);
      expect(trip(leo).ownerId, 'maya');
      expect(group(g).partyTrips.keys, [kim]);
      expect(db.docs['trip_groups/$g/private_contacts/$leo'], isNull);
      expect(db.docs['traveler_invites/${invite['code']}'], isNull);
    });

    test('ending coordination leaves the traveler\'s trip in the group',
        () async {
      await call('maya', 'manage_access',
          {'action': 'end_coordination', 'tripId': leo});
      expect(trip(leo).isCoordinated, false);
      expect(trip(leo).groupId, g);
      expect(group(g).partyTrips[leo]!.isCoordinated, false);
    });
  });

  describe('plans for several', () {
    late String g, leo, kim;
    setUp(() async {
      final made = await lisbon();
      g = '${made['groupId']}';
      leo = idOf(made, 0);
      kim = idOf(made, 1);
    });

    test('copies, once', () async {
      final args = {
        'groupId': g, 'type': 'flight', 'as': 'copies', 'requestId': 'f1', //
        'plan': flightPlan(),
      };
      final done = await call('maya', 'add_to_trips', args);
      expect(done['added'], hasLength(2));
      final count = db.docs.length;
      await call('maya', 'add_to_trips', args);
      expect(db.docs, hasLength(count));
      expect(await db.getFlights(leo), hasLength(1));
      expect((await db.getFlights(kim))!.single.tripId, kim);
      expect((await db.getFlights(kim))!.single.isGroupItem, false);
    });

    test('a copy of a plan leaves out what is personal', () async {
      final own = await call('maya', 'create_flight', {
        ...flightPlan(), 'tripId': leo, 'seat': '12A', 'bookingRef': 'ABC123', //
      });
      expect(own['inTripOf'], 'Leo');
      final id = (own['flight'] as Map)['id'];
      await call('maya', 'add_to_trips', {
        'groupId': g, 'type': 'flight', 'as': 'copies', //
        'fromTripId': leo, 'itemId': id,
      });
      final copy = (await db.getFlights(kim))!.single;
      expect(copy.flightNumber, 'TP204');
      expect(copy.seat, isNull);
      expect(copy.bookingRef, isNull);
      expect((await db.getFlights(leo))!.single.seat, '12A');
    });

    test('one shared plan, which coordinators change with the usual tools',
        () async {
      final made = await call('maya', 'add_to_trips', {
        'groupId': g, 'type': 'activity', 'as': 'shared', //
        'plan': {
          'title': 'Dinner', 'date': '2027-05-14', 'startTime': '19:00', //
        },
      });
      final id = made['itemId'];
      final plan = (await db.getGroupActivities(g))!.single;
      expect(plan.ownedByCoordinators, true);
      expect(plan.ownerTripId, isNull);
      expect(plan.appliesToParty(leo), true);

      join(leo, 'leo');
      expect(
          await refused('leo', 'update_activity',
              {'tripId': leo, 'activityId': id, 'title': 'Lunch'}),
          contains('Trip Coordinator'));
      await refused('leo', 'delete_activity', {'tripId': leo, 'activityId': id});
      final seen = await call('leo', 'get_trip_details', {'tripId': leo});
      expect((seen['activities'] as List).single, containsPair('canEdit', false));

      await call('maya', 'update_activity',
          {'tripId': kim, 'activityId': id, 'title': 'Lunch'});
      final after = (await db.getGroupActivities(g))!.single;
      expect(after.title, 'Lunch');
      expect(after.ownedByCoordinators, true);

      // Leo does not come along
      await call('leo', 'set_group_sharing', {
        'tripId': leo, 'type': 'activity', 'itemId': id, 'removeTripIds': [leo], //
      });
      expect((await db.getGroupActivities(g))!.single.appliesToParty(leo), false);
      await refused('leo', 'set_group_sharing', {
        'tripId': leo, 'type': 'activity', 'itemId': id, 'removeTripIds': [kim], //
      });
      await refused('leo', 'set_group_sharing', {
        'tripId': leo, 'type': 'activity', 'itemId': id, 'sharing': 'private', //
      });

      db.put('trip_groups/$g/activities/$id/party_details/$leo', {'notes': 'x'});
      await call('maya', 'set_group_sharing', {
        'tripId': kim, 'type': 'activity', 'itemId': id, 'sharing': 'private', //
      });
      expect(await db.getGroupActivities(g), isEmpty);
      expect(db.docs.keys.where((k) => k.contains('party_details')), isEmpty);
      final own = (await db.getActivities(kim))!.single;
      expect(own.isGroupItem, false);
      expect(own.ownedByCoordinators, false);
      expect(own.isVisibleToGroup, false);
    });

    test('sharing a plan of one trip', () async {
      final own = await call('maya', 'create_stay', {
        'tripId': leo, 'name': 'Hotel Tejo', //
        'checkInDate': '2027-05-13', 'checkOutDate': '2027-05-17',
      });
      final id = (own['stay'] as Map)['id'];
      await call('maya', 'set_group_sharing',
          {'tripId': leo, 'type': 'stay', 'itemId': id, 'sharing': 'visible'});
      expect((await db.getStays(leo))!.single.isVisibleToGroup, true);
      await call('maya', 'set_group_sharing', {
        'tripId': leo, 'type': 'stay', 'itemId': id, 'sharing': 'shared', //
        'participantTripIds': [leo], 'owner': 'coordinators',
      });
      expect(await db.getStays(leo), isEmpty);
      final shared = (await db.getGroupStays(g))!.single;
      expect(shared.ownedByCoordinators, true);
      expect(shared.appliesToParty(kim), false);
      await call('maya', 'set_group_sharing', {
        'tripId': leo, 'type': 'stay', 'itemId': id, 'addTripIds': [kim], //
      });
      expect((await db.getGroupStays(g))!.single.appliesToParty(kim), true);
    });

    test('a trip that owns shared plans cannot leave', () async {
      final own = await call('maya', 'create_stay', {
        'tripId': leo, 'name': 'Hotel Tejo', //
        'checkInDate': '2027-05-13', 'checkOutDate': '2027-05-17',
      });
      await call('maya', 'set_group_sharing', {
        'tripId': leo, 'type': 'stay', 'itemId': (own['stay'] as Map)['id'], //
        'sharing': 'shared',
      });
      expect(await refused('maya', 'remove_from_group', {'tripId': leo}),
          contains('Hotel Tejo'));
    });

    test('clashes are named, and wrong plans refused', () async {
      await call('maya', 'create_activity', {
        'tripId': leo, 'title': 'Museum', 'date': '2027-05-14', //
        'startTime': '19:00', 'endTime': '21:00',
      });
      final done = await call('maya', 'add_to_trips', {
        'groupId': g, 'type': 'activity', 'as': 'copies', //
        'plan': {
          'title': 'Dinner', 'date': '2027-05-14', 'startTime': '20:00', //
          'endTime': '22:00',
        },
      });
      expect((done['haveOtherPlansThen'] as List).single,
          containsPair('name', 'Leo'));
      for (final plan in [
        {'title': 'Dinner'},
        {'title': ' ', 'date': '2027-05-14', 'startTime': '20:00'},
        {'title': 'Dinner', 'date': 'soon', 'startTime': '20:00'},
        'Dinner',
      ]) {
        await refused('maya', 'add_to_trips', {
          'groupId': g, 'type': 'activity', 'as': 'copies', 'plan': plan, //
        });
      }
    });

    test('logistics', () async {
      await call('maya', 'create_flight', {
        ...flightPlan(), 'tripId': leo, 'bookingRef': 'ABC123', //
      });
      final missing = await call('maya', 'get_logistics', {'groupId': g});
      expect(missing['total'], 2);
      expect(missing['notLoaded'], isEmpty);
      expect('${missing['trips']}', contains('checkInDate'));

      final travel =
          await call('maya', 'get_logistics', {'groupId': g, 'view': 'travel'});
      final there = (travel['travel'] as List).cast<Map>();
      expect(there.first['part'], 'there');
      expect('${there.first['travelers']}', contains(leo));
      expect(there[1], containsPair('name', 'No travel yet'));

      final list = await call(
          'maya', 'get_logistics', {'groupId': g, 'view': 'arrivals_list'});
      expect(list['text'], contains('TP204'));
      expect(list['text'], isNot(contains('ABC123')));
      for (final view in ['stays', 'days', 'rooms_list', 'days_list']) {
        await call('maya', 'get_logistics', {'groupId': g, 'view': view});
      }

      final id = (await db.getFlights(leo))!.single.id;
      await call('maya', 'set_journey_part',
          {'tripId': leo, 'itemId': id, 'part': 'between'});
      expect((await db.getFlights(leo))!.single.journeyPart, 'between');
      await call('maya', 'set_journey_part',
          {'tripId': leo, 'way': 'back', 'notNeeded': true});
      expect(trip(leo).journeyNotNeeded, ['back']);
    });
  });

  describe('whose trip', () {
    test('a trip for others is never picked by itself', () async {
      final made = await lisbon();
      expect(
          await refused('maya', 'create_activity',
              {'title': 'Walk', 'date': '2027-05-14', 'startTime': '10:00'}),
          contains('Leo'));
      expect(
          await refused('maya', 'create_activity', {
            'tripId': 'Lisbon offsite', 'title': 'Walk', //
            'date': '2027-05-14', 'startTime': '10:00',
          }),
          allOf(contains('Several trips'), contains('Kim & Jo')));
      final list = await call('maya', 'list_trips', {});
      expect((list['trips'] as List).cast<Map>().map((t) => t['travelers']),
          unorderedEquals([['Leo'], ['Kim', 'Jo']]));
      final own = await call('maya', 'create_trip', {
        'title': 'Rome', 'destination': 'Rome', //
        'startDate': '2027-07-01', 'endDate': '2027-07-05',
      });
      final walk = await call('maya', 'create_activity',
          {'title': 'Walk', 'date': '2027-07-02', 'startTime': '10:00'});
      expect((walk['activity'] as Map)['tripId'], (own['trip'] as Map)['id']);
      expect(walk.containsKey('inTripOf'), false);
      expect(made, isNotEmpty);
    });
  });

  describe('confirming in Trippy', () {
    late String g, leo;
    setUp(() async {
      final made = await lisbon();
      g = '${made['groupId']}';
      leo = idOf(made, 0);
    });

    test('the change waits for its user', () async {
      final versions = {
        for (final d in db.docs.entries) d.key: d.value.version,
      };
      final asked = await call('maya', 'manage_access',
          {'action': 'delete_trip', 'tripId': leo});
      expect(asked['isDone'], false);
      expect(db.docs.keys.toSet().difference(versions.keys.toSet()).single,
          startsWith('mcp_codes/access_'));
      expect(trip(leo).id, leo);

      final token = Uri.parse('${asked['link']}').pathSegments.last;
      expect('${db.docs}', isNot(contains(token)));
      final requests = AccessRequests(db);
      expect(await requests.open(token, 'zoe'), isNull);
      expect(await requests.open('wrong', 'maya'), isNull);
      final request = await requests.open(token, 'maya');
      expect(request!.action, AccessAction.deleteTrip);
      expect(request.tripId, leo);
      expect(await requests.open(token, 'maya', use: true), isNotNull);
      expect(await requests.open(token, 'maya', use: true), isNull);
    });

    test('the app gets it over HTTP, for its user only', () async {
      HttpOverrides.global = null;
      final server = TrippyMcpServer(
          service: TrippyMcpService(firestore: db, isHttpMode: true),
          accessRequests: AccessRequests(db));
      final http = await server.startHttpServer(port: 0);
      final client = HttpClient();
      addTearDown(() async {
        client.close(force: true);
        await http.close(force: true);
      });
      Future<(int, String)> send(String method, String? user, String body) async {
        final r = await client.openUrl(method,
            Uri.parse('http://127.0.0.1:${http.port}/access-request'));
        if (user != null) r.headers.set('authorization', 'Bearer id-$user');
        r.write(body);
        final answer = await r.close();
        return (
          answer.statusCode,
          await answer.transform(utf8.decoder).join(),
        );
      }

      final asked = await call('maya', 'manage_access',
          {'action': 'delete_trip', 'tripId': leo});
      final token = Uri.parse('${asked['link']}').pathSegments.last;
      final body = jsonEncode({'token': token});
      expect((await send('GET', 'maya', '')).$1, 405);
      expect((await send('POST', 'maya', 'x')).$1, 400);
      expect((await send('POST', null, body)).$1, 401);
      expect((await send('POST', 'zoe', body)).$1, 404);
      final (status, answer) = await send('POST', 'maya', body);
      expect(status, 200);
      expect(jsonDecode(answer), {
        'action': 'delete_trip', 'tripId': leo, 'groupId': g, //
      });
      // Two pages at the same moment
      final use = jsonEncode({'token': token, 'use': true});
      final both = await Future.wait([
        send('POST', 'maya', use),
        send('POST', 'maya', use),
      ]);
      expect(both.map((r) => r.$1), unorderedEquals([200, 404]));
      expect((await send('POST', 'maya', body)).$1, 404);
    });

    test('it ends after an hour', () async {
      final asked = await call('maya', 'manage_access',
          {'action': 'delete_group', 'groupId': g});
      final token = Uri.parse('${asked['link']}').pathSegments.last;
      final later = AccessRequests(db,
          now: () => DateTime.now().add(const Duration(minutes: 61)));
      expect(await later.open(token, 'maya'), isNull);
    });

    test('handing over needs somebody to get it', () async {
      expect(
          await refused('maya', 'manage_access',
              {'action': 'make_traveler_owner', 'tripId': leo}),
          contains('joined'));
      expect(
          await refused('maya', 'manage_access',
              {'action': 'hand_over_group', 'groupId': g, 'userId': 'zoe'}),
          contains('no co-manager'));
      join(leo, 'leo');
      appoint(g, 'ben');
      await call('maya', 'manage_access',
          {'action': 'make_traveler_owner', 'tripId': leo});
      await call('maya', 'manage_access',
          {'action': 'hand_over_group', 'groupId': g, 'userId': 'ben'});
    });
  });

  test('when the database does not answer, nothing looks done', () async {
    db.failing = 1;
    final result = await raw('maya', 'create_group', {
      'title': 'A', 'destination': 'B', 'mode': 'coordinated', //
      'startDate': '2027-05-13', 'endDate': '2027-05-17',
    });
    expect(result['isError'], true);
    expect('${result['content']}', contains('could not be reached'));
    expect(StoreUnavailable(), isA<Exception>());
  });

  describe('Countries of days', () {
    late String leos;
    setUp(() async {
      leos = idOf(await lisbon(), 0);
      join(leos, 'leo');
    });

    test('are set by name or code, for one or several days', () async {
      final done = await call('leo', 'set_day_locations', {
        'tripId': leos,
        'date': '2027-05-14',
        'untilDate': '2027-05-15',
        'mainCountry': 'Spain',
        'otherCountries': ['pt'],
      });
      expect(done['countries'], ['Spain', 'Portugal']);
      expect(trip(leos).dayCountries, {
        '2027-05-14': ['ES', 'PT'],
        '2027-05-15': ['ES', 'PT'],
      });
      // As in calls from before countries: the main country stays
      await call('maya', 'set_day_locations', {
        'tripId': leos,
        'date': '2027-05-14',
        'locations': ['Badajoz'],
      });
      expect(trip(leos).dayCountries['2027-05-14'], ['ES', 'PT']);
      expect(trip(leos).dayLocations['2027-05-14'], ['Badajoz']);
      // Without a main country, the one that was worked out
      await call('maya', 'set_day_locations', {
        'tripId': leos,
        'date': '2027-05-16',
        'otherCountries': ['Morocco'],
      });
      expect(trip(leos).dayCountries['2027-05-16'], ['PT', 'MA']);

      final details =
          await call('leo', 'get_trip_details', {'tripId': leos});
      expect(details['trip']['countries'], [
        {
          'code': 'PT',
          'name': 'Portugal',
          'dates': [
            {'from': '2027-05-13', 'until': '2027-05-17'},
          ],
        },
        {
          'code': 'ES',
          'name': 'Spain',
          'dates': [
            {'from': '2027-05-14', 'until': '2027-05-15'},
          ],
        },
        {
          'code': 'MA',
          'name': 'Morocco',
          'dates': [
            {'from': '2027-05-16', 'until': '2027-05-16'},
          ],
        },
      ]);
    });

    test('are only from the list, and only for who may change the trip',
        () async {
      Map<String, dynamic> spain([String name = 'Spain']) =>
          {'tripId': leos, 'date': '2027-05-14', 'mainCountry': name};
      expect(await refused('leo', 'set_day_locations', spain('Spian')),
          allOf(contains('Did you mean'), contains('Spain')));
      expect(
          await refused('leo', 'set_day_locations', {
            ...spain(),
            'otherCountries': ['Atlantis'],
          }),
          contains('"Atlantis" is not a country'));
      expect(
          await refused('leo', 'set_day_locations',
              {'tripId': leos, 'date': 'soon', 'mainCountry': 'ES'}),
          contains('YYYY-MM-DD'));
      expect(await refused('zoe', 'set_day_locations', spain()),
          contains('not found'));
      join(leos, 'zoe', role: 'viewer');
      expect(await refused('zoe', 'set_day_locations', spain()),
          contains('Viewer'));
      final readOnly = await raw('leo', 'set_day_locations', spain(),
          canChange: false);
      expect(readOnly['isError'], isTrue);
      expect(trip(leos).dayCountries, isEmpty);
    });
  });
}
