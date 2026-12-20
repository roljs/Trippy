import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../models/models.dart';
import '../services/photos/photo_auth.dart';
import '../services/photos/photo_provider_adapter.dart';
import '../services/photos/shared_photo_receiver.dart';
import 'group_trip_providers.dart';
import 'travel_wallet_providers.dart';
import 'trip_providers.dart';

// App registrations, given at build time with --dart-define. A service without
// one is offered as a plain link. See docs/photo-providers.md.
const _adobeClientId = String.fromEnvironment('TRIPPY_ADOBE_CLIENT_ID');
const _adobeRedirectUri = String.fromEnvironment('TRIPPY_ADOBE_REDIRECT_URI');
const _microsoftClientId = String.fromEnvironment('TRIPPY_MICROSOFT_CLIENT_ID');
const _googleDriveEnabled = bool.fromEnvironment('TRIPPY_GOOGLE_DRIVE');

String get _defaultRedirectUri => kIsWeb
    ? '${Uri.base.origin}/auth.html'
    : 'com.roljs.trippy://oauth/callback';

final photoAdaptersProvider =
    Provider<Map<PhotoProviderType, PhotoProviderAdapter>>((ref) {
  final userId = ref.watch(currentUserIdProvider);
  final client = http.Client();
  ref.onDispose(client.close);
  final store = SecurePhotoTokenStore();

  final connected = <PhotoProviderAdapter>[
    if (_adobeClientId.isNotEmpty)
      LightroomPhotoAdapter(
        client: client,
        clientId: _adobeClientId,
        auth: OAuthTokenSource(
          authorizeUrl:
              Uri.parse('https://ims-na1.adobelogin.com/ims/authorize/v2'),
          tokenUrl: Uri.parse('https://ims-na1.adobelogin.com/ims/token/v3'),
          clientId: _adobeClientId,
          redirectUri: !kIsWeb && _adobeRedirectUri.isNotEmpty
              ? _adobeRedirectUri
              : _defaultRedirectUri,
          scopes: LightroomPhotoAdapter.scopes,
          storageKey: 'photos_lightroom_$userId',
          store: store,
          client: client,
        ),
      ),
    if (_microsoftClientId.isNotEmpty)
      OneDrivePhotoAdapter(
        client: client,
        auth: OAuthTokenSource(
          authorizeUrl: Uri.parse(
              'https://login.microsoftonline.com/common/oauth2/v2.0/authorize'),
          tokenUrl: Uri.parse(
              'https://login.microsoftonline.com/common/oauth2/v2.0/token'),
          clientId: _microsoftClientId,
          redirectUri: _defaultRedirectUri,
          scopes: OneDrivePhotoAdapter.scopes,
          storageKey: 'photos_onedrive_$userId',
          store: store,
          client: client,
        ),
      ),
    if (_googleDriveEnabled)
      GoogleDrivePhotoAdapter(
        client: client,
        auth: GoogleTokenSource(GoogleDrivePhotoAdapter.scopes),
      ),
  ];
  return {
    for (final type in PhotoProviderType.values)
      type: connected.where((a) => a.provider == type).firstOrNull ??
          LinkOnlyPhotoAdapter(type),
  };
});

/// Whether this device is signed in to a photo service.
final photoConnectionProvider =
    FutureProvider.autoDispose.family<bool, PhotoProviderType>((ref, type) {
  return ref.watch(photoAdaptersProvider)[type]!.isConnected();
});

final _tripPhotoAlbumsProvider =
    StreamProvider.family<List<PhotoAlbum>, String>((ref, tripId) {
  return ref.watch(tripRepositoryProvider).watchTripPhotoAlbums(tripId);
});

final _groupPhotoAlbumsProvider =
    StreamProvider.family<List<PhotoAlbum>, String>((ref, groupId) {
  return ref.watch(tripRepositoryProvider).watchGroupPhotoAlbums(groupId);
});

