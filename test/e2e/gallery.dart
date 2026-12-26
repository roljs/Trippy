// Draws the screens of the app with an invented trip, to compare them with the
// design in docs/design/ux-overhaul. Not part of the test suite:
//
//   flutter test test/e2e/gallery.dart --dart-define=OUT=C:/somewhere
//   ... --dart-define=ONLY=day,day-dark   only these screens
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/assistant_flow_providers.dart';
import 'package:trippy/state/onboarding_providers.dart';
import 'package:trippy/state/travel_wallet_providers.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/state/allow_providers.dart';
import 'package:trippy/views/auth/sign_in_screen.dart';
import 'package:trippy/views/onboarding/allow_screen.dart';

import '../helpers/account.dart';
import 'package:trippy/views/common/app_nav_scaffold.dart';
import 'package:trippy/views/common/document_viewer.dart';
import 'package:trippy/views/dashboard/group_trip_dialogs.dart';
import 'package:trippy/views/dashboard/trip_transfer.dart';
import 'package:trippy/views/onboarding/assistant_flow.dart';
import 'package:trippy/views/onboarding/assistants.dart';
import 'package:trippy/views/onboarding/group_invite_landing_screen.dart';
import 'package:trippy/views/onboarding/guided_tour.dart';
import 'package:trippy/views/onboarding/start_screen.dart';
import 'package:trippy/views/photos/photo_hub_screen.dart';
import 'package:trippy/views/settings/assistants_screen.dart';
import 'package:trippy/views/settings/settings_screen.dart';

import '../helpers/group_trip_fixtures.dart';

const _out = String.fromEnvironment('OUT', defaultValue: 'build/gallery');
const _only = String.fromEnvironment('ONLY');
const phone = Size(390, 844);
const small = Size(360, 640);
const tablet = Size(820, 1100);
const wide = Size(1280, 800);

final now = DateTime(2026, 12, 21, 13, 30);
DateTime dec(int day, [int hour = 0, int minute = 0]) =>
    DateTime(2026, 12, day, hour, minute);

