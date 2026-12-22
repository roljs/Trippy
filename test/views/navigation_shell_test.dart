import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/state/travel_wallet_providers.dart';
import 'package:trippy/views/common/app_nav_scaffold.dart';

import '../helpers/day.dart';
import '../helpers/group_trip_fixtures.dart' show tapKey;

class _Chosen extends ActiveTripIdNotifier {
  @override
  String? build() => 't';
}

void main() {
  late ProviderContainer container;

  Future<void> open(WidgetTester tester, double width,
      {MemberRole role = MemberRole.owner}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);
    final repo = MockTripRepository();
    await repo.createTrip(Trip(
        id: 't',
        title: 'A trip with a name that is too long for a small phone',
        destination: 'Lisbon',
        startDate: DateTime(2027, 5, 2),
        endDate: DateTime(2027, 5, 24),
        ownerId: role == MemberRole.owner ? 'ann' : 'ben',
        inviteCode: 'T',
        members: {
          'ann': role,
          if (role != MemberRole.owner) 'ben': MemberRole.owner
        },
        createdAt: DateTime(2027),
        updatedAt: DateTime(2027)));
    container = ProviderContainer(overrides: [
      tripRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue('ann'),
      currentTimeProvider.overrideWithValue(DateTime(2027, 5, 3, 9)),
      activeTripIdProvider.overrideWith(_Chosen.new),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: AppTheme.light, home: const AppNavScaffold()),
    ));
    await tester.pumpAndSettle();
  }

  for (final (width, wide) in [
    (360.0, false),
    (599.0, false),
    (600.0, true),
    (1280.0, true)
  ]) {
    testWidgets('all places can be reached and fit at $width', (tester) async {
      await open(tester, width);
      expect(keyed('bottom_bar'), wide ? findsNothing : findsOneWidget);
      expect(keyed('side_rail'), wide ? findsOneWidget : findsNothing);
      for (final place in Destination.values) {
        await tapKey(tester, 'nav_${place.name}');
        expect(container.read(navigationProvider), place);
        expect(tester.takeException(), isNull, reason: place.name);
      }
    });
  }

  testWidgets('turning the device keeps place and day', (tester) async {
    await open(tester, 400);
    await tapStrip(tester, DateTime(2027, 5, 5));
    await tapKey(tester, 'nav_itinerary');
    tester.view.physicalSize = const Size(900, 400);
    await tester.pumpAndSettle();
    expect(container.read(navigationProvider), Destination.itinerary);
    expect(keyed('side_rail'), findsOneWidget);
    await tapKey(tester, 'nav_day');
    expect(container.read(openDayProvider), DateTime(2027, 5, 5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('back leads to Day first', (tester) async {
    await open(tester, 400);
    await tapKey(tester, 'nav_trips');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(container.read(navigationProvider), Destination.day);
    expect(keyed('bottom_bar'), findsOneWidget);
  });

  testWidgets('those who can only look have nothing to add', (tester) async {
    await open(tester, 400, role: MemberRole.viewer);
    for (final place in ['day', 'itinerary', 'plans']) {
      await tapKey(tester, 'nav_$place');
      expect(keyed('add_to_trip'), findsNothing, reason: place);
    }
    await tapKey(tester, 'nav_trips');
    expect(keyed('create_trip_fab'), findsOneWidget);
  });

  testWidgets('what is added starts with the open day', (tester) async {
    await open(tester, 400);
    await tapStrip(tester, DateTime(2027, 5, 5));
    await tapKey(tester, 'add_to_trip');
    for (final what in ['activity', 'flight', 'stay']) {
      expect(keyed('add_$what'), findsOneWidget);
    }
    await tapKey(tester, 'add_activity');
    expect(find.textContaining('May 5'), findsWidgets);
  });
}
