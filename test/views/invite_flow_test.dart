import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/auth/auth_service.dart';
import 'package:trippy/state/onboarding_providers.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/state/waiting_invite.dart';
import 'package:trippy/views/dashboard/group_trip_dialogs.dart';
import 'package:trippy/views/dashboard/invite_people_sheet.dart';
import 'package:trippy/views/dashboard/trip_transfer.dart';
import '../helpers/group_trip_fixtures.dart';

class _User extends Fake implements User {
  @override
  final bool isAnonymous;
  _User({required this.isAnonymous});

  @override
  String get uid => me;
  @override
  String? get displayName => isAnonymous ? null : 'Sam Rivera';
}

class _Auth extends Fake implements AuthService {
  User? user;
  var googleSignIns = 0;
  var appleSignIns = 0;
  _Auth(this.user);

  @override
  User? get currentUser => user;

  @override
  GuestOutcome lastGuest = GuestOutcome.none;

  @override
  Future<UserCredential?> signInWithGoogle() async {
    googleSignIns++;
    user = _User(isAnonymous: false);
    lastGuest = GuestOutcome.became;
    return null;
  }

  @override
  Future<UserCredential?> signInWithApple() async {
    appleSignIns++;
    user = _User(isAnonymous: false);
    lastGuest = GuestOutcome.became;
    return null;
  }
}

class _Repo extends UserScopedTripRepository {
  bool online = true;

  @override
  Future<GroupInvitePreview?> getGroupInviteByCode(String code) {
    if (!online) throw StateError('offline');
    return super.getGroupInviteByCode(code);
  }
}

Trip _tripOn(String id, DateTime start, DateTime end) =>
    buildTrip(id, me, title: 'Trip $id').copyWith(startDate: start, endDate: end);

