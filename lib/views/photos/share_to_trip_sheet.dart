import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../models/models.dart';
import '../../state/photo_hub_providers.dart';
import '../../state/trip_providers.dart';
import 'photo_hub_screen.dart';

/// Sends photos to a trip's album: photos shared from another app, or picked in
/// the Photo Hub.
class ShareToTripSheet extends ConsumerStatefulWidget {
  final List<XFile> photos;

  const ShareToTripSheet({super.key, required this.photos});

  static Future<void> show(BuildContext context, List<XFile> photos) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => ShareToTripSheet(photos: photos),
      );

  @override
  ConsumerState<ShareToTripSheet> createState() => _ShareToTripSheetState();
}

class _ShareToTripSheetState extends ConsumerState<ShareToTripSheet> {
  String? _tripId;
  String? _albumId;
  int? _done;
  String? _error;

  /// Photos that are already in the album, so a retry does not add them twice.
  int _uploaded = 0;

  Future<void> _upload(PhotoAlbum album) async {
    final total = widget.photos.length;
    final messenger = ScaffoldMessenger.of(context);
    final adapter = ref.read(photoAdaptersProvider)[album.provider]!;
    final already = _uploaded;
    setState(() {
      _done = already;
      _error = null;
    });
    try {
      await adapter.uploadPhotos(
        externalAlbumId: album.externalAlbumId!,
        files: widget.photos.sublist(already),
        onProgress: (completed, _) {
          _uploaded = already + completed;
          if (mounted) setState(() => _done = _uploaded);
        },
      );
      messenger.showSnackBar(SnackBar(
        content: Text('${_count(total)} added to "${album.title}".'),
      ));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      final text = _uploaded == 0
          ? 'The upload did not work. $e'
          : '$_uploaded of $total uploaded, then it stopped. $e';
      if (!mounted) {
        messenger.showSnackBar(SnackBar(content: Text(text)));
        return;
      }
      ref.invalidate(photoConnectionProvider(album.provider));
      setState(() {
        _done = null;
        _error = text;
      });
    }
  }

  String _count(int n) => n == 1 ? '1 photo' : '$n photos';

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(currentUserIdProvider);
    final trips = [
      for (final trip in ref.watch(userTripsProvider).value ?? const <Trip>[])
        if (trip.getRole(userId)?.canEdit ?? false) trip,
    ];
    final suggested = _tripId ?? ref.watch(photoTargetTripProvider)?.id;
    final trip = trips.where((t) => t.id == suggested).firstOrNull ??
        trips.firstOrNull;
    final albums = trip == null
        ? const <PhotoAlbum>[]
        : ref.watch(photoAlbumsForTripProvider(trip.id));
    final album =
        albums.where((a) => a.id == _albumId).firstOrNull ?? albums.firstOrNull;
    final busy = _done != null;

    return SafeArea(
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              key: const ValueKey('share_to_trip_sheet'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Add ${_count(widget.photos.length)} to a trip',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                if (trip == null)
                  const Text('Create a trip first, then share your photos again.')
                else ...[
                  DropdownButtonFormField<String>(
                    key: const ValueKey('share_trip_picker'),
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Trip'),
                    initialValue: trip.id,
                    items: [
                      for (final t in trips)
                        DropdownMenuItem(
                          value: t.id,
                          child: Text(t.title, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (id) => setState(() {
                              _tripId = id;
                              _albumId = null;
                              _uploaded = 0;
                              _error = null;
                            }),
                  ),
                  const SizedBox(height: 12),
                  if (album == null)
                    const Text(
                      'This trip has no photo album yet. Link one in its '
                      'Photo Hub first.',
                    )
                  else ...[
                    DropdownButtonFormField<String>(
                      // A new trip brings its own albums.
                      key: ValueKey('share_album_picker_${trip.id}'),
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Album'),
                      initialValue: album.id,
                      items: [
                        for (final a in albums)
                          DropdownMenuItem(
                            value: a.id,
                            child: Text(
                              '${a.title} · ${a.provider.label}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: busy
                          ? null
                          : (id) => setState(() {
                                _albumId = id;
                                _uploaded = 0;
                                _error = null;
                              }),
                    ),
                    const SizedBox(height: 14),
                    ..._action(album),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _action(PhotoAlbum album) {
    final adapter = ref.watch(photoAdaptersProvider)[album.provider]!;
    final done = _done;
    if (done != null) {
      return [
        LinearProgressIndicator(
          value: done == 0 ? null : done / widget.photos.length,
        ),
        const SizedBox(height: 8),
        Text('Uploading: $done of ${widget.photos.length} done'),
      ];
    }
    if (!adapter.supportsDirectUpload || album.externalAlbumId == null) {
      return [
        Text(
          key: const ValueKey('share_link_only_note'),
          adapter.supportsDirectUpload
              ? 'This album was linked by its address only. Pick it from your '
                  'account in the Photo Hub to upload from here.'
              : album.provider.hasApi
                  ? 'Trippy cannot upload to ${album.provider.label} yet. Open '
                      'the album and add the photos there.'
                  : '${album.provider.label} does not accept photos from other '
                      'apps. Open the album and add them there.',
          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const ValueKey('share_open_album'),
          onPressed: () => openPhotoAlbum(context, album),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: const Text('Open album'),
        ),
      ];
    }
    final connected =
        ref.watch(photoConnectionProvider(album.provider)).value ?? false;
    return [
      if (_error != null) ...[
        Text(
          _error!,
          style: TextStyle(fontSize: 13, color: Colors.red.shade700),
        ),
        const SizedBox(height: 10),
      ],
      if (connected)
        FilledButton.icon(
          key: const ValueKey('share_upload'),
          onPressed: () => _upload(album),
          icon: const Icon(Icons.cloud_upload_rounded, size: 18),
          label: Text(_uploaded > 0 ? 'Try the rest again' : 'Upload'),
        )
      else
        FilledButton(
          key: const ValueKey('share_connect'),
          onPressed: () => connectPhotoService(context, ref, album.provider),
          child: Text('Connect ${album.provider.label}'),
        ),
    ];
  }
}
