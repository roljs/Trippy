import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/mcp/trippy_mcp_models.dart';
import 'package:trippy/state/allow_providers.dart';
import 'package:trippy/state/onboarding_providers.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/onboarding/allow_screen.dart';
import 'package:trippy/views/onboarding/assistants.dart';

import '../helpers/account.dart';

void main() {
  late List<http.Request> sent;
  late Map<String, Object?> asks;
  late int status;
  late bool offline;
  late List<Uri> left;

  setUp(() {
    sent = [];
    left = [];
    status = 200;
    offline = false;
    asks = {
      'name': 'Claude',
      'website': 'claude.ai',
      'known': true,
      'canChange': true,
    };
  });

  Future<SignedInForTests> open(
    WidgetTester tester, {
    SignedInForTests? account,
  }) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = account ?? SignedInForTests();
    final client = MockClient((request) async {
      sent.add(request);
      if (offline) throw http.ClientException('offline');
      if (request.url.path == '/authorize/check') {
        return http.Response(jsonEncode(asks), status);
      }
      final allow = (jsonDecode(request.body) as Map)['allow'] == true;
      return http.Response(
        jsonEncode({
          'to':
              'https://claude.ai/cb?${allow ? 'code=1' : 'error=access_denied'}',
        }),
        status,
      );
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pendingAllowProvider.overrideWith(AskedToAllow.new),
          allowServiceProvider.overrideWithValue(AllowService(client)),
          authServiceProvider.overrideWithValue(auth),
          authStateChangesProvider.overrideWith((ref) => const Stream.empty()),
          assistantsProvider.overrideWith(
            (ref) => AssistantInfo.parse(
              File('assets/assistants.json').readAsStringSync(),
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: AllowScreen(onLeave: left.add),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return auth;
  }

  Finder key(String name) => find.byKey(ValueKey(name));

  testWidgets(
    'says who asks, for which account and what it opens, then allows',
    (tester) async {
      await open(tester);
      expect(sent.single.url.queryParameters, AskedToAllow.request);
      expect(find.text('Let Claude plan in Trippy?'), findsOneWidget);
      expect(find.text('ann@example.com'), findsOneWidget);
      expect(find.text('See your trips'), findsOneWidget);
      expect(
        find.text('Create trips, add, change and remove plans'),
        findsOneWidget,
      );
      expect(find.text('Delete trips, send invitations or let others in, unless you '
              'confirm it'), findsOneWidget);
      expect(
        find.textContaining('claude.ai', findRichText: true),
        findsOneWidget,
      );
      expect(key('allow_unknown'), findsNothing);

      await tester.tap(key('allow_yes'));
      await tester.pumpAndSettle();
      expect(sent.last.url.path, '/authorize/answer');
      expect(sent.last.headers['authorization'], 'Bearer ann-signed-in');
      expect(jsonDecode(sent.last.body), {
        'request': AskedToAllow.request,
        'allow': true,
      });
      expect(left.single.queryParameters, {'code': '1'});
      expect(key('allow_done'), findsOneWidget);
    },
  );

  testWidgets(
    'where Apple is offered, another account can be from either',
    (tester) async {
      final auth = await open(tester);
      await tester.tap(key('allow_change_account'));
      await tester.pumpAndSettle();
      expect(find.text('Continue with Google'), findsOneWidget);
      await tester.tap(find.text('Continue with Apple'));
      await tester.pumpAndSettle();
      expect(auth.appleSignIns, 1);
      expect(auth.googleSignIns, 0);
    },
    variant: const TargetPlatformVariant(
        {TargetPlatform.iOS, TargetPlatform.android}),
  );

  testWidgets('saying no sends no sign-in', (tester) async {
    await open(tester);
    await tester.tap(key('allow_no'));
    await tester.pumpAndSettle();
    expect(sent.last.headers['authorization'], isNull);
    expect(jsonDecode(sent.last.body)['allow'], isFalse);
    expect(left.single.queryParameters, {'error': 'access_denied'});
    expect(find.text('Claude got no access'), findsOneWidget);
  });

  testWidgets('warns about an unknown app and shows its website', (
    tester,
  ) async {
    asks = {...asks, 'website': 'planner.example', 'known': false};
    await open(tester);
    expect(find.text('Trippy doesn\'t know this app'), findsOneWidget);
    expect(find.textContaining('belongs to planner.example'), findsOneWidget);
  });

  testWidgets('Grok Bot, which signs in as Cursor, is named', (tester) async {
    asks = {...asks, 'name': 'Cursor', 'website': 'www.cursor.com'};
    await open(tester);
    expect(key('allow_unknown'), findsNothing);
    expect(key('allow_signs_in_as'), findsOneWidget);
    expect(find.text('This may be Grok Bot'), findsOneWidget);
  });

  testWidgets('warns about a program on the own computer, for reading only', (
    tester,
  ) async {
    asks = {
      'name': 'Coding tool',
      'website': null,
      'known': false,
      'canChange': false,
    };
    await open(tester);
    expect(find.text('A program on this computer asks'), findsOneWidget);
    expect(
      find.text('Create trips, add, change and remove plans'),
      findsNothing,
    );
    expect(find.text('Change anything'), findsOneWidget);
  });

  testWidgets('guests and strangers sign in first, then see the question', (
    tester,
  ) async {
    for (final account in [
      SignedInForTests.nobody(),
      SignedInForTests(user: FakeUser(isAnonymous: true)),
    ]) {
      await open(tester, account: account);
      expect(key('allow_yes'), findsNothing);
      expect(find.text('Let Claude plan in Trippy?'), findsOneWidget);
      expect(find.textContaining('guest'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a wrong request offers no way to allow it', (tester) async {
    status = 400;
    asks = {'error': 'invalid_request', 'error_description': 'Wrong address.'};
    await open(tester);
    expect(find.text('This app can\'t be connected'), findsOneWidget);
    expect(find.textContaining('Wrong address.'), findsOneWidget);
    expect(key('allow_yes'), findsNothing);
    expect(key('allow_retry'), findsNothing);
  });

  testWidgets('without a connection, it can be tried again', (tester) async {
    offline = true;
    await open(tester);
    expect(find.text('Trippy couldn\'t check who asks'), findsOneWidget);
    offline = false;
    await tester.tap(key('allow_retry'));
    await tester.pumpAndSettle();

    offline = true;
    await tester.tap(key('allow_yes'));
    await tester.pumpAndSettle();
    expect(find.textContaining('could not be connected'), findsOneWidget);
    expect(left, isEmpty);
    offline = false;
    await tester.tap(key('allow_yes'));
    await tester.pumpAndSettle();
    expect(left, hasLength(1));
  });

  test('only the page of that name opens the question', () {
    Uri at(String path) => Uri.parse('https://trippy.example$path');
    expect(allowRequestFromUri(at('/allow?client_id=x')), {'client_id': 'x'});
    for (final other in ['/', '/allowed', '/join/allow', '/connect']) {
      expect(allowRequestFromUri(at(other)), isNull, reason: other);
    }
  });

  group('The guide for assistants', () {
    final guide = File('web/agents.md').readAsStringSync();

    test('names only tools and addresses that exist', () {
      final tools = {
        for (final tool in TrippyMcpToolDefinitions.tools) tool.name,
      };
      final named = RegExp('trippy_[a-z_]+').allMatches(guide);
      expect(named, isNotEmpty);
      for (final name in named) {
        expect(tools, contains(name[0]));
      }
      expect(guide, contains(McpTokenService.address));
      expect(guide, isNot(contains('trippy.example')));
      expect(
        File('web/llms.txt').readAsStringSync(),
        contains(McpTokenService.address),
      );
    });

    test('gives the Client ID that Trippy publishes for Muse', () {
      final muse = jsonDecode(
        File('web/clients/muse.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final listed =
          (jsonDecode(
                    File('assets/assistants.json').readAsStringSync(),
                  )['assistants']
                  as List)
              .firstWhere((one) => one['id'] == 'muse');
      expect(muse['client_id'], listed['clientId']);
      expect(
        muse['client_id'],
        startsWith('https://trippy-prod-4524f.web.app/'),
      );
      expect(guide, contains(muse['client_id']));
      expect(muse['token_endpoint_auth_method'], 'none');
    });
  });
}
