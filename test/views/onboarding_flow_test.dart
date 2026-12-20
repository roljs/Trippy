import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/main.dart' show TrippyApp;
import 'package:trippy/mcp/firestore_rest_client.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_memory.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_platform.dart';
import 'package:trippy/state/onboarding_providers.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/welcome_tour_dialog.dart';
import 'package:trippy/views/onboarding/group_invite_landing_screen.dart';
import 'package:trippy/views/onboarding/mcp_setup_wizard.dart';
import 'package:trippy/views/settings/settings_screen.dart';
import '../helpers/group_trip_fixtures.dart';

class _FakeTokens implements McpTokenService {
  bool online = true;
  final names = <String>[];
  final used = StreamController<bool>.broadcast();

  @override
  Future<McpAccessToken> create({
    required String userId,
    required String? userEmail,
    required String name,
  }) async {
    if (!online) throw TimeoutException('offline');
    names.add(name);
    return const McpAccessToken(token: 'trippy_pat_abc', hash: 'hash');
  }

  @override
  Stream<bool> watchUsed(String hash) => used.stream;
}

/// Like a phone's storage, which takes a moment to answer.
class _SlowStorage extends AttachmentStorageMemory {
  @override
  Future<bool> hasFile(String key) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    return super.hasFile(key);
  }
}