/// A trip's own albums and those of its group, primary first.
final photoAlbumsForTripProvider =
    Provider.family<List<PhotoAlbum>, String>((ref, tripId) {
  final trip = ref.watch(userTripsProvider.select(
    (trips) => trips.value?.where((t) => t.id == tripId).firstOrNull,
  ));
  if (trip == null) return const [];
  final groupId = trip.groupId;
  return [
    ...?ref.watch(_tripPhotoAlbumsProvider(tripId)).value,
    if (groupId != null && ref.watch(tripShowsGroupProvider(groupId)))
      ...?ref.watch(_groupPhotoAlbumsProvider(groupId)).value,
  ].sortedForHub;
});

final activeTripPhotoAlbumsProvider = Provider<List<PhotoAlbum>>((ref) {
  final tripId = ref.watch(activeTripProvider.select((t) => t?.id));
  if (tripId == null) return const [];
  return ref.watch(photoAlbumsForTripProvider(tripId));
});

class PhotoFeed {
  final List<PhotoDay> days;

  /// Albums whose photos could not be read, with the reason.
  final Map<PhotoAlbum, Object> failed;

  const PhotoFeed({this.days = const [], this.failed = const {}});

  List<ConsolidatedPhotoItem> get photos =>
      [for (final day in days) ...day.photos];
}

/// Photos of every album this user can read, by trip day. Read live and kept in
/// memory only; nothing here goes into the offline document cache.
final activeTripPhotoFeedProvider =
    FutureProvider.autoDispose<PhotoFeed>((ref) async {
  final trip = ref.watch(activeTripProvider);
  final albums = ref.watch(activeTripPhotoAlbumsProvider);
  final adapters = ref.watch(photoAdaptersProvider);
  if (trip == null) return const PhotoFeed();

  final photos = <ConsolidatedPhotoItem>[];
  final failed = <PhotoAlbum, Object>{};
  final readable = albums.where((a) =>
      a.externalAlbumId != null &&
      adapters[a.provider]!.supportsConsolidatedFeed);
  // Watched up front: providers cannot be watched after a wait.
  final connections = {
    for (final type in {for (final a in readable) a.provider})
      type: ref.watch(photoConnectionProvider(type).future),
  };
  await Future.wait([
    for (final album in readable)
      () async {
        try {
          if (!await connections[album.provider]!) return;
          final found = await adapters[album.provider]!
              .fetchAlbumPhotos(album.externalAlbumId!);
          photos.addAll(found.map((p) => p.from(album)));
        } catch (e) {
          failed[album] = e;
        }
      }(),
  ]);
  return PhotoFeed(
    days: PhotoDay.group(
      photos,
      tripStart: trip.startDate,
      tripEnd: trip.endDate,
    ),
    failed: failed,
  );
});

/// Photos another app shared with Trippy that are still to be handled.
class IncomingPhotosNotifier extends Notifier<List<XFile>> {
  @override
  List<XFile> build() {
    final receiver = SharedPhotoReceiver(
      onPhotos: (photos) {
        if (photos.isNotEmpty) state = photos;
      },
    );
    ref.onDispose(receiver.dispose);
    return const [];
  }

  void clear() => state = const [];
}

final incomingPhotosProvider =
    NotifierProvider<IncomingPhotosNotifier, List<XFile>>(
        IncomingPhotosNotifier.new);

/// Where shared photos go unless the user picks another trip: the active trip
/// if it is under way, else any trip under way, else the active trip.
final photoTargetTripProvider = Provider<Trip?>((ref) {
  final active = ref.watch(activeTripProvider);
  if (active != null &&
      ref.watch(activeTripStageProvider) == TripStage.inTrip) {
    return active;
  }
  final today = ref.watch(currentTimeProvider);
  final underWay = (ref.watch(userTripsProvider).value ?? const <Trip>[]).where(
    (t) =>
        TripStage.forDates(today: today, start: t.startDate, end: t.endDate) ==
        TripStage.inTrip,
  );
  return underWay.firstOrNull ?? active;
});