Future<UserScopedTripRepository> lisbon({bool group = false}) async {
  final repo = UserScopedTripRepository();
  // Without the example trips of the mock
  for (final trip in await repo.watchTripsForUser(me).first) {
    await repo.deleteTrip(trip.id);
  }
  Trip trip(String id, String owner, String title, String place, DateTime from,
          DateTime to) =>
      Trip(
        id: id,
        title: title,
        destination: place,
        startDate: from,
        endDate: to,
        startLocation: 'Home',
        endLocation: 'Home',
        ownerId: owner,
        inviteCode: 'LIS-$id',
        members: {owner: MemberRole.owner},
        dayLocations: id == 'lis' ? const {'2026-12-22': ['Sintra', 'Lisbon']} : const {},
        createdAt: dec(1),
        updatedAt: dec(1),
      );
  Activity plan(String id, String title, ActivityCategory category, int day,
          String start, String? end,
          {String? at, String? from, String? to, String? meal, String? code,
          List<String> files = const []}) =>
      Activity(
        id: id,
        tripId: 'lis',
        date: dec(day),
        startTime: start,
        endTime: end,
        title: title,
        category: category,
        location: at,
        fromLocation: from,
        toLocation: to,
        mealType: meal,
        confirmationRef: code,
        attachments: files,
        bookingStatus:
            code == null ? BookingStatus.planned : BookingStatus.booked,
      );

  await repo.createTrip(trip(
      'lis', me, 'Lisbon and Porto', 'Lisbon, Portugal', dec(20), dec(26)));
  await repo.createTrip(trip('alps', me, 'Skiing in the Alps',
      'Zermatt, Switzerland', DateTime(2027, 2, 6), DateTime(2027, 2, 13)));
  await repo.createTrip(trip('rome', me, 'Rome in spring', 'Rome, Italy',
      DateTime(2026, 4, 3), DateTime(2026, 4, 8)));

  await repo.addFlight(Flight(
    id: 'out',
    tripId: 'lis',
    airline: 'TAP Air Portugal',
    flightNumber: '202',
    departureAirport: 'Newark (EWR)',
    arrivalAirport: 'Lisbon (LIS)',
    departureTime: dec(20, 19, 50),
    arrivalTime: dec(21, 7, 35),
    isOvernight: true,
    attachments: const ['Boarding pass|https://example.com/pass.pdf'],
    isNightStay: true,
    terminal: 'B',
    gate: '51',
    seat: '14A',
    bookingRef: 'QX7PLM',
    linkedActivityIds: const ['transfer'],
  ));
  await repo.addFlight(Flight(
    id: 'back',
    tripId: 'lis',
    airline: 'TAP Air Portugal',
    flightNumber: '211',
    departureAirport: 'Porto (OPO)',
    arrivalAirport: 'Newark (EWR)',
    departureTime: dec(26, 11, 30),
    arrivalTime: dec(26, 14, 45),
  ));
  await repo.addStay(Stay(
    id: 'alfama',
    tripId: 'lis',
    type: StayType.rental,
    name: 'Alfama House',
    address: 'Rua dos Remédios 12, Lisbon, Portugal',
    checkInDate: dec(21),
    checkOutDate: dec(24),
    checkInTime: '15:00',
    checkOutTime: '11:00',
    confirmationCode: 'AH-20931',
    notes: 'Key box left of the green door.',
    attachments: const ['Booking|https://example.com/booking.pdf'],
  ));
  await repo.addStay(Stay(
    id: 'ribeira',
    tripId: 'lis',
    type: StayType.hotel,
    name: 'Riverside Hotel',
    address: 'Cais da Ribeira 3, Porto, Portugal',
    checkInDate: dec(24),
    checkOutDate: dec(26),
    checkInTime: '14:00',
    checkOutTime: '12:00',
  ));
  const attraction = ActivityCategory.attraction;
  const dining = ActivityCategory.dining;
  const transport = ActivityCategory.transport;
  for (final activity in [
    plan('transfer', 'Transfer to Alfama House', transport, 21, '08:15',
        '09:00',
        from: 'Lisbon Airport (LIS)', to: 'Alfama House'),
    plan('castle', 'São Jorge Castle', attraction, 21, '10:30', '12:30',
        at: 'Castelo de São Jorge, Lisbon',
        files: const ['Tickets|https://example.com/tickets.pdf']),
    plan('lunch', 'Lunch in Alfama', dining, 21, '13:00', '14:00',
        at: 'Rua de São João, Lisbon', meal: 'lunch'),
    plan('tram', 'Tram 15E to Belém', transport, 21, '15:00', null,
        from: 'Praça da Figueira', to: 'Belém'),
    plan('tower', 'Belém Tower', attraction, 21, '16:00', '17:30',
        at: 'Av. Brasília, Belém, Lisbon', code: 'BT-4417'),
    plan('pastel', 'Pastéis de Belém', dining, 21, '17:00', '17:45',
        at: 'Rua de Belém 84',
        files: const ['Tickets|https://example.com/tickets.pdf']),
    plan('fado', 'Dinner with fado', dining, 21, '19:30', '21:30',
        at: 'Mesa de Frades, Lisbon', meal: 'dinner'),
    plan('pena', 'Pena Palace', attraction, 22, '10:00', '12:30',
        at: 'Estrada da Pena, Sintra, Portugal'),
    plan('regaleira', 'Quinta da Regaleira', attraction, 22, '14:00', '16:00',
        at: 'Sintra, Portugal'),
    plan('train', 'Train to Porto', transport, 24, '12:09', '15:00',
        from: 'Lisboa Oriente', to: 'Porto Campanhã', code: 'CP-88210',
        files: const ['Tickets|https://example.com/tickets.pdf']),
    plan('cellar', 'Port wine cellar tour', ActivityCategory.entertainment, 24,
        '17:00', '18:30',
        at: 'Vila Nova de Gaia, Porto'),
  ]) {
    await repo.addActivity(activity);
  }
  if (group) {
    final friends = (await repo.createTripGroup(
            group: TripGroup(
      id: 'friends',
      title: 'Friends in Portugal',
      destination: 'Lisbon, Portugal',
      startDate: dec(19),
      endDate: dec(26),
      inviteCode: 'GRP-FADO',
      createdByUserId: me,
      memberUserIds: const [me],
      partyTrips: const {},
      createdAt: dec(1),
      updatedAt: dec(1),
    )))
        .id;
    await repo.linkTripToGroup(
        groupId: friends,
        trip: (await repo.getTripById('lis'))!,
        partyDisplayName: 'Kim',
        partyColorHex: '#1B6074');
    final theirs = trip('maya', maya, 'Maya in Portugal', 'Lisbon, Portugal',
        dec(19), dec(26));
    await repo.createTrip(theirs);
    await repo.linkTripToGroup(
        groupId: friends,
        trip: (await repo.getTripById('maya'))!,
        partyDisplayName: 'Maya',
        partyColorHex: '#9B5947');
  }
  return repo;
}

