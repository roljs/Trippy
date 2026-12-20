import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/mcp/firestore_rest_client.dart';
import 'package:trippy/mcp/trippy_mcp_service.dart';
import 'package:trippy/models/models.dart';
import '../helpers/group_trip_fixtures.dart';

PhotoAlbum album(
  String id, {
  String trip = 'mine',
  String? group,
  bool primary = false,
  int minute = 0,
}) =>
    PhotoAlbum(
      id: id,
      title: 'Album $id',
      provider: PhotoProviderType.googlePhotos,
      webUrl: 'https://photos.app.goo.gl/$id',
      ownerTripId: trip,
      ownerUserId: me,
      isPrimary: primary,
      groupId: group,
      createdAt: DateTime(2027, 1, 1, 0, minute),
      updatedAt: DateTime(2027, 1, 1, 0, minute),
    );

ConsolidatedPhotoItem photo(String id, DateTime? at) => ConsolidatedPhotoItem(
      id: id,
      thumbnailUrl: 't',
      fullUrl: 'f',
      capturedAt: at,
    );

class _FakeFirestore extends FirestoreRestClient {
  _FakeFirestore() : super(projectId: 'demo');

  @override
  Future<List<PhotoAlbum>?> getPhotoAlbums({
    String? tripId,
    String? groupId,
  }) async =>
      [album('a'), album('b', primary: true)];
}