void main() {
  late MockTripRepository repo;
  late _FakeTokens tokens;

  setUp(() async {
    AttachmentStorage.testOverride = AttachmentStorageMemory();
    tokens = _FakeTokens();
    repo = UserScopedTripRepository();
    await repo.createTripGroup(group: buildGroup('g', ownerId: maya));
    await repo.link('g', buildTrip('hers', maya), 'Maya');
  });

  Future<ProviderContainer> pump(
    WidgetTester tester,
    Widget app, {
    Size size = mobile,
    String userId = me,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      tripRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue(userId),
      mcpTokenServiceProvider.overrideWithValue(tokens),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: app));
    await tester.pumpAndSettle();
    return container;
  }

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> tap(WidgetTester tester, String value) async {
    await tester.ensureVisible(key(value));
    await tester.pumpAndSettle();
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  test('invite codes are read from links only', () {
    String? read(String url) => inviteCodeFromUri(Uri.parse(url));
    expect(read('https://trippy-prod-4524f.web.app/join/grp-ab12'), 'GRP-AB12');
    expect(read('/join/GRP-AB12/?utm=x'), 'GRP-AB12');
    expect(read(groupInviteLink('GRP-AB12')), 'GRP-AB12');
    for (final other in [
      '/',
      '/join',
      '/join/',
      '/join/a/b',
      '/trips/GRP-AB12',
      '/join/%3Cscript%3E',
    ]) {
      expect(read(other), isNull, reason: other);
    }
  });

  test('a new token is random and only its hash is kept', () {
    final a = McpAccessToken.generate();
    expect(a.token, matches(RegExp(r'^trippy_pat_[0-9a-f]{48}$')));
    expect(a.hash, FirestoreRestClient.hashPat(a.token));
    expect(McpAccessToken.generate().token, isNot(a.token));
  });

  test('token use is recorded at most every five minutes', () {
    final now = DateTime.utc(2027, 1, 1, 12);
    bool stale(Object at) => FirestoreRestClient.isLastUsedStale(at, now);
    expect(stale('2027-01-01T11:56:00.000Z'), isFalse);
    expect(stale('2027-01-01T11:55:00.000Z'), isTrue);
    expect(stale('not a date'), isTrue);
  });

  for (final size in [mobile, desktop]) {
    testWidgets('the invite page shows the trip before signing in at $size',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(
        tester,
        MaterialApp(home: GroupInviteLandingScreen(inviteCode: 'GRP-G')),
        size: size,
      );
      expect(find.text('Maya invited you to a group trip'), findsOneWidget);
      expect(find.text('Lisbon 2027'), findsOneWidget);
      expect(find.text('1 party so far'), findsOneWidget);
      expect(key('invite_install_app'), findsNothing);
      await tap(tester, 'invite_continue');
      expect(find.text('Sign in with Google'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the wizard notices the first use by itself at $size',
        (tester) async {
      await pump(
        tester,
        const MaterialApp(home: Scaffold(body: McpSetupWizard())),
        size: size,
      );
      await tap(tester, 'assistant_claude');
      await tap(tester, 'mcp_wizard_next');
      await tap(tester, 'mcp_wizard_create');
      expect(tokens.names.single, startsWith('Claude Setup ('));
      expect(
        find.text('${McpTokenService.serverUrl}/mcp?key=trippy_pat_abc'),
        findsOneWidget,
      );
      expect(find.textContaining('also connect Gmail'), findsOneWidget);
      await tester.tap(key('mcp_wizard_next'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(McpSetupWizard.testPrompt), findsOneWidget);
      expect(find.text('Connection Verified!'), findsNothing);

      tokens.used.add(false);
      await tester.pump();
      expect(find.text('Connection Verified!'), findsNothing);
      tokens.used.add(true);
      await tester.pumpAndSettle();
      expect(find.text('Connection Verified!'), findsOneWidget);
      expect(find.text(McpSetupWizard.gmailPrompt), findsOneWidget);
    });
  }

  testWidgets('offers the store only where the app can be installed',
      (tester) async {
    await pump(
      tester,
      MaterialApp(
        home: GroupInviteLandingScreen(
          inviteCode: 'GRP-G',
          mobileBrowser: TargetPlatform.android,
          storeUrl: 'https://store.example.com/app',
        ),
      ),
    );
    expect(key('invite_install_app'), findsOneWidget);
    expect(find.text('Continue in the browser'), findsOneWidget);
  });

  testWidgets('an outdated invite says so', (tester) async {
    await pump(
      tester,
      MaterialApp(home: GroupInviteLandingScreen(inviteCode: 'GRP-NONE')),
    );
    expect(find.text('This invite is no longer valid'), findsOneWidget);
  });

  testWidgets('a link leads to joining, the tour and the wizard',
      (tester) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/join/grp-g';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final container = await pump(tester, const TrippyApp(), size: desktop);
    expect(tester.takeException(), isNull);
    expect(find.text('Join Group Trip'), findsOneWidget);
    expect(find.text('Lisbon 2027'), findsWidgets);

    await tester.tap(key('join_group_submit_button'));
    await tester.pumpAndSettle();
    final group = (await repo.getTripGroup('g'))!;
    expect(group.memberUserIds, contains(me));
    expect(container.read(pendingGroupInviteCodeProvider), isNull);

    expect(key('welcome_tour_dialog'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      await tap(tester, 'welcome_tour_next_button');
    }
    expect(find.text('Trippy works best with your AI assistant'),
        findsOneWidget);
    expect(find.text('Add Gmail too'), findsOneWidget);
    await tap(tester, 'welcome_tour_connect_ai');
    expect(key('mcp_setup_wizard'), findsOneWidget);
    expect(container.read(welcomeTourCompletedProvider), isTrue);
  });

  testWidgets('the tour follows although nothing asked for it before',
      (tester) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/join/grp-g';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    AttachmentStorage.testOverride = _SlowStorage();
    await pump(tester, const TrippyApp(), size: desktop);
    await tester.tap(key('join_group_submit_button'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(key('welcome_tour_dialog'), findsOneWidget);
  });

  testWidgets('a new user without an invite is shown where to start',
      (tester) async {
    await pump(tester, const TrippyApp(), size: desktop, userId: leo);
    expect(find.text('Welcome to Trippy'), findsOneWidget);
    await tap(tester, 'no_trip_tour');
    expect(key('welcome_tour_dialog'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    await tap(tester, 'no_trip_start');
    expect(find.text('No trips yet'), findsOneWidget);
  });

  testWidgets('a link tapped in the running app opens the invite',
      (tester) async {
    await pump(tester, const TrippyApp(), size: desktop);
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMethodCodec().encodeMethodCall(const MethodCall(
        'pushRouteInformation',
        {'location': 'https://trippy-prod-4524f.web.app/join/GRP-G'},
      )),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Join Group Trip'), findsOneWidget);
  });

  testWidgets('a member who uses the link again goes to their trip',
      (tester) async {
    await repo.link('g', buildTrip('mine', me), 'Me');
    tester.platformDispatcher.defaultRouteNameTestValue = '/join/GRP-G';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final container = await pump(tester, const TrippyApp(), size: desktop);
    expect(find.text('You are already in "Lisbon 2027".'), findsOneWidget);
    expect(container.read(activeTripIdProvider), 'mine');
    expect(find.text('Join Group Trip'), findsNothing);
  });

  testWidgets('the wizard explains when there is no connection',
      (tester) async {
    tokens.online = false;
    await pump(
        tester, const MaterialApp(home: Scaffold(body: McpSetupWizard())));
    await tap(tester, 'assistant_editor');
    await tap(tester, 'mcp_wizard_next');
    await tap(tester, 'mcp_wizard_create');
    expect(find.textContaining('Check that you are online'), findsOneWidget);
    tokens.online = true;
    await tap(tester, 'mcp_wizard_create');
    expect(find.textContaining('"mcpServers"'), findsOneWidget);

    await tester.tap(key('mcp_wizard_next'));
    await tester.pump(const Duration(milliseconds: 300));
    tokens.used.addError(StateError('gone'));
    await tester.pumpAndSettle();
    expect(find.text('Check again'), findsOneWidget);
  });

  testWidgets('settings opens the wizard', (tester) async {
    await pump(tester, const MaterialApp(home: SettingsScreen()),
        size: desktop);
    await tester.scrollUntilVisible(key('settings_mcp_wizard'), 300,
        scrollable: find.byType(Scrollable).first);
    await tap(tester, 'settings_mcp_wizard');
    expect(key('mcp_setup_wizard'), findsOneWidget);
  });

  testWidgets('everybody can skip the assistant step', (tester) async {
    late WidgetRef ref;
    await pump(
      tester,
      MaterialApp(
        home: Consumer(builder: (context, r, _) {
          ref = r;
          return TextButton(
            onPressed: () => WelcomeTourDialog.show(context, r),
            child: const Text('tour'),
          );
        }),
      ),
    );
    await tester.tap(find.text('tour'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await tap(tester, 'welcome_tour_next_button');
    }
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(key('mcp_setup_wizard'), findsNothing);
    expect(ref.read(welcomeTourCompletedProvider), isTrue);
  });
}