class _Chosen extends ActiveTripIdNotifier {
  final String? id;
  _Chosen(this.id);
  @override
  String? build() => id;
}

/// Some screens show that they are waiting for as long as they are open, so
/// this does not wait for all motion to end.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

Future<void> show(WidgetTester tester,
    {required Size size,
    Widget home = const AppNavScaffold(),
    bool dark = false,
    bool group = false,
    double scale = 1,
    List<Override> more = const [],
    String? trip = 'lis'}) async {
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final repo = await lisbon(group: group);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      tripRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue(me),
      currentTimeProvider.overrideWithValue(now),
      activeTripIdProvider.overrideWith(() => _Chosen(trip)),
      ...more,
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!),
      home: home,
    ),
  ));
  await settle(tester);
}

final _drawn = <ui.Image>[];

/// Everything that was drawn, side by side in half its size
Future<void> _sheet() async {
  const height = 844.0, most = 8;
  for (var from = 0; from < _drawn.length; from += most) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    var x = 0.0;
    for (final image in _drawn.skip(from).take(most)) {
      final width = image.width * height / image.height;
      canvas.drawImageRect(
          image,
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
          Rect.fromLTWH(x, 0, width, height),
          Paint()..filterQuality = FilterQuality.medium);
      x += width + 10;
    }
    final sheet =
        await recorder.endRecording().toImage(x.toInt(), height.toInt());
    final bytes = await sheet.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/_sheet${from ~/ most}.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  }
}

Future<void> shoot(WidgetTester tester, String name) async {
  await settle(tester);
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(view.paintBounds);
    _drawn.add(image);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(ValueKey(key)).hitTestable().first);
  await settle(tester);
}

class _Progress extends AssistantProgressNotifier {
  final AssistantProgress? start;
  _Progress(this.start);
  @override
  AssistantProgress? build() => start;
}

final _assistants = AssistantInfo.parse(
    File('assets/assistants.json').readAsStringSync());

List<Override> assistants(
        {AssistantProgress? at,
        Set<String> installed = const {},
        String country = 'US',
        bool connected = false}) =>
    [
      canConnectAssistantProvider.overrideWithValue(true),
      assistantsProvider.overrideWith((ref) => _assistants),
      installedAssistantsProvider.overrideWith((ref) => installed),
      countryProvider.overrideWithValue(country),
      connectedAssistantsProvider.overrideWith((ref) => Stream.value([
            if (connected) ...[
              ConnectedAssistant(
                  id: 'a',
                  name: 'Claude',
                  connectedAt: dec(20),
                  lastUsedAt: dec(21, 13, 25)),
              ConnectedAssistant(
                  id: 'b',
                  name: 'Gemini',
                  connectedAt: dec(12),
                  lastUsedAt: dec(20, 9)),
            ],
          ])),
      accessKeysProvider.overrideWith((ref) => Stream.value([
            if (connected) ...[
              ConnectedAssistant(
                  id: 'k1',
                  name: 'My laptop tool',
                  keyPrefix: 'trippy_pat_1',
                  lastUsedAt: dec(21, 9),
                  endsAt: DateTime(2027, 3, 1)),
              const ConnectedAssistant(
                  id: 'k2',
                  name: 'Old script',
                  keyPrefix: 'trippy_pat_2',
                  isEnabled: false),
            ],
          ])),
      if (at != null) assistantProgressProvider.overrideWith(() => _Progress(at)),
    ];

