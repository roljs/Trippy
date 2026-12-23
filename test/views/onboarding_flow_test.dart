import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/main.dart' show TrippyApp;
import 'package:trippy/mcp/firestore_rest_client.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_memory.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_platform.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/assistant_flow_providers.dart';
import 'package:trippy/state/onboarding_providers.dart';
import 'package:trippy/views/auth/sign_in_screen.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/services/app_update/app_updater.dart';
import 'package:trippy/views/common/user_account_button.dart';
import 'package:trippy/views/onboarding/group_invite_landing_screen.dart';
import 'package:trippy/views/onboarding/assistant_flow.dart';
import 'package:trippy/views/onboarding/assistants.dart';
import 'package:trippy/views/settings/assistants_screen.dart';
import 'package:trippy/views/ui/ui.dart';
import 'package:trippy/views/settings/settings_screen.dart';

import '../helpers/account.dart';
import '../helpers/group_trip_fixtures.dart';

class _FakeTokens implements McpTokenService {
  bool online = true;
  final names = <String>[];
  final ended = <String>[];
  final assistants = StreamController<List<ConnectedAssistant>>.broadcast();

  @override
  Future<McpAccessToken> create({
    required String userId,
    required String name,
    Duration validFor = const Duration(days: 90),
  }) async {
    if (!online) throw TimeoutException('offline');
    names.add('$name for ${validFor.inDays} days');
    return const McpAccessToken(token: 'trippy_pat_abc', hash: 'hash');
  }

  @override
  Stream<List<ConnectedAssistant>> watchAssistants(String userId) =>
      assistants.stream;

  @override
  Stream<List<ConnectedAssistant>> watchKeys(String userId) => Stream.value([
    const ConnectedAssistant(
      id: 'live',
      name: 'My laptop tool',
      keyPrefix: 'trippy_pat_1',
    ),
    const ConnectedAssistant(
      id: 'off',
      name: 'Old script',
      keyPrefix: 'x',
      isEnabled: false,
    ),
    ConnectedAssistant(
      id: 'late',
      name: 'Last year',
      keyPrefix: 'y',
      endsAt: DateTime(2020),
    ),
  ]);

  @override
  Future<void> disconnect(ConnectedAssistant assistant) async =>
      ended.add(assistant.id);
}

/// Opens nothing, and remembers what it would have opened
class _FakeApps extends AssistantApps {
  final opened = <String>[];
  final inBrowserOnly = <String>[];

  /// Whether it can tell which apps are on the phone
  bool look = false;

  @override
  bool get canLook => look;

  @override
  Future<Set<String>> installed(List<AssistantInfo> assistants) async => const {
    'com.anthropic.claude',
  };

  @override
  Future<bool> open(AssistantInfo assistant) async {
    opened.add(assistant.id);
    return true;
  }

  @override
  Future<bool> openPage(Uri page, {bool inBrowser = false}) async {
    opened.add('$page');
    if (inBrowser) inBrowserOnly.add('$page');
    return true;
  }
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
  late _FakeApps apps;
  final assistants = AssistantInfo.parse(
    File('assets/assistants.json').readAsStringSync(),
  );

  setUp(() async {
    AttachmentStorage.testOverride = AttachmentStorageMemory();
    tokens = _FakeTokens();
    apps = _FakeApps();
    repo = UserScopedTripRepository();
    await repo.createTripGroup(group: buildGroup('g', ownerId: maya));
    await repo.link('g', buildTrip('hers', maya), 'Maya');
  });

