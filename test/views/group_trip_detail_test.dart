import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/views/dashboard/group_trip_detail_screen.dart';

import '../helpers/group_trip_fixtures.dart';

void main() {
  late UserScopedTripRepository repo;

  setUp(() => repo = UserScopedTripRepository());

  Future<void> open(
    WidgetTester tester, {
    String userId = me,
    Size size = mobile,
  }) async {
    await pumpGroupApp(
      tester,
      repo: repo,
      userId: userId,
      size: size,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            key: const ValueKey('open'),
            onPressed: () => GroupTripDetailScreen.open(context, 'g'),
            child: const Text('Home'),
          ),
        ),
      ),
    );
    await tapKey(tester, 'open');
  }

  Finder byKey(String key) => find.byKey(ValueKey(key));

  const ownerActions = [
    'edit_group_button',
    'transfer_group_button',
    'delete_group_button',
  ];

  for (final (name, size) in [('mobile', mobile), ('desktop', desktop)]) {
    testWidgets('owner and member see the right actions on $name',
        (tester) async {
      await repo.createTripGroup(group: buildGroup('g'));
      await repo.link('g', buildTrip('a', me, title: 'Our Lisbon'), 'Us');
      await repo.link('g', buildTrip('m', maya, title: 'Maya solo'), 'Maya');

      await open(tester, size: size);
      for (final key in ownerActions) {
        expect(byKey(key), findsOneWidget);
      }
      expect(find.textContaining('Maya solo'), findsOneWidget);
      expect(byKey('unlink_trip_a'), findsOneWidget);
      expect(byKey('unlink_trip_m'), findsNothing);
      expect(tester.takeException(), isNull);

      // Fresh tree for the other user.
      await tester.pumpWidget(const SizedBox());
      await open(tester, userId: maya, size: size);
      for (final key in ownerActions) {
        expect(byKey(key), findsNothing);
      }
      expect(byKey('link_trip_button'), findsOneWidget);
      expect(byKey('unlink_trip_m'), findsOneWidget);
      expect(byKey('copy_group_code_g'), findsOneWidget);
    });
  }

  testWidgets('a Viewer can only look', (tester) async {
    await repo.createTripGroup(group: buildGroup('g', ownerId: maya));
    await repo.link(
      'g',
      buildTrip('m', maya, others: {me: MemberRole.viewer}),
      'Maya',
    );
    await open(tester);
    for (final key in [...ownerActions, 'link_trip_button', 'unlink_trip_m']) {
      expect(byKey(key), findsNothing);
    }
    expect(byKey('open_trip_m'), findsOneWidget);
    expect(byKey('copy_group_code_g'), findsOneWidget);
  });

  testWidgets('links an existing trip, offering only unlinked ones',
      (tester) async {
    await repo.createTripGroup(group: buildGroup('g'));
    await repo.createTripGroup(group: buildGroup('other'));
    await repo.link('other', buildTrip('taken', me, title: 'Taken'), 'Us');
    await repo.createTrip(buildTrip('free', me, title: 'Free trip'));
    await open(tester);

    await tapKey(tester, 'link_trip_button');
    await tapKey(tester, 'link_trip_dropdown');
    expect(find.text('Taken'), findsNothing);
    await tester.tap(find.text('Free trip').last);
    await tester.pumpAndSettle();
    await tester.enterText(byKey('link_trip_party_name_field'), 'Alex & Sam');
    await tapKey(tester, 'link_trip_confirm_button');

    expect((await repo.getTripById('free'))!.groupId, 'g');
    expect(find.text('Alex & Sam (You)'), findsOneWidget);
  });

  testWidgets('creates and links a new trip from the group details',
      (tester) async {
    await repo.createTripGroup(group: buildGroup('g'));
    await open(tester);
    await tapKey(tester, 'link_trip_button');
    await tester.tap(find.text('Create new trip'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'link_trip_confirm_button');

    final tripId = (await repo.getTripGroup('g'))!.partyTrips.keys.single;
    final trip = (await repo.getTripById(tripId))!;
    expect(trip.title, 'Lisbon 2027');
    expect(trip.startDate, DateTime(2027, 5, 1));
    expect(trip.ownerId, me);
    expect(trip.groupId, 'g');
  });

  testWidgets('unlinking is blocked by owned items until resolved',
      (tester) async {
    await repo.createTripGroup(group: buildGroup('g'));
    await repo.link('g', buildTrip('a', me), 'Us');
    await repo.addGroupStay('g', 'a', 'stay_a');
    await open(tester);

    await tapKey(tester, 'unlink_trip_a');
    await tapKey(tester, 'unlink_trip_confirm_button');
    expect(byKey('leave_group_blocking_panel'), findsOneWidget);
    await tester.tap(find.text('Downgrade'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'unlink_trip_confirm_button');

    expect((await repo.getTripById('a'))!.isInGroup, isFalse);
    // The owner keeps the now empty group.
    expect(find.text('No trips are linked yet.'), findsOneWidget);
    expect(byKey('delete_group_button'), findsOneWidget);
  });

  testWidgets('transfer needs another party, then hands over the actions',
      (tester) async {
    await repo.createTripGroup(group: buildGroup('g'));
    await repo.link('g', buildTrip('a', me), 'Us');
    await open(tester);
    await tapKey(tester, 'transfer_group_button');
    expect(byKey('transfer_group_no_targets'), findsOneWidget);
    expect(byKey('transfer_group_confirm_button'), findsNothing);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await repo.link('g', buildTrip('m', maya), 'Maya');
    await tester.pumpAndSettle();
    await tapKey(tester, 'transfer_group_button');
    expect(byKey('transfer_target_a'), findsNothing);
    await tapKey(tester, 'transfer_target_m');
    await tapKey(tester, 'transfer_group_confirm_button');

    expect((await repo.getTripGroup('g'))!.effectiveOwnerUserId, maya);
    expect(byKey('delete_group_button'), findsNothing);
  });

  testWidgets('owner edits the details', (tester) async {
    await repo.createTripGroup(group: buildGroup('g'));
    await open(tester);
    await tapKey(tester, 'edit_group_button');
    await tester.enterText(byKey('edit_group_title_field'), 'Porto 2027');
    await tapKey(tester, 'edit_group_save_button');
    expect(find.text('Porto 2027'), findsOneWidget);
  });

  testWidgets('delete lists the affected parties and closes the page',
      (tester) async {
    await repo.createTripGroup(group: buildGroup('g'));
    await repo.link('g', buildTrip('a', me), 'Us');
    await repo.link('g', buildTrip('m', maya), 'Maya');
    await open(tester);
    await tapKey(tester, 'delete_group_button');
    expect(find.text('• Us'), findsOneWidget);
    expect(find.text('• Maya'), findsOneWidget);
    await tapKey(tester, 'delete_group_confirm_button');

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Group "Lisbon 2027" was deleted.'), findsOneWidget);
    expect((await repo.getTripGroup('g'))!.isDissolved, isTrue);
    expect((await repo.getTripById('a'))!.isInGroup, isFalse);
  });
}