AssistantProgress progress(AssistantStage stage,
        {String who = 'claude',
        bool sent = false,
        bool late = false,
        Map<String, String> plans = const {}}) =>
    AssistantProgress(
        assistant: who,
        stage: stage,
        sent: sent,
        since: DateTime.now().subtract(Duration(minutes: late ? 5 : 0)),
        known: const {'lis', 'alps', 'rome', 'a', 'b', 'k1'},
        tripId: 'lis',
        plans: plans);

void main() {
  setUpAll(() async {
    final flutter = Platform.environment['FLUTTER_ROOT'];
    final icons = File(
        '$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) {
      await (FontLoader('MaterialIcons')
            ..addFont(Future.value(
                ByteData.sublistView(icons.readAsBytesSync()))))
          .load();
    }
  });

  tearDownAll(_sheet);

  void screen(String name, Size size, Future<void> Function(WidgetTester) go,
          {bool dark = false,
          bool group = false,
          double scale = 1,
          Widget home = const AppNavScaffold(),
          List<Override> more = const []}) =>
      testWidgets(name, skip: _only.isNotEmpty && !_only.split(',').contains(name),
          (tester) async {
        await show(tester,
            size: size,
            dark: dark,
            group: group,
            scale: scale,
            home: home,
            more: more);
        await go(tester);
        await shoot(tester, name);
        while (tester.takeException() != null) {}
      });

  screen('day', phone, (t) async {});
  screen('day-dark', phone, (t) async {}, dark: true);
  screen('day-large-text', small, (t) async {}, scale: 1.6);
  screen('day-open', phone, (t) async {
    await t.drag(find.byKey(const ValueKey('trip_switcher')), const Offset(0, 400));
  });
  screen('day-suggestions', phone, (t) => tap(t, 'floating_suggestions_bulb'));
  screen('day-list', phone, (t) => tap(t, 'day_list_button'));
  screen('day-empty', phone, (t) => tap(t, 'day_strip_2026-12-23'));
  screen('day-group', phone, (t) async {}, group: true);
  screen('day-tablet', tablet, (t) async {});
  screen('day-wide', wide, (t) async {});

  Future<void> itinerary(WidgetTester t, [String mode = 'Full']) async {
    await tap(t, 'nav_itinerary');
    if (mode != 'Full') {
      await t.tap(find.text(mode).last);
      await settle(t);
    }
  }

  screen('itin-full', phone, itinerary);
  screen('itin-compact', phone, (t) => itinerary(t, 'Compact'));
  screen('itin-calendar', phone, (t) => itinerary(t, 'Calendar'));
  screen('itin-map', phone, (t) => itinerary(t, 'Map'));
  screen('itin-dark', phone, itinerary, dark: true);
  screen('itin-group', phone, (t) => itinerary(t, 'Calendar'), group: true);
  screen('itin-places', phone, (t) async {
    await itinerary(t);
    await tap(t, 'board_places_2026-12-21');
  });
  screen('itin-numbers', phone, (t) async {
    await itinerary(t);
    await tap(t, 'itinerary_numbers');
  });
  screen('itin-large-text', small, itinerary, scale: 1.6);
  screen('itin-calendar-large', small, (t) => itinerary(t, 'Calendar'),
      scale: 1.6);
  screen('itin-wide', wide, itinerary);
  screen('itin-wide-calendar', wide, (t) => itinerary(t, 'Calendar'));
  screen('itin-wide-compact', tablet, (t) => itinerary(t, 'Compact'));

  Future<void> openActivity(WidgetTester t, String field) async {
    await Scrollable.ensureVisible(
        t.element(find.text('São Jorge Castle').first), alignment: .5);
    await settle(t);
    await t.tap(find.text('São Jorge Castle').first);
    await settle(t);
    await t.ensureVisible(find.byKey(ValueKey(field)));
    await tap(t, field);
  }

  screen('pick-place', phone,
      (t) => openActivity(t, 'standard_location_picker_button'));
  screen('directions', phone,
      (t) => openActivity(t, 'activity_directions_button'));
  screen('route', phone, (t) => tap(t, 'header_map_button'));
  screen('route-open', phone, (t) async {
    await tap(t, 'header_map_button');
    await t.tap(find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('route_stop_stop_act')).first);
  });

  Future<void> groups(WidgetTester t) async {
    await tap(t, 'nav_trips');
    await t.tap(find.text('Group Trips'));
    await settle(t);
  }

  Future<void> openGroup(WidgetTester t) async {
    await groups(t);
    await t.tap(find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('group_card_')).first);
    await settle(t);
  }

  screen('groups', phone, groups, group: true);
  screen('groups-empty', phone, groups);
  screen('group', phone, openGroup, group: true);
  screen('group-new', phone, (t) async {
    await groups(t);
    await tap(t, 'group_tab_create_button');
  });
  screen('group-join', phone, (t) async {
    await groups(t);
    await tap(t, 'group_tab_join_button');
  });

  screen('wallet', phone, (t) => tap(t, 'travel_wallet_button'));
  screen('wallet-dark', phone, (t) => tap(t, 'travel_wallet_button'), dark: true);
  screen('wallet-wide', wide, (t) => tap(t, 'travel_wallet_button'));
  screen('viewer', phone, (t) async {},
      home: const DocumentViewerScreen(initialIndex: 0, documents: [
        ViewedDocument('Booking|https://example.com/booking.pdf',
            title: 'Alfama House', source: 'Stay', code: 'AH-20931',
            address: 'Rua dos Remédios 12'),
        ViewedDocument('Key box|https://example.com/key.png', title: 'Key box'),
      ]));
  screen('photos', phone, (t) async {}, home: const PhotoHubScreen());

  final connected = assistants(connected: true);
  screen('settings', phone, (t) async {},
      home: const SettingsScreen(), more: connected);
  screen('settings-dark', phone, (t) async {},
      home: const SettingsScreen(), more: connected, dark: true);
  screen('settings-home', phone, (t) => tap(t, 'settings_home_location_card'),
      home: const SettingsScreen(), more: connected);
  screen('assistants', phone, (t) async {},
      home: const AssistantsScreen(), more: connected);
  screen('things', phone, (t) => tap(t, 'things_to_ask'),
      home: const AssistantsScreen(), more: connected);
  screen('keys', phone, (t) async {},
      home: const AccessKeysScreen(), more: connected);
  screen('key-new', phone, (t) => tap(t, 'new_access_key'),
      home: const AccessKeysScreen(), more: connected);

  List<Override> asking(AssistantRequest who) => [
        pendingAllowProvider.overrideWith(AskedToAllow.new),
        assistantRequestProvider.overrideWith((ref) => who),
        authServiceProvider.overrideWithValue(SignedInForTests()),
        authStateChangesProvider.overrideWith((ref) => const Stream.empty()),
      ];
  const claude = (
    name: 'Claude',
    website: 'claude.ai',
    isKnown: true,
    canChange: true
  );
  for (final (name, size, dark) in [
    ('allow', phone, false),
    ('allow-dark', phone, true),
    ('allow-wide', wide, false),
  ]) {
    screen(name, size, (t) async {},
        home: const AllowScreen(), dark: dark, more: asking(claude));
  }
  screen('allow-unknown', phone, (t) async {},
      home: const AllowScreen(),
      more: asking((
        name: 'Claude',
        website: 'planner.example',
        isKnown: false,
        canChange: true
      )));

  screen('signin', phone, (t) async {}, home: const SignInScreen());
  screen('signin-wide', wide, (t) async {}, home: const SignInScreen());
  screen('start', phone, (t) async {}, home: const StartScreen());
  screen('start-large', small, (t) async {},
      home: const StartScreen(), scale: 1.6);
  screen('landing-bad', phone, (t) async {},
      home: GroupInviteLandingScreen(inviteCode: 'GRP-7K9X'));
  screen('invite-web', phone, (t) async {},
      group: true,
      home: GroupInviteLandingScreen(
          inviteCode: 'GRP-FADO',
          mobileBrowser: TargetPlatform.android,
          inBrowser: true));
  screen('invite-app', phone, (t) async {},
      group: true,
      home: GroupInviteLandingScreen(inviteCode: 'GRP-FADO', inBrowser: false));
  screen('invite-trip', phone, (t) async {},
      home: GroupInviteLandingScreen(
          inviteCode: 'LIS-ABCD1234', inBrowser: false));
  screen('join-code', phone, (t) async {
    JoinTripSheet.show(t.element(find.byType(AppNavScaffold)),
        code: 'grp-fado');
    await settle(t);
  }, group: true);
  for (final (name, from) in [('join-overlap', dec(20)), ('join-new', dec(2))]) {
    screen(name, phone, (t) async {
      final context = t.element(find.byType(AppNavScaffold));
      await ProviderScope.containerOf(context)
          .read(tripRepositoryProvider)
          .createTripGroup(
              group: buildGroup('surf', ownerId: maya, title: 'Surf week')
                  .copyWith(
                      startDate: from,
                      endDate: from.add(const Duration(days: 6))));
      JoinGroupTripDialog.show(context,
          initialInviteCode: 'GRP-SURF', choosing: true);
      await settle(t);
    });
  }

  void flow(String name, AssistantStage? stage,
          {Size size = phone,
          bool dark = false,
          bool sent = false,
          bool late = false,
          String who = 'claude',
          Set<String> installed = const {},
          Future<void> Function(WidgetTester)? go}) =>
      screen('ai-$name', size, go ?? (t) async {},
          dark: dark,
          home: const AssistantFlow(),
          more: assistants(
              installed: installed,
              at: stage == null
                  ? null
                  : progress(stage, who: who, sent: sent, late: late)));
  flow('pick', null, installed: {'com.anthropic.claude', 'com.openai.chatgpt'});
  flow('pick-none', null);
  flow('none', null, go: (t) => tap(t, 'assistant_none'));
  flow('install', AssistantStage.install, who: 'muse');
  flow('claude', AssistantStage.connect);
  flow('claude-wide', AssistantStage.connect, size: wide);
  flow('gemini', AssistantStage.connect, who: 'gemini');
  flow('chatgpt', AssistantStage.connect, who: 'chatgpt');
  flow('ask', AssistantStage.connect, who: 'muse');
  flow('asked', AssistantStage.connect, who: 'muse', sent: true);
  flow('code', AssistantStage.connect, who: 'coding');
  flow('late', AssistantStage.connect, sent: true, late: true);
  flow('computer', AssistantStage.connect, go: (t) async {
    await t.tap(find.byKey(const ValueKey('assistant_on_computer')));
  });
  flow('connected', AssistantStage.connected);
  flow('trip', AssistantStage.trip);
  flow('trip-sent', AssistantStage.trip, sent: true);
  flow('trip-dark', AssistantStage.trip, sent: true, dark: true);
  flow('watch', AssistantStage.watch);
  flow('change', AssistantStage.change);
  flow('finish', AssistantStage.finish);
  screen('ai-day', phone, (t) async {},
      more: assistants(at: progress(AssistantStage.planned)));
  screen('ai-changed', phone, (t) async {},
      more: assistants(
          at: progress(AssistantStage.changed, plans: const {
        'castle': '2026-12-21|09:00|11:00|São Jorge Castle',
        'gone': '2026-12-21|14:00|15:00|Museum',
      })));
  screen('ai-resume', phone, (t) async {},
      more: assistants(at: progress(AssistantStage.connected)));

  Future<void> tour(WidgetTester t, [String? task]) async {
    for (var i = 0; i < 12; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
    }
    await settle(t);
    if (task != null) await tap(t, 'tour_task_$task');
  }

  screen('tour', phone, tour, home: const GuidedTourApp());
  screen('tour-booking', phone, (t) => tour(t, 'booking'),
      home: const GuidedTourApp());
  screen('tour-wallet', phone, (t) async {
    await tour(t, 'booking');
    await tap(t, 'travel_wallet_button');
  }, home: const GuidedTourApp());
  screen('tour-group', phone, (t) => tour(t, 'group'),
      home: const GuidedTourApp());
  screen('tour-wide', wide, (t) => tour(t, 'dinner'),
      home: const GuidedTourApp());
}