void main() {
  late _Repo repo;
  late _Auth auth;
  setUp(() {
    repo = _Repo();
    auth = _Auth(_User(isAnonymous: false));
  });

  Future<ProviderContainer> pump(WidgetTester tester, Widget body) async {
    tester.view.physicalSize = mobile;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      tripRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue(me),
      authServiceProvider.overrideWithValue(auth),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: Scaffold(body: body)),
    ));
    await tester.pumpAndSettle();
    return container;
  }

  /// Opens [sheet] the way the app does, above another screen
  Future<ProviderContainer> open(
      WidgetTester tester, Future<void> Function(BuildContext) sheet) async {
    final container = await pump(
        tester,
        Builder(
            builder: (context) => TextButton(
                key: const ValueKey('open'),
                onPressed: () => sheet(context),
                child: const Text('Open'))));
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    return container;
  }

  Finder key(String value) => find.byKey(ValueKey(value));

  test('the trip that shares the most days with the group is picked', () {
    final group = (DateTime(2027, 5, 1), DateTime(2027, 5, 10));
    final a = _tripOn('a', DateTime(2027, 4, 25), DateTime(2027, 5, 2));
    final b = _tripOn('b', DateTime(2027, 5, 3), DateTime(2027, 5, 9));
    final far = _tripOn('far', DateTime(2027, 10, 3), DateTime(2027, 10, 9));
    expect(overlappingTrip([a, b, far], group.$1, group.$2)?.id, 'b');
    expect(overlappingTrip([far], group.$1, group.$2), isNull);
    // One shared day is enough
    final edge = _tripOn('edge', DateTime(2027, 5, 10), DateTime(2027, 5, 12));
    expect(overlappingTrip([edge], group.$1, group.$2)?.id, 'edge');
  });

  testWidgets('a guest sees the group, signs in with Google and goes on',
      (tester) async {
    auth = _Auth(_User(isAnonymous: true));
    await repo.createTripGroup(group: buildGroup('g', ownerId: maya));
    await open(tester, (c) => JoinTripSheet.show(c, code: 'grp-g'));

    expect(key('join_found_group'), findsOneWidget);
    expect(key('join_sign_in_note'), findsOneWidget);
    expect(find.text('Sign in with Google to join'), findsOneWidget);
    await tester.tap(key('join_trip_button'));
    await tester.pumpAndSettle();

    expect(auth.googleSignIns, 1);
    expect(find.text('Your trips are saved to your Google account'),
        findsOneWidget);
    // Straight on with the same code
    expect(find.text('Which of your trips will you share?'), findsOneWidget);
  });

  testWidgets('on phones, a guest can sign in with Apple to join',
      (tester) async {
    auth = _Auth(_User(isAnonymous: true));
    await repo.createTrip(buildTrip('hers', maya));
    await open(tester, (c) => JoinTripSheet.show(c, code: 'T-hers'));
    await tester.tap(find.text('Sign in with Apple to join'));
    await tester.pumpAndSettle();
    expect(auth.appleSignIns, 1);
    expect(auth.googleSignIns, 0);
    expect((await repo.getTripById('hers'))!.members.keys, contains(me));
  }, variant: const TargetPlatformVariant(
        {TargetPlatform.iOS, TargetPlatform.android}));

  testWidgets('a guest with a trip code signs in first, too', (tester) async {
    auth = _Auth(_User(isAnonymous: true));
    await repo.createTrip(buildTrip('hers', maya));
    await open(tester, (c) => JoinTripSheet.show(c, code: 'T-hers'));
    expect(key('join_found_trip'), findsOneWidget);
    expect(find.textContaining('Shared trips need an account'), findsOneWidget);
    await tester.tap(key('join_trip_button'));
    await tester.pumpAndSettle();
    expect(auth.googleSignIns, 1);
    expect((await repo.getTripById('hers'))!.members.keys, contains(me));
  });

  testWidgets('a trip whose dates overlap is picked, and says why',
      (tester) async {
    await repo.createTripGroup(group: buildGroup('g', ownerId: maya));
    await repo.createTrip(
        _tripOn('far', DateTime(2027, 10, 3), DateTime(2027, 10, 9)));
    await repo.createTrip(
        _tripOn('mine', DateTime(2027, 5, 3), DateTime(2027, 5, 9)));
    await pump(tester,
        const JoinGroupTripDialog(initialInviteCode: 'GRP-G', choosing: true));

    expect(find.textContaining('you take part with a trip of your own'),
        findsOneWidget);
    expect(key('join_overlap_note'), findsOneWidget);
    expect(find.textContaining('Trip mine overlaps'), findsOneWidget);
    final picked = tester.getTopLeft(key('join_with_mine')).dy;
    expect(picked, lessThan(tester.getTopLeft(key('join_with_far')).dy));
    expect(picked, lessThan(tester.getTopLeft(key('join_with_new')).dy));
    expect(find.textContaining('How the group sees you'), findsOneWidget);
    expect(find.textContaining('A color that stands out'), findsOneWidget);

    await tester.tap(key('join_with_new'));
    await tester.pumpAndSettle();
    expect(key('join_overlap_note'), findsNothing);
  });

  testWidgets('without an overlapping trip, a new one is picked',
      (tester) async {
    await repo.createTripGroup(group: buildGroup('g', ownerId: maya));
    await repo.createTrip(
        _tripOn('far', DateTime(2027, 10, 3), DateTime(2027, 10, 9)));
    await pump(tester,
        const JoinGroupTripDialog(initialInviteCode: 'GRP-G', choosing: true));
    expect(key('join_overlap_note'), findsNothing);
    expect(tester.getTopLeft(key('join_with_new')).dy,
        lessThan(tester.getTopLeft(key('join_with_far')).dy));

    await tester.ensureVisible(key('join_group_submit_button'));
    await tester.tap(key('join_group_submit_button'));
    await tester.pumpAndSettle();
    final group = (await repo.getTripGroup('g'))!;
    expect(group.partyTrips.keys, isNot(contains('far')));
    expect(group.memberUserIds, contains(me));
  });

  testWidgets('a code closed while offline is looked up once back',
      (tester) async {
    await repo.createTripGroup(group: buildGroup('g', ownerId: maya));
    repo.online = false;
    final container = await pump(tester, const JoinTripSheet(code: 'GRP-G'));
    expect(key('join_offline_note'), findsOneWidget);
    expect(find.text('Waiting for a connection'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    expect(container.read(waitingInviteProvider), 'GRP-G');
    expect(container.read(pendingGroupInviteCodeProvider), isNull);

    repo.online = true;
    await container.read(waitingInviteProvider.notifier).check();
    expect(container.read(waitingInviteProvider), isNull);
    expect(container.read(pendingGroupInviteCodeProvider), 'GRP-G');
  });

  testWidgets('the invitation is shared with the link first', (tester) async {
    final shared = <String>[];
    const channel = MethodChannel('trippy/share');
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      shared.add((call.arguments as Map)['text'] as String);
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    final trip = await repo.createTrip(buildTrip('mine', me, title: 'Lisbon'));
    await pump(tester, InvitePeopleSheet(trip: trip));

    await tester.tap(key('share_invitation'));
    await tester.pumpAndSettle();
    expect(
      shared.single,
      'Sam invites you to plan "Lisbon" together in Trippy: '
      'https://trippy-prod-4524f.web.app/join/T-MINE\n\n'
      'Or open Trippy, choose Join with a code, and enter T-mine.',
    );
  });
}
