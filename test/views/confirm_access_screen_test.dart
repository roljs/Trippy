import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/access_request.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/confirm_providers.dart';
import 'package:trippy/state/travel_documents.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/onboarding/confirm_access_screen.dart';

import '../helpers/account.dart';

class _Asked extends PendingConfirmNotifier {
  @override
  String? build() => 'the-token-of-the-link';
  @override
  void clear() => state = null;
}

/// Fails as often as asked, then works
class _Repo extends MockTripRepository {
  int failing = 0;
  final done = <String>[];

  Future<void> _do(String what) async {
    if (failing > 0) {
      failing--;
      throw StateError('offline');
    }
    done.add(what);
  }

  @override
  Future<void> deleteTrip(String tripId) => _do('delete $tripId');
  @override
  Future<void> makeTravelerOwner(String tripId, String userId) =>
      _do('$userId owns $tripId');
  @override
  Future<void> transferGroupOwnership(String groupId, String to,
          {bool staysCoordinator = true}) =>
      _do('$to owns $groupId');
  @override
  Future<void> allowCoordination(String tripId) => _do('allow $tripId');
  @override
  Future<Trip?> getTripById(String id) async => trips[id];
  @override
  Future<TripGroup?> getTripGroup(String id) async => groups[id];

  final trips = <String, Trip>{};
  final groups = <String, TripGroup>{};
}

class _Documents extends TravelDocumentServer {
  final used = <String>[];
  _Documents() : super('http://test', idToken: (() async => 'token'));

  @override
  Future<TravelDocument> use(String passportId, String tripId,
      {required String travelerId, List<String>? countries}) async {
    used.add('$passportId in $tripId for $travelerId: $countries');
    return _passport;
  }
}

final _passport = TravelDocument(
    id: 'p',
    kind: TravelDocumentKind.passport,
    nationality: 'US',
    updatedAt: DateTime(2027));

