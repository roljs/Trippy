import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/utils/code_generator.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/trip_invite_publisher.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/dashboard/group_trip_dialogs.dart';
import 'package:trippy/views/dashboard/trip_dashboard_screen.dart';
import '../helpers/group_trip_fixtures.dart';

class _Repo extends UserScopedTripRepository {
  bool online = true;
  final published = <String>[];

  @override
  Future<bool> joinTripWithCode(String code, String userId) {
    if (!online) throw StateError('offline');
    return super.joinTripWithCode(code, userId);
  }

  @override
  Future<void> publishTripInvite(Trip trip) async =>
      published.add('${trip.inviteCode}/${trip.defaultInviteRole.name}');
}

void main() {
  late _Repo repo;
  setUp(() => repo = _Repo());

  ProviderContainer containerFor(String userId) {
    final container = ProviderContainer(overrides: [
      tripRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue(userId),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  Future<void> pump(WidgetTester tester, Widget home, String userId) async {
    tester.view.physicalSize = mobile;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: containerFor(userId),
      child: MaterialApp(home: home),
    ));
    await tester.pumpAndSettle();
  }

  test('codes are long enough not to be guessed', () {
    expect(CodeGenerator.generateInviteCode(),
        matches(RegExp(r'^TRIP-[A-Z2-9]{8}$')));
  });

  test('publishes the invites of own trips once, and again after a change',
      () async {
    await repo.createTrip(buildTrip('mine', leo));
    await repo.createTrip(buildTrip('hers', maya, others: {
      leo: MemberRole.editor,
    }));
    final container = containerFor(leo);
    container.listen(tripInvitePublisherProvider, (_, _) {});
    await pumpEventQueue();
    expect(repo.published, ['T-mine/editor']);
    final trip = (await repo.getTripById('mine'))!;
    await repo.updateTrip(trip.copyWith(title: 'Other title'));
    await pumpEventQueue();
    expect(repo.published, hasLength(1));
    await repo.updateTrip(trip.copyWith(defaultInviteRole: MemberRole.viewer));
    await pumpEventQueue();
    expect(repo.published.last, 'T-mine/viewer');
  });

  testWidgets('joining says what went wrong, and works afterwards',
      (tester) async {
    await repo.createTrip(buildTrip('hers', maya));
    await pump(tester, const TripDashboardScreen(), leo);
    await tester.tap(find.text('Join Trip'));
    await tester.pumpAndSettle();
    final join = find.widgetWithText(ElevatedButton, 'Join Trip');

    await tester.enterText(find.byType(TextField), 'NOPE-1');
    await tester.tap(join);
    await tester.pumpAndSettle();
    expect(find.textContaining('This code does not work'), findsOneWidget);

    repo.online = false;
    await tester.tap(join);
    await tester.pumpAndSettle();
    expect(find.textContaining('Check your connection'), findsOneWidget);

    repo.online = true;
    await tester.enterText(find.byType(TextField), 'T-hers');
    await tester.tap(join);
    await tester.pumpAndSettle();
    expect((await repo.getTripById('hers'))!.members.keys, contains(leo));
  });

  testWidgets('the owner of a group replaces its code', (tester) async {
    final group = await repo.createTripGroup(group: buildGroup('g'));
    await pump(
        tester, Scaffold(body: GroupInviteCodeRow(group: group)), me);
    await tester.tap(find.byTooltip('Replace invite code'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm_replace_code')));
    await tester.pumpAndSettle();
    expect(await repo.getGroupInviteByCode(group.inviteCode), isNull);
    final code = (await repo.getTripGroup('g'))!.inviteCode;
    expect(code, startsWith('GRP-'));
    expect(await repo.getGroupInviteByCode(code), isNotNull);
  });

  testWidgets('other members cannot replace a group code', (tester) async {
    final group = await repo.createTripGroup(group: buildGroup('g'));
    await pump(
        tester, Scaffold(body: GroupInviteCodeRow(group: group)), leo);
    expect(find.byTooltip('Replace invite code'), findsNothing);
  });
}
