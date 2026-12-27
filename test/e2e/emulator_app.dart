// Runs the real app, or its real Firestore repository, against LOCAL emulators.
// It never uses the production Firebase options.
//
//   firebase emulators:start --only auth,firestore,storage --project demo-trippy
//   flutter run -d web-server --web-port 5055 -t test/e2e/emulator_app.dart
//
//   http://localhost:5055/?user=alex   the app, signed in as a test user
//   http://localhost:5055/?user=kim&seed=wallet   with a trip in progress
//   http://localhost:5055/?run=coordination   runs the flows of Trip Coordinators
//   http://localhost:5055/?user=sam&seed=coordinated   plans trips for others
//   http://localhost:5055/?user=sam&seed=coordinated&confirm=delete_trip   confirms
//     what an assistant prepared
//   http://localhost:5055/?user=lee&seed=group   in a group of somebody else
//   http://localhost:5055/join/DEMO-TRIP?user=none&seed=invite   a new invitee
//   http://localhost:5055/?run=uploads   who may add and open attachments
//   http://localhost:5055/?run=flows   every Group Trip flow, with many users
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:trippy/core/logistics/group_logistics.dart' show copyFor;
import 'package:trippy/core/utils/attachment_upload_helper.dart';
import 'package:trippy/data/repositories/firestore_trip_repository.dart';
import 'package:trippy/main.dart' show TrippyApp;
import 'package:trippy/models/access_request.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/export_import/trip_export_service.dart';
import 'package:trippy/state/confirm_providers.dart';
import 'package:trippy/state/travel_documents.dart';

/// Other ports, with --dart-define, for emulators beside others
const _firestorePort =
    int.fromEnvironment('FIRESTORE_PORT', defaultValue: 8080);

/// The server that holds travel documents. Run it for the emulators:
///   TRIPPY_PROJECT_ID=demo-trippy TRIPPY_STORAGE_BUCKET=demo-trippy.appspot.com
///   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080
///   FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099
///   FIREBASE_STORAGE_EMULATOR_HOST=127.0.0.1:9199
///   dart run bin/trippy_mcp_server.dart --port 8090
const _documentServer = String.fromEnvironment('DOCUMENT_SERVER',
    defaultValue: 'http://localhost:8090');

const _options = FirebaseOptions(
  apiKey: 'demo',
  appId: '1:1:web:1',
  messagingSenderId: '1',
  projectId: 'demo-trippy',
  storageBucket: 'demo-trippy.appspot.com',
);

typedef Session = ({String uid, FirestoreTripRepository repo});

Future<({FirebaseAuth auth, FirebaseFirestore db})> _connect(
  String name, {
  FirebaseApp? app,
}) async {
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
  db.useFirestoreEmulator('$name.localhost', _firestorePort);
  return (auth: auth, db: db);
}

Future<Session> signIn(String name, {FirebaseApp? app}) async {
  final (:auth, :db) = await _connect(name, app: app);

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
    runApp(_FlowReport(_flows));
    return;
  }
  if (query['run'] == 'coordination') {
    runApp(_FlowReport(_coordination));
    return;
  }
  if (query['run'] == 'uploads') {
    runApp(_FlowReport({'who may add and open attachments': _uploads}));
    return;
  }
  final app = await Firebase.initializeApp(options: _options);
  if (query['seed'] == 'invite') await _seedInvite();
  if (query['user'] == 'none') {
    await _connect('none', app: app);
  } else {
    final session = await signIn(query['user'] ?? 'alex', app: app);
    if (query['seed'] == 'wallet') await _seedWallet(session);
    if (query['seed'] == 'group') await _seedGroup(session);
    if (query['seed'] == 'coordinated') await _seedCoordinated(session);
  }
  final confirms = query['confirm'];
  runApp(ProviderScope(overrides: [
    travelDocumentServerProvider.overrideWithValue(TravelDocumentServer(
        _documentServer,
        idToken: () async => FirebaseAuth.instance.currentUser?.getIdToken())),
    if (confirms != null) ...[
      pendingConfirmProvider.overrideWith(_AskedToConfirm.new),
      accessRequestServiceProvider.overrideWithValue(_Prepared(confirms)),
    ],
  ], child: const TrippyApp()));
}

class _AskedToConfirm extends PendingConfirmNotifier {
  @override
  String? build() => 'a-token-that-is-not-real';
}

/// Answers like the server, about the first group that the user coordinates
class _Prepared extends AccessRequestService {
  final String action;
  _Prepared(this.action);

  @override
  Future<AccessRequest?> open(String token,
      {required String idToken, bool use = false}) async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final repo = FirestoreTripRepository();
    final group = (await repo.watchGroupsForUser(uid).first).first;
    final trip = (await repo.getTripsForUser(uid))
        .firstWhere((t) => t.isCoordinatedBy(uid));
    return AccessRequest(AccessAction.of(action)!,
        groupId: group.id,
        tripId: trip.id,
        userId: trip.travelerUserIds.keys.firstOrNull);
  }
}

/// A group by somebody else that the code DEMO-TRIP leads to.
Future<void> _seedInvite() async {
  final host = await _as('host');
  if (await host.repo.getGroupInviteByCode('DEMO-TRIP') != null) return;
  await _newGroup(host, trip: await _newTrip(host), code: 'DEMO-TRIP');
}

/// A trip of the user in a group with somebody else's trip.
Future<void> _seedGroup(Session user) async {
  if ((await user.repo.getTripsForUser(user.uid)).isNotEmpty) return;
  final host = await _as('host');
  final group = await _newGroup(host, trip: await _newTrip(host));
  await _join(user, group, await _newTrip(user));
}

