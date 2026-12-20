import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/views/common/app_nav_scaffold.dart';

import '../helpers/group_trip_fixtures.dart';

const _notice =
    '"Lisbon 2027" was deleted by its owner; your trip was unlinked.';

void main() {
  late UserScopedTripRepository repo;

  Future<void> mayasGroupWithMyTrip({MemberRole? myRole}) async {
    repo = UserScopedTripRepository();
    await repo.createTripGroup(group: buildGroup('g', ownerId: maya));
    final trip = myRole == null
        ? buildTrip('a', me)
        : buildTrip('a', leo, others: {me: myRole});
    await repo.link('g', trip, 'Us');
    await repo.addGroupStay('g', 'a', 'stay_a');
  }

  testWidgets('opening the app unlinks the trip and restores its items',
      (tester) async {
    await mayasGroupWithMyTrip();
    await repo.deleteOrDissolveTripGroup('g');
    expect((await repo.getTripById('a'))!.isInGroup, isTrue);

    await pumpGroupApp(tester, repo: repo, home: const AppNavScaffold(), size: desktop);

    expect((await repo.getTripById('a'))!.isInGroup, isFalse);
    expect((await repo.getStays('a')).single.isGroupItem, isFalse);
    expect(find.text(_notice), findsOneWidget);

    // Shown once: later trip updates do not bring it back.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await repo.updateTrip((await repo.getTripById('a'))!);
    await tester.pumpAndSettle();
    expect(find.text(_notice), findsNothing);
  });

  testWidgets('a group deleted while the app is open is cleaned up too',
      (tester) async {
    await mayasGroupWithMyTrip();
    await pumpGroupApp(tester, repo: repo, home: const AppNavScaffold(), size: desktop);
    expect((await repo.getTripById('a'))!.isInGroup, isTrue);
    expect(find.byType(SnackBar), findsNothing);

    await repo.deleteOrDissolveTripGroup('g');
    await tester.pumpAndSettle();
    expect((await repo.getTripById('a'))!.isInGroup, isFalse);
    expect(find.text(_notice), findsOneWidget);
  });

  testWidgets('a Viewer writes nothing and sees no notice', (tester) async {
    await mayasGroupWithMyTrip(myRole: MemberRole.viewer);
    await repo.deleteOrDissolveTripGroup('g');
    await pumpGroupApp(tester, repo: repo, home: const AppNavScaffold(), size: desktop);
    expect((await repo.getTripById('a'))!.isInGroup, isTrue);
    expect(await repo.getGroupStays('g'), hasLength(1));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('the owner\'s app removes the group after the last cleanup',
      (tester) async {
    repo = UserScopedTripRepository();
    await repo.createTripGroup(group: buildGroup('g'));
    await repo.link('g', buildTrip('m', maya), 'Maya');
    await repo.deleteOrDissolveTripGroup('g');
    await pumpGroupApp(tester, repo: repo, home: const AppNavScaffold(), size: desktop);
    expect(await repo.getTripGroup('g'), isNotNull);

    await repo.cleanupDissolvedGroupForTrip(groupId: 'g', tripId: 'm');
    await tester.pumpAndSettle();
    expect(await repo.getTripGroup('g'), isNull);
    expect(find.byType(SnackBar), findsNothing);
  });
}
