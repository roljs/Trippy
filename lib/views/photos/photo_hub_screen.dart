import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/photo_hub_providers.dart';
import '../../state/trip_providers.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'photo_album_dialog.dart';
import 'share_to_trip_sheet.dart';

IconData photoProviderIcon(PhotoProviderType provider) => switch (provider) {
      PhotoProviderType.lightroom => Icons.camera_rounded,
      PhotoProviderType.oneDrive => Icons.cloud_rounded,
      PhotoProviderType.googleDrive => Icons.add_to_drive_rounded,
      PhotoProviderType.googlePhotos => Icons.photo_library_rounded,
      PhotoProviderType.amazonPhotos => Icons.photo_album_rounded,
      PhotoProviderType.iCloud => Icons.cloud_circle_rounded,
      PhotoProviderType.other => Icons.link_rounded,
    };

/// Opens an album in its own app or the browser.
Future<void> openPhotoAlbum(BuildContext context, PhotoAlbum album) async {
  final messenger = ScaffoldMessenger.of(context);
  var opened = false;
  // Another member may have written the link, so check it again here.
  if (PhotoAlbum.isValidUrl(album.webUrl)) {
    try {
      opened = await launchUrl(
        Uri.parse(album.webUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
  }
  if (!opened) {
    messenger.showSnackBar(
        SnackBar(content: Text('${album.title} could not be opened')));
  }
}

/// Every photo album linked to the active trip and its group, plus the photos
/// of the albums this user can read.
class PhotoHubScreen extends ConsumerWidget {
  const PhotoHubScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const PhotoHubScreen()),
      );

  Future<void> _upload(BuildContext context, WidgetRef ref) async {
    final picked = await FilePicker.pickFiles(type: FileType.image);
    if (picked.isEmpty || !context.mounted) return;
    await ShareToTripSheet.show(context, [for (final p in picked) p.xFile]);
    ref.invalidate(activeTripPhotoFeedProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(activeTripProvider);
    final albums = ref.watch(activeTripPhotoAlbumsProvider);
    final canEdit = ref.watch(canEditActiveTripProvider);
    final adapters = ref.watch(photoAdaptersProvider);
    final canUpload = canEdit &&
        albums.any((a) =>
            a.externalAlbumId != null &&
            adapters[a.provider]!.supportsDirectUpload);

    final albumList = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: TideSpace.s3,
      children: [
        const GroupTitle('Albums'),
        RowBlock(children: [
          for (final (i, album) in albums.indexed)
            _AlbumRow(
              album: album,
              isPrimary: i == 0 && album.isPrimary,
              albums: albums,
            ),
        ]),
      ],
    );
    return PageFrame(
      key: const ValueKey('photo_hub_screen'),
      title: 'Photos',
      subtitle: trip?.title,
      actions: [
        if (canUpload)
          IconButton(
            key: const ValueKey('photo_hub_upload'),
            tooltip: 'Add photos',
            icon: const Icon(Icons.add_photo_alternate_outlined),
            onPressed: () => _upload(context, ref),
          ),
      ],
      floatingActionButton: canEdit && albums.isNotEmpty
          ? FloatingActionButton(
              key: const ValueKey('photo_hub_add_album'),
              tooltip: 'Link an album',
              onPressed: () => PhotoAlbumDialog.show(context),
              child: const Icon(Icons.add_rounded),
            )
          : null,
      body: albums.isEmpty
          ? EmptyState(
              icon: Icons.photo_library_outlined,
              title:
                  canEdit ? 'Everyone\'s photos together' : 'No albums yet',
              text: canEdit
                  ? 'Link an album from Google Drive, OneDrive, Lightroom, '
                      'Google Photos or iCloud. The photos stay where they are.'
                  : 'Albums that are linked to this trip appear here.',
              actions: [
                if (canEdit)
                  FilledButton.icon(
                    key: const ValueKey('photo_hub_add_first_album'),
                    onPressed: () => PhotoAlbumDialog.show(context),
                    icon: const Icon(Icons.add_link_rounded),
                    label: const Text('Link an album'),
                  ),
              ],
            )
          : LayoutBuilder(builder: (context, box) {
              final side = box.maxWidth > 1032
                  ? (box.maxWidth - 1000) / 2
                  : TideSpace.s4;
              return CustomScrollView(slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 8, side, 0),
                  sliver: SliverToBoxAdapter(child: albumList),
                ),
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: side),
                  sliver: const _PhotoGrid(),
                ),
                SliverToBoxAdapter(
                    child: SizedBox(
                        height: 92 + MediaQuery.paddingOf(context).bottom)),
              ]);
            }),
    );
  }
}

