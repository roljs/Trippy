// One-time steps for the change `protect-group-trips`. Only reports, unless
// --apply is given.
//
//   dart run tool/protect_group_trips.dart describe [--apply]
//     Before the new rules: tells each group what its members may know about
//     the trips in it.
//   dart run tool/protect_group_trips.dart codes --since=<UTC time> [--apply]
//     After the new rules: replaces the invite codes of trips in a group, which
//     other members could read. Codes newer than --since stay, so pass the time
//     the rules were released, also when running it again.
//
// TRIPPY_AUTH_TOKEN holds an access token for the database of
// TRIPPY_PROJECT_ID. With FIRESTORE_EMULATOR_HOST it uses the emulator.
import 'dart:io';

import 'package:trippy/core/utils/code_generator.dart';
import 'package:trippy/mcp/firestore_rest_client.dart';
import 'package:trippy/models/models.dart';

Future<void> main(List<String> args) async {
  final apply = args.contains('--apply');
  final since = args
      .where((a) => a.startsWith('--since='))
      .map((a) => DateTime.tryParse(a.substring('--since='.length)))
      .firstOrNull;
  final step = args.firstOrNull;
  final project = Platform.environment['TRIPPY_PROJECT_ID'];
  if (project == null ||
      !(step == 'describe' || (step == 'codes' && since != null))) {
    stderr.writeln('Set TRIPPY_PROJECT_ID and see the top of this file.');
    exit(64);
  }
  final store = FirestoreRestClient(projectId: project);
  final trips = await store.getTrips();
  if (trips == null) {
    stderr.writeln('The trips could not be read.');
    exit(1);
  }
  final result = await protectGroupTrips(
    store,
    trips.where((t) => t.isInGroup),
    codesSince: step == 'codes' ? since : null,
    apply: apply,
  );
  stdout.writeln(
    '$step in $project: ${result.changed} '
    '${apply ? 'changed' : 'to change'}, ${result.kept} as they should be, '
    '${result.failed} failed.${apply ? '' : ' Nothing was written.'}',
  );
  exit(result.failed == 0 ? 0 : 1);
}

/// Describes [trips] in their groups or, with [codesSince], replaces their
/// codes that are older.
Future<({int changed, int kept, int failed})> protectGroupTrips(
  FirestoreRestClient store,
  Iterable<Trip> trips, {
  DateTime? codesSince,
  required bool apply,
}) async {
  var changed = 0, kept = 0, failed = 0;
  for (final trip in trips) {
    try {
      final done = codesSince == null
          ? await _describe(store, trip, apply)
          : await _replaceCode(store, trip, codesSince, apply);
      done ? changed++ : kept++;
    } catch (e) {
      failed++;
      stderr.writeln('Trip ${trip.id}: ${e.runtimeType}');
    }
  }
  return (changed: changed, kept: kept, failed: failed);
}

Future<bool> _describe(
  FirestoreRestClient store,
  Trip trip,
  bool apply,
) async {
  if (apply) return store.describeTripInGroup(trip.id);
  final group = await store.readDocument('trip_groups/${trip.groupId}');
  final party = (group?.data['partyTrips'] as Map?)?[trip.id];
  return party is Map && party['tripTitle'] != trip.title;
}

Future<bool> _replaceCode(
  FirestoreRestClient store,
  Trip trip,
  DateTime since,
  bool apply,
) async {
  final path = 'trips/${trip.id}';
  final now = await store.readDocument(path);
  if (now == null) return false;
  final old = '${now.data['inviteCode']}'.trim().toUpperCase();
  final invite = await store.readDocument('trip_invites/$old');
  final ownsInvite = invite?.data['tripId'] == trip.id;
  if (ownsInvite) {
    // Each code has its own document, so this is when the code was made
    final madeAt = await store.documentCreatedAt('trip_invites/$old');
    if (madeAt != null && !madeAt.isBefore(since)) return false;
  }
  if (!apply) return true;
  final code = CodeGenerator.generateInviteCode();
  await store.createDocument('trip_invites/$code', {
    'inviteCode': code,
    'tripId': trip.id,
    'defaultInviteRole': now.data['defaultInviteRole'] ?? 'editor',
    'updatedAt': DateTime.now().toUtc().toIso8601String(),
  });
  if (!await store.updateDocument(
    path,
    {'inviteCode': code},
    ifUnchangedSince: now.version,
  )) {
    await store.deleteDocument('trip_invites/$code');
    throw StoreUnavailable();
  }
  if (ownsInvite) await store.deleteDocument('trip_invites/$old');
  return true;
}
