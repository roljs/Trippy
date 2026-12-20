import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/offline/attachment_cache_service.dart';

void main() {
  group('TripStage', () {
    TripStage on(DateTime today) => TripStage.forDates(
          today: today,
          start: DateTime(2026, 3, 1, 9),
          end: DateTime(2026, 3, 5),
        );

    test('changes the day before the trip and the day after it', () {
      expect(on(DateTime(2026, 2, 27, 23, 59)), TripStage.planning);
      expect(on(DateTime(2026, 2, 28)), TripStage.inTrip);
      expect(on(DateTime(2026, 3, 5, 23, 59)), TripStage.inTrip);
      expect(on(DateTime(2026, 3, 6)), TripStage.postTrip);
    });
  });

  group('AttachmentMeta', () {
    const url = 'https://example.com/visa.pdf';
    final meta = <String, AttachmentMeta>{}.withMeta(
      'My visa|$url',
      const AttachmentMeta(
        category: AttachmentCategory.visa,
        isPinned: true,
        mimeType: 'application/pdf',
      ),
    );
    final now = DateTime(2026, 3, 1);

    test('follows the URL, not the label, and shares the cache key', () {
      expect(meta.of('Renamed|$url').isPinned, isTrue);
      expect(meta.of('https://example.com/other.pdf').isPinned, isFalse);
      expect(meta.keys.single, AttachmentCacheService.hashKey(url));
      expect(meta.keepFor(['Renamed|$url']), meta);
      expect(meta.keepFor(const []), isEmpty);
    });

    test('tolerates unknown or malformed stored values', () {
      expect(AttachmentMeta.mapFrom('nonsense'), isEmpty);
      expect(AttachmentMeta.mapFrom({'a': 1}), isEmpty);
      final parsed = AttachmentMeta.mapFrom({
        'a': {'category': 'from_the_future', 'isPinned': 'yes'},
      })['a']!;
      expect(parsed, const AttachmentMeta());
    });

    test('unpinning is written out, because saves are merged', () {
      expect(const AttachmentMeta().toMap(), {'isPinned': false});
    });

    final trip = Trip(
      id: 't', title: 'T', destination: 'D', startDate: now, endDate: now,
      ownerId: 'u', inviteCode: 'TRP-1', members: const {'u': MemberRole.owner},
      attachments: const [url], createdAt: now, updatedAt: now,
    );
    final stay = Stay(
      id: 's', tripId: 't', type: StayType.hotel, name: 'H',
      checkInDate: now, checkOutDate: now, attachments: const [url],
    );
    final flight = Flight(
      id: 'f', tripId: 't', airline: 'TAP', flightNumber: '1',
      departureAirport: 'JFK', arrivalAirport: 'LIS',
      departureTime: now, arrivalTime: now, attachments: const [url],
    );
    final activity = Activity(
      id: 'a', tripId: 't', date: now, startTime: '10:00', title: 'A',
      attachments: const [url],
    );
    final details = GroupPartyDetails(
      partyTripId: 't', partyDisplayName: 'P', groupId: 'g',
      itemType: GroupItemType.stay, itemId: 's', attachments: const [url],
      updatedAt: now,
    );

    final cases = <String, (Map<String, dynamic>, Map<String, dynamic>,
        Map<String, AttachmentMeta> Function(Map<String, dynamic>))>{
      'Trip': (trip.toMap(), trip.copyWith(attachmentMeta: meta).toMap(),
          (m) => Trip.fromMap(m).attachmentMeta),
      'Stay': (stay.toMap(), stay.copyWith(attachmentMeta: meta).toMap(),
          (m) => Stay.fromMap(m).attachmentMeta),
      'Flight': (flight.toMap(), flight.copyWith(attachmentMeta: meta).toMap(),
          (m) => Flight.fromMap(m).attachmentMeta),
      'Activity': (
        activity.toMap(),
        activity.copyWith(attachmentMeta: meta).toMap(),
        (m) => Activity.fromMap(m).attachmentMeta,
      ),
      'GroupPartyDetails': (
        details.toMap(),
        details.copyWith(attachmentMeta: meta).toMap(),
        (m) => GroupPartyDetails.fromMap(m).attachmentMeta,
      ),
    };
    cases.forEach((name, data) {
      final (legacy, tagged, read) = data;
      test('$name: old documents are unchanged, new ones round-trip', () {
        expect(legacy.containsKey('attachmentMeta'), isFalse);
        expect(read(legacy), isEmpty);
        expect(read(tagged), meta);
        expect(tagged['attachments'], [url]);
      });
    });
  });
}