class _AlbumRow extends ConsumerWidget {
  final PhotoAlbum album;
  final bool isPrimary;
  final List<PhotoAlbum> albums;

  const _AlbumRow({
    required this.album,
    required this.isPrimary,
    required this.albums,
  });

  Future<void> _run(BuildContext context, Future<void> Function() work) =>
      attempt(context, work, failed: 'The album could not be changed');

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final agreed = await confirm(
      context,
      title: 'Remove ${album.title}?',
      text: 'Trippy forgets the link. The album and its photos stay in '
          '${album.provider.label}.',
      action: 'Remove',
      destructive: true,
    );
    if (!agreed || !context.mounted) return;
    await _run(
      context,
      () => ref.read(tripRepositoryProvider).deletePhotoAlbum(album),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(activeTripProvider);
    final userId = ref.watch(currentUserIdProvider);
    final group = ref.watch(activeGroupProvider).value;
    final isMine =
        album.ownerTripId == trip?.id && ref.watch(canEditActiveTripProvider);
    final ownsGroup = album.isSharedWithGroup &&
        group?.id == album.groupId &&
        (group?.isOwnedBy(userId) ?? false);
    // Others may only replace a primary album that is their own.
    final rival = albums
        .where((a) => a.isPrimary && a.groupId == album.groupId)
        .firstOrNull;
    final canMakePrimary = !isPrimary &&
        (ownsGroup ||
            (isMine &&
                (rival == null || rival.ownerTripId == album.ownerTripId)));
    final source = !album.isSharedWithGroup && (trip?.isInGroup ?? false)
        ? 'Only your trip'
        : album.ownerPartyName;
    final actions = [
      if (canMakePrimary)
        MenuAction(
          Icons.star_outline_rounded,
          'Make it the main album',
          () => _run(
            context,
            () => ref
                .read(tripRepositoryProvider)
                .setPrimaryPhotoAlbum(album, siblings: albums),
          ),
        ),
      if (isMine)
        MenuAction(Icons.edit_outlined, 'Edit',
            () => PhotoAlbumDialog.show(context, album: album)),
      if (isMine || ownsGroup)
        MenuAction(Icons.link_off_rounded, 'Remove', () => _remove(context, ref),
            destructive: true),
    ];
    return RowEntry(
      key: ValueKey('photo_album_${album.id}'),
      icon: photoProviderIcon(album.provider),
      title: album.title,
      subtitle: [
        if (isPrimary) 'Main album',
        album.provider.label,
        ?source,
      ].join(' · '),
      onTap: () => openPhotoAlbum(context, album),
      padding: EdgeInsets.fromLTRB(16, 6, actions.isEmpty ? 16 : 4, 6),
      end: actions.isEmpty
          ? Icon(Icons.open_in_new_rounded,
              size: 20, color: context.tide.inkMuted)
          : ActionsButton(
              key: ValueKey('photo_album_menu_${album.id}'),
              tooltip: 'More for ${album.title}',
              title: album.title,
              actions: actions,
            ),
    );
  }
}

class _PhotoGrid extends ConsumerWidget {
  const _PhotoGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final albums = ref.watch(activeTripPhotoAlbumsProvider);
    final adapters = ref.watch(photoAdaptersProvider);
    final services = {
      for (final album in albums)
        if (adapters[album.provider]!.supportsConsolidatedFeed) album.provider,
    };
    if (services.isEmpty) {
      return const SliverToBoxAdapter(
        child: _Hint('Tap an album to see its photos where they are kept.'),
      );
    }

    final feedState = ref.watch(activeTripPhotoFeedProvider);
    final feed = feedState.value ?? const PhotoFeed();
    final photos = feed.photos;
    final unconnected = [
      for (final service in services)
        if (ref.watch(photoConnectionProvider(service)).value == false) service,
    ];
    var offset = 0;

