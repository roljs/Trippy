// Runs the real app, or its real Firestore repository, against LOCAL emulators.
// It never uses the production Firebase options.
//
//   flutter run -d web-server --web-port 5055 -t test/e2e/emulator_app.dart
//
//   http://localhost:5055/?user=alex   the app, signed in as a test user
//   http://localhost:5055/?run=flows   every Group Trip flow, with many users
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trippy/data/repositories/firestore_trip_repository.dart';
import 'package:trippy/main.dart' show TrippyApp;
import 'package:trippy/models/models.dart';

const _options = FirebaseOptions(
  apiKey: 'demo',
  appId: '1:1:web:1',
  messagingSenderId: '1',
  projectId: 'demo-trippy',
);

typedef Session = ({String uid, FirestoreTripRepository repo});

Future<Session> signIn(String name, {FirebaseApp? app}) async {
  final target =
      app ?? await Firebase.initializeApp(name: name, options: _options);
  final auth = FirebaseAuth.instanceFor(app: target);
  await auth.useAuthEmulator('127.0.0.1', 9099);
  final db = FirebaseFirestore.instanceFor(app: target);
  // Same settings as lib/main.dart for the app itself.
  db.settings = Settings(
    persistenceEnabled: app != null,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );
  // A browser allows six connections per host, and each user holds two open, so
  // every user gets their own name for this machine.
  db.useFirestoreEmulator('$name.localhost', 8080);

  final email = '$name@example.test';
  const password = 'emulator-only';
  UserCredential user;
  try {
    user = await auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
  } on FirebaseAuthException {
    user = await auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }
  return (uid: user.user!.uid, repo: FirestoreTripRepository(db));
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final query = Uri.base.queryParameters;
  if (query['run'] == 'flows') {
    runApp(const _FlowReport());
    return;
  }
  final app = await Firebase.initializeApp(options: _options);
  await signIn(query['user'] ?? 'alex', app: app);
  runApp(const ProviderScope(child: TrippyApp()));
}

class _FlowReport extends StatefulWidget {
  const _FlowReport();

  @override
  State<_FlowReport> createState() => _FlowReportState();
}

class _FlowReportState extends State<_FlowReport> {
  final _lines = <String>[];

  @override
  void initState() {
    super.initState();
    _run();
  }

  void _log(String line) {
    debugPrint('FLOW $line');
    setState(() => _lines.add(line));
  }

  Future<void> _run() async {
    var failed = 0;
    for (final flow in _flows.entries) {
      try {
        await flow.value().timeout(const Duration(seconds: 30));
        _log('PASS ${flow.key}');
      } catch (e, st) {
        failed++;
        _log('FAIL ${flow.key}: $e\n$st');
      }
    }
    _log('DONE ${_flows.length - failed} passed, $failed failed');
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(
          body: ListView(children: [for (final l in _lines) Text(l)]),
        ),
      );
}

// --- Fixtures ---

final _run = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
var _next = 0;
String _id(String prefix) => '${prefix}_${_run}_${_next++}';
String _code(String prefix) =>
    '$prefix-${_run.substring(_run.length - 5)}${_next++}'.toUpperCase();

final _sessions = <String, Future<Session>>{};
Future<Session> _as(String name) =>
    _sessions[name] ??= signIn('$name-$_run');

void _check(bool ok, String what) {
  if (!ok) throw StateError('Expected: $what');
}

Future<void> _throws(Future<Object?> action, String what) async {
  try {
    await action;
  } catch (_) {
    return;
  }
  throw StateError('Expected a refusal: $what');
}

Future<Trip> _newTrip(
  Session owner, {
  MemberRole inviteRole = MemberRole.editor,
}) {
  final now = DateTime.now();
  return owner.repo.createTrip(Trip(
    id: _id('trip'),
    title: 'Lisbon',
    destination: 'Lisbon',
    startDate: DateTime(2027, 5, 2),
    endDate: DateTime(2027, 5, 8),
    ownerId: owner.uid,
    inviteCode: _code('T'),
    defaultInviteRole: inviteRole,
    members: {owner.uid: MemberRole.owner},
    createdAt: now,
    updatedAt: now,
  ));
}