void main() {
  test('an album survives being stored and read back', () {
    final original = PhotoAlbum(
      id: 'a',
      title: 'Lisbon',
      provider: PhotoProviderType.oneDrive,
      webUrl: 'https://1drv.ms/f/x',
      externalAlbumId: 'drive/item',
      ownerTripId: 't',
      ownerUserId: 'u',
      ownerPartyName: 'Maya',
      isPrimary: true,
      groupId: 'g',
      createdAt: DateTime(2027),
      updatedAt: DateTime(2028),
    );
    expect(original.toMap()['isSharedWithGroup'], isTrue);
    final read = PhotoAlbum.fromMap(original.toMap(), groupId: 'g');
    expect(read.toMap(), original.toMap());
    expect(read.groupId, 'g');
    expect(
      PhotoAlbum.fromMap({'provider': 'something new'}).provider,
      PhotoProviderType.other,
    );
  });

  test('providers are recognised from their links', () {
    const links = {
      'https://photos.app.goo.gl/abc': PhotoProviderType.googlePhotos,
      'https://photos.google.com/share/x': PhotoProviderType.googlePhotos,
      'https://drive.google.com/drive/folders/x': PhotoProviderType.googleDrive,
      'https://adobe.ly/x': PhotoProviderType.lightroom,
      'https://1drv.ms/f/x': PhotoProviderType.oneDrive,
      'https://www.icloud.com/sharedalbum/#x': PhotoProviderType.iCloud,
      'https://www.amazon.co.uk/photos/share/x': PhotoProviderType.amazonPhotos,
      'https://notamazon.com/x': null,
      'https://evil-icloud.com/x': null,
    };
    for (final MapEntry(key: url, value: provider) in links.entries) {
      expect(PhotoProviderType.fromUrl(url), provider, reason: url);
    }
  });

  test('only https links are accepted', () {
    expect(PhotoAlbum.isValidUrl('https://photos.app.goo.gl/x'), isTrue);
    for (final bad in ['', 'http://a.com', 'javascript:alert(1)', 'https://x']) {
      expect(PhotoAlbum.isValidUrl(bad), isFalse, reason: bad);
    }
  });

  test('the group primary album comes first', () {
    final sorted = [
      album('late', minute: 9),
      album('own', primary: true, minute: 8),
      album('group', group: 'g', primary: true, minute: 1),
      album('early'),
    ].sortedForHub;
    expect(sorted.map((a) => a.id), ['group', 'early', 'own', 'late']);
  });

  test('photos are grouped by trip day in the order they were taken', () {
    final days = PhotoDay.group(
      [
        photo('d3', DateTime(2027, 5, 4, 23, 59)),
        photo('none', null),
        photo('d1b', DateTime(2027, 5, 2, 18)),
        photo('after', DateTime(2027, 6, 1)),
        photo('d1a', DateTime(2027, 5, 2)),
        photo('before', DateTime(2027, 4, 1)),
      ],
      tripStart: DateTime(2027, 5, 2),
      tripEnd: DateTime(2027, 5, 8),
    );
    expect(
      {for (final d in days) d.label: d.photos.map((p) => p.id).join(',')},
      {
        'Before the trip': 'before',
        'Day 1': 'd1a,d1b',
        'Day 3': 'd3',
        'After the trip': 'after',
        'Date unknown': 'none',
      },
    );
    expect(days[1].date, DateTime(2027, 5, 2));
  });

  group('repository', () {
    late MockTripRepository repo;
    Future<List<String>> inGroup() async => [
          for (final a in await repo.watchGroupPhotoAlbums('g').first) a.id,
        ];
    Future<List<String>> onTrip(String trip) async => [
          for (final a in await repo.watchTripPhotoAlbums(trip).first) a.id,
        ];

    setUp(() async {
      repo = UserScopedTripRepository();
      await repo.createTripGroup(group: buildGroup('g'));
      await repo.link('g', buildTrip('mine', me), 'Me');
      await repo.link('g', buildTrip('hers', maya), 'Maya');
    });

    test('sharing an album moves it to the group and back', () async {
      await repo.savePhotoAlbum(album('a'));
      expect(await onTrip('mine'), ['a']);
      await repo.savePhotoAlbum(album('a', group: 'g'), previous: album('a'));
      expect(await onTrip('mine'), isEmpty);
      expect(await inGroup(), ['a']);
    });

    test('only one album of a group is primary', () async {
      final a = album('a', group: 'g', primary: true);
      final b = album('b', group: 'g');
      await repo.savePhotoAlbum(a);
      await repo.savePhotoAlbum(b);
      await repo.setPrimaryPhotoAlbum(b, siblings: [a, b]);
      final now = await repo.watchGroupPhotoAlbums('g').first;
      expect({for (final x in now) x.id: x.isPrimary}, {'a': false, 'b': true});
    });

    test('a party that leaves takes its albums with it', () async {
      await repo.savePhotoAlbum(album('a', group: 'g'));
      await repo.savePhotoAlbum(album('m', trip: 'hers', group: 'g'));
      await repo.leaveTripGroup(groupId: 'g', tripId: 'hers');
      expect(await inGroup(), ['a']);
      expect(await onTrip('hers'), ['m']);
    });

    test('deleting the group gives its albums back', () async {
      await repo.savePhotoAlbum(album('a', group: 'g'));
      await repo.deleteOrDissolveTripGroup('g');
      expect(await onTrip('mine'), ['a']);
    });
  });

  test('assistants see the albums linked to a trip', () async {
    final service = TrippyMcpService(
      projectId: 'demo',
      firestore: _FakeFirestore(),
      preconfiguredPats: {
        'trippy_pat_test': {
          'userId': 'sample_user',
          'userEmail': 'sample@example.com',
        },
      },
    );
    await service.executeTool(
        'trippy_authenticate', {'apiKey': 'trippy_pat_test'});
    final created = await service.executeTool('trippy_create_trip', {
      'title': 'Lisbon',
      'destination': 'Lisbon',
      'startDate': '2027-05-02',
      'endDate': '2027-05-08',
    });
    final id = RegExp(r'trip_[0-9a-f]{8}').firstMatch('$created')!.group(0);
    final details =
        await service.executeTool('trippy_get_trip_details', {'tripId': id});
    final text = '$details';
    expect(text, contains('photoAlbums'));
    expect(text.indexOf('Album b'), lessThan(text.indexOf('Album a')));
    expect(text, contains('https://photos.app.goo.gl/a'));
  });
}