    return SliverMainAxisGroup(
      slivers: [
        for (final service in unconnected)
          SliverToBoxAdapter(child: _ConnectNote(service: service)),
        for (final entry in feed.failed.entries)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: TideSpace.s3),
              child: NoteBanner(
                icon: Icons.warning_amber_rounded,
                tone: NoteTone.warn,
                title: '${entry.key.title} couldn\'t be loaded',
                text: '${entry.value}',
                action: TextButton(
                  onPressed: () =>
                      ref.invalidate(activeTripPhotoFeedProvider),
                  child: const Text('Try again'),
                ),
              ),
            ),
          ),
        if (feedState.isLoading && photos.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (photos.isEmpty &&
            feed.failed.isEmpty &&
            unconnected.length < services.length)
          const SliverToBoxAdapter(
            child: _Hint('No photos in the connected albums yet.'),
          ),
        for (final day in feed.days) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: GroupTitle(day.date == null
                  ? day.label
                  : '${day.label} · ${DateFormatters.dayHeader.format(day.date!)}'),
            ),
          ),
          _dayGrid(
            context,
            photos,
            (offset += day.photos.length) - day.photos.length,
            day.photos.length,
          ),
        ],
      ],
    );
  }

  Widget _dayGrid(
    BuildContext context,
    List<ConsolidatedPhotoItem> photos,
    int first,
    int count,
  ) {
    return SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 160,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
      ),
      itemCount: count,
      itemBuilder: (context, i) {
        final photo = photos[first + i];
        return Semantics(
          button: true,
          label: 'Photo from ${photo.albumTitle}',
          child: GestureDetector(
            key: ValueKey('photo_${photo.id}'),
            onTap: () => PhotoLightbox.open(context, photos, first + i),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(TideRadius.small),
              child: _NetworkPhoto(
                url: photo.thumbnailUrl,
                headers: photo.headers,
                fit: BoxFit.cover,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NetworkPhoto extends StatelessWidget {
  final String url;
  final Map<String, String> headers;
  final BoxFit fit;

  const _NetworkPhoto({
    required this.url,
    required this.headers,
    required this.fit,
  });

  @override
  Widget build(BuildContext context) => Image.network(
        url,
        headers: headers.isEmpty ? null : headers,
        fit: fit,
        errorBuilder: (_, _, _) => Container(
          color: context.tide.line,
          alignment: Alignment.center,
          child: Icon(Icons.broken_image_outlined,
              color: context.tide.inkMuted),
        ),
      );
}

class _Hint extends StatelessWidget {
  final String text;
  const _Hint(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: TideSpace.s4),
        child: Text(text,
            style: TideText.body.copyWith(color: context.tide.inkMuted)),
      );
}

class _ConnectNote extends ConsumerWidget {
  final PhotoProviderType service;
  const _ConnectNote({required this.service});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
        padding: const EdgeInsets.only(top: TideSpace.s3),
        child: NoteBanner(
          icon: Icons.cloud_outlined,
          title: 'See the photos here',
          text: 'Connect ${service.label} for this.',
          action: TextButton(
            key: ValueKey('connect_${service.id}'),
            onPressed: () => connectPhotoService(context, ref, service),
            child: const Text('Connect'),
          ),
        ),
      );
}

/// Signs in to a photo service. Returns whether it worked.
Future<bool> connectPhotoService(
  BuildContext context,
  WidgetRef ref,
  PhotoProviderType service,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref.read(photoAdaptersProvider)[service]!.connectOAuth();
    ref.invalidate(photoConnectionProvider(service));
    return true;
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('${service.label} was not connected. $e')),
    );
    return false;
  }
}

/// Full-screen photo viewer.
class PhotoLightbox extends StatefulWidget {
  final List<ConsolidatedPhotoItem> photos;
  final int initialIndex;

  const PhotoLightbox({
    super.key,
    required this.photos,
    required this.initialIndex,
  });

  static Future<void> open(
    BuildContext context,
    List<ConsolidatedPhotoItem> photos,
    int index,
  ) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => PhotoLightbox(photos: photos, initialIndex: index),
        ),
      );

  @override
  State<PhotoLightbox> createState() => _PhotoLightboxState();
}

class _PhotoLightboxState extends State<PhotoLightbox> {
  late final _pages = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photos[_index];
    final at = photo.capturedAt;
    return Scaffold(
      key: const ValueKey('photo_lightbox'),
      backgroundColor: TideFixed.viewer,
      appBar: AppBar(
        backgroundColor: TideFixed.viewer,
        foregroundColor: TideFixed.onViewer,
        title: Text(
          '${_index + 1} of ${widget.photos.length}',
          style: TideText.bodyStrong,
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _pages,
              itemCount: widget.photos.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => InteractiveViewer(
                child: _NetworkPhoto(
                  url: widget.photos[i].fullUrl,
                  headers: widget.photos[i].headers,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                [
                  ?photo.ownerPartyName,
                  photo.albumTitle,
                  if (at != null) DateFormatters.dayHeader.format(at),
                ].join(' · '),
                textAlign: TextAlign.center,
                style: TideText.detail
                    .copyWith(color: context.tide.onHeaderMuted),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