/// A trip that is under way, with a document on every kind of item.
Future<void> _seedWallet(Session user) async {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final trip = await _newTrip(user);
  await user.repo.updateTrip(trip.copyWith(
    title: 'Lisbon with friends',
    startDate: today,
    endDate: DateTime(today.year, today.month, today.day + 6),
    attachments: const ['Portugal visa|https://example.com/visa.pdf'],
  ));
  await user.repo.addFlight(Flight(
    id: _id('flight'),
    tripId: trip.id,
    airline: 'TAP',
    flightNumber: '202',
    departureAirport: 'JFK',
    arrivalAirport: 'LIS',
    departureTime: now.add(const Duration(hours: 3)),
    arrivalTime: now.add(const Duration(hours: 10)),
    attachments: [
      'Boarding pass|${Uri.base.origin}/icons/Icon-512.png',
      'Lounge voucher|https://example.com/lounge.pdf',
    ],
  ));
  await user.repo.addStay(Stay(
    id: _id('stay'),
    tripId: trip.id,
    type: StayType.hotel,
    name: 'Alfama House',
    checkInDate: today,
    checkOutDate: DateTime(today.year, today.month, today.day + 3),
    attachments: const ['Booking|https://example.com/booking.pdf'],
  ));
}

class _FlowReport extends StatefulWidget {
  final Map<String, Future<void> Function()> flows;
  const _FlowReport(this.flows);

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
    for (final flow in widget.flows.entries) {
      try {
        await flow.value().timeout(const Duration(seconds: 30));
        _log('PASS ${flow.key}');
      } catch (e, st) {
        failed++;
        _log('FAIL ${flow.key}: $e\n$st');
      }
    }
    _log('DONE ${widget.flows.length - failed} passed, $failed failed');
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
  String? code,
}) async {
  final now = DateTime.now();
  final trip = await owner.repo.createTrip(Trip(
    id: _id('trip'),
    title: 'Lisbon',
    destination: 'Lisbon',
    startDate: DateTime(2027, 5, 2),
    endDate: DateTime(2027, 5, 8),
    ownerId: owner.uid,
    inviteCode: code ?? _code('T'),
    defaultInviteRole: inviteRole,
    members: {owner.uid: MemberRole.owner},
    createdAt: now,
    updatedAt: now,
  ));
  // The app does this for every trip of the signed-in user.
  if (code == null) await owner.repo.publishTripInvite(trip);
  return trip;
}

