import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/auth/auth_service.dart';
import 'package:trippy/state/coordination.dart';
import 'package:trippy/state/group_trip_providers.dart';
import 'package:trippy/state/onboarding_providers.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/app_nav_scaffold.dart';
import 'package:trippy/views/common/participant_lens_bar.dart';
import 'package:trippy/views/common/trip_screen.dart';
import 'package:trippy/views/coordination/co_managers_screen.dart';
import 'package:trippy/views/coordination/invite_travelers.dart';
import 'package:trippy/views/coordination/people_sheet.dart';
import 'package:trippy/views/dashboard/group_trip_detail_screen.dart';
import 'package:trippy/views/dashboard/group_trip_dialogs.dart';
import 'package:trippy/views/dashboard/trip_dashboard_screen.dart';
import 'package:trippy/views/dashboard/trip_transfer.dart';

import '../helpers/group_trip_fixtures.dart';

class _User extends Fake implements User {
  @override
  final bool isAnonymous;
  _User({this.isAnonymous = false});
  @override
  String get uid => me;
  @override
  String? get displayName => isAnonymous ? null : 'Alex Reed';
  @override
  String? get photoURL => null;
}

class _Auth extends Fake implements AuthService {
  @override
  User? currentUser;
  _Auth(this.currentUser);
  @override
  GuestOutcome lastGuest = GuestOutcome.none;
  @override
  Future<UserCredential?> signInWithGoogle() async {
    currentUser = _User();
    lastGuest = GuestOutcome.became;
    return null;
  }
}

class _Repo extends UserScopedTripRepository {
  /// Creating the trip of this traveler fails
  String? failing;

  @override
  Future<Trip> addCoordinatedTrip({
    required String groupId,
    required Trip trip,
    required String partyName,
    required String partyColorHex,
    Map<String, String> emails = const {},
  }) {
    if (partyName == failing) throw Exception('offline');
    return super.addCoordinatedTrip(
        groupId: groupId,
        trip: trip,
        partyName: partyName,
        partyColorHex: partyColorHex,
        emails: emails);
  }
}