void main() {
  late _Documents documents;
  late _Repo repo;
  late AccessRequest? request;
  late List<Map<String, dynamic>> sent;
  late int status;
  final now = DateTime(2027, 1, 1);

  setUp(() {
    status = 200;
    sent = [];
    repo = _Repo();
    documents = _Documents();
    // FakeUser is "ann", who coordinates this group with Ben
    repo.groups['g'] = TripGroup(
      id: 'g',
      title: 'Lisbon offsite',
      destination: 'Lisbon',
      startDate: DateTime(2027, 5, 13),
      endDate: DateTime(2027, 5, 17),
      inviteCode: 'GRP-1',
      createdByUserId: 'ann',
      ownerUserId: 'ann',
      memberUserIds: const ['ann', 'ben', 'leo'],
      partyTrips: const {},
      mode: GroupMode.coordinated,
      coordinators: {
        'ann': GroupCoordinator(name: 'Ann', joinedAt: now),
        'ben': GroupCoordinator(name: 'Ben', joinedAt: now),
      },
      createdAt: now,
      updatedAt: now,
    );
    repo.trips['t'] = Trip(
      id: 't',
      title: 'Lisbon offsite',
      destination: 'Lisbon',
      startDate: DateTime(2027, 5, 13),
      endDate: DateTime(2027, 5, 17),
      ownerId: 'ann',
      inviteCode: 'T-1',
      members: const {'ann': MemberRole.owner, 'leo': MemberRole.editor},
      travelers: const [Traveler(id: 'p1', name: 'Leo')],
      travelerUserIds: const {'leo': 'p1'},
      isCoordinated: true,
      coordinatorIds: const ['ann'],
      groupId: 'g',
      createdAt: now,
      updatedAt: now,
    );
  });

  Future<SignedInForTests> open(WidgetTester tester, AccessRequest? asked,
      {SignedInForTests? account}) async {
    request = asked;
    final auth = account ?? SignedInForTests();
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        pendingConfirmProvider.overrideWith(_Asked.new),
        tripRepositoryProvider.overrideWithValue(repo),
        travelDocumentServerProvider.overrideWithValue(documents),
        passportsProvider.overrideWith((ref) => Stream.value([_passport])),
        authServiceProvider.overrideWithValue(auth),
        authStateChangesProvider.overrideWith((ref) => const Stream.empty()),
        accessRequestServiceProvider.overrideWithValue(
            AccessRequestService(MockClient((r) async {
          expect(r.headers['authorization'], 'Bearer ann-signed-in');
          sent.add(jsonDecode(r.body) as Map<String, dynamic>);
          final now = request;
          return now == null
              ? http.Response('{}', 404)
              : http.Response(jsonEncode(now.toMap()), status);
        }))),
      ],
      child: MaterialApp(
          theme: AppTheme.light, home: const ConfirmAccessScreen()),
    ));
    await tester.pumpAndSettle();
    return auth;
  }

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> tap(WidgetTester tester, String name) async {
    await tester.ensureVisible(key(name));
    await tester.tap(key(name));
    await tester.pumpAndSettle();
  }

  testWidgets('says what happens to whom, and does it once confirmed',
      (tester) async {
    for (final (asked, title, done) in [
      (
        const AccessRequest(AccessAction.deleteTrip, tripId: 't', groupId: 'g'),
        'Delete Leo · Lisbon offsite?',
        'delete t',
      ),
      (
        const AccessRequest(AccessAction.makeTravelerOwner,
            tripId: 't', groupId: 'g', userId: 'leo'),
        'Make Leo the owner?',
        'leo owns t',
      ),
      (
        const AccessRequest(AccessAction.handOverGroup,
            groupId: 'g', userId: 'ben'),
        'Hand over Lisbon offsite to Ben?',
        'ben owns g',
      ),
    ]) {
      sent.clear();
      repo.done.clear();
      await open(tester, asked);
      expect(find.text(title), findsOneWidget);
      expect(find.text('Your assistant prepared this'), findsOneWidget);
      expect(repo.done, isEmpty);
      expect(sent.single['use'], false);
      await tap(tester, 'confirm_yes');
      expect(sent.last,
          {'token': 'the-token-of-the-link', 'use': true});
      expect(repo.done, [done]);
      expect(key('confirm_done'), findsOneWidget);
    }
  });

  testWidgets('a passport: names who can open it, and uses it as the user',
      (tester) async {
    const asked = AccessRequest(AccessAction.usePassport,
        tripId: 't',
        groupId: 'g',
        documentId: 'p',
        travelerId: 'p1',
        countries: ['PT', 'ES']);
    await open(tester, asked);
    expect(find.text('Use your US passport in Leo · Lisbon offsite?'),
        findsOneWidget);
    expect(
        find.textContaining('It is for Leo in Portugal & Spain. Leo can then '
            'open it, with its number and picture.'),
        findsOneWidget);
    await tap(tester, 'confirm_yes');
    expect(documents.used, ['p in t for p1: [PT, ES]']);
    expect(find.text('The passport is in the trip now'), findsOneWidget);

    // Not one of this account
    documents.used.clear();
    await open(tester, const AccessRequest(AccessAction.usePassport,
        tripId: 't', documentId: 'other', travelerId: 'p1'));
    expect(key('confirm_ended'), findsOneWidget);
  });

  testWidgets('leaving changes nothing', (tester) async {
    await open(tester, const AccessRequest(AccessAction.deleteTrip, tripId: 't'));
    await tap(tester, 'confirm_leave');
    expect(repo.done, isEmpty);
    expect(sent.where((s) => s['use'] == true), isEmpty);
  });

  testWidgets('can be tried again although the link works once',
      (tester) async {
    await open(tester, const AccessRequest(AccessAction.deleteTrip, tripId: 't'));
    repo.failing = 1;
    await tap(tester, 'confirm_yes');
    expect(find.textContaining('couldn\'t be changed'), findsOneWidget);
    request = null;
    await tap(tester, 'confirm_yes');
    expect(repo.done, ['delete t']);
  });

  testWidgets('a link that ended, or was used elsewhere meanwhile',
      (tester) async {
    await open(tester, null);
    expect(find.text('This link doesn\'t work any more'), findsOneWidget);
    expect(find.textContaining('ann@example.com'), findsOneWidget);

    await open(tester, const AccessRequest(AccessAction.deleteTrip, tripId: 't'));
    request = null;
    await tap(tester, 'confirm_yes');
    expect(repo.done, isEmpty);
    expect(key('confirm_ended'), findsOneWidget);
  });

  testWidgets('what the user may not do is not offered', (tester) async {
    final group = repo.groups['g']!;
    repo.groups['g'] = group.copyWith(ownerUserId: 'ben');
    for (final action in [
      AccessAction.deleteGroup,
      AccessAction.appointCoManager,
      AccessAction.handOverGroup,
    ]) {
      await open(tester, AccessRequest(action, groupId: 'g', userId: 'ben'));
      expect(key('confirm_yes'), findsNothing, reason: action.id);
      expect(find.text('This can\'t be changed any more'), findsOneWidget);
    }
  });

  testWidgets('a co-manager is chosen by the user, not by the assistant',
      (tester) async {
    await open(tester,
        const AccessRequest(AccessAction.appointCoManager, groupId: 'g'));
    await tap(tester, 'confirm_yes');
    expect(key('co_manager_email'), findsOneWidget);
  });

  testWidgets('signing in comes first', (tester) async {
    await open(tester, const AccessRequest(AccessAction.deleteTrip, tripId: 't'),
        account: SignedInForTests.nobody());
    expect(find.text('Confirm a change in Trippy'), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('no connection', (tester) async {
    status = 503;
    await open(tester, const AccessRequest(AccessAction.deleteTrip, tripId: 't'));
    expect(key('confirm_failed'), findsOneWidget);
    status = 200;
    await tap(tester, 'confirm_retry');
    expect(key('confirm_screen'), findsOneWidget);
  });

  test('only addresses of such a link', () {
    String? of(String path) =>
        confirmTokenFromUri(Uri.parse('https://trippy.example$path'));
    expect(of('/confirm/abcdefghij_klmnop-qrst'), 'abcdefghij_klmnop-qrst');
    expect(of('/confirm/short'), isNull);
    expect(of('/confirm/abcdefghij_klmnop-qrst/x'), isNull);
    expect(of('/join/abcdefghijklmnopqrst'), isNull);
  });
}
