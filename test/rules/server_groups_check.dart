// Checks against the emulator that the MCP server can do what its group tools
// need, and that the app's users can go on with what it wrote under the
// security rules.
//
//   firebase emulators:exec --only firestore --project demo-trippy "dart run test/rules/server_groups_check.dart"
import 'dart:convert';
import 'dart:io';

import 'package:trippy/mcp/firestore_rest_client.dart';
import 'package:trippy/mcp/trippy_mcp_service.dart';

class _Emulator extends FirestoreRestClient {
  _Emulator([String token = 'owner'])
      : super(projectId: 'demo-trippy', initialToken: token);

  /// Somebody in the app, whom the security rules apply to
  factory _Emulator.asUser(String uid) {
    String part(Object o) =>
        base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
    return _Emulator('${part({'alg': 'none', 'typ': 'JWT'})}.${part({
          'iss': 'https://securetoken.google.com/demo-trippy',
          'aud': 'demo-trippy', 'sub': uid, 'user_id': uid, 'iat': 1, //
          'exp': 4102444800,
          'firebase': {'sign_in_provider': 'password', 'identities': {}},
        })}.');
  }

  @override
  Future<({String? name, bool isGuest})?> accountOf(String userId) async =>
      (name: userId, isGuest: false);
}

Future<void> main() async {
  if (Platform.environment['FIRESTORE_EMULATOR_HOST'] == null) {
    stderr.writeln('Only for the emulator.');
    exit(1);
  }
  final db = _Emulator();
  final run = DateTime.now().millisecondsSinceEpoch;
  final user = 'maya$run';
  Future<Map<String, dynamic>> call(String tool, Map<String, dynamic> args) async {
    final service = TrippyMcpService(
        projectId: 'demo-trippy', firestore: db, isHttpMode: true)
      ..signInAssistant(user, canChange: true);
    final watch = Stopwatch()..start();
    final r = await service.executeTool('trippy_$tool', args);
    stdout.writeln('${r['isError'] == true ? 'FAILED' : 'ok'} $tool '
        '${watch.elapsedMilliseconds} ms');
    if (r['isError'] == true) {
      stdout.writeln(r['content']);
      exit(1);
    }
    return r['data'] as Map<String, dynamic>;
  }

  final made = await call('create_group', {
    'title': 'Lisbon $run', 'destination': 'Lisbon', 'mode': 'coordinated', //
    'startDate': '2027-05-13', 'endDate': '2027-05-17', 'requestId': '$run',
    'trips': [
      for (var i = 0; i < 50; i++)
        {
          'travelers': [
            {'name': 'Traveler $i', 'email': 't$i@example.com'},
          ],
        },
    ],
  });
  final g = made['groupId'];
  final trips = (made['trips'] as List).cast<Map>();
  if (trips.length != 50) throw StateError('${made['failed']}');
  await call('get_group', {'groupId': g});
  final flight = {
    'airline': 'TAP', 'flightNumber': 'TP204', //
    'departureAirport': 'EWR', 'arrivalAirport': 'LIS',
    'departureTime': '2027-05-13T08:00:00', 'arrivalTime': '2027-05-13T19:35:00',
  };
  await call('add_to_trips', {
    'groupId': g, 'type': 'flight', 'as': 'copies', 'plan': flight, //
    'requestId': 'f$run',
  });
  final again = await call('add_to_trips', {
    'groupId': g, 'type': 'flight', 'as': 'copies', 'plan': flight, //
    'requestId': 'f$run',
  });
  if ((again['added'] as List).length != 50) throw StateError('$again');
  final dinner = await call('add_to_trips', {
    'groupId': g, 'type': 'activity', 'as': 'shared', //
    'plan': {'title': 'Dinner', 'date': '2027-05-14', 'startTime': '19:00'},
  });
  final one = trips.first['tripId'];
  await call('update_activity', {
    'tripId': one, 'activityId': dinner['itemId'], 'title': 'Lunch', //
  });
  await call('set_group_sharing', {
    'tripId': one, 'type': 'activity', 'itemId': dinner['itemId'], //
    'removeTripIds': [one],
  });
  await call('set_group_sharing', {
    'tripId': one, 'type': 'activity', 'itemId': dinner['itemId'], //
    'sharing': 'private',
  });
  for (final view in ['missing', 'travel', 'stays', 'days', 'rooms_list']) {
    final seen = await call('get_logistics', {'groupId': g, 'view': view});
    if ((seen['notLoaded'] as List).isNotEmpty) throw StateError('$seen');
  }
  final invite = await call('get_invitation', {'tripId': one});
  await call('get_invitation', {'tripId': one});

  // From here on as the app does it
  void check(String what, bool ok) {
    stdout.writeln('${ok ? 'ok' : 'FAILED'} $what');
    if (!ok) exit(1);
  }

  final leo = _Emulator.asUser('leo$run');
  final maya = _Emulator.asUser(user);
  final code = invite['code'];
  Future<Map<String, dynamic>> now(String path) async =>
      (await db.readDocument(path))!.data;
  Future<bool> isRefused(Future<Object?> Function() ask) async {
    try {
      return await ask() == false;
    } on StoreUnavailable {
      return true;
    }
  }

  final trip = await now('trips/$one');
  final person = ((trip['travelers'] as List).single as Map)['id'];
  check('a stranger cannot read the trip',
      await isRefused(() => leo.readDocument('trips/$one')));
  final asked = await leo.readDocument('traveler_invites/$code');
  check('whoever has the code sees the invitation',
      asked?.data['travelerId'] == person);
  final joining = [
    StoreWrite.update('trips/$one', {
      'members': {...trip['members'] as Map<String, dynamic>, 'leo$run': 'editor'},
      'memberIds': [...trip['memberIds'] as List, 'leo$run'],
      'travelerUserIds': {'leo$run': person},
      'joinCode': '$code:leo$run',
      'updatedAt': DateTime.now().toIso8601String(),
    }),
    StoreWrite.update('traveler_invites/$code', {'usedBy': 'leo$run'}),
  ];
  check('the traveler accepts it', await leo.commitAll(joining));
  check('once', await isRefused(() => leo.commitAll(joining)));
  check('and sees the trip',
      (await leo.readDocument('trips/$one'))?.data['id'] == one);
  final flights = await leo.listDocuments('trips/$one/flights');
  check('with its flight', flights.length == 1);
  check('and changes it', await leo.commitAll([
    StoreWrite.update(flights.single.path, {'seat': '12A'}),
  ]));
  check('the coordinator changes it too', await maya.commitAll([
    StoreWrite.update(flights.single.path, {'gate': 'B4'}),
    StoreWrite.update('trips/$one', {
      'title': 'Offsite', 'updatedAt': DateTime.now().toIso8601String(), //
    }),
  ]));
  check('no other trip opens for the traveler', await isRefused(
      () => leo.readDocument('trips/${trips[2]['tripId']}')));
  final group = await now('trip_groups/$g');
  check('the coordinator changes the group in the app', await maya.commitAll([
    StoreWrite.update('trip_groups/$g', {
      'title': 'Lisbon offsite', 'updatedAt': DateTime.now().toIso8601String(), //
    }),
    StoreWrite.update('group_invites/${group['inviteCode']}',
        {'title': 'Lisbon offsite'}),
  ]));
  check('and reads the emails', (await maya.listDocuments(
      'trip_groups/$g/private_contacts')).length == 50);
  final shared = await call('add_to_trips', {
    'groupId': g, 'type': 'stay', 'as': 'shared', //
    'plan': {
      'name': 'Hotel Tejo', 'checkInDate': '2027-05-13', //
      'checkOutDate': '2027-05-17',
    },
  });
  check('and changes a shared plan', await maya.commitAll([
    StoreWrite.update(
        'trip_groups/$g/stays/${shared['itemId']}', {'address': 'Rua A'}),
  ]));

  await call('update_traveler', {'tripId': one, 'name': 'Leo', 'email': ''});
  await call('manage_access', {'action': 'delete_trip', 'tripId': one});
  await call('manage_access', {'action': 'end_coordination', 'tripId': one});
  await call('remove_from_group', {'tripId': trips[1]['tripId']});
  final left = await call('get_group', {'groupId': g});
  if ((left['trips'] as List).length != 49) throw StateError('$left');
  stdout.writeln('All as expected.');
  exit(0);
}
