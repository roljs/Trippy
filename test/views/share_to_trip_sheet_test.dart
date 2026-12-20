import 'dart:async';
import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/data/repositories/mock_trip_repository.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/offline/offline_sync_service.dart';
import 'package:trippy/services/photos/photo_provider_adapter.dart';
import 'package:trippy/services/photos/shared_photo_receiver.dart';
import 'package:trippy/state/photo_hub_providers.dart';
import 'package:trippy/state/travel_wallet_providers.dart';
import 'package:trippy/state/trip_providers.dart';
import 'package:trippy/views/common/app_nav_scaffold.dart';
import 'package:trippy/views/photos/photo_hub_screen.dart';
import 'package:trippy/views/photos/share_to_trip_sheet.dart';
import '../helpers/group_trip_fixtures.dart';

class _FakeAdapter extends LinkOnlyPhotoAdapter {
  _FakeAdapter(super.provider);

  bool connected = true;
  List<ConsolidatedPhotoItem> photos = [];
  final uploads = <String>[];
  Completer<void>? gate;
  int? failAt;

  @override
  bool get supportsDirectUpload => true;

  @override
  bool get supportsConsolidatedFeed => true;

  @override
  Future<bool> isConnected() async => connected;

  @override
  Future<void> connectOAuth() async => connected = true;

  @override
  Future<List<ExternalAlbumSummary>> listUserAlbums() async => const [
        ExternalAlbumSummary(
          id: 'ext',
          title: 'From my account',
          webUrl: 'https://lightroom.adobe.com/libraries/c/albums/ext',
        ),
      ];

  @override
  Future<List<ConsolidatedPhotoItem>> fetchAlbumPhotos(String id) async =>
      photos;

  @override
  Future<void> uploadPhotos({
    required String externalAlbumId,
    required List<XFile> files,
    void Function(int completed, int total)? onProgress,
  }) async {
    for (final (i, file) in files.indexed) {
      if (i == failAt) throw const PhotoServiceException('No space left.');
      uploads.add(file.name);
      onProgress?.call(i + 1, files.length);
      await gate?.future;
    }
  }
}

