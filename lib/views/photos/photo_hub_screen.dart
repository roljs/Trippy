import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/photo_hub_providers.dart';
import '../../state/trip_providers.dart';
import 'photo_album_dialog.dart';
import 'share_to_trip_sheet.dart';

final _dayFormat = DateFormat('EEE, MMM d');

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
      SnackBar(content: Text('Could not open "${album.title}".')),
    );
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

    return Scaffold(
      key: const ValueKey('photo_hub_screen'),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Photo Hub',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            if (trip != null)
              Text(
                trip.title,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        actions: [
          if (canUpload)
            IconButton(
              key: const ValueKey('photo_hub_upload'),
              tooltip: 'Upload photos',
              icon: const Icon(Icons.add_photo_alternate_outlined),
              onPressed: () => _upload(context, ref),
            ),
          if (canEdit && albums.isNotEmpty)
            IconButton(
              key: const ValueKey('photo_hub_add_album'),
              tooltip: 'Link an album',
              icon: const Icon(Icons.add_link_rounded),
              onPressed: () => PhotoAlbumDialog.show(context),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: albums.isEmpty
          ? _EmptyHub(canEdit: canEdit)
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      sliver: SliverToBoxAdapter(
                        child: _AlbumCards(albums: albums),
                      ),
                    ),
                    const _PhotoGrid(),
                    const SliverToBoxAdapter(child: SizedBox(height: 32)),
                  ],
                ),
              ),
            ),
    );
  }
}

class _EmptyHub extends StatelessWidget {
  final bool canEdit;

  const _EmptyHub({required this.canEdit});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.photo_library_outlined,
                size: 52, color: AppColors.textMuted),
            const SizedBox(height: 14),
            Text(
              canEdit
                  ? 'Bring everyone\'s photos together.\n'
                      'Link an album from Google Photos, iCloud, Lightroom or '
                      'wherever you keep yours.'
                  : 'No photo albums yet.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            if (canEdit) ...[
              const SizedBox(height: 18),
              FilledButton.icon(
                key: const ValueKey('photo_hub_add_first_album'),
                onPressed: () => PhotoAlbumDialog.show(context),
                icon: const Icon(Icons.add_link_rounded, size: 18),
                label: const Text('Link an album'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AlbumCards extends StatelessWidget {
  final List<PhotoAlbum> albums;

  const _AlbumCards({required this.albums});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth < 600 ? 1 : (box.maxWidth < 900 ? 2 : 3);
        final width = (box.maxWidth - 12 * (columns - 1)) / columns;
        return Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [
            for (final (i, album) in albums.indexed)
              SizedBox(
                width: width,
                child: _AlbumCard(
                  album: album,
                  isPrimary: i == 0 && album.isPrimary,
                  albums: albums,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AlbumCard extends ConsumerWidget {
  final PhotoAlbum album;
  final bool isPrimary;
  final List<PhotoAlbum> albums;

  const _AlbumCard({
    required this.album,
    required this.isPrimary,
    required this.albums,
  });

  Future<void> _run(BuildContext context, Future<void> Function() work) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await work();
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text('Could not update the album: $e'),
        backgroundColor: Colors.red.shade700,
      ));
    }
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove this album?'),
        content: Text(
          'Trippy will forget the link to "${album.title}". The album and its '
          'photos stay in ${album.provider.label}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('confirm_remove_album'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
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

    return Card(
      key: ValueKey('photo_album_${album.id}'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isPrimary ? AppColors.primary : Colors.grey.shade200,
          width: isPrimary ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: () => openPhotoAlbum(context, album),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(photoProviderIcon(album.provider),
                    size: 22, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      album.title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      [album.provider.label, ?source].join(' · '),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (isPrimary)
                      const Text(
                        'Primary',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.open_in_new_rounded,
                  size: 16, color: AppColors.textMuted),
              if (isMine || canMakePrimary || ownsGroup)
                PopupMenuButton<VoidCallback>(
                  key: ValueKey('photo_album_menu_${album.id}'),
                  tooltip: 'Album options',
                  icon: const Icon(Icons.more_vert_rounded, size: 18),
                  onSelected: (action) => action(),
                  itemBuilder: (_) => [
                    if (canMakePrimary)
                      PopupMenuItem(
                        value: () => _run(
                          context,
                          () => ref
                              .read(tripRepositoryProvider)
                              .setPrimaryPhotoAlbum(album, siblings: albums),
                        ),
                        child: const Text('Make primary'),
                      ),
                    if (isMine)
                      PopupMenuItem(
                        value: () =>
                            PhotoAlbumDialog.show(context, album: album),
                        child: const Text('Edit'),
                      ),
                    if (isMine || ownsGroup)
                      PopupMenuItem(
                        value: () => _remove(context, ref),
                        child: const Text('Remove'),
                      ),
                  ],
                )
              else
                const SizedBox(width: 12),
            ],
          ),
        ),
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
        child: _Note('Tap an album to see its photos where they are kept.'),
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
          SliverToBoxAdapter(child: _ConnectBanner(service: service)),
        for (final entry in feed.failed.entries)
          SliverToBoxAdapter(
            child: _Note(
              'Could not load "${entry.key.title}". ${entry.value}',
              onRetry: () => ref.invalidate(activeTripPhotoFeedProvider),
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
            child: _Note('No photos in the connected albums yet.'),
          ),
        for (final day in feed.days) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
              child: Text(
                day.date == null
                    ? day.label
                    : '${day.label} · ${_dayFormat.format(day.date!)}',
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: _dayGrid(
              context,
              photos,
              (offset += day.photos.length) - day.photos.length,
              day.photos.length,
            ),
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
              borderRadius: BorderRadius.circular(6),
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
          color: Colors.grey.shade200,
          alignment: Alignment.center,
          child: const Icon(Icons.broken_image_outlined,
              color: AppColors.textMuted),
        ),
      );
}

class _Note extends StatelessWidget {
  final String text;
  final VoidCallback? onRetry;

  const _Note(this.text, {this.onRetry});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            if (onRetry != null)
              TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      );
}

class _ConnectBanner extends ConsumerWidget {
  final PhotoProviderType service;

  const _ConnectBanner({required this.service});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Connect ${service.label} to see its photos here.',
              style: const TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            key: ValueKey('connect_${service.id}'),
            onPressed: () => connectPhotoService(context, ref, service),
            child: const Text('Connect'),
          ),
        ],
      ),
    );
  }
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
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          '${_index + 1} of ${widget.photos.length}',
          style: const TextStyle(fontSize: 15),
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
                  if (at != null) _dayFormat.format(at),
                ].join(' · '),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