  Future<ProviderContainer> pump(
    WidgetTester tester,
    Widget app, {
    Size size = mobile,
    String userId = me,
    bool signedIn = true,
    bool settle = true,
    List<dynamic> overrides = const [],
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        tripRepositoryProvider.overrideWithValue(repo),
        currentUserIdProvider.overrideWithValue(userId),
        mcpTokenServiceProvider.overrideWithValue(tokens),
        assistantsProvider.overrideWith((ref) => assistants),
        assistantAppsProvider.overrideWithValue(apps),
        canConnectAssistantProvider.overrideWithValue(signedIn),
        connectedAssistantsProvider.overrideWith(
          (ref) => tokens.watchAssistants(userId),
        ),
        accessKeysProvider.overrideWith((ref) => tokens.watchKeys(userId)),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: app),
    );
    if (settle) await tester.pumpAndSettle();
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
    testWidgets('the invite page shows the trip before signing in at $size', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(
        tester,
        MaterialApp(
            home: GroupInviteLandingScreen(inviteCode: 'GRP-G', inBrowser: true)),
        size: size,
      );
      expect(find.text('Join Lisbon 2027'), findsOneWidget);
      expect(find.textContaining('Maya invites you'), findsOneWidget);
      expect(find.text('1 party so far'), findsOneWidget);
      expect(key('invite_install_app'), findsNothing);
      await tap(tester, 'invite_continue');
      expect(find.text('Sign in to join'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      // Invitations need an account
      expect(key('sign_in_guest'), findsNothing);
      semantics.dispose();
    });

    testWidgets('a key is shown once and never put in an address at $size', (
      tester,
    ) async {
      await pump(
        tester,
        const MaterialApp(home: AccessKeysScreen()),
        size: size,
      );
      await tap(tester, 'new_access_key');
      await tester.enterText(key('access_key_name'), 'Laptop');
      await tap(tester, 'create_access_key');
      expect(tokens.names.single, 'Laptop for 90 days');
      expect(key('copy_access_key'), findsOneWidget);
      expect(find.textContaining('key='), findsNothing);
    });
  }

  testWidgets('offers the store only where the app can be installed', (
    tester,
  ) async {
    await pump(
      tester,
      MaterialApp(
        home: GroupInviteLandingScreen(
          inviteCode: 'GRP-G',
          mobileBrowser: TargetPlatform.android,
          inBrowser: true,
          storeUrl: 'https://store.example.com/app?id=x',
        ),
      ),
    );
    expect(find.text('Get Trippy on Google Play'), findsOneWidget);
    expect(key('invite_comes_along'), findsOneWidget);
    expect(key('invite_continue'), findsOneWidget);
    expect(key('invite_open_app'), findsOneWidget);
  });

  test('the store link carries the invite to the app', () {
    expect(
      storeUrlWithInvite('https://store.example.com/app?id=x', 'grp-g1'),
      'https://store.example.com/app?id=x&referrer=invite%3DGRP-G1',
    );
    final open = openInAppUrl('https://store.example.com/app?id=x', 'GRP-G1');
    expect(open, startsWith('intent://trippy-prod-4524f.web.app/join/GRP-G1#'));
    expect(open, contains('package=com.roljs.trippy'));
    expect(open, contains(Uri.encodeComponent('referrer=invite%3DGRP-G1')));
  });

  test('an invite is found in a code, a link or the whole message', () {
    expect(inviteCodeIn(' grp-7k9x '), 'GRP-7K9X');
    expect(inviteCodeIn('https://trippy-prod-4524f.web.app/join/GRP-7K9X'),
        'GRP-7K9X');
    expect(
        inviteCodeIn('Sam invites you to plan "Lisbon" together in Trippy: '
            'https://trippy-prod-4524f.web.app/join/GRP-7K9X\n\nOr open '
            'Trippy, choose Join with a code, and enter GRP-7K9X.'),
        'GRP-7K9X');
    expect(inviteCodeIn('Or enter TRIP-AB12CD34.'), 'TRIP-AB12CD34');
    expect(inviteCodeIn('hello there'), isNull);
    expect(inviteCodeIn(''), isNull);
  });