void main() {
  late _Repo repo;
  late _Auth auth;
  late List<({String? to, String subject, String body})> mails;
  setUp(() {
    repo = _Repo();
    auth = _Auth(_User());
    mails = [];
  });

  Future<ProviderContainer> pump(WidgetTester tester, Widget home,
      {String userId = me,
      Size size = const Size(360, 780),
      bool signedIn = true,
      String? link}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      tripRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue(userId),
      if (signedIn) authServiceProvider.overrideWithValue(auth),
      emailOpenerProvider.overrideWithValue(
          ({to, required subject, required body}) async {
        mails.add((to: to, subject: subject, body: body));
        return true;
      }),
    ]);
    addTearDown(container.dispose);
    if (link != null) {
      container.read(pendingGroupInviteCodeProvider.notifier).open(link);
    }
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: Scaffold(body: home))));
    await tester.pumpAndSettle();
    return container;
  }

  /// What a stream says first, outside of the test's own clock
  Future<T> now<T extends Object>(
          WidgetTester tester, Stream<T> stream) async =>
      (await tester.runAsync(
          () => stream.first.timeout(const Duration(seconds: 2))))!;

  Finder key(String value) => find.byKey(ValueKey(value));
  Future<void> enter(WidgetTester tester, String field, String text) async {
    await tester.ensureVisible(key(field));
    await tester.enterText(key(field), text);
    await tester.pumpAndSettle();
  }

  Future<Trip> trip([String id = 't_leo']) async => (await repo.getTripById(id))!;
  Future<void> joinLeo() async {
    await repo.inviteTraveler(inviteFor(await trip(), 'TRP-LEO'));
    await repo.acceptTravelerInvite('TRP-LEO', leo);
  }

  /// Opens the sheet for a new group and fills in its details.
  Future<void> details(WidgetTester tester) async {
    await tester.tap(find.text('New'));
    await tester.pumpAndSettle();
    await enter(tester, 'create_group_title_field', 'Lisbon in May');
    await enter(tester, 'create_group_dest_field', 'Lisbon');
    for (final field in ['group_start_date_field', 'group_end_date_field']) {
      await tapKey(tester, field);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }
  }

  Widget opener() => Builder(
      builder: (context) => TextButton(
          onPressed: () => GroupTripDetailScreen.createAndOpen(context),
          child: const Text('New')));

  for (final size in const [Size(360, 780), Size(1200, 900)]) {
    group('creating at ${size.width}', () {
      testWidgets('a trip for each traveler, and nobody is contacted',
          (tester) async {
        await pump(tester, opener(), size: size);
        await details(tester);
        await tapKey(tester, 'mode_coordinated');
        await tapKey(tester, 'traveling_no');
        await tapKey(tester, 'create_group_submit_button');
        await enter(tester, 'traveler_name_field', 'Kim & Jo');
        await enter(tester, 'traveler_email_field', 'kim@example.com');
        await tapKey(tester, 'add_traveler_button');
        expect(find.text('2 people, 1 trip · kim@example.com'), findsOneWidget);
        await tapKey(tester, 'paste_travelers_button');
        await enter(tester, 'paste_travelers_field',
            'Maya, maya@example.com\nnobody@example.com');
        expect(find.text('Couldn\'t read'), findsOneWidget);
        await tapKey(tester, 'paste_travelers_add');
        // Not added with the button: it counts anyway
        await enter(tester, 'traveler_name_field', 'Leo');
        expect(find.text('Create 3 trips'), findsOneWidget);
        await tapKey(tester, 'create_traveler_trips');
        expect(find.text('3 trips are ready to plan'), findsOneWidget);
        await tapKey(tester, 'start_planning');

        final group = (await now(tester, repo.watchGroupsForUser(me))).single;
        expect(group.mode, GroupMode.coordinated);
        expect(group.coordinators[me]!.name, 'Alex Reed');
        expect(group.partyTrips.values.map((p) => p.displayName),
            unorderedEquals(['Kim & Jo', 'Maya', 'Leo']));
        final emails = await now(tester, repo.watchTravelerEmails(group.id));
        expect(emails.values.expand((e) => e.values),
            unorderedEquals(['kim@example.com', 'maya@example.com']));
        expect(mails, isEmpty);
        expect(find.byType(GroupTripDetailScreen), findsOneWidget);
        expect(find.text('Not invited'), findsNWidgets(3));
      });
    });
  }

  testWidgets('each traveler: as before, without trips for others',
      (tester) async {
    await pump(tester, opener());
    await details(tester);
    await tapKey(tester, 'create_group_submit_button');
    final group = (await now(tester, repo.watchGroupsForUser(me))).single;
    expect(group.mode, GroupMode.self);
    expect(group.partyTrips, isEmpty);
    expect(find.text('Link your trip'), findsOneWidget);
  });

  testWidgets('trying again creates only what is missing', (tester) async {
    repo.failing = 'Leo';
    await pump(tester, opener());
    await details(tester);
    await tapKey(tester, 'mode_coordinated');
    await tapKey(tester, 'traveling_newTrip');
    await tapKey(tester, 'create_group_submit_button');
    for (final name in ['Maya', 'Leo']) {
      await enter(tester, 'traveler_name_field', name);
      await tapKey(tester, 'add_traveler_button');
    }
    await tapKey(tester, 'create_traveler_trips');
    expect(find.textContaining('1 trip of 2 exist'), findsOneWidget);
    expect(key('trips_ready'), findsNothing);
    repo.failing = null;
    await tapKey(tester, 'create_traveler_trips');
    expect(key('trips_ready'), findsOneWidget);
    final groups = await now(tester, repo.watchGroupsForUser(me));
    // The coordinator's own trip is there once, too
    expect(groups.single.partyTrips, hasLength(3));
    final trips = await now(tester, repo.watchTripsForUser(me));
    expect(trips.where((t) => t.groupId == groups.single.id), hasLength(3));
    expect(trips.where((t) => t.title == 'Lisbon in May'), hasLength(3));
  });

  group('the coordinator travels too:', () {
    Future<TripGroup> createWithLeo(WidgetTester tester) async {
      await tapKey(tester, 'create_group_submit_button');
      expect(key('own_trip_row'), findsOneWidget);
      await enter(tester, 'traveler_name_field', 'Leo');
      await tapKey(tester, 'create_traveler_trips');
      expect(key('own_trip_ready'), findsOneWidget);
      await tapKey(tester, 'start_planning');
      return (await now(tester, repo.watchGroupsForUser(me))).single;
    }

    testWidgets('nothing goes on without an answer', (tester) async {
      for (final t in await now(tester, repo.watchTripsForUser(me))) {
        await repo.deleteTrip(t.id);
      }
      await pump(tester, opener());
      await details(tester);
      await tapKey(tester, 'mode_coordinated');
      expect(key('traveling_error'), findsNothing);
      // No trip of theirs could join
      expect(key('traveling_existingTrip'), findsNothing);
      await tapKey(tester, 'create_group_submit_button');
      expect(key('traveling_error'), findsOneWidget);
      expect(key('traveler_name_field'), findsNothing);
    });

    testWidgets('with a new trip, which stays their own', (tester) async {
      await pump(tester, opener());
      await details(tester);
      await tapKey(tester, 'mode_coordinated');
      await tapKey(tester, 'traveling_newTrip');
      final group = await createWithLeo(tester);
      final own = group.partyTrips.values
          .singleWhere((p) => p.displayName == 'Alex Reed');
      final mine = await trip(own.tripId);
      expect(mine.title, 'Lisbon in May');
      expect(mine.startDate, group.startDate);
      expect(mine.isCoordinated, isFalse);
      expect(mine.ownerId, me);
      expect(group.partyTrips, hasLength(2));
      expect(find.textContaining('Your party'), findsOneWidget);
    });

    testWidgets('with one of their trips, which keeps its dates',
        (tester) async {
      await repo.createTrip(buildTrip('mine', me));
      final before = await trip('mine');
      await pump(tester, opener());
      await details(tester);
      await tapKey(tester, 'mode_coordinated');
      await tapKey(tester, 'traveling_existingTrip');
      await tapKey(tester, 'create_group_submit_button');
      expect(key('traveler_name_field'), findsNothing);
      await tapKey(tester, 'own_trip_field');
      await tester.tap(find.text(before.title).last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Private'));
      await tester.tap(find.text('Private'));
      await tester.pumpAndSettle();
      final group = await createWithLeo(tester);
      final after = await trip('mine');
      expect(after.groupId, group.id);
      expect(after.startDate, before.startDate);
      expect(after.endDate, before.endDate);
      expect(after.groupDefaultVisibility, GroupVisibilityDefault.private);
      expect(group.title, 'Lisbon in May');
      expect(group.startDate, isNot(before.startDate));
      expect(group.partyTrips, hasLength(2));
    });
  });

  testWidgets('a guest signs in first and keeps what they entered',
      (tester) async {
    auth.currentUser = _User(isAnonymous: true);
    await pump(tester, opener());
    await details(tester);
    await tapKey(tester, 'mode_coordinated');
    expect(key('coordinator_sign_in_note'), findsOneWidget);
    expect(find.text('Are you traveling too?'), findsNothing);
    await tapKey(tester, 'create_group_submit_button');
    // Now that they have a name and trips, they are asked
    expect(find.text('Are you traveling too?'), findsOneWidget);
    expect(key('traveling_error'), findsNothing);
    await tapKey(tester, 'traveling_no');
    await tapKey(tester, 'create_group_submit_button');
    expect(find.text('Travelers'), findsOneWidget);
    expect(find.textContaining('in Lisbon'), findsOneWidget);
  });

  group('the group page', () {
    testWidgets('of the coordinator: status and actions per traveler',
        (tester) async {
      await seedCoordinated(repo, travelers: ['Leo', 'Kim'], coManager: true);
      await joinLeo();
      await repo.inviteTraveler(inviteFor(await trip('t_kim'), 'TRP-KIM'));
      await pump(tester, const GroupTripDetailScreen(groupId: 'g'));
      expect(find.text('Joined'), findsOneWidget);
      expect(find.text('Invited'), findsOneWidget);
      expect(find.text('Maya plans with you'), findsOneWidget);

      await tapKey(tester, 'party_menu_t_kim');
      expect(key('make_owner_p_kim'), findsNothing);
      expect(find.text('Invite Kim'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tapKey(tester, 'party_menu_t_leo');
      await tapKey(tester, 'make_owner_p_leo');
      expect(find.textContaining('You & Maya keep coordinating it'),
          findsOneWidget);
      await tester.tap(find.text('Make owner'));
      await tester.pumpAndSettle();
      expect((await trip()).ownerId, leo);
      expect((await trip()).isCoordinatedBy(me), isTrue);
    });

    testWidgets('of a co-manager: plans, but neither edits nor deletes',
        (tester) async {
      await seedCoordinated(repo, coManager: true);
      await pump(tester, const GroupTripDetailScreen(groupId: 'g'), userId: maya);
      expect(key('add_travelers_button'), findsOneWidget);
      expect(key('invite_travelers_button'), findsOneWidget);
      expect(key('edit_group_button'), findsNothing);
      expect(key('delete_group_button'), findsNothing);
      expect(key('transfer_group_button'), findsNothing);
    });

    testWidgets('of a traveler: who can see the trip, and nothing to manage',
        (tester) async {
      await seedCoordinated(repo, travelers: ['Leo', 'Kim'], coManager: true);
      await joinLeo();
      await pump(tester, const GroupTripDetailScreen(groupId: 'g'), userId: leo);
      expect(find.text('Alex & Maya can see and change everything on it'),
          findsOneWidget);
      expect(key('allow_coordination'), findsNothing);
      expect(key('add_travelers_button'), findsNothing);
      expect(key('unlink_trip_t_leo'), findsNothing);
      expect(find.text('Manage'), findsNothing);
      await tester.ensureVisible(find.text('Private'));
      await tester.tap(find.text('Private'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Only you and the coordinators see your plans'),
          findsOneWidget);
      expect(key('party_menu_t_kim'), findsNothing);
      expect(find.textContaining('example.test'), findsNothing);
    });

    testWidgets('names, emails and people who share the trip', (tester) async {
      await seedCoordinated(repo);
      await pump(tester, const GroupTripDetailScreen(groupId: 'g'));
      await tapKey(tester, 'party_menu_t_leo');
      await tapKey(tester, 'edit_travelers_t_leo');
      expect(find.text('leo@example.test'), findsOneWidget);
      await tapKey(tester, 'add_person_to_trip');
      await enter(tester, 'edit_traveler_name_1', 'Nina');
      await enter(tester, 'edit_traveler_email_1', 'nope');
      await tapKey(tester, 'save_travelers');
      expect(find.text('Check the email'), findsOneWidget);
      await enter(tester, 'edit_traveler_email_1', 'nina@example.test');
      await tapKey(tester, 'save_travelers');
      expect((await trip()).travelerNames, 'Leo & Nina');
      expect((await repo.getTripGroup('g'))!.partyTrips['t_leo']!.displayName,
          'Leo & Nina');
      expect((await now(tester, repo.watchTravelerEmails('g')))['t_leo'],
          hasLength(2));
    });

    testWidgets('taking a traveler out', (tester) async {
      await seedCoordinated(repo);
      await pump(tester, const GroupTripDetailScreen(groupId: 'g'));
      await tapKey(tester, 'party_menu_t_leo');
      await tapKey(tester, 'unlink_trip_t_leo');
      expect(find.text('Take Leo out of the group'), findsOneWidget);
      expect(find.textContaining('It stays with you.'), findsOneWidget);
      await tapKey(tester, 'unlink_trip_confirm_button');
      expect((await trip()).isInGroup, isFalse);
    });
  });

  group('inviting', () {
    testWidgets('one traveler by email', (tester) async {
      await seedCoordinated(repo);
      await repo.updateTravelers(await trip(), (await trip()).travelers,
          emails: {});
      final t = await trip();
      await pump(
          tester,
          InviteTravelerSheet(
              groupId: 'g', tripId: t.id, travelerId: 'p_leo'));
      await tapKey(tester, 'invite_by_email');
      expect(find.text('Enter their email'), findsOneWidget);
      expect(mails, isEmpty);
      await enter(tester, 'invite_email_field', 'leo@example.com');
      await tapKey(tester, 'invite_by_email');
      final code = (await now(tester, repo.watchOpenInvites(t.id)))['p_leo']!.code;
      expect(mails.single.to, 'leo@example.com');
      expect(mails.single.body, contains('/join/$code'));
      expect(mails.single.body, contains('Alex planned a trip for you'));
      expect(find.text('Code $code'), findsOneWidget);
      // Again: the same code, so that the first email keeps working
      await tapKey(tester, 'invite_by_email');
      expect(mails.last.body, contains(code));
      await tapKey(tester, 'cancel_invite');
      expect(await now(tester, repo.watchOpenInvites(t.id)), isEmpty);
    });

    testWidgets('several: an email each, not again for those invited',
        (tester) async {
      await seedCoordinated(repo, travelers: ['Leo', 'Kim', 'Zoe']);
      await repo.inviteTraveler(inviteFor(await trip('t_zoe'), 'TRP-ZOE'));
      await pump(tester, const InviteTravelersSheet(groupId: 'g'));
      await enter(tester, 'invite_message_field', 'See you in Lisbon!');
      await tester.tap(find.text('Write to Leo (2 to go)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Write to Kim'));
      await tester.pumpAndSettle();
      expect(find.text('Done'), findsOneWidget);
      expect(mails.map((m) => m.to), ['leo@example.test', 'kim@example.test']);
      expect(mails.first.body, contains('See you in Lisbon!'));
      final codes = [
        for (final id in ['t_leo', 't_kim'])
          (await now(tester, repo.watchOpenInvites(id))).values.single.code,
      ];
      expect(mails.first.body, contains(codes[0]));
      expect(mails.first.body, isNot(contains(codes[1])));
    });
  });

  group('accepting', () {
    Widget joiner(String code) => Builder(
        builder: (context) => TextButton(
            onPressed: () => JoinTripSheet.show(context, code: code, goesOn: true),
            child: const Text('Join')));

    testWidgets('a trip, after reading who can see it', (tester) async {
      await seedCoordinated(repo);
      await repo.inviteTraveler(inviteFor(await trip(), 'TRP-LEO'));
      final container =
          await pump(tester, joiner('TRP-LEO'), userId: leo);
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();
      expect(find.text('Leo, join your trip'), findsOneWidget);
      expect(find.textContaining('can see everything in this trip'),
          findsOneWidget);
      expect((await trip()).getRole(leo), isNull);
      await tapKey(tester, 'accept_invite');
      expect((await trip()).getRole(leo), MemberRole.editor);
      expect(container.read(activeTripIdProvider), 't_leo');
    });

    for (final (what, code) in [('trip', 'TRP-LEO'), ('group', 'CMG-ABCD')]) {
      testWidgets('leads a new user to the $what, not to the introduction',
          (tester) async {
        await seedCoordinated(repo);
        await repo.inviteTraveler(inviteFor(await trip(), 'TRP-LEO'));
        await repo.inviteCoordinator(PersonalInvite(
            code: 'CMG-ABCD',
            groupId: 'g',
            title: 'Lisbon 2027',
            createdBy: me,
            coordinatorNames: const ['Alex'],
            createdAt: DateTime.now()));
        final container = await pump(tester, const AppNavScaffold(),
            userId: 'new', link: code);
        expect(await container
            .read(welcomeTourCompletedProvider.notifier)
            .isCompleted(), isFalse);
        if (what == 'group') await enter(tester, 'coordinator_name', 'Nia');
        await tapKey(tester, 'accept_invite');
        expect(key('start_screen'), findsNothing);
        if (what == 'trip') {
          expect(container.read(activeTripIdProvider), 't_leo');
        } else {
          expect(find.byType(GroupTripDetailScreen), findsOneWidget);
        }
      });
    }

    testWidgets('a forwarded code is refused', (tester) async {
      await seedCoordinated(repo);
      await joinLeo();
      await pump(tester, joiner('TRP-LEO'), userId: 'stranger');
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();
      expect(key('invite_used'), findsOneWidget);
      expect(key('accept_invite'), findsNothing);
    });

    testWidgets('as co-manager', (tester) async {
      await seedCoordinated(repo);
      await repo.inviteCoordinator(PersonalInvite(
          code: 'CMG-ABCD',
          groupId: 'g',
          title: 'Lisbon 2027',
          createdBy: me,
          coordinatorNames: const ['Alex'],
          createdAt: DateTime.now()));
      await pump(tester, joiner('CMG-ABCD'), userId: maya);
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();
      await enter(tester, 'coordinator_name', '');
      await tapKey(tester, 'accept_invite');
      expect(find.text('Enter your name'), findsOneWidget);
      await enter(tester, 'coordinator_name', 'Maya');
      await tapKey(tester, 'accept_invite');
      expect((await trip()).isCoordinatedBy(maya), isTrue);
      expect(find.byType(GroupTripDetailScreen), findsOneWidget);
    });
  });

  group('co-managers', () {
    testWidgets('are invited, and removed with all codes', (tester) async {
      final before = await seedCoordinated(repo, coManager: true);
      await pump(tester, const CoManagersScreen(groupId: 'g'));
      await tapKey(tester, 'add_co_manager');
      await enter(tester, 'co_manager_email', 'tom@example.com');
      await tapKey(tester, 'co_manager_write');
      expect(mails.single.body, contains('asks you to help coordinate'));
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      final invite = (await now(tester, repo.watchCoordinatorInvites('g', me))).single;
      expect(key('co_invite_${invite.code}'), findsOneWidget);
      await tapKey(tester, 'coordinator_menu_$maya');
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
      await tester.pumpAndSettle();
      final after = (await repo.getTripGroup('g'))!;
      expect(after.isCoordinator(maya), isFalse);
      expect(after.inviteCode, isNot(before.inviteCode));
    });

    testWidgets('only they can take over the group', (tester) async {
      await seedCoordinated(repo, coManager: true);
      await joinLeo();
      await pump(tester,
          TransferGroupOwnershipDialog(group: (await repo.getTripGroup('g'))!));
      expect(key('transfer_target_$leo'), findsNothing);
      await tapKey(tester, 'transfer_target_$maya');
      await tapKey(tester, 'transfer_stay');
      await tapKey(tester, 'transfer_group_confirm_button');
      expect((await repo.getTripGroup('g'))!.isOwnedBy(maya), isTrue);
      expect((await trip()).getRole(me), isNull);
    });
  });

  group('the traveler', () {
    testWidgets('sees who has access, and can leave', (tester) async {
      await seedCoordinated(repo, coManager: true);
      await joinLeo();
      await pump(tester, TripPeopleSheet(trip: await trip()), userId: leo);
      expect(find.text('Trip Coordinator, owns this trip'), findsOneWidget);
      expect(find.text('Co-manager'), findsOneWidget);
      expect(key('person_menu_$me'), findsNothing);
      await tapKey(tester, 'leave_trip');
      await tester.tap(find.widgetWithText(FilledButton, 'Leave'));
      await tester.pumpAndSettle();
      expect((await trip()).getRole(leo), isNull);
    });

    testWidgets('who is the wrong person is removed', (tester) async {
      await seedCoordinated(repo);
      await joinLeo();
      await pump(tester, TripPeopleSheet(trip: await trip()));
      await tapKey(tester, 'person_menu_$leo');
      await tester.tap(find.text('Remove from this trip'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
      await tester.pumpAndSettle();
      expect((await trip()).hasJoined('p_leo'), isFalse);
      expect(key('invite_person_p_leo'), findsOneWidget);
    });

    testWidgets('is told once about a new co-manager', (tester) async {
      await seedCoordinated(repo, coManager: true);
      await joinLeo();
      final container = await pump(
          tester, const TripScreen(headline: 'Day', body: SizedBox()),
          userId: leo, signedIn: false);
      container.read(activeTripIdProvider.notifier).selectTrip('t_leo');
      container.read(knownCoordinatorsProvider.notifier).know('t_leo', [me]);
      await tester.pumpAndSettle();
      expect(find.text('Maya can now see and change this trip'), findsOneWidget);
      await tapKey(tester, 'new_coordinator_ok');
      expect(key('new_coordinator_note'), findsNothing);
      expect(find.text('Leo · Lisbon'), findsNothing);
    });
  });

  group('one\'s own trip', () {
    testWidgets('is managed only after turning it on, until it is off',
        (tester) async {
      await seedCoordinated(repo);
      await repo.link('g', buildTrip('own', maya), 'Nina');
      await pump(tester, const GroupTripDetailScreen(groupId: 'g'), userId: maya);
      expect(find.text('Let Alex manage my trip'), findsOneWidget);
      await tapKey(tester, 'allow_coordination');
      expect((await trip('own')).isCoordinatedBy(me), isTrue);
      await tapKey(tester, 'allow_coordination');
      await tester.tap(find.text('End it'));
      await tester.pumpAndSettle();
      expect((await trip('own')).members, {maya: MemberRole.owner});
    });

    for (final on in [false, true]) {
      testWidgets('when joining: ${on ? 'turned on' : 'off by default'}',
          (tester) async {
        await seedCoordinated(repo);
        await repo.createTrip(buildTrip('own', maya));
        final code = (await repo.getTripGroup('g'))!.inviteCode;
        await pump(tester,
            JoinGroupTripDialog(initialInviteCode: code, choosing: true),
            userId: maya);
        if (on) await tapKey(tester, 'allow_coordination');
        await tapKey(tester, 'join_group_submit_button');
        expect((await trip('own')).isInGroup, isTrue);
        expect((await trip('own')).isCoordinatedBy(me), on);
      });
    }
  });

  group('whose trip is open', () {
    testWidgets('the header and the bar name the traveler', (tester) async {
      await seedCoordinated(repo, travelers: ['Leo', 'Kim']);
      final container = await pump(
          tester, const TripScreen(headline: 'Day', body: SizedBox()),
          signedIn: false);
      container.read(activeTripIdProvider.notifier).selectTrip('t_leo');
      await tester.pumpAndSettle();
      expect(find.text('Leo · Lisbon'), findsOneWidget);
      expect(find.textContaining('You coordinate'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(ParticipantLensBar), matching: find.text('You')),
          findsNothing);
      await tapKey(tester, 'lens_pill_t_kim');
      expect(container.read(activeTripIdProvider), 't_kim');
      expect(find.text('Kim · Lisbon'), findsOneWidget);
      expect(container.read(participantLensProvider).isSolo, isTrue);
    });

    testWidgets('My Trips lists them apart, under their group', (tester) async {
      await seedCoordinated(repo, travelers: ['Leo', 'Kim']);
      await repo.createTrip(buildTrip('mine', me, title: 'Italy'));
      final container = await pump(tester, const TripDashboardScreen(),
          size: const Size(360, 1600), signedIn: false);
      expect(find.text('Trips you coordinate'), findsOneWidget);
      expect(find.text('2 trips · May 1 – 10, 2027'), findsOneWidget);
      final heading = tester.getTopLeft(find.text('Trips you coordinate')).dy;
      expect(tester.getTopLeft(key('trip_card_mine')).dy, lessThan(heading));
      expect(tester.getTopLeft(key('trip_card_t_leo')).dy, greaterThan(heading));
      container.read(activeTripIdProvider.notifier).selectTrip(null);
      expect(container.read(effectiveActiveTripIdProvider), isNot('t_leo'));
    });
  });

  for (final (name, screen) in const [
    ('the group', GroupTripDetailScreen(groupId: 'g')),
    ('co-managers', CoManagersScreen(groupId: 'g')),
    ('inviting', InviteTravelersSheet(groupId: 'g')),
  ]) {
    testWidgets('long names fit on a small phone: $name', (tester) async {
      await seedCoordinated(repo,
          travelers: ['Maximiliana Featherstonehaugh-Cholmondeley'],
          coManager: true);
      await pump(tester, screen, size: const Size(320, 640));
      expect(tester.takeException(), isNull);
    });
  }
}
