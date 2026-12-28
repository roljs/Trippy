import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/utils/attachment_picker/attachment_picker.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/documents/passport_reader.dart';
import 'package:trippy/state/travel_documents.dart';
import 'package:trippy/state/travel_wallet_providers.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/user_account_button.dart';
import 'package:trippy/views/documents/document_camera.dart';
import 'package:trippy/views/documents/document_parts.dart';
import 'package:trippy/views/documents/passports_screen.dart';

import '../helpers/account.dart';
import '../helpers/memory_firestore.dart';
import '../helpers/travel_documents.dart';

final _pdf = Uint8List.fromList(utf8.encode('%PDF-1.4 passport %%EOF'));

void main() {
  late MemoryFirestore db;
  late TestDocumentServer server;
  late SignedInForTests auth;
  final now = DateTime(2027, 10, 1);

  setUp(() {
    db = MemoryFirestore();
    server = TestDocumentServer(db, 'ann', now: () => now);
    auth = SignedInForTests();
    final trip = Trip(
      id: 't1',
      title: 'Mekong in November',
      destination: 'Hanoi, Vietnam',
      startDate: DateTime(2027, 11, 6),
      endDate: DateTime(2027, 11, 20),
      ownerId: 'ann',
      inviteCode: 'X',
      members: {'ann': MemberRole.owner},
      createdAt: now,
      updatedAt: now,
    );
    db.put('trips/t1', trip.toMap());
  });

  Future<void> pump(WidgetTester tester, Widget home,
      {Size size = const Size(360, 780)}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authServiceProvider.overrideWithValue(auth),
        currentUserIdProvider.overrideWithValue('ann'),
        currentTimeProvider.overrideWithValue(now),
        travelDocumentServerProvider.overrideWithValue(server),
        travelDocumentDataProvider.overrideWithValue(TestDocumentData(server)),
        documentVaultProvider.overrideWithValue(MemoryVault()),
        documentPickerProvider.overrideWithValue(() async =>
            PickedAttachmentFile(name: 'scan.pdf', bytes: _pdf)),
        documentCameraProvider.overrideWithValue(
            (context, {ofPassport = false}) async => PickedAttachmentFile(
                name: 'passport.jpg', bytes: Uint8List.fromList([7]))),
      ],
      child: MaterialApp(home: home),
    ));
    await tester.pumpAndSettle();
  }

  Future<TravelDocument> add(
          {String person = '',
          String nationality = 'US',
          String until = '2033-08-14'}) =>
      server.addPassport({
        'personName': person,
        'fullName': 'Joana Silva',
        'nationality': nationality,
        'issuingCountry': nationality,
        'number': 'X12345678',
        'birthDate': '1988-04-12',
        'validUntil': until,
      }, id: 'id_$person${nationality}_0123456789abcdef');

  Finder key(String k) => find.byKey(ValueKey(k));

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  /// Types a date in the dialog
  Future<void> date(WidgetTester tester, String field, String text) async {
    await tap(tester, key(field));
    await tap(tester, find.byIcon(Icons.edit_outlined).last);
    await tester.enterText(find.byType(TextField).last, text);
    await tap(tester, find.text('OK'));
  }

  Future<void> country(WidgetTester tester, String field, String name) async {
    await tap(tester, key(field));
    await tester.enterText(find.byType(TextField).last, name);
    await tester.pumpAndSettle();
    await tap(tester, find.text(name).last);
  }

  testWidgets('lists passports by person and marks those that end soon',
      (tester) async {
    await add();
    await add(nationality: 'PT', until: '2031-06-01');
    await add(person: 'Mia', until: '2028-02-03');
    await pump(tester, const PassportsScreen());
    expect(find.text('You'), findsOneWidget);
    expect(find.text('US passport'), findsNWidgets(2));
    expect(find.text('Portugal passport'), findsOneWidget);
    expect(find.text('Mia'), findsOneWidget);
    expect(find.text('Ends soon'), findsOneWidget);
    expect(find.text('Only you can see these'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a guest is asked to sign in first', (tester) async {
    auth.user = FakeUser(isAnonymous: true);
    await pump(tester, const PassportsScreen());
    expect(find.text('Sign in to keep passports'), findsOneWidget);
    expect(find.text('Add passport'), findsNothing);
    expect(server.asked, isEmpty);
  });

  testWidgets('the account menu leads there', (tester) async {
    await pump(tester, Scaffold(appBar: AppBar(actions: const [UserAccountButton()])));
    await tap(tester, find.byType(UserAccountButton));
    await tap(tester, key('menu_passports'));
    expect(find.text('Kept in your account, for all your trips'), findsOneWidget);
  });

  testWidgets('adding one asks for what is missing and saves the file',
      (tester) async {
    await pump(tester, const PassportsScreen());
    await tap(tester, key('add_passport_'));
    await tap(tester, key('passport_save'));
    expect(find.text('Choose a country'), findsWidgets);
    expect(server.asked, isEmpty);

    await tap(tester, key('document_pick'));
    expect(find.text('scan.pdf'), findsOneWidget);
    await tester.enterText(key('passport_name'), 'Joana Silva');
    await country(tester, 'passport_nationality', 'Portugal');
    await tester.enterText(key('passport_number_field'), 'P7654321');
    await date(tester, 'passport_until', '06/01/2031');
    await tap(tester, key('passport_save'));

    final saved = TravelDocument.fromMap(db.docs.entries
        .singleWhere((e) => e.key.startsWith('users/ann/passports/'))
        .value
        .data);
    expect(saved.nationality, 'PT');
    expect(saved.issuingCountry, 'PT', reason: 'follows the nationality');
    expect(saved.validUntil, DateTime(2031, 6));
    expect(saved.hasFile && saved.hasNumber, isTrue);
    expect(saved.toMap().toString(), isNot(contains('P7654321')));
    expect(find.text('Portugal passport'), findsOneWidget);
  });

  testWidgets('details are read from a photo, or stay as they were typed',
      (tester) async {
    var lines = <String>['too', 'blurred'];
    final sent = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        PassportReader.channel, (call) async {
      sent.add(call.arguments);
      return lines;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(PassportReader.channel, null));
    await pump(tester, const PassportsScreen());
    await tap(tester, key('add_passport_'));
    await tester.enterText(key('passport_name'), 'Typed Name');
    await tap(tester, key('document_photo'));
    expect(sent, [
      [7],
    ]);
    expect(key('passport_not_read'), findsOneWidget);
    expect(find.text('Typed Name'), findsOneWidget);
    expect(find.text('passport.jpg'), findsOneWidget);

    lines = [
      'P<USAERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<',
      'L898902C36USA7408122F1204159ZE184226B<<<<<10',
    ];
    await tap(tester, key('document_photo'));
    expect(key('passport_read'), findsOneWidget);
    expect(key('passport_not_read'), findsNothing);
    for (final text in [
      'Anna Maria Eriksson', 'L898902C3', 'Aug 12, 1974', 'Apr 15, 2012', //
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.text('United States'), findsNWidgets(2));
    // Nothing is saved before the user looked at it
    expect(server.asked, isEmpty);

    // A PDF is not read
    await tap(tester, key('document_pick'));
    expect(sent, hasLength(2));
  });

  testWidgets('for a person the user looks after', (tester) async {
    await pump(tester, const PassportsScreen());
    await tap(tester, key('add_passport_person'));
    await tap(tester, key('person_next'));
    expect(find.text('Enter a name'), findsOneWidget);
    await tester.enterText(key('person_name'), 'Mia');
    await tap(tester, key('person_next'));
    expect(find.text('For Mia'), findsOneWidget);
    await country(tester, 'passport_nationality', 'France');
    await date(tester, 'passport_until', '06/01/2031');
    await tap(tester, key('passport_save'));
    expect(find.text('Mia'), findsOneWidget);
    expect(find.text('France passport'), findsOneWidget);
  });

  testWidgets('a failure keeps the sheet, and trying again adds it once',
      (tester) async {
    await pump(tester, const PassportsScreen());
    await tap(tester, key('add_passport_'));
    await country(tester, 'passport_nationality', 'France');
    await date(tester, 'passport_until', '06/01/2031');
    server.isOffline = true;
    await tap(tester, key('passport_save'));
    // On top of the sheet, not behind it
    expect(find.textContaining('could not be saved').hitTestable(),
        findsOneWidget);
    await tap(tester, find.text('OK'));
    server.isOffline = false;
    await tap(tester, key('passport_save'));
    expect(await server.as('ann').passports(), hasLength(1));
  });

  testWidgets('the number shows only when asked for', (tester) async {
    final p = await add();
    await pump(tester, PassportScreen(p));
    expect(find.text('X12345678'), findsNothing);
    expect(server.asked, isNot(contains('GET ')));
    await tap(tester, key('passport_show_number'));
    expect(find.text('X12345678'), findsOneWidget);
    expect(find.text('Apr 12, 1988'), findsOneWidget);
  });

  testWidgets('a new passport reaches the trips that use the old one',
      (tester) async {
    final p = await add();
    await server.use(p.id, 't1', travelerId: 'ann', countries: ['VN']);
    await pump(tester, PassportScreen(p));
    expect(find.text('Mekong in November'), findsOneWidget);
    expect(find.text('Vietnam'), findsOneWidget);

    await tap(tester, key('passport_replace'));
    expect(find.text('X12345678'), findsNothing);
    expect(find.text('Joana Silva'), findsWidgets);
    await tester.enterText(key('passport_number_field'), 'NEW99');
    await date(tester, 'passport_until', '09/01/2037');
    await tap(tester, key('passport_save'));

    final copy = (await server.usesOf(p.id)).single;
    expect(copy.countries, ['VN']);
    final inTrip = (await TestDocumentData(server).watchTrip('t1').first).single;
    expect(inTrip.validUntil, DateTime(2037, 9));
    expect((await server.secrets(inTrip.id)).number, 'NEW99');
  });

  testWidgets('changing a detail keeps the number', (tester) async {
    final p = await add();
    await pump(tester, PassportScreen(p));
    await tap(tester, key('passport_change'));
    await tester.enterText(key('passport_name'), 'Joana M Silva');
    await tap(tester, key('passport_save'));
    expect((await server.secrets(p.id)).number, 'X12345678');
    expect(find.textContaining('Joana M Silva'), findsOneWidget);
  });

  for (final inTrips in [true, false]) {
    testWidgets('removing it ${inTrips ? 'also from' : 'but not from'} the trip',
        (tester) async {
      final p = await add();
      await server.use(p.id, 't1', travelerId: 'ann');
      await pump(tester, PassportScreen(p));
      await tap(tester, key('passport_remove'));
      expect(find.textContaining('1 trip that isn\'t over: Mekong'),
          findsOneWidget);
      if (!inTrips) await tap(tester, key('remove_in_trips'));
      await tap(tester, key('remove_passport_confirm'));
      expect(await server.as('ann').passports(), isEmpty);
      expect(await TestDocumentData(server).watchTrip('t1').first,
          hasLength(inTrips ? 0 : 1));
    });
  }
}