Future<TripGroup> _newGroup(Session owner, {Trip? trip}) {
  final now = DateTime.now();
  return owner.repo.createTripGroup(
    group: TripGroup(
      id: _id('group'),
      title: 'Lisbon 2027',
      destination: 'Lisbon',
      startDate: DateTime(2027, 5, 1),
      endDate: DateTime(2027, 5, 10),
      inviteCode: _code('G'),
      createdByUserId: owner.uid,
      memberUserIds: [owner.uid],
      partyTrips: const {},
      createdAt: now,
      updatedAt: now,
    ),
    initialPartyTrip: trip,
    partyDisplayName: 'Alex',
    partyColorHex: '#2563EB',
  );
}

Future<void> _join(Session user, TripGroup group, Trip trip) async {
  final joined = await user.repo.joinTripGroup(
    inviteCode: group.inviteCode,
    partyTrip: trip,
    partyDisplayName: 'Party',
    partyColorHex: '#0D9488',
  );
  _check(joined != null, 'the invite code finds the group');
}

typedef Party = ({
  Session alex,
  Session maya,
  Trip alexTrip,
  Trip mayaTrip,
  TripGroup group,
});

/// Alex owns a group with a trip of their own and one of Maya's.
Future<Party> _twoParties({MemberRole inviteRole = MemberRole.editor}) async {
  final alex = await _as('alex');
  final maya = await _as('maya');
  final alexTrip = await _newTrip(alex);
  final mayaTrip = await _newTrip(maya, inviteRole: inviteRole);
  final group = await _newGroup(alex, trip: alexTrip);
  await _join(maya, group, mayaTrip);
  return (
    alex: alex,
    maya: maya,
    alexTrip: alexTrip,
    mayaTrip: mayaTrip,
    group: (await alex.repo.getTripGroup(group.id))!,
  );
}

/// Maya shares one stay, activity and flight; both parties add private notes.
Future<({Stay stay, Activity activity, Flight flight})> _shareItems(
  Party p,
) async {
  final tripId = p.mayaTrip.id;
  final stay = Stay(
    id: _id('stay'),
    tripId: tripId,
    type: StayType.rental,
    name: 'Alfama House',
    checkInDate: DateTime(2027, 5, 2),
    checkOutDate: DateTime(2027, 5, 5),
    notes: 'Key under the mat',
    links: const ['https://example.com/house'],
  );
  final activity = Activity(
    id: _id('activity'),
    tripId: tripId,
    date: DateTime(2027, 5, 3),
    startTime: '10:00',
    title: 'Tram 28',
  );
  final flight = Flight(
    id: _id('flight'),
    tripId: tripId,
    airline: 'TAP',
    flightNumber: 'TP1',
    departureAirport: 'JFK',
    arrivalAirport: 'LIS',
    departureTime: DateTime(2027, 5, 1, 20),
    arrivalTime: DateTime(2027, 5, 2, 8),
  );
  final repo = p.maya.repo;
  await repo.addStay(stay);
  await repo.addActivity(activity);
  await repo.addFlight(flight);
  final shared = (
    stay: await repo.upgradeStayToGroup(
      groupId: p.group.id, stay: stay, ownerPartyName: 'Maya'),
    activity: await repo.upgradeActivityToGroup(
      groupId: p.group.id, activity: activity, ownerPartyName: 'Maya'),
    flight: await repo.upgradeFlightToGroup(
      groupId: p.group.id, flight: flight, ownerPartyName: 'Maya'),
  );
  for (final (type, id) in [
    (GroupItemType.stay, stay.id),
    (GroupItemType.activity, activity.id),
    (GroupItemType.flight, flight.id),
  ]) {
    for (final (session, trip) in [
      (p.alex, p.alexTrip),
      (p.maya, p.mayaTrip),
    ]) {
      await session.repo.saveGroupPartyDetails(GroupPartyDetails(
        partyTripId: trip.id,
        partyDisplayName: 'Party',
        groupId: p.group.id,
        itemType: type,
        itemId: id,
        seat: '1A',
        updatedAt: DateTime.now(),
      ));
    }
  }
  return shared;
}

Future<int> _groupItemCount(Session s, String groupId) async =>
    (await s.repo.getGroupStays(groupId)).length +
    (await s.repo.getGroupActivities(groupId)).length +
    (await s.repo.getGroupFlights(groupId)).length;

