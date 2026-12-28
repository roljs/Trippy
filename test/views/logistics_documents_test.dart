import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/travel_documents.dart';
import 'package:trippy/state/travel_wallet_providers.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/coordination/logistics_screen.dart';
import 'package:trippy/views/documents/docs_view.dart';

import '../helpers/account.dart';
import '../helpers/group_trip_fixtures.dart';
import '../helpers/memory_firestore.dart';
import '../helpers/travel_documents.dart';

DateTime at(int day, [int hour = 0]) => DateTime(2027, 5, day, hour);

/// Trips are May 2 to 8, 2027: Portugal, and for Maya also Morocco
void main() {
  late UserScopedTripRepository repo;
  late MemoryFirestore db;
  late TestDocumentServer server;
  final now = DateTime(2027, 3, 1);

  Finder key(String value) => find.byKey(ValueKey(value));
  Finder inside(String of, Finder what) =>
      find.descendant(of: key(of), matching: what);

  void put(String trip, String id, TravelDocumentKind kind,
      {required String traveler,
      List<String> countries = const [],
      bool everywhere = false,
      String? nationality,
      DateTime? until}) {
    final d = TravelDocument(
      id: id,
      tripId: trip,
      kind: kind,
      travelerId: traveler,
      countries: countries,
      isForWholeTrip: everywhere,
      nationality: nationality,
      validUntil: until ?? DateTime(2030),
      fileName: 'a.pdf',
      fileType: 'application/pdf',
      updatedAt: now,
    );
    db.put('trips/$trip/travel_documents/$id', d.toMap());
  }

  void rule(EntryRule rule) =>
      db.put('trip_groups/g/entry_rules/${rule.country}', rule.toMap());

  setUp(() async {
    repo = UserScopedTripRepository();
    db = MemoryFirestore();
    await seedCoordinated(repo, travelers: ['Kim', 'Maya']);
    for (final t in ['t_kim', 't_maya']) {
      await repo.updateDayCountries(t, {
        for (var d = 2; d <= 8; d++)
          at(d): [t == 't_maya' && d >= 6 ? 'MA' : 'PT'],
      });
    }
    await repo.addStay(Stay(
      id: 's',
      tripId: 't_maya',
      name: 'Baixa Hotel',
      type: StayType.hotel,
      checkInDate: at(2),
      checkOutDate: at(6),
      confirmationCode: 'X',
    ));
  });

  /// Kim is complete. Maya's passport ends too soon for Morocco, where she
  /// needs a visa.
  void seedDocuments() {
    put('t_kim', 'kp', TravelDocumentKind.passport,
        traveler: 'p_kim', everywhere: true, nationality: 'US');
    put('t_maya', 'mp', TravelDocumentKind.passport,
        traveler: 'p_maya',
        everywhere: true,
        nationality: 'US',
        until: DateTime(2027, 7, 1));
    rule(const EntryRule(country: 'PT', visa: {'US': false}, validMonths: 0));
    rule(const EntryRule(country: 'MA', visa: {'US': true}, validMonths: 6));
  }

  Future<ProviderContainer> pump(WidgetTester tester, String? view,
      {Size size = const Size(360, 1400), String userId = me}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    server = TestDocumentServer(db, userId, now: () => now);
    final container = ProviderContainer(overrides: [
      authServiceProvider.overrideWithValue(SignedInForTests()),
      tripRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue(userId),
      currentTimeProvider.overrideWithValue(now),
      travelDocumentServerProvider.overrideWithValue(server),
      travelDocumentDataProvider.overrideWithValue(TestDocumentData(server)),
      documentVaultProvider.overrideWithValue(MemoryVault()),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: LogisticsScreen(groupId: 'g'))));
    await tester.pumpAndSettle();
    if (view != null) await tapKey(tester, 'logistics_$view');
    return container;
  }

  testWidgets('countries on a phone: a check, a number, or nothing',
      (tester) async {
    seedDocuments();
    await pump(tester, 'countries');
    expect(find.text('2 documents not ready'), findsOneWidget);
    expect(find.text('2 countries, 2 people'), findsOneWidget);
    expect(inside('cell_PT_p_kim', find.byIcon(Icons.check_rounded)),
        findsOneWidget);
    expect(inside('cell_MA_p_maya', find.text('2')), findsOneWidget);
    // Kim does not go to Morocco
    expect(tester.widget<InkWell>(key('cell_MA_p_kim')).onTap, isNull);
    expect(inside('cell_MA_p_kim', find.byType(Text)), findsNothing);
  });

  testWidgets('a cell lists the documents, opens Docs there, and back',
      (tester) async {
    seedDocuments();
    await pump(tester, 'countries');
    await tapKey(tester, 'cell_MA_p_maya');
    expect(find.text('Maya in Morocco'), findsOneWidget);
    expect(find.textContaining('2 documents not ready'), findsNWidgets(2));
    await tapKey(tester, 'open_docs');
    final docs = tester.widget<TripDocsScreen>(find.byType(TripDocsScreen));
    expect((docs.travelerId, docs.country), ('p_maya', 'MA'));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(key('countries_table'), findsOneWidget);
  });

  testWidgets('a country asks whose Docs to open', (tester) async {
    seedDocuments();
    await pump(tester, 'countries');
    await tapKey(tester, 'table_row_Portugal');
    expect(find.text('Whose Docs do you want to open?'), findsOneWidget);
    expect(key('person_p_kim'), findsOneWidget);
    await tapKey(tester, 'person_p_maya');
    final docs = tester.widget<TripDocsScreen>(find.byType(TripDocsScreen));
    expect((docs.travelerId, docs.country), ('p_maya', 'PT'));
  });

  testWidgets('countries in a wide window: every document in words',
      (tester) async {
    seedDocuments();
    await pump(tester, 'countries', size: const Size(1200, 900));
    expect(find.text('US passport ends too soon'), findsOneWidget);
    expect(find.text('Visa missing'), findsOneWidget);
    expect(find.text('No visa needed'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an added visa shows in all three views', (tester) async {
    seedDocuments();
    await pump(tester, null);
    expect(find.text('2 travel documents aren\'t ready'), findsOneWidget);
    put('t_maya', 'v', TravelDocumentKind.visa,
        traveler: 'p_maya', countries: ['MA']);
    server.changed();
    await tester.pumpAndSettle();
    expect(find.text('1 travel document isn\'t ready'), findsOneWidget);
    await tapKey(tester, 'logistics_countries');
    expect(inside('cell_MA_p_maya', find.text('1')), findsOneWidget);
    await tapKey(tester, 'logistics_documents');
    expect(inside('docs_visas_p_maya', find.byIcon(Icons.check_rounded)),
        findsOneWidget);
    expect(inside('docs_passports_p_maya', find.text('1')), findsOneWidget);
  });

  testWidgets('documents: visas and confirmations that are missing',
      (tester) async {
    seedDocuments();
    await pump(tester, 'documents');
    expect(find.text('3 documents not ready'), findsOneWidget);
    expect(find.text('2 travel documents, 1 for bookings'), findsOneWidget);
    expect(inside('docs_visas_p_maya', find.text('1')), findsOneWidget);
    expect(inside('docs_stays_p_maya', find.text('1')), findsOneWidget);
    expect(inside('docs_stays_p_kim', find.text('–')), findsOneWidget);
    expect(inside('docs_passports_p_kim', find.byIcon(Icons.check_rounded)),
        findsOneWidget);
    await tapKey(tester, 'docs_stays_p_maya');
    expect(find.text('Baixa Hotel'), findsOneWidget);
    await tester.tapAt(const Offset(180, 10));
    await tester.pumpAndSettle();
    await tapKey(tester, 'docs_visas_p_maya');
    expect(find.text('Visa, Morocco'), findsOneWidget);
    await tapKey(tester, 'missing_0');
    final docs = tester.widget<TripDocsScreen>(find.byType(TripDocsScreen));
    expect((docs.travelerId, docs.country), ('p_maya', 'MA'));
  });

  testWidgets('Overview is quiet until the group uses travel documents',
      (tester) async {
    await pump(tester, null, size: const Size(1200, 900));
    expect(find.textContaining('travel document'), findsNothing);
    expect(find.text('None added yet'), findsNWidgets(2));
  });

  testWidgets('what a country needs is saved for the group', (tester) async {
    seedDocuments();
    await pump(tester, 'countries');
    await tapKey(tester, 'country_needs');
    await tapKey(tester, 'needs_MA');
    expect(find.textContaining('Morocco'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a trip that is not coordinated has no column, only a note',
      (tester) async {
    seedDocuments();
    final leo = buildTrip('t_leo', 'leo')
        .copyWith(travelers: const [Traveler(id: 'p_leo', name: 'Leo')]);
    await repo.createTrip(leo);
    await repo.linkTripToGroup(
        groupId: 'g',
        trip: leo,
        partyDisplayName: 'Leo',
        partyColorHex: '#2563EB');
    put('t_leo', 'lp', TravelDocumentKind.passport,
        traveler: 'p_leo', everywhere: true, nationality: 'US');
    final c = await pump(tester, 'countries');
    expect(key('documents_hidden'), findsOneWidget);
    expect(find.text('Without Leo'), findsOneWidget);
    expect(key('cell_PT_p_leo'), findsNothing);
    final data = c.read(travelDocumentDataProvider) as TestDocumentData;
    expect(data.asked, isNot(contains(startsWith('t_leo'))));
  });

  testWidgets('large text on a small phone', (tester) async {
    seedDocuments();
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, 'countries', size: const Size(320, 640));
    expect(tester.takeException(), isNull);
    await tapKey(tester, 'logistics_documents');
    expect(tester.takeException(), isNull);
  });
}
