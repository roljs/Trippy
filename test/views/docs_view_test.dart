import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/utils/attachment_picker/attachment_picker.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/group_trip_providers.dart';
import 'package:trippy/state/travel_documents.dart';
import 'package:trippy/state/travel_wallet_providers.dart';
import 'package:trippy/state/trip_countries.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/documents/docs_view.dart';
import 'package:trippy/views/documents/document_parts.dart';

import '../helpers/account.dart';
import '../helpers/memory_firestore.dart';
import '../helpers/travel_documents.dart';

final _pdf = Uint8List.fromList(utf8.encode('%PDF-1.4 a document %%EOF'));

/// Knows from the start which trips were asked about
class _Asked extends AskedPassportNotifier {
  @override
  Set<String>? build() => const {};
  @override
  Future<void> add(String tripId) async => state = {...?state, tripId};
}

void main() {
  late MemoryFirestore db;
  late TestDocumentServer server;
  late TestDocumentData data;
  final now = DateTime(2027, 10, 1);
  late Trip trip;
  late TripGroup group;

  Trip makeTrip({
    Map<String, MemberRole>? members,
    List<Traveler>? travelers,
    Map<String, String>? userIds,
  }) =>
      Trip(
        id: 't1',
        title: 'Mekong in November',
        destination: 'Bangkok, Thailand',
        startDate: DateTime(2027, 11, 6),
        endDate: DateTime(2027, 11, 20),
        ownerId: 'kim',
        inviteCode: 'X',
        groupId: 'g1',
        isCoordinated: true,
        coordinatorIds: const ['sam'],
        members: members ??
            {
              'kim': MemberRole.owner,
              'sam': MemberRole.editor,
              'jo': MemberRole.viewer,
            },
        travelers: travelers ??
            const [
              Traveler(id: 'tk', name: 'Kim'),
              Traveler(id: 'tj', name: 'Jo'),
            ],
        travelerUserIds: userIds ?? const {'kim': 'tk', 'jo': 'tj'},
        createdAt: now,
        updatedAt: now,
      );

  void putTrip(Trip value) {
    trip = value;
    db.put('trips/t1', trip.toMap());
  }

  setUp(() {
    db = MemoryFirestore();
    putTrip(makeTrip());
    group = TripGroup(
      id: 'g1',
      title: 'Mekong',
      destination: 'Bangkok',
      startDate: DateTime(2027, 11, 6),
      endDate: DateTime(2027, 11, 20),
      inviteCode: 'G',
      createdByUserId: 'sam',
      memberUserIds: const ['sam', 'kim', 'jo'],
      coordinators: {
        'sam': GroupCoordinator(name: 'Sam', joinedAt: DateTime(2027)),
      },
      partyTrips: const {},
      createdAt: now,
      updatedAt: now,
    );
    db.put('trip_groups/g1', group.toMap());
  });

  List<DayCountries> days() => [
        for (var d = 6; d <= 20; d++)
          DayCountries(DateTime(2027, 11, d), [d < 14 ? 'TH' : 'VN'], const [],
              isChosen: true),
      ];

  Future<ProviderContainer> pump(WidgetTester tester, String user,
      {Size size = const Size(360, 1600),
      List<DayCountries>? countries,
      String? country}) async {
    server = TestDocumentServer(db, user, now: () => now);
    data = TestDocumentData(server);
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      authServiceProvider.overrideWithValue(SignedInForTests()),
      currentUserIdProvider.overrideWithValue(user),
      currentTimeProvider.overrideWithValue(now),
      activeTripProvider.overrideWith((ref) => trip),
      activeGroupProvider.overrideWith((ref) => Stream.value(group)),
      canEditActiveTripProvider.overrideWithValue(trip.canUserEdit(user)),
      tripCountriesProvider.overrideWithValue(countries ?? days()),
      travelDocumentServerProvider.overrideWithValue(server),
      travelDocumentDataProvider.overrideWithValue(data),
      documentVaultProvider.overrideWithValue(MemoryVault()),
      askedPassportProvider.overrideWith(_Asked.new),
      documentPickerProvider.overrideWithValue(
          () async => PickedAttachmentFile(name: 'visa.pdf', bytes: _pdf)),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: DocsView(country: country),
          floatingActionButton: const AddDocumentButton(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return container;
  }

  Finder key(String k) => find.byKey(ValueKey(k));
  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Finder inRow(String row, String text) =>
      find.descendant(of: key(row), matching: find.text(text));

  Future<TravelDocument> addToAccount(String user, String nationality,
      {String until = '2033-08-14'}) async {
    final store = TestDocumentServer(db, user, now: () => now).as(user);
    final made = await store.addPassport({
      'fullName': 'Name', 'nationality': nationality, 'number': 'N1', //
      'validUntil': until,
    });
    return store.setFile(made.id, _pdf, name: 'p.pdf');
  }

  Future<List<TravelDocument>> inTrip() => data.watchTrip('t1').first;

  testWidgets('shows each country with what is missing', (tester) async {
    await pump(tester, 'sam');
    expect(find.text('Thailand, Nov 6 – 13, 2027'), findsOneWidget);
    expect(find.text('Vietnam, Nov 14 – 20, 2027'), findsOneWidget);
    expect(find.text('Add passport'), findsNWidgets(2));
    expect(find.text('Is it needed?'), findsNWidgets(2));
    expect(key('passport_offer'), findsNothing, reason: 'Sam does not travel');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a Viewer sees and asks only for their own', (tester) async {
    await pump(tester, 'jo');
    expect(key('docs_traveler_tk'), findsNothing);
    expect(key('rules_VN'), findsNothing);
    expect(data.asked, everyElement('t1 tj'));
    expect(key('add_document'), findsOneWidget);
  });

  testWidgets('a Viewer who is not a traveler sees why nothing is there',
      (tester) async {
    putTrip(makeTrip(userIds: const {'kim': 'tk'}));
    await pump(tester, 'jo');
    expect(find.text('Only Editors can see travel documents'), findsOneWidget);
    expect(data.asked, isEmpty);
    expect(key('add_document'), findsNothing);
  });

  testWidgets('offers the passport of the account once', (tester) async {
    await addToAccount('jo', 'US', until: '2027-11-15');
    await pump(tester, 'jo');
    expect(key('passport_offer'), findsOneWidget);
    expect(find.textContaining('It ends too soon for Vietnam'), findsOneWidget);
    expect(find.textContaining('Kim & Sam can then open it'), findsOneWidget);
    expect(await inTrip(), isEmpty, reason: 'nothing is shared yet');

    await tap(tester, key('offer_use'));
    final copy = (await inTrip()).single;
    expect(copy.isForWholeTrip, isTrue);
    expect(copy.travelerId, 'tj');
    expect(key('passport_offer'), findsNothing);
    expect(find.text('Ends too soon'), findsOneWidget);
  });

  testWidgets('not now is remembered', (tester) async {
    await addToAccount('jo', 'US');
    final container = await pump(tester, 'jo');
    await tap(tester, key('offer_no'));
    expect(key('passport_offer'), findsNothing);
    expect(container.read(askedPassportProvider), contains('t1'));
    expect(await inTrip(), isEmpty);
  });

  testWidgets('two passports for two countries, and back to one',
      (tester) async {
    final us = await addToAccount('kim', 'US');
    final pt = await addToAccount('kim', 'PT');
    await pump(tester, 'kim');
    await tap(tester, key('check_VN_passport_Passport'));
    expect(find.text('Passport for Vietnam'), findsOneWidget);
    await tap(tester, key('pick_${us.id}'));
    await tap(tester, key('use_everywhere'));
    await tap(tester, key('use_passport'));
    expect((await inTrip()).single.countries, ['VN']);

    await tap(tester, key('check_TH_passport_Passport'));
    await tap(tester, key('pick_${pt.id}'));
    expect(find.text('Vietnam now uses the US passport'), findsOneWidget);
    await tap(tester, key('use_passport'));
    expect(inRow('check_TH_passport_Portugal passport', 'Portugal passport'),
        findsOneWidget);
    expect(inRow('check_VN_passport_US passport', 'US passport'),
        findsOneWidget);

    await tap(tester, key('check_VN_passport_US passport'));
    await tap(tester, key('choose_other_passport'));
    await tap(tester, key('pick_${pt.id}'));
    await tap(tester, key('use_everywhere'));
    await tap(tester, key('use_passport'));
    expect((await inTrip()).single.nationality, 'PT');
  });

  testWidgets('taking a passport back leaves it in the account',
      (tester) async {
    final p = await addToAccount('jo', 'US');
    await pump(tester, 'jo');
    await tap(tester, key('offer_use'));
    await tap(tester, key('check_VN_passport_US passport'));
    expect(key('document_change'), findsNothing);
    await tap(tester, key('document_remove'));
    await tap(tester, find.text('Take it back').last);
    expect(await inTrip(), isEmpty);
    expect((await server.as('jo').passports()).single.id, p.id);
    expect(find.text('Add passport'), findsNWidgets(2));
  });

  testWidgets('a coordinator sets a visa need for all trips of the group',
      (tester) async {
    await TestDocumentServer(db, 'kim', now: () => now)
        .use((await addToAccount('kim', 'US')).id, 't1', travelerId: 'tk');
    db.put('trips/t1/entry_rules/VN',
        const EntryRule(country: 'VN', visa: {'US': false}).toMap());
    await pump(tester, 'sam');
    await tap(tester, key('rules_VN'));
    expect(find.text('United States'), findsOneWidget);
    await tap(tester, find.text('Visa needed'));
    await tap(tester, key('rule_months'));
    await tap(tester, key('months_6'));
    await tap(tester, key('rule_entry_form'));
    await tap(tester, key('rule_save'));

    final saved = (await data.watchRules(groupId: 'g1').first)['VN']!;
    expect(saved.visa, {'US': true});
    expect(saved.validMonths, 6);
    expect(saved.otherDocuments, ['Entry form']);
    expect(await data.watchRules(tripId: 't1').first, isEmpty,
        reason: 'or it would hide what was just set');
    expect(inRow('check_VN_visa_Visa', 'Add visa'), findsOneWidget);
    expect(find.text('Add entry form'), findsOneWidget);
  });

  testWidgets('an Owner sets it for their own trip, also for one person',
      (tester) async {
    await pump(tester, 'kim');
    await tap(tester, key('rules_VN'));
    await tap(tester, key('rule_one_person'));
    await tap(tester, key('rule_person_tj'));
    await tap(tester, key('rule_save'));
    expect(await data.watchRules(groupId: 'g1').first, isEmpty);
    expect((await data.watchRules(tripId: 't1').first)['VN']!.visaOfTraveler,
        {'tj': false});
    await tap(tester, key('docs_traveler_tj'));
    expect(find.text('No visa needed'), findsOneWidget);
  });

  testWidgets('what an assistant set is marked until it is saved',
      (tester) async {
    db.put(
        'trip_groups/g1/entry_rules/VN',
        const EntryRule(country: 'VN', visa: {
          'CA': true
        }, toCheck: {
          'CA': 'https://example.gov'
        }).toMap());
    await pump(tester, 'sam');
    await tap(tester, key('rules_VN'));
    expect(key('rule_to_check'), findsOneWidget);
    expect(find.textContaining('Visa, Canada: https://example.gov'),
        findsOneWidget);
    await tap(tester, key('rule_save'));
    final saved = (await data.watchRules(groupId: 'g1').first)['VN']!;
    expect(saved.visa, {'CA': true});
    expect(saved.toCheck, isEmpty);
  });

  testWidgets('adding a visa completes the country', (tester) async {
    db.put('trip_groups/g1/entry_rules/VN',
        const EntryRule(country: 'VN', visaOfTraveler: {}, visa: {'US': true})
            .toMap());
    await TestDocumentServer(db, 'kim', now: () => now)
        .use((await addToAccount('kim', 'US')).id, 't1', travelerId: 'tk');
    await pump(tester, 'sam');
    await tap(tester, key('check_VN_visa_Visa'));
    expect(find.text('Add travel document'), findsOneWidget);
    await tap(tester, key('document_pick'));
    await tap(tester, key('document_save'));
    final visa =
        (await inTrip()).singleWhere((d) => d.kind == TravelDocumentKind.visa);
    expect(visa.countries, ['VN']);
    expect((visa.travelerId, visa.hasFile), ('tk', true));
    expect(inRow('check_VN_visa_Visa', 'Visa'), findsOneWidget);
    expect(find.text('Add visa'), findsNothing);
  });

  testWidgets('a document of another kind shows in both its countries',
      (tester) async {
    await pump(tester, 'kim');
    await tap(tester, key('add_document'));
    await tap(tester, key('document_kind'));
    await tap(tester, key('kind_Another document'));
    await tap(tester, key('document_save'));
    expect(find.text('Give it a name'), findsOneWidget);
    await tester.enterText(key('document_title'), 'Travel permit');
    await tap(tester, key('document_in_TH'));
    await tap(tester, key('document_in_VN'));
    await tap(tester, key('document_for_tj'));
    await tap(tester, key('document_save'));
    await tap(tester, key('docs_traveler_tj'));
    expect(find.text('Travel permit'), findsNWidgets(2));
  });

  testWidgets('says once who else can open a passport now', (tester) async {
    await TestDocumentServer(db, 'jo', now: () => now)
        .use((await addToAccount('jo', 'US')).id, 't1', travelerId: 'tj');
    await pump(tester, 'jo');
    expect(key('new_readers'), findsNothing);

    putTrip(makeTrip(members: {
      'kim': MemberRole.owner,
      'sam': MemberRole.editor,
      'ana': MemberRole.editor,
      'jo': MemberRole.viewer,
    }));
    await tester.pumpWidget(const SizedBox());
    await pump(tester, 'jo');
    expect(find.textContaining('can now open your passport'), findsOneWidget);
    await tap(tester, key('new_readers_ok'));
    expect(key('new_readers'), findsNothing);
  });

  testWidgets('a passport among the attachments moves here, one at a time',
      (tester) async {
    const path = 'trips/t1/attachments/1_passport.pdf';
    final link = db.linkFor(path);
    db.files[path] = _pdf;
    putTrip(makeTrip().copyWith(attachments: [
      'Passport Jo|$link',
      'https://a.b/map.pdf',
    ], attachmentMeta: {
      AttachmentMeta.keyFor(link):
          const AttachmentMeta(category: AttachmentCategory.idPassport),
      AttachmentMeta.keyFor('https://a.b/map.pdf'):
          const AttachmentMeta(category: AttachmentCategory.visa),
    }));
    final container = await pump(tester, 'kim');
    // The other one is only a link to somewhere else
    expect(find.text('Move 1 passport or visa here?'), findsOneWidget);
    await tap(tester, find.text('Move'));
    expect(find.text('Choose whose it is'), findsOneWidget);
    await tap(tester, key('move_for_tj_t1'));
    await tap(tester, key('move_t1'));
    final moved = (await inTrip()).single;
    expect((moved.isPassport, moved.travelerId, moved.hasFile), (true, 'tj', true));
    expect(db.files, isNot(contains(path)), reason: 'the old link is dead');
    expect(db.docs['trips/t1']!.data['attachments'], ['https://a.b/map.pdf']);

    trip = Trip.fromMap(db.docs['trips/t1']!.data);
    container.invalidate(activeTripProvider);
    await tester.pumpAndSettle();
    expect(find.textContaining('No passports or visas are left'),
        findsOneWidget);
  });

  testWidgets('Viewers are not asked to move anything', (tester) async {
    final link = db.linkFor('trips/t1/attachments/1_passport.pdf');
    putTrip(makeTrip().copyWith(attachments: [
      link
    ], attachmentMeta: {
      AttachmentMeta.keyFor(link):
          const AttachmentMeta(category: AttachmentCategory.idPassport),
    }));
    await pump(tester, 'jo');
    expect(key('move_documents'), findsNothing);
  });

  testWidgets('without countries it leads to choosing them', (tester) async {
    await pump(tester, 'kim', countries: const []);
    expect(find.text('No countries yet'), findsOneWidget);
    expect(find.text('Choose countries'), findsOneWidget);
  });

  testWidgets('opens at a country, also with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, 'sam', size: const Size(360, 640), country: 'VN');
    final top = tester.getTopLeft(find.textContaining('Vietnam, Nov')).dy;
    expect(top, inInclusiveRange(0, 639));
    expect(tester.takeException(), isNull);
  });
}