Future<TripGroup> _newGroup(Session owner, {Trip? trip, String? code}) {
  final now = DateTime.now();
  return owner.repo.createTripGroup(
    group: TripGroup(
      id: _id('group'),
      title: 'Lisbon 2027',
      destination: 'Lisbon',
      startDate: DateTime(2027, 5, 1),
      endDate: DateTime(2027, 5, 10),
      inviteCode: code ?? _code('G'),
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

/// Uses the app's real upload code, which works on the default Firebase app.
Future<void> _uploads() async {
  final app = await Firebase.initializeApp(options: _options);
  final owner = await signIn('owner-$_run', app: app);
  await FirebaseStorage.instance.useStorageEmulator('127.0.0.1', 9199);
  final trip = await _newTrip(owner);
  final viewer = await _as('viewer');
  await owner.repo.updateTrip(trip.copyWith(
      members: {...trip.members, viewer.uid: MemberRole.viewer}));
  final bytes = Uint8List.fromList(List.filled(2000, 7));
  Future<String> upload({String? tripId}) => AttachmentUploadHelper.uploadBytes(
      bytes: bytes, fileName: 'visa.pdf', tripId: tripId);
  Future<void> isSaved(String url) async => _check(
      (await http.get(Uri.parse(url))).bodyBytes.length == 2000, 'saved');
  Future<void> read(String url) =>
      FirebaseStorage.instance.ref(Uri.parse(url).pathSegments.last).getData();
  Future<void> become(String name) async {
    await FirebaseAuth.instance.signOut();
    try {
      await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: '$name-$_run@example.test', password: 'emulator-only');
    } on FirebaseAuthException {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: '$name-$_run@example.test', password: 'emulator-only');
    }
  }

  final url = await upload(tripId: trip.id);
  await isSaved(url);
  await read(url);
  final early = await upload();
  await isSaved(early);

  await become('viewer');
  await read(url);
  await _throws(upload(tripId: trip.id), 'a viewer uploads');

  await become('outsider');
  await _throws(read(url), 'an outsider reads the file');
  await _throws(read(early), 'an outsider reads a file without a trip');
  await _throws(
      FirebaseStorage.instance.ref('trips/${trip.id}/attachments').listAll(),
      'an outsider lists the files');
  await _throws(
      FirebaseStorage.instance.ref('attachments').listAll(), 'listing all');
  try {
    await upload(tripId: trip.id);
    _check(false, 'a refused upload');
  } on AttachmentUploadException catch (e) {
    _check(e.message.contains('not allowed'), 'a clear message, not: $e');
  }
}

typedef Coordinated = ({
  Session alex,
  Session bea,
  Session leo,
  TripGroup group,
  Trip leoTrip,
  Trip kimTrip,
});

PersonalInvite _inviteTo(Trip trip, Session by, {String? code}) =>
    PersonalInvite(
      code: code ?? _code('T-CODE'),
      tripId: trip.id,
      travelerId: trip.travelers.first.id,
      travelerName: trip.travelers.first.name,
      title: trip.title,
      startDate: trip.startDate,
      endDate: trip.endDate,
      groupId: trip.groupId,
      createdBy: by.uid,
      coordinatorNames: const ['Alex'],
      createdAt: DateTime.now(),
    );

Future<Trip> _addTraveler(Session by, TripGroup group, String name,
    {String? id}) {
  final now = DateTime.now();
  return by.repo.addCoordinatedTrip(
    groupId: group.id,
    trip: Trip(
      id: id ?? _id('trip'),
      title: group.title,
      destination: group.destination,
      startDate: group.startDate,
      endDate: group.endDate,
      ownerId: by.uid,
      inviteCode: _code('T'),
      members: {by.uid: MemberRole.owner},
      travelers: [Traveler(id: 'p_$name', name: name)],
      createdAt: now,
      updatedAt: now,
    ),
    partyName: name,
    partyColorHex: '#2563EB',
    emails: {'p_$name': '$name@example.test'},
  );
}

/// Alex coordinates a group with trips for Leo and Kim, Bea is co-manager and
/// Leo has joined.
Future<Coordinated> _coordinate({bool withBea = true}) async {
  final alex = await _as('alex');
  final bea = await _as('bea');
  final leo = await _as('leo');
  final now = DateTime.now();
  var group = await alex.repo.createTripGroup(
    group: TripGroup(
      id: _id('group'),
      title: 'Lisbon 2027',
      destination: 'Lisbon',
      startDate: DateTime(2027, 5, 1),
      endDate: DateTime(2027, 5, 10),
      inviteCode: _code('G'),
      createdByUserId: alex.uid,
      memberUserIds: [alex.uid],
      partyTrips: const {},
      mode: GroupMode.coordinated,
      coordinators: {alex.uid: GroupCoordinator(name: 'Alex', joinedAt: now)},
      createdAt: now,
      updatedAt: now,
    ),
  );
  final leoTrip = await _addTraveler(alex, group, 'Leo');
  if (withBea) await _appoint(alex, bea, group);
  final kimTrip = await _addTraveler(withBea ? bea : alex, group, 'Kim');
  final invite = _inviteTo(leoTrip, alex);
  await alex.repo.inviteTraveler(invite);
  _check(await leo.repo.acceptTravelerInvite(invite.code, leo.uid), 'Leo joins');
  group = (await alex.repo.getTripGroup(group.id))!;
  return (
    alex: alex,
    bea: bea,
    leo: leo,
    group: group,
    leoTrip: (await alex.repo.getTripById(leoTrip.id))!,
    kimTrip: (await alex.repo.getTripById(kimTrip.id))!,
  );
}

Future<void> _appoint(Session owner, Session who, TripGroup group) async {
  final code = _code('C-CODE');
  await owner.repo.inviteCoordinator(PersonalInvite(
    code: code,
    groupId: group.id,
    title: group.title,
    createdBy: owner.uid,
    coordinatorNames: const ['Alex'],
    createdAt: DateTime.now(),
  ));
  _check(await who.repo.acceptCoordinatorInvite(code, who.uid, name: 'Bea'),
      'the co-manager accepts');
}

Activity _dinner(String groupId) => Activity(
      id: _id('dinner'),
      tripId: groupId,
      groupId: groupId,
      ownedByCoordinators: true,
      ownerPartyName: 'Trip Coordinator',
      date: DateTime(2027, 5, 3),
      startTime: '19:00',
      title: 'Welcome dinner',
      category: ActivityCategory.dining,
    );

Flight _flight(String tripId, String number, DateTime departs, DateTime arrives,
        {String from = 'FRA', String to = 'LIS', String? code = 'QX4T7P'}) =>
    Flight(
      id: _id('flight'),
      tripId: tripId,
      airline: number.split(' ').first,
      flightNumber: number.split(' ').last,
      departureAirport: from,
      arrivalAirport: to,
      departureTime: departs,
      arrivalTime: arrives,
      bookingRef: code,
    );

/// The group of the mockups: Kim & Jo, Maya, Leo and Priya in Lisbon
Future<void> _seedCoordinated(Session user) async {
  if ((await user.repo.watchGroupsForUser(user.uid).first).isNotEmpty) return;
  DateTime on(int day, [int hour = 0, int minute = 0]) =>
      DateTime(2027, 5, day, hour, minute);
  final now = DateTime.now();
  final group = await user.repo.createTripGroup(
    group: TripGroup(
      id: _id('group'),
      title: 'Lisbon in May',
      destination: 'Lisbon',
      startDate: on(8),
      endDate: on(15),
      inviteCode: _code('G'),
      createdByUserId: user.uid,
      memberUserIds: [user.uid],
      partyTrips: const {},
      mode: GroupMode.coordinated,
      coordinators: {user.uid: GroupCoordinator(name: 'Sam', joinedAt: now)},
      createdAt: now,
      updatedAt: now,
    ),
  );
  final repo = user.repo;
  final trips = <String, String>{};
  for (final (i, names) in const [
    ['Kim', 'Jo'],
    ['Maya'],
    ['Leo'],
    ['Priya'],
  ].indexed) {
    final trip = await repo.addCoordinatedTrip(
      groupId: group.id,
      trip: Trip(
        id: _id('trip'),
        title: group.title,
        destination: 'Lisbon',
        startDate: names.first == 'Leo' ? on(9) : on(8),
        endDate: on(15),
        ownerId: user.uid,
        inviteCode: _code('T'),
        members: {user.uid: MemberRole.owner},
        travelers: [for (final n in names) Traveler(id: 'p_$n', name: n)],
        // One day across the border
        dayCountries: {
          for (var day = names.first == 'Leo' ? 9 : 8; day <= 15; day++)
            Trip.dateToKey(on(day)): ['PT', if (day == 14) 'ES'],
        },
        createdAt: now,
        updatedAt: now,
      ),
      partyName: names.join(' & '),
      partyColorHex: kGroupPartyColorPalette[i],
      emails: {'p_${names.first}': '${names.first.toLowerCase()}@example.test'},
    );
    trips[names.first] = trip.id;
  }
  Future<void> flights(List<String> who, Flight Function(String trip) f) async {
    for (final w in who) {
      await repo.addFlight(f(trips[w]!));
    }
  }

  Future<void> stay(List<String> who, String name, String address, int from,
      int until) async {
    for (final w in who) {
      await repo.addStay(Stay(
        id: _id('stay'),
        tripId: trips[w]!,
        type: StayType.hotel,
        name: name,
        address: address,
        checkInDate: w == 'Leo' && from == 8 ? on(9) : on(from),
        checkOutDate: on(until),
        confirmationCode: w == 'Maya' ? null : 'BX-20$from',
      ));
    }
  }

  Future<void> plan(List<String> who, String title, int day, String start,
      String? end, ActivityCategory category,
      {BookingStatus status = BookingStatus.booked,
      String? from,
      String? to}) async {
    for (final w in who) {
      await repo.addActivity(Activity(
        id: _id('act'),
        tripId: trips[w]!,
        date: on(day),
        startTime: start,
        endTime: end,
        title: title,
        category: category,
        bookingStatus: status,
        fromLocation: from,
        toLocation: to,
      ));
    }
  }

  const all = ['Kim', 'Maya', 'Leo', 'Priya'];
  await flights(['Kim', 'Maya'], (t) => _flight(t, 'TAP 202', on(7, 19, 50),
      on(8, 7, 35), from: 'JFK', code: t == trips['Kim'] ? null : 'M4Y4'));
  await flights(['Priya'], (t) => _flight(t, 'BA 500', on(8, 8, 35),
      on(8, 11, 20), from: 'LHR'));
  await flights(['Leo'], (t) => _flight(t, 'LH 1172', on(9, 11, 55),
      on(9, 14, 5)));
  await flights(['Kim'], (t) => _flight(t, 'TAP 201', on(15, 10, 15),
      on(15, 13), from: 'OPO', to: 'JFK'));
  await flights(['Priya'], (t) => _flight(t, 'BA 543', on(15, 13, 40),
      on(15, 16), from: 'OPO', to: 'LHR'));
  await flights(['Leo'], (t) => _flight(t, 'LH 1177', on(15, 13, 40),
      on(15, 17), from: 'OPO', to: 'FRA'));
  await stay(['Kim', 'Maya', 'Leo'], 'Baixa Hotel', 'Rua Augusta 12', 8, 13);
  await stay(['Priya'], 'Alfama House', 'Beco do Carneiro 3', 8, 13);
  await stay(['Kim', 'Priya'], 'Ribeira Rooms', 'Porto', 13, 15);
  await stay(['Leo'], 'Ribeira Rooms', 'Porto', 13, 14);
  await plan(all, 'Train to Porto', 13, '09:39', '12:58',
      ActivityCategory.transport, from: 'Lisbon', to: 'Porto');
  await plan(['Kim', 'Maya', 'Priya'], 'São Jorge Castle', 9, '10:30', '12:30',
      ActivityCategory.attraction);
  await plan(['Leo'], 'Tile Museum', 10, '11:00', '13:00',
      ActivityCategory.attraction, status: BookingStatus.planned);
  await plan(['Maya', 'Leo'], 'Fado night', 10, '20:30', null,
      ActivityCategory.entertainment, status: BookingStatus.planned);
  await repo.updateGroupActivity(_dinner(group.id).copyWith(
      date: on(9), startTime: '19:30', endTime: '21:30',
      bookingStatus: BookingStatus.booked));
}

final _coordination = <String, Future<void> Function()>{
  'travelers: prepared by coordinators, joined by invitation': () async {
    final c = await _coordinate();
    _check(c.kimTrip.ownerId == c.alex.uid, 'the owner owns a co-manager\'s trip');
    _check(c.leoTrip.hasJoined('p_Leo'), 'Leo joined');
    _check(c.leoTrip.coordinatorIds.length == 2, 'two coordinators');
    _check(c.group.hasMember(c.leo.uid), 'Leo is in the group');
    _check(c.group.partyTrips[c.kimTrip.id]!.isCoordinated, 'the group knows');
    await _throws(c.leo.repo.getTripById(c.kimTrip.id), 'Leo reading Kim\'s trip');
    await _throws(c.leo.repo.watchTravelerEmails(c.group.id).first,
        'Leo reading emails');
    final emails = await c.bea.repo.watchTravelerEmails(c.group.id).first;
    _check(emails[c.leoTrip.id]!['p_Leo'] == 'Leo@example.test', 'Bea sees emails');
    // It may show the cached copy first.
    await c.alex.repo.watchOpenInvites(c.leoTrip.id).firstWhere((i) => i.isEmpty);
    // Asking again after a lost answer
    await _addTraveler(c.bea, c.group, 'Kim', id: c.kimTrip.id);
    _check((await c.alex.repo.getTripGroup(c.group.id))!.partyTrips.length == 2,
        'still two trips');
    final old = c.leoTrip;
    await c.leo.repo.updateTrip(old.copyWith(title: 'By Leo'));
    await c.bea.repo.updateTrip(old.copyWith(title: 'By Bea'));
    _check((await c.leo.repo.getTripById(old.id))!.title == 'By Bea', 'both edit');
  },
  'invitation: once, replaced, canceled, and no general code': () async {
    final c = await _coordinate();
    final zoe = await _as('zoe');
    final first = _inviteTo(c.kimTrip, c.bea);
    await c.bea.repo.inviteTraveler(first);
    final second = _inviteTo(c.kimTrip, c.alex);
    await c.alex.repo.inviteTraveler(second);
    _check(!await zoe.repo.acceptTravelerInvite(first.code, zoe.uid), 'replaced');
    final preview = await zoe.repo.getPersonalInvite(second.code);
    _check(preview!.travelerName == 'Kim' && preview.isUsable(DateTime.now()),
        'the preview');
    await c.alex.repo.cancelTravelerInvite(c.kimTrip.id, 'p_Kim');
    _check(!await zoe.repo.acceptTravelerInvite(second.code, zoe.uid), 'canceled');
    await c.alex.repo.publishTripInvite(c.kimTrip);
    _check(!await zoe.repo.joinTripWithCode(c.kimTrip.inviteCode, zoe.uid),
        'the general code');
    final third = _inviteTo(c.kimTrip, c.alex);
    await c.alex.repo.inviteTraveler(third);
    final max = await _as('max');
    final both = await Future.wait([
      zoe.repo.acceptTravelerInvite(third.code, zoe.uid),
      max.repo.acceptTravelerInvite(third.code, max.uid),
    ]);
    _check(both.where((ok) => ok).length == 1, 'only one of two gets in');
  },
  'the wrong person is removed, and a traveler leaves': () async {
    final c = await _coordinate();
    await c.bea.repo.removeFromTrip(c.leoTrip.id, c.leo.uid);
    await _throws(c.leo.repo.getTripById(c.leoTrip.id), 'Leo reading it');
    _check(!(await c.alex.repo.getTripGroup(c.group.id))!.hasMember(c.leo.uid),
        'not in the group');
    final again = _inviteTo(c.leoTrip, c.bea);
    await c.bea.repo.inviteTraveler(again);
    _check(await c.leo.repo.acceptTravelerInvite(again.code, c.leo.uid), 'back');
    await c.leo.repo.leaveTrip(c.leoTrip.id, c.leo.uid);
    final trip = (await c.alex.repo.getTripById(c.leoTrip.id))!;
    _check(!trip.hasJoined('p_Leo') && trip.travelers.length == 1, 'not joined');
  },
  'co-manager: joins later, reaches trips that opt in, and is removed': () async {
    final c = await _coordinate(withBea: false);
    final maya = await _as('maya');
    final own = await _newTrip(maya);
    await _join(maya, c.group, own);
    await _appoint(c.alex, c.bea, c.group);
    _check((await c.bea.repo.getTripById(c.leoTrip.id))!.isCoordinatedBy(c.bea.uid),
        'an earlier trip');
    await _throws(c.bea.repo.getTripById(own.id), 'a trip that did not opt in');
    await maya.repo.allowCoordination(own.id);
    _check((await c.bea.repo.getTripById(own.id))!.coordinatorIds.length == 2,
        'one that did');
    final invite = _inviteTo(c.kimTrip, c.bea);
    await c.bea.repo.inviteTraveler(invite);
    final oldCode = c.group.inviteCode;
    await c.alex.repo
        .removeCoordinator(c.group.id, c.bea.uid, newGroupCode: _code('G'));
    for (final id in [c.leoTrip.id, c.kimTrip.id, own.id]) {
      await _throws(c.bea.repo.getTripById(id), 'the removed co-manager reads');
    }
    _check(await c.bea.repo.getTripGroup(c.group.id) == null, 'nor the group');
    _check(!await c.bea.repo.acceptTravelerInvite(invite.code, c.bea.uid),
        'their own invitation');
    _check(await c.bea.repo.getGroupInviteByCode(oldCode) == null, 'old code');
    await maya.repo.endCoordination(own.id);
    await _throws(c.alex.repo.getTripById(own.id), 'after it ended');
    _check((await maya.repo.getTripById(own.id))!.members.length == 1, 'only Maya');
  },
  'handing over a trip, then the group': () async {
    final c = await _coordinate();
    await c.alex.repo.makeTravelerOwner(c.leoTrip.id, c.leo.uid);
    await _throws(c.alex.repo.deleteTrip(c.leoTrip.id), 'deleting Leo\'s trip');
    await _throws(c.alex.repo.transferGroupOwnership(c.group.id, c.leo.uid),
        'handing it to a traveler');
    await c.alex.repo.transferGroupOwnership(c.group.id, c.bea.uid,
        staysCoordinator: false);
    final kim = (await c.bea.repo.getTripById(c.kimTrip.id))!;
    _check(kim.ownerId == c.bea.uid && kim.members.length == 1, 'Bea owns it');
    final group = (await c.bea.repo.getTripGroup(c.group.id))!;
    _check(group.isOwnedBy(c.bea.uid) && !group.hasMember(c.alex.uid), 'and the group');
    await _throws(c.alex.repo.getTripById(c.leoTrip.id), 'the former owner');
    final leo = (await c.leo.repo.getTripById(c.leoTrip.id))!;
    _check(leo.ownerId == c.leo.uid && leo.isCoordinatedBy(c.bea.uid), 'Leo\'s');
  },
  'a co-manager steps down': () async {
    final c = await _coordinate();
    await c.bea.repo.removeCoordinator(c.group.id, c.bea.uid);
    _check(await c.bea.repo.getTripGroup(c.group.id) == null, 'out of the group');
    await _throws(c.bea.repo.getTripById(c.kimTrip.id), 'and the trips');
  },
  'one plan for several trips, and correcting the sorting': () async {
    final c = await _coordinate();
    _check(
        await c.bea.repo
                .watchPlansLoaded(c.kimTrip.id)
                .firstWhere((loaded) => loaded) &&
            await c.bea.repo
                .watchPlansLoaded(c.group.id, ofGroup: true)
                .firstWhere((loaded) => loaded),
        'empty trips are loaded too');
    // Never saved in the trip it is entered with
    final plan = _dinner(c.group.id).copyWith(
        tripId: c.kimTrip.id, clearGroupItemFields: true);
    final shared = await c.bea.repo.upgradeActivityToGroup(
        groupId: c.group.id,
        activity: plan,
        ownerPartyName: 'Trip Coordinator',
        participantTripIds: [c.leoTrip.id],
        ownedByCoordinators: true);
    await c.alex.repo.updateGroupActivity(shared.copyWith(startTime: '21:00'));
    _check((await c.leo.repo.getGroupActivities(c.group.id)).single.startTime ==
        '21:00', 'Leo sees it');
    await _throws(
        c.leo.repo.upgradeActivityToGroup(
            groupId: c.group.id,
            activity: _dinner(c.group.id).copyWith(
                tripId: c.leoTrip.id, clearGroupItemFields: true),
            ownerPartyName: 'Trip Coordinator',
            ownedByCoordinators: true),
        'a traveler making one for the coordinators');
    final flight = _flight(c.leoTrip.id, 'LH 1172', DateTime(2027, 5, 9, 11),
        DateTime(2027, 5, 9, 14));
    for (final trip in [c.leoTrip, c.kimTrip]) {
      await c.bea.repo.addFlight(copyFor(flight, trip.id, _id('flight')));
    }
    final leos = (await c.leo.repo.getFlights(c.leoTrip.id)).single;
    await c.bea.repo.updateFlight(leos.copyWith(journeyPart: 'between'));
    await c.bea.repo.setJourneyNotNeeded(c.leoTrip.id, ['back']);
    final trip = (await c.leo.repo.getTripById(c.leoTrip.id))!;
    _check(trip.journeyNotNeeded.single == 'back', 'not needed');
    _check((await c.leo.repo.getFlights(trip.id)).single.journeyPart ==
        'between', 'moved');
  },
  'shared plans of the coordinators, and deleting the group': () async {
    final c = await _coordinate();
    await c.alex.repo.makeTravelerOwner(c.leoTrip.id, c.leo.uid);
    final dinner = _dinner(c.group.id);
    await c.bea.repo.updateGroupActivity(dinner);
    await _throws(c.leo.repo.updateGroupActivity(dinner.copyWith(title: 'Mine')),
        'a traveler changing it');
    await c.leo.repo.saveGroupPartyDetails(GroupPartyDetails(
      partyTripId: c.leoTrip.id,
      partyDisplayName: 'Leo',
      groupId: c.group.id,
      itemType: GroupItemType.activity,
      itemId: dinner.id,
      seat: '4',
      updatedAt: DateTime.now(),
    ));
    await c.alex.repo.updateGroupActivity(dinner.copyWith(startTime: '20:00'));
    await c.alex.repo.deleteOrDissolveTripGroup(c.group.id);
    for (final (who, trip) in [(c.leo, c.leoTrip), (c.alex, c.kimTrip)]) {
      final plans = await who.repo.getActivities(trip.id);
      _check(plans.single.startTime == '20:00' && !plans.single.isGroupItem,
          'a copy in ${trip.id}');
      final t = (await who.repo.getTripById(trip.id))!;
      _check(!t.isInGroup && !t.isCoordinated && t.members.length == 1, 'free');
    }
    await _throws(c.alex.repo.getTripById(c.leoTrip.id), 'Leo\'s trip');
    _check(await c.alex.repo.getTripGroup(c.group.id) == null, 'no group left');
  },
};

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
    _check(await p.maya.repo.getTripGroup(p.group.id) == null,
        'Maya can no longer read the group');
    // It may show the cached copy first.
    await p.maya.repo
        .watchTripGroup(p.group.id)
        .firstWhere((group) => group == null);
    await _join(p.maya, p.group,
        (await p.maya.repo.getTripById(p.mayaTrip.id))!);
    _check((await p.maya.repo.getTripGroup(p.group.id))!.partyTrips.length == 2,
        'Maya can come back with the code');
  },
  'the group knows title and dates of a trip, not the trip': () async {
    final p = await _twoParties();
    await _throws(p.alex.repo.getTripById(p.mayaTrip.id), 'reading the trip');
    final copy = (await p.maya.repo.getTripById(p.mayaTrip.id))!;

    final mia = await _as('mia');
    await mia.repo.joinTripWithCode(copy.inviteCode, mia.uid);
    final withMia = (await p.maya.repo.getTripById(p.mayaTrip.id))!;
    // Saved from a copy that is from before Mia joined
    await p.maya.repo.updateTrip(
        copy.copyWith(title: 'Longer trip', endDate: DateTime(2027, 6)));
    var party =
        (await p.alex.repo.getTripGroup(p.group.id))!.partyTrips[p.mayaTrip.id]!;
    _check(party.tripTitle == 'Longer trip', 'the new title');
    _check(party.tripEndDate == DateTime(2027, 6), 'the new dates');
    _check(party.tripOwnerId == p.maya.uid, 'the owner');
    _check(party.memberIds.contains(mia.uid), 'Mia stays in the party');
    _check((await mia.repo.getTripById(p.mayaTrip.id)) != null, 'and trip');

    await mia.repo.leaveTrip(p.mayaTrip.id, mia.uid);
    await p.maya.repo.updateTrip(withMia.copyWith(title: 'Final'));
    await _throws(mia.repo.getTripById(p.mayaTrip.id), 'Mia reading it again');
    final group = (await p.alex.repo.getTripGroup(p.group.id))!;
    party = group.partyTrips[p.mayaTrip.id]!;
    _check(party.tripTitle == 'Final', 'the last title');
    _check(!group.hasMember(mia.uid), 'Mia left the group too');
  },
  'the invite counts parties and names the first as host': () async {
    final alex = await _as('alex');
    final maya = await _as('maya');
    final leo = await _as('leo');
    final group = await _newGroup(alex);
    await _join(maya, group, await _newTrip(maya));
    await _join(leo, group, await _newTrip(leo));
    final invite = (await leo.repo.getGroupInviteByCode(group.inviteCode))!;
    _check(invite.partyCount == 2 && invite.hostPartyName == 'Party',
        'the invite is up to date');
  },
  'join a trip whose group was deleted': () async {
    final p = await _twoParties();
    await p.alex.repo.deleteOrDissolveTripGroup(p.group.id);
    final mia = await _as('mia');
    _check(await mia.repo.joinTripWithCode(p.mayaTrip.inviteCode, mia.uid),
        'joined the trip');
    _check((await mia.repo.getTripById(p.mayaTrip.id))!.getRole(mia.uid) ==
        MemberRole.editor, 'Mia is in the trip');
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
  'a trip is only readable by its members, and not by browsing': () async {
    final alex = await _as('alex');
    final trip = await _newTrip(alex);
    final (:auth, :db) = await _connect('nosy-$_run');
    await _throws(db.collection('trips').limit(1).get(), 'browsing signed out');
    await auth.createUserWithEmailAndPassword(
        email: 'nosy-$_run@example.test', password: 'emulator-only');
    await _throws(db.collection('trips').limit(1).get(), 'browsing trips');
    await _throws(
        db
            .collection('trips')
            .where('inviteCode', isEqualTo: trip.inviteCode)
            .limit(1)
            .get(),
        'finding a trip by its code');
    await _throws(db.collection('trips').doc(trip.id).get(), 'the trip itself');
    await _throws(
        db.collection('trip_invites').limit(1).get(), 'browsing invites');
    await _throws(
        db.collection('trips').doc(trip.id).update({
          'members.${auth.currentUser!.uid}': 'editor',
          'memberIds': FieldValue.arrayUnion([auth.currentUser!.uid]),
          'joinCode': 'WRONG-1:${auth.currentUser!.uid}',
        }),
        'joining with a wrong code');
  },
  'a trip from before invites works once its owner opens the app': () async {
    final alex = await _as('alex');
    final mia = await _as('mia');
    final code = _code('old').toLowerCase();
    final trip = await _newTrip(alex, code: code);
    _check(!await mia.repo.joinTripWithCode(code, mia.uid), 'not yet');
    await alex.repo.publishTripInvite(trip);
    _check(await mia.repo.joinTripWithCode(code, mia.uid), 'joined');
    _check((await mia.repo.getTripByInviteCode(code))?.id == trip.id,
        'a member finds the trip with the code');
  },
  'the role of new members follows the trip': () async {
    final alex = await _as('alex');
    final leo = await _as('leo');
    final trip = (await _newTrip(alex))
        .copyWith(defaultInviteRole: MemberRole.viewer);
    await alex.repo.updateTrip(trip);
    await alex.repo.publishTripInvite(trip);
    _check(await leo.repo.joinTripWithCode(trip.inviteCode, leo.uid), 'joined');
    _check((await leo.repo.getTripById(trip.id))!.getRole(leo.uid) ==
        MemberRole.viewer, 'Leo is a viewer');
  },
  'replace the code of a trip': () async {
    final alex = await _as('alex');
    final mia = await _as('mia');
    final leo = await _as('leo');
    final trip = await _newTrip(alex);
    await mia.repo.joinTripWithCode(trip.inviteCode, mia.uid);
    await _throws(mia.repo.resetTripInviteCode(trip, _code('T')),
        'an editor replaces the code');
    final updated = await alex.repo.resetTripInviteCode(trip, _code('T'));
    _check(!await leo.repo.joinTripWithCode(trip.inviteCode, leo.uid),
        'the old code is dead');
    _check(await leo.repo.joinTripWithCode(updated.inviteCode, leo.uid),
        'the new code works');
    _check((await mia.repo.getTripById(trip.id))!.members.length == 3,
        'nobody was removed');
    final latest = (await alex.repo.getTripById(trip.id))!;
    await alex.repo
        .updateTrip(latest.copyWith(inviteCode: trip.inviteCode, title: 'New'));
    _check((await alex.repo.getTripById(trip.id))!.inviteCode ==
        updated.inviteCode, 'an old copy does not bring the code back');
    await alex.repo.deleteTrip(trip.id);
    _check(!await leo.repo.joinTripWithCode(updated.inviteCode, leo.uid),
        'the code is gone with the trip');
  },
  "importing someone else's trip makes a copy with its own code": () async {
    final alex = await _as('alex');
    final leo = await _as('leo');
    final trip = await _newTrip(alex);
    final bundle =
        (await TripExportService.exportSingleTrip(alex.repo, trip.id))!;
    final result = await TripExportService.importFromJson(
      leo.repo,
      bundle.toJson(),
      leo.uid,
    );
    final copy = (await leo.repo.getTripById(result.importedTripIds.single))!;
    _check(copy.id != trip.id && copy.inviteCode != trip.inviteCode, 'a copy');
  },
  'two trips with the same code: replacing it separates them': () async {
    final alex = await _as('alex');
    final maya = await _as('maya');
    final first = await _newTrip(alex);
    final second = await _newTrip(maya, code: first.inviteCode);
    await _throws(maya.repo.publishTripInvite(second), 'taking over a code');
    final own = await maya.repo.resetTripInviteCode(second, _code('T'));
    final leo = await _as('leo');
    await leo.repo.joinTripWithCode(own.inviteCode, leo.uid);
    await leo.repo.joinTripWithCode(first.inviteCode, leo.uid);
    _check((await leo.repo.getTripById(first.id)) != null, 'in the first');
    _check((await leo.repo.getTripById(second.id)) != null, 'in the second');
  },
  'replace the code of a group': () async {
    final p = await _twoParties();
    final leo = await _as('leo');
    await _throws(p.maya.repo.resetGroupInviteCode(p.group, _code('G')),
        'a member replaces the code');
    final updated =
        await p.alex.repo.resetGroupInviteCode(p.group, _code('G'));
    _check(await leo.repo.getGroupInviteByCode(p.group.inviteCode) == null,
        'the old code is dead');
    await _join(leo, updated, await _newTrip(leo));
    _check((await leo.repo.getTripGroup(p.group.id))!.partyTrips.length == 3,
        'the new code works');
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
  'document types and pins are saved wherever documents are kept': () async {
    const url = 'https://example.com/b.pdf';
    Map<String, AttachmentMeta> meta({required bool isPinned}) =>
        <String, AttachmentMeta>{}.withMeta(
          url,
          AttachmentMeta(
            category: AttachmentCategory.visa,
            isPinned: isPinned,
            mimeType: 'application/pdf',
          ),
        );
    final p = await _twoParties();
    final items = await _shareItems(p);
    for (final isPinned in [true, false]) {
      final value = meta(isPinned: isPinned);
      final trip = (await p.maya.repo.getTripById(p.mayaTrip.id))!;
      await p.maya.repo.updateTrip(
          trip.copyWith(attachments: [url], attachmentMeta: value));
      await p.maya.repo.updateGroupStay(
          items.stay.copyWith(attachments: [url], attachmentMeta: value));
      await p.maya.repo.updateGroupFlight(
          items.flight.copyWith(attachments: [url], attachmentMeta: value));
      await p.maya.repo.updateGroupActivity(
          items.activity.copyWith(attachments: [url], attachmentMeta: value));
      await p.alex.repo.saveGroupPartyDetails(GroupPartyDetails(
        partyTripId: p.alexTrip.id,
        partyDisplayName: 'Alex',
        groupId: p.group.id,
        itemType: GroupItemType.stay,
        itemId: items.stay.id,
        attachments: const [url],
        attachmentMeta: value,
        updatedAt: DateTime.now(),
      ));
      _check(
          (await p.maya.repo.getTripById(p.mayaTrip.id))!
                  .attachmentMeta
                  .of(url) ==
              value.of(url),
          'the trip keeps the type, and pinned: $isPinned');
    }
    await _throws(
        p.alex.repo.updateGroupStay(
            items.stay.copyWith(attachmentMeta: meta(isPinned: true))),
        "pinning on another party's item");
    await p.maya.repo.downgradeGroupStay(
      groupId: p.group.id,
      groupStay: items.stay.copyWith(
          attachments: [url], attachmentMeta: meta(isPinned: true)),
      targetTripId: p.mayaTrip.id,
    );
    _check(
        (await p.maya.repo.getStays(p.mayaTrip.id))
            .single
            .attachmentMeta
            .of(url)
            .isPinned,
        'the pin survives making the stay personal');
  },
  'an invite is readable before signing in, the group is not': () async {
    final alex = await _as('alex');
    final group = await _newGroup(alex, trip: await _newTrip(alex));
    final (auth: _, :db) = await _connect('guest-$_run');
    final guest = FirestoreTripRepository(db);
    final preview = await guest.getGroupInviteByCode(group.inviteCode);
    _check(preview?.title == group.title && preview?.partyCount == 1,
        'the preview');
    await _throws(
        db.collection('trip_groups').doc(group.id).get(), 'the group itself');
  },
  'photo albums: private, shared, primary, leaving': () async {
    final p = await _twoParties();
    final now = DateTime.now();
    PhotoAlbum album(Session s, Trip t, String title) => PhotoAlbum(
          id: _id('album'),
          title: title,
          provider: PhotoProviderType.googlePhotos,
          webUrl: 'https://photos.app.goo.gl/abc',
          ownerTripId: t.id,
          ownerUserId: s.uid,
          ownerPartyName: title,
          createdAt: now,
          updatedAt: now,
        );
    final maya = p.maya.repo;
    final alex = p.alex.repo;
    // The first answer can be what that browser still remembers, so this waits
    // for the group to have exactly these albums, the primary one first.
    Future<List<PhotoAlbum>> shared(Session s, List<String> titles) => s.repo
        .watchGroupPhotoAlbums(p.group.id)
        .map((all) => all.sortedForHub)
        .firstWhere((all) =>
            all.map((a) => a.title).join(',') == titles.join(','));

    final private = album(p.maya, p.mayaTrip, 'Maya');
    await maya.savePhotoAlbum(private);
    _check((await maya.watchTripPhotoAlbums(p.mayaTrip.id).first).length == 1,
        'Maya sees a private album');
    await _throws(alex.watchTripPhotoAlbums(p.mayaTrip.id).first,
        "reading another party's private albums");

    final mayas = private.copyWith(groupId: p.group.id, isPrimary: true);
    await maya.savePhotoAlbum(mayas, previous: private);
    await shared(p.alex, ['Maya']);
    _check((await maya.watchTripPhotoAlbums(p.mayaTrip.id).first).isEmpty,
        'it is stored once');

    final alexs = album(p.alex, p.alexTrip, 'Alex')
        .copyWith(groupId: p.group.id);
    await alex.savePhotoAlbum(alexs);
    await alex.setPrimaryPhotoAlbum(alexs, siblings: await shared(p.alex, ['Maya', 'Alex']));
    final seen = await shared(p.maya, ['Alex', 'Maya']);
    _check(seen.where((a) => a.isPrimary).length == 1,
        'the group has one primary album');

    await maya.leaveTripGroup(groupId: p.group.id, tripId: p.mayaTrip.id);
    _check(
        (await maya.watchTripPhotoAlbums(p.mayaTrip.id).first).single.title ==
            'Maya',
        "Maya's album went back with the trip");
    final left = await shared(p.alex, ['Alex']);
    await alex.deletePhotoAlbum(left.single);
    await shared(p.alex, []);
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
