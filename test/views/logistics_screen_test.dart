import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/group_trip_providers.dart';
import 'package:trippy/state/plan_actions.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/add_activity_sheet.dart';
import 'package:trippy/views/common/add_flight_sheet.dart';
import 'package:trippy/views/common/add_stay_sheet.dart';
import 'package:trippy/views/coordination/add_to_trips_sheet.dart';
import 'package:trippy/views/coordination/logistics_screen.dart';
import 'package:trippy/views/dashboard/group_trip_detail_screen.dart';

import '../helpers/group_trip_fixtures.dart';

/// Trips are May 2 to 8, 2027
DateTime at(int day, [int hour = 0, int minute = 0]) =>
    DateTime(2027, 5, day, hour, minute);

class _Repo extends UserScopedTripRepository {
  String? failing;
  final notLoaded = <String>{};

  @override
  Stream<bool> watchPlansLoaded(String id, {bool ofGroup = false}) =>
      Stream.value(!notLoaded.contains(id));

  @override
  Future<void> addActivity(Activity activity) {
    if (activity.tripId == failing) throw Exception('offline');
    return super.addActivity(activity);
  }
}

void main() {
  late _Repo repo;
  setUp(() => repo = _Repo());

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> scrollTo(WidgetTester tester, Finder finder) =>
      tester.scrollUntilVisible(finder, 200,
          scrollable: find
              .descendant(
                  of: find.byType(ListView), matching: find.byType(Scrollable))
              .first);

  Flight fly(String trip, String number, DateTime departs, DateTime arrives,
          {String from = 'JFK', String to = 'LIS', String? seat}) =>
      Flight(
        id: '$trip-$number',
        tripId: trip,
        airline: 'TAP',
        flightNumber: number,
        departureAirport: from,
        arrivalAirport: to,
        departureTime: departs,
        arrivalTime: arrives,
        bookingRef: 'CODE-$trip',
        seat: seat,
      );
  Stay sleep(String trip, String name, int from, int until) => Stay(
        id: '$trip-$name',
        tripId: trip,
        name: name,
        type: StayType.hotel,
        checkInDate: at(from),
        checkOutDate: at(until),
        confirmationCode: 'X',
      );
  Activity act(String trip, String title, int day, String start,
          [String? end]) =>
      Activity(
        id: '$trip-$title',
        tripId: trip,
        date: at(day),
        startTime: start,
        endTime: end,
        title: title,
        category: ActivityCategory.dining,
        bookingStatus: BookingStatus.booked,
      );

  /// Kim has everything, Maya no way home and two nights open, Leo nothing
  Future<void> seed() async {
    await seedCoordinated(repo, travelers: ['Kim', 'Maya', 'Leo']);
    for (final t in ['t_kim', 't_maya']) {
      await repo.addFlight(fly(t, '202', at(1, 19, 50), at(2, 7, 35),
          seat: t == 't_kim' ? '12A' : '14C'));
      await repo.addActivity(act(t, 'Dinner', 3, '19:30', '21:30'));
    }
    await repo.addFlight(fly('t_kim', '201', at(8, 10), at(8, 13),
        from: 'LIS', to: 'JFK'));
    await repo.addStay(sleep('t_kim', 'Baixa Hotel', 2, 8));
    await repo.addStay(sleep('t_maya', 'Baixa Hotel', 2, 6));
  }

  Future<ProviderContainer> pump(WidgetTester tester, Widget home,
      {String userId = me, Size size = const Size(360, 780)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      tripRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue(userId),
    ]);
    addTearDown(container.dispose);
    container.read(activeTripIdProvider.notifier).selectTrip('t_leo');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container, child: MaterialApp(home: home)));
    await tester.pumpAndSettle();
    return container;
  }

  Future<ProviderContainer> logistics(WidgetTester tester,
          {String? view, Size size = const Size(360, 780), String userId = me}) async {
    final c = await pump(tester, const LogisticsScreen(groupId: 'g'),
        size: size, userId: userId);
    if (view != null) await tapKey(tester, 'logistics_$view');
    return c;
  }

  Future<List<Activity>> activities(String trip) => repo.getActivities(trip);

  testWidgets('overview: the most urgent first, each in words',
      (tester) async {
    await seed();
    await logistics(tester);
    expect(find.text('2 of 3 trips need something'), findsOneWidget);
    double top(String t) =>
        tester.getTopLeft(key('logistics_party_$t')).dy;
    expect(top('t_leo'), lessThan(top('t_maya')));
    await scrollTo(tester, key('logistics_party_t_kim'));
    expect(find.text('Nothing missing'), findsOneWidget);
    expect(find.text('No stay for 2 nights'), findsOneWidget);
    expect(find.text('No way home yet'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a gap opens in that trip, and back is Logistics again',
      (tester) async {
    await seed();
    final c = await logistics(tester);
    await scrollTo(tester, key('gap_t_maya_nights_6'));
    await tapKey(tester, 'gap_t_maya_nights_6');
    expect(find.byType(AddStaySheet), findsOneWidget);
    expect(find.text('In the trip of Maya'), findsOneWidget);
    expect(find.text('Thu, May 6'), findsOneWidget);
    await tester.enterText(key('stay_name_field'), 'Ribeira Rooms');
    await tapKey(tester, 'save_item');
    expect(find.byType(LogisticsScreen), findsOneWidget);
    expect(c.read(activeTripIdProvider), 't_leo');
    expect((await repo.getStays('t_maya')).map((s) => s.name),
        contains('Ribeira Rooms'));
    expect(find.text('No stay for 2 nights'), findsNothing);
  });

  testWidgets('a way that is not needed, and needed after all',
      (tester) async {
    await seed();
    await logistics(tester);
    await scrollTo(tester, key('gap_t_maya_wayBack'));
    await tapKey(tester, 'gap_t_maya_wayBack');
    await tapKey(tester, 'gap_not_needed');
    expect((await repo.getTripById('t_maya'))!.journeyNotNeeded, ['back']);
    expect(key('gap_t_maya_wayBack'), findsNothing);

    await tapKey(tester, 'logistics_travel');
    await scrollTo(tester, key('not_needed_back'));
    await tapKey(tester, 'not_needed_back');
    expect((await repo.getTripById('t_maya'))!.journeyNotNeeded, isEmpty);
  });

  testWidgets('the same flight once; asks whose, with what differs',
      (tester) async {
    await seed();
    final c = await logistics(tester, view: 'travel');
    expect(find.text('Sun, May 2, 7:35 AM'), findsOneWidget);
    expect(find.text('Kim, Maya'), findsOneWidget);
    await tester.tap(find.text('Sun, May 2, 7:35 AM'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Seat 12A'), findsOneWidget);
    expect(find.textContaining('Seat 14C'), findsOneWidget);
    await tapKey(tester, 'whose_t_maya');
    expect(find.byType(AddFlightSheet), findsOneWidget);
    expect(find.text('In the trip of Maya'), findsOneWidget);
    expect(find.text('14C'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Getting there'), findsOneWidget);
    expect(c.read(activeTripIdProvider), 't_leo');
  });

  testWidgets('moving a flight changes it for one traveler only',
      (tester) async {
    await seed();
    await logistics(tester, view: 'travel');
    await tapKey(tester, 'leg_menu_t_kim-202');
    await tapKey(tester, 'move_between');
    await tapKey(tester, 'whose_t_maya');
    expect((await repo.getFlights('t_maya')).single.journeyPart, 'between');
    expect((await repo.getFlights('t_kim')).map((f) => f.journeyPart),
        everyElement(isNull));
    expect(find.text('In between'), findsOneWidget);
  });

  testWidgets('stays by night, and days with who takes part', (tester) async {
    await seed();
    await logistics(tester, view: 'stays');
    expect(find.text('Sun, May 2 – Thu, May 6 · 4 nights'), findsOneWidget);
    expect(find.text('Baixa Hotel'), findsWidgets);
    expect(find.text('No stay yet'), findsWidgets);
    await tapKey(tester, 'logistics_days');
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('Kim, Maya'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a wide window shows a table, whose cells open', (tester) async {
    await seed();
    await logistics(tester, size: const Size(1200, 900));
    expect(key('logistics_table'), findsOneWidget);
    expect(find.text('4 of 6 nights'), findsOneWidget);
    expect(find.text('6 of 6 nights'), findsOneWidget);
    expect(find.text('Not invited'), findsNWidgets(3));
    await tester.tap(find.text('4 of 6 nights'));
    await tester.pumpAndSettle();
    expect(find.byType(AddStaySheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a trip that is not coordinated: shared plans, for reading',
      (tester) async {
    await seedCoordinated(repo, travelers: ['Leo']);
    await repo.link('g', buildTrip('t_nina', 'uid_nina'), 'Nina');
    await repo.addActivity(act('t_nina', 'Surprise', 3, '10:00')
        .copyWith(isVisibleToGroup: false));
    await repo.addActivity(
        act('t_nina', 'Museum', 4, '10:00').copyWith(isVisibleToGroup: true));
    await logistics(tester);
    await scrollTo(tester, find.text('Shared plans only'));
    expect(find.text('1 of 1 trips needs something'), findsOneWidget);
    await tapKey(tester, 'logistics_days');
    expect(find.text('Surprise'), findsNothing);
    await tester.tap(find.text('Museum'));
    await tester.pumpAndSettle();
    expect(key('shared_plan_note'), findsOneWidget);
    expect(find.byType(AddActivitySheet), findsNothing);
  });

  testWidgets('a trip that is not loaded has nothing missing', (tester) async {
    await seed();
    repo.notLoaded.add('t_leo');
    await logistics(tester);
    expect(find.text('1 of 2 trips needs something'), findsOneWidget);
    await scrollTo(tester, key('logistics_party_t_leo'));
    expect(find.text('Its plans are not loaded yet.'), findsOneWidget);
    await tapKey(tester, 'logistics_stays');
    expect(key('logistics_not_loaded'), findsOneWidget);
  });

  testWidgets('only for coordinators', (tester) async {
    await seed();
    await repo.inviteTraveler(
        inviteFor((await repo.getTripById('t_leo'))!, 'TRP-LEO'));
    await repo.acceptTravelerInvite('TRP-LEO', leo);
    await logistics(tester, userId: leo);
    expect(find.text('Only the coordinators of the group see this.'),
        findsOneWidget);
    await pump(tester, const GroupTripDetailScreen(groupId: 'g'), userId: leo);
    expect(key('logistics_button'), findsNothing);
  });

  testWidgets('the group page counts what is left to do', (tester) async {
    await seed();
    await pump(tester, const GroupTripDetailScreen(groupId: 'g'));
    expect(find.text('2 of 3 trips need something'), findsOneWidget);
    expect(find.text('Nothing missing'), findsOneWidget);
    expect(find.text('2 to do'), findsOneWidget);
    await tapKey(tester, 'logistics_button');
    expect(find.byType(LogisticsScreen), findsOneWidget);
  });

  group('adding to several trips', () {
    Widget opener(Object item, {String? source}) => Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => AddToTripsSheet.show(context,
                  groupId: 'g', item: item, sourceTripId: source),
              child: const Text('Open'),
            ),
          ),
        );
    Future<void> open(WidgetTester tester, Object item, {String? source}) async {
      await pump(tester, opener(item, source: source));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    testWidgets('copies, without who has other plans; again after a failure',
        (tester) async {
      await seed();
      repo.failing = 't_maya';
      await open(tester, act('x', 'Fado', 4, '20:00', '22:00'));
      await tester.tap(find.text('A copy for each'));
      await tester.pumpAndSettle();
      expect(find.text('Add to 3 trips'), findsOneWidget);
      await tapKey(tester, 'add_to_trips');
      expect(find.text('Added to 1 of 3 trips'), findsOneWidget);
      repo.failing = null;
      await tapKey(tester, 'add_to_trips');
      final ids = <String>{};
      for (final t in ['t_kim', 't_maya', 't_leo']) {
        final fado =
            (await activities(t)).where((a) => a.title == 'Fado').single;
        expect(fado.tripId, t);
        ids.add(fado.id);
      }
      expect(ids, hasLength(3));
    });

    testWidgets('who has other plans is said and not ticked', (tester) async {
      await seed();
      await open(tester, act('x', 'Concert', 3, '20:00', '22:00'));
      expect(find.text('Has Dinner then'), findsNWidgets(2));
      expect(find.text('Add to 1 trip'), findsOneWidget);
      await tapKey(tester, 'takes_part_all');
      expect(find.text('Add to 3 trips'), findsOneWidget);
    });

    testWidgets('one shared plan of the coordinators', (tester) async {
      await seed();
      await open(tester, act('x', 'Concert', 4, '20:00', '22:00'));
      await tapKey(tester, 'takes_part_t_leo');
      await tapKey(tester, 'add_to_trips');
      final plan = (await repo.getGroupActivities('g')).single;
      expect(plan.ownedByCoordinators, isTrue);
      expect(plan.ownerTripId, isNull);
      expect(plan.participantTripIds, unorderedEquals(['t_kim', 't_maya']));
    });

    testWidgets('a plan of one trip: personal details stay there',
        (tester) async {
      await seed();
      final flight = (await repo.getFlights('t_kim')).first;
      await open(tester, flight.copyWith(notes: 'Kim is afraid of flying'),
          source: 't_kim');
      expect(find.text('Has it already'), findsOneWidget);
      await tester.tap(find.text('A copy for each'));
      await tester.pumpAndSettle();
      await tapKey(tester, 'add_to_trips');
      final copy = (await repo.getFlights('t_leo')).single;
      expect((copy.seat, copy.bookingRef, copy.notes), (null, null, null));
      expect(copy.flightNumber, '202');
      expect(await repo.getFlights('t_kim'), hasLength(2));
    });

    testWidgets('from Logistics, through the normal form', (tester) async {
      await seed();
      final c = await logistics(tester);
      await tapKey(tester, 'logistics_add');
      await tapKey(tester, 'add_activity_for_several');
      expect(find.text('Next, choose who takes part'), findsOneWidget);
      await tester.enterText(key('activity_title_field'), 'Welcome drinks');
      await tester.pumpAndSettle();
      await tapKey(tester, 'save_item');
      expect(find.byType(AddToTripsSheet), findsOneWidget);
      await tapKey(tester, 'takes_part_all');
      if (find.text('Choose who takes part').evaluate().isNotEmpty) {
        await tapKey(tester, 'takes_part_all');
      }
      await tapKey(tester, 'add_to_trips');
      expect(find.byType(AddActivitySheet), findsNothing);
      expect(find.byType(LogisticsScreen), findsOneWidget);
      expect((await repo.getGroupActivities('g')).single.title,
          'Welcome drinks');
      expect(await activities('t_leo'), isEmpty);
      expect(c.read(activeTripIdProvider), 't_leo');
    });
  });

  testWidgets('coordinators change a shared plan, travelers take part or not',
      (tester) async {
    await seed();
    final trip = (await repo.getTripById('t_leo'))!;
    await repo.inviteTraveler(inviteFor(trip, 'TRP-LEO'));
    await repo.acceptTravelerInvite('TRP-LEO', leo);
    Future<Activity> plan() async => (await repo.getGroupActivities('g')).single;
    final c = await pump(tester, const SizedBox());
    await c.read(planActionsProvider).shareWithGroup(
        trip, act('t_leo', 'Concert', 4, '20:00'), ownedByCoordinators: true);

    Widget editor(Activity a) => Scaffold(body: AddActivitySheet(activityToEdit: a));
    await pump(tester, editor(await plan()));
    await tester.enterText(key('activity_title_field'), 'Big concert');
    await tapKey(tester, 'save_item');
    final changed = await plan();
    expect((changed.title, changed.ownedByCoordinators, changed.tripId),
        ('Big concert', true, 'g'));

    final asLeo = await pump(tester, editor(changed), userId: leo);
    await tester.pumpAndSettle();
    expect(find.textContaining('by Trip Coordinator'), findsOneWidget);
    expect(key('save_item'), findsNothing);
    expect(asLeo.read(lensScopedActivitiesProvider).single,
        isA<ScopedItem<Activity>>()
            .having((s) => s.partyName, 'by', 'Trip Coordinator')
            .having((s) => s.isEditable, 'editable', false));
    await tapKey(tester, 'group_item_participation_toggle');
    expect((await plan()).excludedTripIds, ['t_leo']);
  });

  testWidgets('a list to send is shown before it is copied', (tester) async {
    await seed();
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    await logistics(tester);
    await tapKey(tester, 'logistics_share');
    expect(find.textContaining('TAP 202 from JFK to LIS'), findsOneWidget);
    await tapKey(tester, 'list_rooms');
    await tapKey(tester, 'copy_list');
    expect(copied, contains('Baixa Hotel'));
    expect(copied, isNot(contains('CODE')));
  });

  for (final view in LogisticsView.values) {
    testWidgets('fits a small phone with large text: ${view.name}',
        (tester) async {
      await seed();
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await logistics(tester, view: view.name, size: const Size(320, 640));
      expect(tester.takeException(), isNull);
    });
  }
}
