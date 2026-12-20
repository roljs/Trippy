import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/state/group_trip_providers.dart';
import 'package:trippy/state/travel_wallet_providers.dart';
import 'package:trippy/state/trip_providers.dart';
import '../helpers/group_trip_fixtures.dart';

void main() {
  // The trip runs from 2 to 8 May 2027.
  late MockTripRepository repo;

  Future<ProviderContainer> start(DateTime now) async {
    final container = ProviderContainer(overrides: [
      tripRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue(me),
      currentTimeProvider.overrideWithValue(now),
    ]);
    addTearDown(container.dispose);
    container.listen(activeTripStageProvider, (_, _) {});
    container.listen(walletSpotlightProvider, (_, _) {});
    container.read(activeTripIdProvider.notifier).selectTrip('mine');
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    return container;
  }

  setUp(() => repo = UserScopedTripRepository());

  Flight flight(DateTime departure) => Flight(
        id: 'f1',
        tripId: 'mine',
        airline: 'TAP',
        flightNumber: '1',
        departureAirport: 'JFK',
        arrivalAirport: 'LIS',
        departureTime: departure,
        arrivalTime: departure.add(const Duration(hours: 7)),
        attachments: const ['Pass|https://example.com/pass.pdf'],
      );

  test('relevance: flights within 24 h, tonight\'s stay, today\'s activity', () {
    final now = DateTime(2027, 5, 2, 12);
    bool flies(DateTime t) => isFlightRelevantNow(flight(t), now);
    expect(flies(DateTime(2027, 5, 2, 6)), isTrue, reason: 'left today');
    expect(flies(DateTime(2027, 5, 3, 11)), isTrue, reason: 'in 23 h');
    expect(flies(DateTime(2027, 5, 1, 20)), isTrue, reason: 'landed today');
    expect(flies(DateTime(2027, 5, 3, 13)), isFalse, reason: 'in 25 h');
    expect(flies(DateTime(2027, 5, 1, 6)), isFalse, reason: 'yesterday');

    bool sleeps(int from, int to) => isStayRelevantNow(
          Stay(
            id: 's',
            tripId: 'mine',
            type: StayType.hotel,
            name: 'H',
            checkInDate: DateTime(2027, 5, from, 15),
            checkOutDate: DateTime(2027, 5, to, 11),
          ),
          now,
        );
    expect(sleeps(2, 4), isTrue);
    expect(sleeps(1, 4), isTrue);
    expect(sleeps(1, 2), isFalse, reason: 'checking out today');
    expect(sleeps(3, 4), isFalse);
  });

  test('own documents get default types, and pins join the spotlight',
      () async {
    const visa = 'Visa|https://example.com/visa.pdf';
    await repo.createTrip(buildTrip('mine', me).copyWith(
      attachments: const [visa, 'Map|https://example.com/map.pdf'],
      attachmentMeta: <String, AttachmentMeta>{}.withMeta(
        visa,
        const AttachmentMeta(category: AttachmentCategory.visa, isPinned: true),
      ),
    ));
    await repo.addFlight(flight(DateTime(2027, 5, 2, 9)));
    await repo.addActivity(Activity(
      id: 'a1',
      tripId: 'mine',
      date: DateTime(2027, 5, 6),
      startTime: '10:00',
      title: 'Museum',
      attachments: const ['Tickets|https://example.com/t.pdf'],
    ));

    final container = await start(DateTime(2027, 5, 1, 12));
    expect(container.read(activeTripStageProvider), TripStage.inTrip);
    expect(
      {
        for (final d in container.read(activeTripWalletDocumentsProvider))
          d.title: (d.category, d.section),
      },
      {
        'Pass': (AttachmentCategory.boardingPass, WalletSection.flights),
        'Visa': (AttachmentCategory.visa, WalletSection.ids),
        'Tickets': (AttachmentCategory.ticket, WalletSection.tickets),
        'Map': (AttachmentCategory.other, WalletSection.tripDocs),
      },
    );
    expect(
      container.read(walletSpotlightProvider).map((d) => d.title),
      ['Pass', 'Visa'],
    );
  });

  test('a document marked Other leaves the section of its item', () async {
    await repo.createTrip(buildTrip('mine', me));
    final pass = flight(DateTime(2027, 5, 2, 9));
    await repo.addFlight(pass.copyWith(
      attachmentMeta: pass.attachmentMeta.withMeta(pass.attachments.first,
          const AttachmentMeta(category: AttachmentCategory.other)),
    ));
    final container = await start(DateTime(2027, 5, 1, 12));
    expect(
      container.read(activeTripWalletDocumentsProvider).single.section,
      WalletSection.tripDocs,
    );
  });

  test('the stage follows the trip dates', () async {
    await repo.createTrip(buildTrip('mine', me));
    for (final (day, stage) in [
      (DateTime(2027, 4, 30, 23), TripStage.planning),
      (DateTime(2027, 5, 1), TripStage.inTrip),
      (DateTime(2027, 5, 8, 23), TripStage.inTrip),
      (DateTime(2027, 5, 9), TripStage.postTrip),
    ]) {
      final container = await start(day);
      expect(container.read(activeTripStageProvider), stage, reason: '$day');
    }
  });

  group('in a group', () {
    setUp(() async {
      await repo.createTripGroup(group: buildGroup('g1'));
      await repo.link('g1', buildTrip('mine', me), 'Us');
      await repo.link('g1', buildTrip('theirs', maya), 'Maya');
      await repo.addGroupStay('g1', 'theirs', 'house');
    });

    GroupPartyDetails details(String tripId, String party, bool shared) =>
        GroupPartyDetails(
          partyTripId: tripId,
          partyDisplayName: party,
          groupId: 'g1',
          itemType: GroupItemType.stay,
          itemId: 'house',
          isSharedWithGroup: shared,
          attachments: ['$party room|https://example.com/$tripId.pdf'],
          attachmentMeta: <String, AttachmentMeta>{}.withMeta(
            'https://example.com/$tripId.pdf',
            const AttachmentMeta(isPinned: true),
          ),
          updatedAt: DateTime(2027, 4, 1),
        );

    test('adds group items, own details and what others shared', () async {
      await repo.saveGroupPartyDetails(details('mine', 'Us', false));
      await repo.saveGroupPartyDetails(details('theirs', 'Maya', true));
      final container = await start(DateTime(2027, 5, 7));
      final docs = {
        for (final d in container.read(activeTripWalletDocumentsProvider))
          d.title: d,
      };

      expect(docs.keys, unorderedEquals(['Booking.pdf', 'Us room', 'Maya room']));
      expect(docs['Booking.pdf']!.isFromGroup, isTrue);
      expect(docs['Booking.pdf']!.canEdit, isFalse);
      expect(docs['Us room']!.ownerName, isNull);
      expect(docs['Us room']!.canEdit, isTrue);
      expect(docs['Maya room']!.ownerName, 'Maya');
      expect(docs['Maya room']!.canEdit, isFalse);
      expect(docs['Maya room']!.isPinned, isFalse, reason: 'it is her pin');
      expect(
        container.read(walletSpotlightProvider).map((d) => d.title),
        ['Us room'],
      );
    });

    test('leaves out private details and items the party opted out of',
        () async {
      await repo.saveGroupPartyDetails(details('theirs', 'Maya', false));
      expect(
        (await start(DateTime(2027, 5, 7)))
            .read(activeTripWalletDocumentsProvider)
            .map((d) => d.title),
        ['Booking.pdf'],
      );
      await repo.setGroupItemParticipation(
        groupId: 'g1',
        itemType: GroupItemType.stay,
        itemId: 'house',
        partyTripId: 'mine',
        isParticipating: false,
      );
      final container = await start(DateTime(2027, 5, 7));
      expect(container.read(activeGroupStaysProvider), isNotEmpty);
      expect(container.read(activeTripWalletDocumentsProvider), isEmpty);
    });
  });
}
