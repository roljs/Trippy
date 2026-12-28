// Checks tool/protect_group_trips.dart, and how the MCP server describes a
// trip in its group, against the emulator.
//
//   firebase emulators:exec --only firestore --project demo-trippy "dart run test/rules/protect_group_trips_check.dart"
import 'dart:io';

import 'package:trippy/mcp/firestore_rest_client.dart';

import '../../tool/protect_group_trips.dart' show protectGroupTrips;

void main() async {
  if (Platform.environment['FIRESTORE_EMULATOR_HOST'] == null) {
    stderr.writeln('Run this through `firebase emulators:exec`.');
    exit(1);
  }
  final store =
      FirestoreRestClient(projectId: 'demo-trippy', initialToken: 'owner');
  var failed = 0;
  void expect(String what, bool ok) {
    stdout.writeln('${ok ? 'ok    ' : 'FAILED'} $what');
    if (!ok) failed++;
  }

  Map<String, Object?> trip(String id, String? groupId) => {
        'id': id,
        'title': 'Trip $id',
        'destination': 'Lisbon',
        'startDate': '2027-05-02T00:00:00.000',
        'endDate': '2027-05-08T00:00:00.000',
        'ownerId': 'maya',
        'members': {'maya': 'owner'},
        'memberIds': ['maya'],
        'inviteCode': 'TRIP-OLD$id',
        'defaultInviteRole': 'viewer',
        'groupId': ?groupId,
        'createdAt': '2026-12-01T00:00:00.000',
        'updatedAt': '2026-12-01T00:00:00.000',
      };
  Map<String, Object?> party(String id) =>
      {'tripId': id, 'displayName': 'Maya', 'memberIds': ['maya']};
  await store.createDocument('trips/m', trip('m', 'g'));
  await store.createDocument('trips/solo', trip('solo', null));
  await store.createDocument('trips/lost', trip('lost', 'gone'));
  await store.createDocument('trip_groups/g', {
    'title': 'Group',
    'partyTrips': {'m': party('m'), 'other-party': party('other-party')},
  });
  await store.createDocument(
      'trip_invites/TRIP-OLDM', {'tripId': 'm', 'inviteCode': 'TRIP-OLDM'});

  Future<Map<String, dynamic>> doc(String path) async =>
      (await store.readDocument(path))!.data;
  final grouped = (await store.getTrips())!.where((t) => t.isInGroup).toList();
  expect('finds the trips in a group', grouped.length == 2);

  var r = await protectGroupTrips(store, grouped, apply: false);
  expect('reports first', r == (changed: 1, kept: 1, failed: 0));
  expect('and writes nothing',
      (await doc('trip_groups/g'))['partyTrips']['m']['tripTitle'] == null);
  r = await protectGroupTrips(store, grouped, apply: true);
  expect('describes', r == (changed: 1, kept: 1, failed: 0));
  final parties = (await doc('trip_groups/g'))['partyTrips'] as Map;
  expect(
      'with title, dates and owner, and keeps the rest',
      parties['m']['tripTitle'] == 'Trip m' &&
          parties['m']['tripStartDate'] == '2027-05-02T00:00:00.000' &&
          parties['m']['tripOwnerId'] == 'maya' &&
          parties['m']['displayName'] == 'Maya' &&
          '${parties['other-party']}' == '${party('other-party')}');
  r = await protectGroupTrips(store, grouped, apply: true);
  expect('has nothing to do again', r.changed == 0 && r.failed == 0);

  final renamed = (await store.getTrips())!.firstWhere((t) => t.id == 'm');
  await store.saveTrip(renamed.copyWith(title: 'By an assistant'));
  expect(
      'an assistant\'s change reaches the group',
      (await doc('trip_groups/g'))['partyTrips']['m']['tripTitle'] ==
          'By an assistant');
  await store.saveTrip(renamed);

  final since = DateTime.now().toUtc().add(const Duration(seconds: 1));
  await Future<void>.delayed(const Duration(seconds: 2));
  r = await protectGroupTrips(store, grouped, codesSince: since, apply: false);
  expect('reports codes', r.changed == 2);
  expect('and keeps them', (await doc('trips/m'))['inviteCode'] == 'TRIP-OLDm');
  r = await protectGroupTrips(store, grouped, codesSince: since, apply: true);
  expect('replaces codes', r == (changed: 2, kept: 0, failed: 0));
  final code = (await doc('trips/m'))['inviteCode'];
  final invite = await doc('trip_invites/$code');
  expect('the new code leads to the trip',
      code != 'TRIP-OLDm' && invite['tripId'] == 'm' && invite['defaultInviteRole'] == 'viewer');
  expect('the old one leads nowhere',
      await store.readDocument('trip_invites/TRIP-OLDM') == null);
  expect('other fields stay', (await doc('trips/m'))['title'] == 'Trip m');
  expect('a trip without a group keeps its code',
      (await doc('trips/solo'))['inviteCode'] == 'TRIP-OLDsolo');
  r = await protectGroupTrips(store, grouped, codesSince: since, apply: true);
  expect('running it again keeps new codes', r == (changed: 0, kept: 2, failed: 0));
  exit(failed == 0 ? 0 : 1);
}