void main() {
  late MockTripRepository repo;
  late _FakeAdapter lightroom;

  PhotoAlbum album(
    String id,
    PhotoProviderType provider, {
    String trip = 'mine',
    String? group,
    String? external,
    String? party,
    bool primary = false,
  }) =>
      PhotoAlbum(
        id: id,
        title: 'Album $id',
        provider: provider,
        webUrl: 'https://example.com/$id',
        externalAlbumId: external,
        ownerTripId: trip,
        ownerUserId: me,
        ownerPartyName: party,
        isPrimary: primary,
        groupId: group,
        createdAt: DateTime(2027),
        updatedAt: DateTime(2027),
      );

  // Trips run from 2 to 8 May 2027.
  setUp(() async {
    repo = UserScopedTripRepository();
    lightroom = _FakeAdapter(PhotoProviderType.lightroom);
    await repo.createTrip(buildTrip('mine', me, title: 'Lisbon with friends'));
  });

  Future<ProviderContainer> pump(
    WidgetTester tester,
    Widget home, {
    Size size = mobile,
    DateTime? now,
    String active = 'mine',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      tripRepositoryProvider.overrideWithValue(repo),
      currentUserIdProvider.overrideWithValue(me),
      currentTimeProvider.overrideWithValue(now ?? DateTime(2027, 5, 4)),
      photoAdaptersProvider.overrideWithValue({
        for (final type in PhotoProviderType.values)
          type: type == PhotoProviderType.lightroom
              ? lightroom
              : LinkOnlyPhotoAdapter(type),
      }),
    ]);
    addTearDown(container.dispose);
    container.read(activeTripIdProvider.notifier).selectTrip(active);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: home),
    ));
    await tester.pumpAndSettle();
    return container;
  }

  Finder key(String value) => find.byKey(ValueKey(value));

  /// Read in real time: a stream does not finish on the test clock.
  Future<List<PhotoAlbum>> stored(WidgetTester tester) async =>
      (await tester.runAsync(
          () => repo.watchTripPhotoAlbums('mine').first))!;

  Widget sheetHost([int photos = 3]) => Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => ShareToTripSheet.show(context, [
              for (var i = 0; i < photos; i++)
                XFile.fromData(Uint8List(1), name: '$i.jpg', path: '$i.jpg'),
            ]),
            child: const Text('share'),
          ),
        ),
      );

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.text('share'));
    await tester.pumpAndSettle();
  }

  group('Share to trip', () {
    testWidgets('uploads to the connected album with live progress',
        (tester) async {
      await repo.savePhotoAlbum(album('lr', PhotoProviderType.lightroom,
          external: 'ext', primary: true));
      await pump(tester, sheetHost());
      await openSheet(tester);
      expect(find.text('Add 3 photos to a trip'), findsOneWidget);
      expect(find.text('Lisbon with friends'), findsOneWidget);

      lightroom.gate = Completer();
      await tester.tap(key('share_upload'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Uploading: 1 of 3 done'), findsOneWidget);

      lightroom.gate!.complete();
      await tester.pumpAndSettle();
      expect(lightroom.uploads, hasLength(3));
      expect(find.text('3 photos added to "Album lr".'), findsOneWidget);
      expect(key('share_to_trip_sheet'), findsNothing);
    });

    testWidgets('a retry sends only what is missing', (tester) async {
      await repo.savePhotoAlbum(
          album('lr', PhotoProviderType.lightroom, external: 'ext'));
      await pump(tester, sheetHost());
      await openSheet(tester);
      lightroom.failAt = 2;
      await tester.tap(key('share_upload'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2 of 3 uploaded, then it stopped'),
          findsOneWidget);

      lightroom.failAt = null;
      await tester.tap(find.text('Try the rest again'));
      await tester.pumpAndSettle();
      expect(lightroom.uploads, hasLength(3));
    });

    testWidgets('explains link-only albums and offers to open them',
        (tester) async {
      await repo.savePhotoAlbum(album('gp', PhotoProviderType.googlePhotos));
      await pump(tester, sheetHost());
      await openSheet(tester);
      expect(
        find.textContaining(
            'Google Photos does not accept photos from other apps'),
        findsOneWidget,
      );
      expect(key('share_open_album'), findsOneWidget);
      expect(key('share_upload'), findsNothing);
    });

    testWidgets('asks to connect the account first', (tester) async {
      lightroom.connected = false;
      await repo.savePhotoAlbum(
          album('lr', PhotoProviderType.lightroom, external: 'ext'));
      await pump(tester, sheetHost());
      await openSheet(tester);
      await tester.tap(key('share_connect'));
      await tester.pumpAndSettle();
      expect(key('share_upload'), findsOneWidget);
    });

    testWidgets('prefers the trip that is under way', (tester) async {
      await repo.createTrip(buildTrip('later', me, title: 'Next year')
          .copyWith(
              startDate: DateTime(2028, 5, 1), endDate: DateTime(2028, 5, 9)));
      await pump(tester, sheetHost(), active: 'later');
      await openSheet(tester);
      expect(find.text('Lisbon with friends'), findsOneWidget);
      expect(find.textContaining('no photo album yet'), findsOneWidget);
    });

    testWidgets('opens when Android hands photos over', (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SharedPhotoReceiver.channel,
        (call) async => [
          {'path': '/cache/0/a.jpg', 'mimeType': 'image/jpeg'},
        ],
      );
      addTearDown(() => messenger.setMockMethodCallHandler(
          SharedPhotoReceiver.channel, null));
      final container = await pump(tester, const AppNavScaffold());
      expect(find.text('Add 1 photo to a trip'), findsOneWidget);
      expect(container.read(incomingPhotosProvider), isEmpty);
    });
  });

  group('Photo Hub', () {
    for (final size in [mobile, desktop]) {
      testWidgets('header button appears after the trip at $size',
          (tester) async {
        await repo.savePhotoAlbum(album('a', PhotoProviderType.googlePhotos));
        await pump(tester, const AppNavScaffold(),
            size: size, now: DateTime(2027, 5, 9));
        expect(
          find.descendant(of: key('photo_hub_button'), matching: find.text('1')),
          findsOneWidget,
        );
        expect(key('travel_wallet_button'), findsOneWidget);
        await tester.tap(key('trip_header_more_menu'));
        await tester.pumpAndSettle();
        expect(key('photo_hub_menu_item'), findsNothing);
      });

      testWidgets('shows everyone\'s albums and photos by day at $size',
          (tester) async {
        await repo.createTripGroup(group: buildGroup('g'));
        await repo.link('g', buildTrip('ours', me, title: 'Ours'), 'Alex');
        await repo.link('g', buildTrip('hers', maya), 'Maya');
        await repo.savePhotoAlbum(album('gp', PhotoProviderType.googlePhotos,
            trip: 'hers', group: 'g', party: 'Maya'));
        await repo.savePhotoAlbum(album('lr', PhotoProviderType.lightroom,
            trip: 'ours',
            group: 'g',
            external: 'ext',
            party: 'Alex',
            primary: true));
        lightroom.photos = [
          for (final (id, day) in [('p2', 4), ('p1', 2)])
            ConsolidatedPhotoItem(
              id: id,
              thumbnailUrl: 'https://example.com/$id',
              fullUrl: 'https://example.com/$id',
              capturedAt: DateTime(2027, 5, day, 10),
            ),
        ];
        await pump(tester, const PhotoHubScreen(), size: size, active: 'ours');
        expect(find.text('Adobe Lightroom · Alex'), findsOneWidget);
        expect(find.text('Google Photos · Maya'), findsOneWidget);
        expect(find.text('Primary'), findsOneWidget);
        expect(find.text('Day 1 · Sun, May 2'), findsOneWidget);
        expect(find.text('Day 3 · Tue, May 4'), findsOneWidget);

        await tester.tap(key('photo_p2'));
        await tester.pumpAndSettle();
        expect(find.text('2 of 2'), findsOneWidget);
        expect(find.text('Alex · Album lr · Tue, May 4'), findsOneWidget);
      });

      testWidgets('links a Google Photos album honestly at $size',
          (tester) async {
        await pump(tester, const PhotoHubScreen(), size: size);
        await tester.tap(key('photo_hub_add_first_album'));
        await tester.pumpAndSettle();
        await tester.enterText(
            key('photo_album_url'), 'https://photos.app.goo.gl/abc');
        await tester.pumpAndSettle();
        expect(
          find.textContaining('does not let other apps add or show photos'),
          findsOneWidget,
        );
        await tester.enterText(key('photo_album_title'), 'Our photos');
        await tester.ensureVisible(key('save_photo_album'));
        await tester.pumpAndSettle();
        await tester.tap(key('save_photo_album'));
        await tester.pumpAndSettle();
        expect(find.text('Our photos'), findsOneWidget);
        expect(find.text('Primary'), findsOneWidget);
        final saved = (await stored(tester)).single;
        expect(saved.provider, PhotoProviderType.googlePhotos);
      });
    }

    testWidgets('refuses links that are not web addresses', (tester) async {
      await pump(tester, const PhotoHubScreen());
      await tester.tap(key('photo_hub_add_first_album'));
      await tester.pumpAndSettle();
      await tester.enterText(key('photo_album_url'), 'javascript://x.com/%0a');
      await tester.enterText(key('photo_album_title'), 'Bad');
      await tester.ensureVisible(key('save_photo_album'));
      await tester.tap(key('save_photo_album'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Paste the full link'), findsOneWidget);
      expect(await stored(tester), isEmpty);
    });

    testWidgets('picks an album from a connected account', (tester) async {
      await pump(tester, const PhotoHubScreen());
      await tester.tap(key('photo_hub_add_first_album'));
      await tester.pumpAndSettle();
      await tester.tap(key('photo_provider_lightroom'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from my albums'));
      await tester.pumpAndSettle();
      await tester.tap(key('account_album_picker'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('From my account').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('save_photo_album'));
      await tester.pumpAndSettle();
      await tester.tap(key('save_photo_album'));
      await tester.pumpAndSettle();
      final saved = (await stored(tester)).single;
      expect(saved.externalAlbumId, 'ext');
      expect(saved.title, 'From my account');
    });

    testWidgets('stays in the menu during the trip', (tester) async {
      await pump(tester, const AppNavScaffold());
      expect(key('photo_hub_button'), findsNothing);
      await tester.tap(key('trip_header_more_menu'));
      await tester.pumpAndSettle();
      await tester.tap(key('photo_hub_menu_item'));
      await tester.pumpAndSettle();
      expect(key('photo_hub_screen'), findsOneWidget);
    });
  });

  test('saving a trip for offline leaves photos out', () async {
    await repo.savePhotoAlbum(album('a', PhotoProviderType.lightroom,
        external: 'ext'));
    final status = await OfflineSyncService(repo: repo)
        .prefetchTripForOffline('mine');
    expect(status.isDownloaded, isTrue);
    expect(status.totalAttachments, 0);
  });
}