// --- Flows ---

final _flows = <String, Future<void> Function()>{
  'standalone group: create, list live, link a trip, delete': () async {
    final solo = await _as('solo');
    final group = await _newGroup(solo);
    final listed = await solo.repo
        .watchGroupsForUser(solo.uid)
        .firstWhere((gs) => gs.any((g) => g.id == group.id));
    _check(listed.single.partyTrips.isEmpty, 'one group with no parties');

    final trip = await _newTrip(solo);
    await solo.repo.linkTripToGroup(
      groupId: group.id,
      trip: trip,
      partyDisplayName: 'Solo',
      partyColorHex: '#2563EB',
    );
    _check((await solo.repo.getTripById(trip.id))!.groupId == group.id,
        'the trip is linked');
    await solo.repo.deleteOrDissolveTripGroup(group.id);
    _check(await solo.repo.getTripGroup(group.id) == null, 'group deleted');
    _check(!(await solo.repo.getTripById(trip.id))!.isInGroup, 'trip unlinked');
    _check(await solo.repo.getGroupInviteByCode(group.inviteCode) == null,
        'invite deleted');
  },
  'join, rename the party, leave': () async {
    final p = await _twoParties();
    _check(p.group.partyTrips.length == 2, 'two parties');
    await p.maya.repo.updatePartyGroupSettings(
      groupId: p.group.id,
      tripId: p.mayaTrip.id,
      displayName: 'Maya & Max',
    );
    await p.maya.repo
        .leaveTripGroup(groupId: p.group.id, tripId: p.mayaTrip.id);
    final after = (await p.alex.repo.getTripGroup(p.group.id))!;
    _check(after.partyTrips.keys.single == p.alexTrip.id, 'only Alex is left');
    _check(!after.hasMember(p.maya.uid), 'Maya is no longer a member');
    _check(!(await p.maya.repo.getTripById(p.mayaTrip.id))!.isInGroup,
        'the trip lost its group fields');
  },
  'two parties join, then leave, at the same moment': () async {
    final alex = await _as('alex');
    final maya = await _as('maya');
    final leo = await _as('leo');
    final group = await _newGroup(alex);
    final mayaTrip = await _newTrip(maya);
    final leoTrip = await _newTrip(leo);
    await Future.wait([
      _join(maya, group, mayaTrip),
      _join(leo, group, leoTrip),
    ]);
    final after = (await alex.repo.getTripGroup(group.id))!;
    _check(after.partyTrips.length == 2, 'neither join was lost');
    _check(after.hasMember(maya.uid) && after.hasMember(leo.uid),
        'both are members');
    await Future.wait([
      maya.repo.leaveTripGroup(groupId: group.id, tripId: mayaTrip.id),
      leo.repo.leaveTripGroup(groupId: group.id, tripId: leoTrip.id),
    ]);
    final empty = (await alex.repo.getTripGroup(group.id))!;
    _check(empty.partyTrips.isEmpty && empty.memberUserIds.length == 1,
        'both left at the same moment too');
  },
  for (final role in [MemberRole.editor, MemberRole.viewer])
    'join a trip that is already in a group, as ${role.name}': () async {
      final p = await _twoParties(inviteRole: role);
      final mia = await _as('mia');
      for (var i = 0; i < 2; i++) {
        _check(
            await mia.repo.joinTripWithCode(p.mayaTrip.inviteCode, mia.uid),
            'joined');
      }
      final group = (await mia.repo.getTripGroup(p.group.id))!;
      _check(group.hasMember(mia.uid), 'Mia is in the group');
      _check(
          group.partyTrips[p.mayaTrip.id]!.memberIds.contains(mia.uid),
          'Mia is in the party');
      _check((await mia.repo.getTripById(p.mayaTrip.id))!.getRole(mia.uid) ==
          role, 'Mia has the invited role');
      await mia.repo.getGroupStays(p.group.id);
    },
  'edit details and transfer ownership': () async {
    final p = await _twoParties();
    Future<void> rename(Session s, String title) =>
        s.repo.updateTripGroupDetails(
          p.group.id,
          title: title,
          destination: 'Porto',
          startDate: DateTime(2027, 6, 1),
          endDate: DateTime(2027, 6, 5),
        );
    await rename(p.alex, 'Porto');
    await _throws(rename(p.maya, 'Hijacked'), 'a member edits the details');
    await p.alex.repo.transferGroupOwnership(p.group.id, p.maya.uid);
    await rename(p.maya, 'Maya edits');
    await _throws(rename(p.alex, 'Hijacked'), 'the old owner edits');
    await _throws(p.alex.repo.deleteOrDissolveTripGroup(p.group.id),
        'the old owner deletes');
    final invite =
        (await p.alex.repo.getGroupInviteByCode(p.group.inviteCode))!;
    _check(invite.title == 'Maya edits', 'the invite follows the group');
  },
  'delete shared items that others have private notes on': () async {
    final p = await _twoParties();
    final items = await _shareItems(p);
    _check(await _groupItemCount(p.alex, p.group.id) == 3, 'three items');
    await _throws(p.alex.repo.deleteGroupStay(p.group.id, items.stay.id),
        'another party deletes the item');
    await p.maya.repo.deleteGroupStay(p.group.id, items.stay.id);
    await p.maya.repo.deleteGroupActivity(p.group.id, items.activity.id);
    await p.maya.repo.deleteGroupFlight(p.group.id, items.flight.id);
    _check(await _groupItemCount(p.alex, p.group.id) == 0, 'no items');
  },
  'items block leaving; transfer and downgrade free the party': () async {
    final p = await _twoParties();
    final items = await _shareItems(p);
    Future<void> leave() => p.maya.repo
        .leaveTripGroup(groupId: p.group.id, tripId: p.mayaTrip.id);
    await _throws(leave(), 'leaving while owning items');
    await p.maya.repo.transferGroupItemOwnership(
      groupId: p.group.id,
      itemType: GroupItemType.stay,
      itemId: items.stay.id,
      newOwnerTripId: p.alexTrip.id,
      newOwnerPartyName: 'Alex',
    );
    await p.maya.repo.downgradeGroupActivity(
      groupId: p.group.id,
      groupActivity: items.activity,
      targetTripId: p.mayaTrip.id,
    );
    await p.maya.repo.downgradeGroupFlight(
      groupId: p.group.id,
      groupFlight: items.flight,
      targetTripId: p.mayaTrip.id,
    );
    await leave();
  },
  'delete a shared group: each party cleans up its own trip': () async {
    final p = await _twoParties();
    await _shareItems(p);
    await p.alex.repo.deleteOrDissolveTripGroup(p.group.id);
    final dissolved = (await p.alex.repo.getTripGroup(p.group.id))!;
    _check(dissolved.isDissolved, 'dissolved while Maya is still linked');
    _check(!(await p.alex.repo.getTripById(p.alexTrip.id))!.isInGroup,
        'Alex is unlinked at once');
    final late = await _as('leo');
    final lateTrip = await _newTrip(late);
    _check(
        await late.repo.joinTripGroup(
              inviteCode: p.group.inviteCode,
              partyTrip: lateTrip,
              partyDisplayName: 'Late',
              partyColorHex: '#0D9488',
            ).then((g) => g == null, onError: (_) => true),
        'nobody can join any more');

    for (var i = 0; i < 2; i++) {
      await p.maya.repo.cleanupDissolvedGroupForTrip(
          groupId: p.group.id, tripId: p.mayaTrip.id);
    }
    final stay = (await p.maya.repo.getStays(p.mayaTrip.id)).single;
    _check(!stay.isGroupItem && stay.notes == 'Key under the mat',
        'the stay is personal again, with its notes');
    _check((await p.maya.repo.getActivities(p.mayaTrip.id)).length == 1,
        'one activity');
    _check((await p.maya.repo.getFlights(p.mayaTrip.id)).length == 1,
        'one flight');
    _check(!(await p.maya.repo.getTripById(p.mayaTrip.id))!.isInGroup,
        'Maya is unlinked');
    await p.alex.repo.deleteOrDissolveTripGroup(p.group.id);
    _check(await p.alex.repo.getTripGroup(p.group.id) == null,
        'the empty group is gone');
  },
};
