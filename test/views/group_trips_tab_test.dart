import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/views/dashboard/trip_dashboard_screen.dart';

import '../helpers/group_trip_fixtures.dart';

void main() {
  Finder inCard(String groupId, Finder finder) => find.descendant(
        of: find.byKey(ValueKey('group_card_$groupId')),
        matching: finder,
      );

  for (final (name, size) in [('mobile', mobile), ('desktop', desktop)]) {
    testWidgets('lists every group including an empty owned one on $name',
        (tester) async {
      final repo = UserScopedTripRepository();
      await repo.createTripGroup(
        group: buildGroup(
          'empty',
          title: 'A very long group name that has to wrap on a small screen',
        ),
      );
      await repo.createTripGroup(group: buildGroup('g', ownerId: maya));
      await repo.link('g', buildTrip('m', maya), 'Maya');
      await repo.link('g', buildTrip('a', me, title: 'Our Lisbon'), 'Us');

      await pumpGroupApp(
        tester,
        repo: repo,
        home: const Scaffold(body: TripDashboardScreen()),
        size: size,
      );
      await tester.tap(find.text('Group Trips'));
      await tester.pumpAndSettle();

      expect(inCard('empty', find.text('No trip linked')), findsOneWidget);
      expect(inCard('empty', find.text('Owner')), findsOneWidget);
      expect(inCard('empty', find.textContaining('0 parties')), findsOneWidget);
      expect(inCard('g', find.text('Your trip: Our Lisbon')), findsOneWidget);
      expect(inCard('g', find.text('Owner')), findsNothing);
      expect(inCard('g', find.textContaining('2 parties')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('copies and shares the invite code of an unlinked group',
      (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final repo = UserScopedTripRepository();
    await repo.createTripGroup(group: buildGroup('g'));
    await pumpGroupApp(tester, repo: repo, home: const Scaffold(body: TripDashboardScreen()));
    await tester.tap(find.text('Group Trips'));
    await tester.pumpAndSettle();

    await tapKey(tester, 'copy_group_code_g');
    expect(copied, ['GRP-G']);
    expect(find.text('GRP-G copied'), findsOneWidget);

    await tapKey(tester, 'share_group_code_g');
    await tapKey(tester, 'share_group_copy_message');
    expect(copied.last, contains('GRP-G'));
    expect(copied.last, contains('Lisbon 2027'));
  });

  testWidgets('empty state offers create and join', (tester) async {
    await pumpGroupApp(
      tester,
      repo: UserScopedTripRepository(),
      home: const Scaffold(body: TripDashboardScreen()),
    );
    await tester.tap(find.text('Group Trips'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('group_trips_empty_state')),
      findsOneWidget,
    );
    expect(find.text('Join with a code'), findsOneWidget);
    await tapKey(tester, 'group_tab_create_button');
    expect(
      find.byKey(const ValueKey('create_group_title_field')),
      findsOneWidget,
    );
  });

  testWidgets('a dissolved group is hidden, also on its trip card',
      (tester) async {
    final repo = UserScopedTripRepository();
    await repo.createTripGroup(group: buildGroup('g', ownerId: maya));
    await repo.link('g', buildTrip('a', me), 'Us');
    await pumpGroupApp(tester, repo: repo, home: const Scaffold(body: TripDashboardScreen()));
    expect(find.byKey(const ValueKey('trip_group_badge_a')), findsOneWidget);

    await repo.deleteOrDissolveTripGroup('g');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('trip_group_badge_a')), findsNothing);
    await tester.tap(find.text('Group Trips'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('group_card_g')), findsNothing);
  });
}