  testWidgets('in the app, an invite asks for Google and can wait', (
    tester,
  ) async {
    final container = await pump(
      tester,
      MaterialApp(home: GroupInviteLandingScreen(inviteCode: 'GRP-G')),
      overrides: [
        pendingGroupInviteCodeProvider.overrideWith(_Invited.new),
      ],
    );
    expect(find.text('Join Lisbon 2027'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(key('sign_in_guest'), findsNothing);
    expect(key('invite_install_app'), findsNothing);
    await tap(tester, 'sign_in_not_now');
    expect(container.read(pendingGroupInviteCodeProvider), isNull);
  });

  testWidgets('a trip code asks to sign in without showing the trip', (
    tester,
  ) async {
    await pump(
      tester,
      MaterialApp(home: GroupInviteLandingScreen(inviteCode: 'TRIP-AB12CD34')),
    );
    expect(find.text('Join a shared trip'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('This invite no longer works'), findsNothing);
  });

  testWidgets('an invite typed on the sign-in page opens it', (tester) async {
    final container = await pump(
      tester,
      const MaterialApp(home: SignInScreen()),
    );
    await tap(tester, 'sign_in_have_invite');
    await tester.enterText(key('enter_invite_field'),
        'Join us: https://trippy-prod-4524f.web.app/join/grp-g');
    await tap(tester, 'enter_invite_find');
    expect(container.read(pendingGroupInviteCodeProvider), 'GRP-G');
  });

  testWidgets('an outdated invite says so', (tester) async {
    await pump(
      tester,
      MaterialApp(home: GroupInviteLandingScreen(inviteCode: 'GRP-NONE')),
    );
    expect(find.text('This invite no longer works'), findsOneWidget);
  });

  testWidgets('a link leads to joining, the start and the assistant', (
    tester,
  ) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/join/grp-g';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final container = await pump(tester, const TrippyApp(), size: desktop);
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Lisbon 2027'), findsWidgets);
    // The link goes straight to choosing a trip
    expect(find.text('Which of your trips will you share?'), findsOneWidget);

    await tester.tap(key('join_group_submit_button'));
    await tester.pumpAndSettle();
    final group = (await repo.getTripGroup('g'))!;
    expect(group.memberUserIds, contains(me));
    expect(container.read(pendingGroupInviteCodeProvider), isNull);

    expect(
      find.text('Trippy works best with your AI assistant'),
      findsOneWidget,
    );
    await tap(tester, 'start_with_assistant');
    expect(key('assistant_flow'), findsOneWidget);
    expect(container.read(welcomeTourCompletedProvider), isTrue);
  });

  testWidgets('the start follows although nothing asked for it before', (
    tester,
  ) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/join/grp-g';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    AttachmentStorage.testOverride = _SlowStorage();
    await pump(tester, const TrippyApp(), size: desktop);
    await tester.tap(key('join_group_submit_button'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(key('start_screen'), findsOneWidget);
  });

  testWidgets('a new user without an invite is shown where to start', (
    tester,
  ) async {
    await pump(tester, const TrippyApp(), size: desktop, userId: leo);
    expect(key('start_screen'), findsOneWidget);
    await tap(tester, 'start_skip');
    expect(find.text('Where to first?'), findsOneWidget);
    expect(key('no_trip_assistant'), findsOneWidget);
    expect(key('no_trip_tour'), findsOneWidget);
    await tap(tester, 'no_trip_start');
    expect(find.text('New trip'), findsWidgets);
    expect(find.byTooltip('Close'), findsOneWidget);
  });

  testWidgets('somebody with trips is not interrupted', (tester) async {
    await repo.createTrip(buildTrip('mine', me));
    await pump(tester, const TrippyApp(), size: desktop);
    expect(key('start_screen'), findsNothing);
  });

  testWidgets('a link tapped in the running app opens the invite', (
    tester,
  ) async {
    await pump(tester, const TrippyApp(), size: desktop);
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMethodCodec().encodeMethodCall(
        const MethodCall('pushRouteInformation', {
          'location': 'https://trippy-prod-4524f.web.app/join/GRP-G',
        }),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(key('join_group_submit_button'), findsOneWidget);
  });

  testWidgets('a member who uses the link again goes to their trip', (
    tester,
  ) async {
    await repo.link('g', buildTrip('mine', me), 'Me');
    tester.platformDispatcher.defaultRouteNameTestValue = '/join/GRP-G';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final container = await pump(tester, const TrippyApp(), size: desktop);
    expect(find.text('You are already in "Lisbon 2027".'), findsOneWidget);
    expect(container.read(activeTripIdProvider), 'mine');
    expect(key('join_group_submit_button'), findsNothing);
  });

  testWidgets('a key needs a connection', (tester) async {
    tokens.online = false;
    await pump(tester, const MaterialApp(home: AccessKeysScreen()));
    await tap(tester, 'new_access_key');
    await tap(tester, 'create_access_key');
    expect(key('copy_access_key'), findsNothing);
    expect(find.textContaining('Check that you are online'), findsOneWidget);
    tokens.online = true;
    await tap(tester, 'create_access_key');
    expect(key('copy_access_key'), findsOneWidget);
  });

  testWidgets('keys that ended are shown as ended', (tester) async {
    await pump(tester, const MaterialApp(home: AccessKeysScreen()));
    expect(find.text('Ended. It no longer works.'), findsNWidgets(2));
    await tester.tap(
      find.descendant(of: key('access_key_off'), matching: find.text('Remove')),
    );
    await tester.pumpAndSettle();
    expect(tokens.ended, ['off']);
    // One that works is only ended after asking
    await tester.tap(
      find.descendant(of: key('access_key_live'), matching: find.text('End')),
    );
    await tester.pumpAndSettle();
    expect(tokens.ended, ['off']);
    await tester.tap(find.text('End key'));
    await tester.pumpAndSettle();
    expect(tokens.ended, ['off', 'live']);
  });

  testWidgets('the account menu leads to the list of assistants', (
    tester,
  ) async {
    await pump(
      tester,
      const MaterialApp(home: Scaffold(body: UserAccountButton())),
      overrides: [authServiceProvider.overrideWithValue(SignedInForTests())],
    );
    tokens.assistants.add(const []);
    await tester.tap(find.byType(UserAccountButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My AI assistants'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    tokens.assistants.add(const []);
    await tester.pumpAndSettle();
    expect(key('assistants_screen'), findsOneWidget);
    expect(key('assistant_flow'), findsNothing);
  });

  testWidgets('a newer version puts a dot on the account, until it is newest', (
    tester,
  ) async {
    final updater = _WaitingUpdater();
    await pump(
      tester,
      const MaterialApp(
        home: Scaffold(body: Center(child: UserAccountButton())),
      ),
      overrides: [
        authServiceProvider.overrideWithValue(SignedInForTests()),
        appUpdaterProvider.overrideWithValue(updater),
      ],
    );
    expect(updater.looked, 1);
    expect(key('account_update_dot'), findsOneWidget);
    await tester.tap(find.byType(UserAccountButton));
    await tester.pumpAndSettle();
    expect(find.text('Update Trippy'), findsOneWidget);
    expect(find.text('A newer version is ready'), findsOneWidget);
    expect(key('menu_dot'), findsOneWidget);
    // Updated elsewhere, say by the store: looking finds the newest
    updater.newer = false;
    await tester.tap(key('check_for_updates'));
    await tester.pumpAndSettle();
    expect(key('account_update_dot'), findsNothing);

    // Coming back soon does not look again; after a while it does
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(updater.looked, 1);
  });

  testWidgets('the account menu looks for updates', (tester) async {
    await pump(
      tester,
      const MaterialApp(
        home: Scaffold(body: Center(child: UserAccountButton())),
      ),
      overrides: [
        authServiceProvider.overrideWithValue(SignedInForTests()),
        appUpdaterProvider.overrideWithValue(_NewestUpdater()),
      ],
    );
    await tester.tap(find.byType(UserAccountButton));
    await tester.pumpAndSettle();
    await tester.tap(key('check_for_updates'));
    await tester.pumpAndSettle();
    expect(find.text('You have the newest version of Trippy'), findsOneWidget);
  });

  testWidgets('a shared connection names the apps that use it', (tester) async {
    await pump(
      tester,
      const MaterialApp(home: AssistantsScreen()),
      settle: false,
    );
    await tester.pump();
    tokens.assistants.add(const [
      ConnectedAssistant(id: 'c1', name: 'Claude'),
      ConnectedAssistant(id: 'c2', name: 'Grok'),
    ]);
    await tester.pumpAndSettle();
    expect(find.textContaining('Claude Duet can use it too'), findsOneWidget);
  });

  testWidgets('the list offers what was left, which can be ended', (
    tester,
  ) async {
    final container = await pump(
      tester,
      const MaterialApp(home: AssistantsScreen()),
      settle: false,
    );
    await tester.pump();
    tokens.assistants.add(const []);
    await container
        .read(assistantProgressProvider.notifier)
        .go(AssistantStage.trip, assistant: 'muse');
    await tester.pumpAndSettle();
    expect(key('assistant_resume'), findsOneWidget);
    await tap(tester, 'connect_assistant');
    expect(find.text('Which assistant do you use?'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, 'assistant_resume_close');
    expect(container.read(assistantProgressProvider), isNull);
    expect(key('assistant_resume'), findsNothing);
  });

  testWidgets('settings opens the flow', (tester) async {
    await pump(
      tester,
      const MaterialApp(home: SettingsScreen()),
      size: desktop,
    );
    tokens.assistants.add(const []);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      key('settings_mcp_wizard'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(tester, 'settings_mcp_wizard');
    expect(key('assistant_flow'), findsOneWidget);
  });

  group('Planning with an assistant', () {
    late List<String> copied;

    setUp(() => copied = []);

    /// Waiting spins, so nothing ever settles here.
    Future<void> step(WidgetTester tester, [String? tapped]) async {
      if (tapped != null) {
        await tester.ensureVisible(key(tapped));
        await tester.pump();
        await tester.tap(key(tapped));
      }
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<ProviderContainer> open(WidgetTester tester) async {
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
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await repo.createTrip(buildTrip('mine', me));
      final container = await pump(
        tester,
        MaterialApp(
          home: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  key: const ValueKey('open'),
                  onPressed: () => AssistantFlow.open(context),
                  child: const Text('open'),
                ),
                TextButton(
                  key: const ValueKey('open_fresh'),
                  onPressed: () => AssistantFlow.open(context, fresh: true),
                  child: const Text('open fresh'),
                ),
              ],
            ),
          ),
        ),
      );
      await step(tester, 'open');
      tokens.assistants.add(const []);
      await step(tester);
      return container;
    }

    testWidgets('what is waited for is noticed, up to the change', (
      tester,
    ) async {
      final container = await open(tester);
      await step(tester, 'assistant_muse');
      expect(find.text('Ask Muse to connect itself'), findsOneWidget);
      await step(tester, 'assistant_copy');
      final muse = assistants.firstWhere((one) => one.id == 'muse');
      expect(copied.single, connectMessage(muse));
      expect(copied.single, contains(muse.clientId));
      expect(copied.single, isNot(contains('trippy_pat')));
      expect(find.text('Copied. Now switch to Muse'), findsOneWidget);
      // What to do when Muse asks for a Client ID
      expect(key('assistant_then'), findsOneWidget);
      await step(tester, 'assistant_copy_client_id');
      expect(copied.last, muse.clientId);

      tokens.assistants.add(const [ConnectedAssistant(id: 'c1', name: 'Muse')]);
      await step(tester);
      expect(find.text('Muse is connected'), findsOneWidget);

      await step(tester, 'assistant_test_trip');
      await step(tester, 'assistant_copy_trip');
      expect(copied.last, contains('Barcelona test'));
      await repo.createTrip(buildTrip('test', me, title: 'Barcelona test'));
      final first = Activity(
        id: 'w1',
        tripId: 'test',
        title: 'Market',
        date: DateTime(2027, 5, 2),
        startTime: '09:00',
      );
      await repo.addActivity(first);
      await step(tester);
      expect(find.text('Barcelona test'), findsWidgets);
      expect(find.text('Market'), findsOneWidget);

      await step(tester, 'assistant_open_trip');
      expect(container.read(activeTripIdProvider), 'test');
      expect(
        container.read(assistantProgressProvider)!.stage,
        AssistantStage.planned,
      );

      container.listen(assistantChangesProvider, (_, _) {});
      await step(tester, 'open');
      await step(tester, 'assistant_copy_change');
      expect(copied.last, contains('make the second day slower'));
      await repo.updateActivity(first.copyWith(startTime: '10:00'));
      await step(tester);
      // Several changes may arrive one after the other
      await tester.pump(const Duration(seconds: 3));
      await step(tester);
      expect(
        container.read(assistantProgressProvider)!.stage,
        AssistantStage.changed,
      );
      expect('${container.read(assistantChangesProvider)}', '1 moved');
    });

    testWidgets('it goes on where it was left', (tester) async {
      await open(tester);
      await step(tester, 'assistant_claude');
      expect(find.text('Connect Claude'), findsOneWidget);
      await step(tester, 'assistant_flow_later');
      expect(key('assistant_flow'), findsNothing);
      await step(tester, 'open');
      expect(find.text('Connect Claude'), findsOneWidget);
    });

    Future<void> askForTrip(WidgetTester tester) async {
      await step(tester, 'assistant_muse');
      await step(tester, 'assistant_copy');
      tokens.assistants.add(const [ConnectedAssistant(id: 'c1', name: 'Muse')]);
      await step(tester);
      await step(tester, 'assistant_test_trip');
    }

    testWidgets('each test trip gets a name of its own', (tester) async {
      await repo.createTrip(buildTrip('old', me, title: 'Barcelona test'));
      final container = await open(tester);
      await askForTrip(tester);
      await step(tester, 'assistant_copy_trip');
      expect(copied.last, contains('“Barcelona test 2”'));
      expect(copied.last, contains('Create a new trip'));
      expect(container.read(testTripsAskedProvider), 2);
      // The next one is never the same, even when that trip is deleted
      await repo.deleteTrip('old');
      expect(
        TestTrip.city.nameFor(container.read(testTripsAskedProvider), []),
        'Barcelona test 3',
      );
    });

    testWidgets('a test trip that is there already counts when it changes', (
      tester,
    ) async {
      await repo.createTrip(buildTrip('old', me, title: 'Barcelona test'));
      await open(tester);
      await askForTrip(tester);
      await step(tester, 'assistant_copy_trip');
      final old = (await repo.getTripById('old'))!;
      await repo.updateTrip(
        old.copyWith(
          lastModifiedAt: DateTime.now().add(const Duration(seconds: 1)),
          lastModifiedSource: 'mcp',
        ),
      );
      await step(tester);
      expect(find.text('Copied. Now switch to Muse'), findsNothing);
    });

    testWidgets('assistants are grouped, with one entry per connection', (
      tester,
    ) async {
      apps.look = true;
      await open(tester);
      // Tall enough for the whole list
      tester.view.physicalSize = const Size(400, 1600);
      await step(tester);
      // On this phone stands out next to the name, apart from other notes
      final claude = key('assistant_claude');
      expect(
        find.descendant(
          of: claude,
          matching: find.widgetWithText(StatusBadge, 'On this phone'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: claude,
          matching: find.text('Shares its connection with Claude Duet'),
        ),
        findsOneWidget,
      );
      // Apps that are missing can be installed; Grok Bot has no phone app
      expect(
        find.descendant(
          of: key('assistant_grok'),
          matching: key('badge_not_on_phone'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: key('assistant_grokbot'),
          matching: find.byType(StatusBadge),
        ),
        findsNothing,
      );
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      for (final title in ['Chat apps', 'Personal agents', 'Others']) {
        expect(find.text(title), findsOneWidget);
      }
      // Personal agents stand out at the top
      expect(top('Personal agents'), lessThan(top('Chat apps')));
      expect(find.text(AssistantKind.agent.note!), findsOneWidget);
      for (final (name, group) in [
        ('Claude', 'Chat apps'),
        ('ChatGPT', 'Chat apps'),
        ('Grok', 'Chat apps'),
        ('Gemini', 'Chat apps'),
        ('Grok Bot', 'Personal agents'),
        ('Claude Duet', 'Personal agents'),
        ('ChatGPT Dots', 'Personal agents'),
        ('Muse', 'Personal agents'),
      ]) {
        expect(top(name), greaterThan(top(group)), reason: name);
      }
      expect(top('Muse'), lessThan(top('Chat apps')));
      expect(top('Gemini'), lessThan(top('Others')));
      // Claude Duet has its own entry, among the personal agents
      expect(key('assistant_duet'), findsOneWidget);
      // What is on the phone comes first in its group
      expect(top('Claude'), lessThan(top('ChatGPT')));

      tokens.assistants.add(const [
        ConnectedAssistant(id: 'c1', name: 'Claude'),
      ]);
      await step(tester);
      // One connection counts for both
      Finder badge(String id, String which) =>
          find.descendant(of: key('assistant_$id'), matching: key(which));
      expect(badge('claude', 'badge_connected'), findsOneWidget);
      expect(badge('claude', 'badge_on_phone'), findsNothing);
      expect(find.text('Also Claude Duet'), findsOneWidget);
      expect(badge('duet', 'badge_connected'), findsOneWidget);
      // Connected, but its app is not here: a note, not the yellow badge
      expect(find.text('Through Claude · Not on this phone'), findsOneWidget);
      expect(badge('duet', 'badge_not_on_phone'), findsNothing);
      // Grok Bot needs its own, and it signs in as Cursor
      tokens.assistants.add(const [
        ConnectedAssistant(id: 'c1', name: 'Claude'),
        ConnectedAssistant(id: 'c2', name: 'Grok'),
      ]);
      await step(tester);
      expect(badge('grokbot', 'badge_connected'), findsNothing);
      tokens.assistants.add(const [
        ConnectedAssistant(id: 'c1', name: 'Claude'),
        ConnectedAssistant(id: 'c3', name: 'Cursor', website: 'www.cursor.com'),
      ]);
      await step(tester);
      expect(badge('grokbot', 'badge_connected'), findsOneWidget);
      expect(find.text('Signs in as Cursor'), findsOneWidget);
    });

    testWidgets('an app that is not on the phone can be installed first', (
      tester,
    ) async {
      apps.look = true;
      await open(tester);
      await step(tester, 'assistant_chatgpt');
      expect(find.text('Get ChatGPT'), findsOneWidget);
      await step(tester, 'assistant_get_app');
      expect(apps.opened.last, contains('id=com.openai.chatgpt'));
      await step(tester, 'assistant_without_app');
      expect(find.text('Connect ChatGPT'), findsOneWidget);
    });

    for (final id in ['chatgpt', 'dots']) {
      testWidgets('$id opens the page to add Trippy, in the browser', (
        tester,
      ) async {
        await open(tester);
        await step(tester, 'assistant_$id');
        expect(find.text('Copy link and open ChatGPT in browser'), findsOneWidget);
        expect(
          find.textContaining('Add Trippy in your browser', findRichText: true),
          findsOneWidget,
        );
        await step(tester, 'assistant_open_settings');
        const page = 'https://chatgpt.com/plugins?no_universal_links=1';
        expect(apps.opened.last, page);
        expect(apps.inBrowserOnly, [page]);
      });
    }

    testWidgets('connecting ChatGPT connects its Dots', (tester) async {
      await open(tester);
      expect(find.text('Shares its connection with ChatGPT'), findsOneWidget);
      expect(
        find.text('Shares its connection with ChatGPT Dots'),
        findsOneWidget,
      );
      tokens.assistants.add(const [
        ConnectedAssistant(id: 'c1', name: 'ChatGPT'),
      ]);
      await step(tester);
      expect(
        find.descendant(
          of: key('assistant_dots'),
          matching: key('badge_connected'),
        ),
        findsOneWidget,
      );
      expect(find.text('Through ChatGPT'), findsOneWidget);
      expect(find.text('Also ChatGPT Dots'), findsOneWidget);
    });

    testWidgets('a new connection starts with the choice', (tester) async {
      await open(tester);
      await step(tester, 'assistant_claude');
      await step(tester, 'assistant_flow_later');
      await step(tester, 'open_fresh');
      expect(find.text('Which assistant do you use?'), findsOneWidget);
      // Leaving again keeps what was left
      await step(tester, 'assistant_flow_later');
      await step(tester, 'open');
      expect(find.text('Connect Claude'), findsOneWidget);
    });

    testWidgets('an assistant that stopped answering can connect again', (
      tester,
    ) async {
      await open(tester);
      await step(tester, 'assistant_muse');
      await step(tester, 'assistant_copy');
      tokens.assistants.add(const [ConnectedAssistant(id: 'c1', name: 'Muse')]);
      await step(tester);
      await step(tester, 'assistant_test_trip');
      await step(tester, 'assistant_copy_trip');
      expect(key('assistant_reconnect'), findsNothing);
      await tester.pump(const Duration(minutes: 2));
      await step(tester);
      await step(tester, 'assistant_reconnect');
      expect(find.text('Ask Muse to connect itself'), findsOneWidget);
    });

    testWidgets('help is offered when nothing arrives', (tester) async {
      await open(tester);
      await step(tester, 'assistant_muse');
      await step(tester, 'assistant_copy');
      expect(find.text('Try another assistant'), findsNothing);
      await tester.pump(const Duration(minutes: 2));
      await step(tester);
      expect(find.text('Try another assistant'), findsOneWidget);
    });

    testWidgets('a guest signs in first', (tester) async {
      await pump(
        tester,
        const MaterialApp(home: AssistantFlow()),
        signedIn: false,
      );
      expect(key('assistant_flow_sign_in'), findsOneWidget);
      expect(key('assistant_claude'), findsNothing);
    });

    testWidgets('on phones, a guest can sign in with Apple', (tester) async {
      await pump(
        tester,
        const MaterialApp(home: AssistantFlow()),
        signedIn: false,
      );
      expect(key('assistant_flow_sign_in'), findsOneWidget);
      expect(key('sign_in_apple'), findsOneWidget);
    }, variant: const TargetPlatformVariant(
        {TargetPlatform.iOS, TargetPlatform.android}));
  });

  test('assistants are suggested where they are offered', () {
    List<String> ids(String? country) => [
      for (final one in suggestedAssistants(assistants, country)) one.id,
    ];
    for (final country in ['US', 'DE', null]) {
      expect(ids(country), isNotEmpty, reason: country);
      expect(ids(country).length, lessThanOrEqualTo(2));
      // One of them can be used without paying
      expect(
        suggestedAssistants(assistants, country).any((a) => a.isFree),
        isTrue,
        reason: country,
      );
    }
  });

  test('Trippy does not speak for the plans of providers', () {
    final text = File('assets/assistants.json').readAsStringSync();
    for (final word in [
      RegExp('plans? only', caseSensitive: false),
      RegExp(r'\bpaid\b', caseSensitive: false),
      RegExp(r'\bpay\b', caseSensitive: false),
      RegExp(r'free (plan|to start)', caseSensitive: false),
      RegExp('Business|Enterprise|Edu\b'),
      RegExp(r'\b(Pro|Max|Plus|Team) plan', caseSensitive: false),
    ]) {
      expect(word.hasMatch(text), isFalse, reason: word.pattern);
    }
  });

  test('an app that connects through another needs that one', () {
    expect(
      () => AssistantInfo.parse(
        '{"assistants":[{"id":"x","name":"X",'
        '"way":"link","listedAs":"nobody"}]}',
      ),
      throwsFormatException,
    );
    final duet = assistants.firstWhere((one) => one.id == 'duet');
    expect(duet.listedAs, 'claude');
    // Still suggested to those who have no assistant yet
    expect(
      suggestedAssistants(assistants, 'US').map((one) => one.id),
      contains('duet'),
    );
  });

  test('steps from the website cannot open anything but web pages', () {
    expect(
      () => AssistantInfo.parse(
        '{"assistants":[{"id":"x","name":"X",'
        '"way":"link","open":"javascript:alert(1)"}]}',
      ),
      throwsFormatException,
    );
    expect(
      () => AssistantInfo.parse('{"assistants":[]}'),
      throwsFormatException,
    );
  });

  test('changes are counted in words people use', () {
    Activity at(String id, String title, String time, [int day = 1]) =>
        Activity(
          id: id,
          tripId: 't',
          title: title,
          date: DateTime(2027, 5, day),
          startTime: time,
        );
    final before = PlanChanges.describe([
      at('a', 'Museum', '09:00'),
      at('b', 'Park', '11:00', 2),
      at('c', 'Lunch', '13:00'),
    ]);
    final changes = PlanChanges.between(before, [
      at('a', 'Museum', '10:00'),
      at('b', 'Aquarium', '11:00', 2),
      at('d', 'Picnic', '13:00', 3),
      at('e', 'Bar', '21:00', 3),
    ]);
    expect('$changes', '1 moved, 2 replaced, 1 added');
    expect(changes.ids, {'a', 'b', 'd', 'e'});
    expect(changes.firstDay, DateTime(2027, 5, 1));
    expect(
      PlanChanges.between(before, [
        at('a', 'Museum', '09:00'),
        at('b', 'Park', '11:00', 2),
        at('c', 'Lunch', '13:00'),
      ]).isEmpty,
      isTrue,
    );
  });
}

class _WaitingUpdater extends AppUpdater {
  bool newer = true;
  int looked = 0;

  @override
  Future<bool> hasNewer() async {
    looked++;
    return newer;
  }

  @override
  Future<UpdateOutcome> update() async =>
      newer ? UpdateOutcome.updating : UpdateOutcome.upToDate;
}

class _NewestUpdater extends AppUpdater {
  _NewestUpdater() : super(ownBuild: () async => 31);
  @override
  Future<UpdateOutcome> update() async => UpdateOutcome.upToDate;
}

class _Invited extends PendingGroupInviteCodeNotifier {
  @override
  String? build() => 'GRP-G';
}
