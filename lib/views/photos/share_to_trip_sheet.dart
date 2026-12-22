import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/models.dart';
import '../../state/photo_hub_providers.dart';
import '../../state/trip_providers.dart';
import '../ui/ui.dart';
import 'photo_hub_screen.dart';

/// Sends photos to a trip's album: photos shared from another app, or picked in
/// the Photo Hub.
class ShareToTripSheet extends ConsumerStatefulWidget {
  final List<XFile> photos;

  const ShareToTripSheet({super.key, required this.photos});

  static Future<void> show(BuildContext context, List<XFile> photos) =>
      showEditor<void>(context, (_) => ShareToTripSheet(photos: photos));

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
        content: Text('${_count(total)} added to ${album.title}'),
      ));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) {
        messenger.showSnackBar(SnackBar(
            content: Text('$_uploaded of $total photos added, then it '
                'stopped. $e')));
        return;
      }
      ref.invalidate(photoConnectionProvider(album.provider));
      setState(() {
        _done = null;
        _error = '$e';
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

    final count = _count(widget.photos.length);
    if (trip == null) {
      return SheetFrame(title: 'Add $count to a trip', children: const [
        Text('Create a trip first, then share your photos again.'),
      ]);
    }
    return SheetFrame(
      key: const ValueKey('share_to_trip_sheet'),
      title: 'Add $count to a trip',
      footer: album == null ? null : _action(album),
      children: [
        Builder(
          builder: (context) => ChoiceField(
            key: const ValueKey('share_trip_picker'),
            label: 'Trip',
            value: trip.title,
            onTap: busy
                ? null
                : () => showActions(context, title: 'Trip', [
                      for (final t in trips)
                        MenuAction(
                          Icons.luggage_outlined,
                          t.title,
                          () => setState(() {
                            _tripId = t.id;
                            _albumId = null;
                            _uploaded = 0;
                            _error = null;
                          }),
                          checked: t.id == trip.id,
                        ),
                    ]),
          ),
        ),
        if (album == null)
          const NoteBanner(
            icon: Icons.photo_library_outlined,
            title: 'This trip has no photo album yet',
            text: 'Link one under Photos in the trip first.',
          )
        else ...[
          Builder(
            builder: (context) => ChoiceField(
              key: ValueKey('share_album_picker_${trip.id}'),
              label: 'Album',
              value: album.title,
              onTap: busy
                  ? null
                  : () => showActions(context, title: 'Album', [
                        for (final a in albums)
                          MenuAction(
                            photoProviderIcon(a.provider),
                            a.title,
                            () => setState(() {
                              _albumId = a.id;
                              _uploaded = 0;
                              _error = null;
                            }),
                            detail: a.provider.label,
                            checked: a.id == album.id,
                          ),
                      ]),
            ),
          ),
          ?_state(album),
        ],
      ],
    );
  }

  bool _takesPhotos(PhotoAlbum album) =>
      album.externalAlbumId != null &&
      ref.watch(photoAdaptersProvider)[album.provider]!.supportsDirectUpload;

  /// How far it is, or why it does not work
  Widget? _state(PhotoAlbum album) {
    final total = widget.photos.length;
    if (_done case final done?) {
      return TintPanel(
        icon: Icons.photo_library_outlined,
        title: '$done of $total added',
        children: [
          LinearProgressIndicator(value: done == 0 ? null : done / total),
          Text('Keep Trippy open until it\'s done.',
              style: TideText.detail.copyWith(color: context.tide.inkMuted)),
        ],
      );
    }
    if (_error != null) {
      return NoteBanner(
          icon: Icons.warning_amber_rounded,
          tone: NoteTone.warn,
          title: _uploaded == 0
              ? 'The photos were not added'
              : '$_uploaded of $total added, then it stopped',
          text: _error);
    }
    if (_takesPhotos(album)) return null;
    final service = album.provider.label;
    return NoteBanner(
      key: const ValueKey('share_link_only_note'),
      icon: photoProviderIcon(album.provider),
      title: 'Add them in $service',
      text: album.externalAlbumId == null &&
              ref
                  .watch(photoAdaptersProvider)[album.provider]!
                  .supportsDirectUpload
          ? 'This album was linked by its address only. Pick it from your '
              'account under Photos to add photos from here.'
          : album.provider.hasApi
              ? 'Trippy can\'t add photos to $service yet. Open the album and '
                  'add them there.'
              : '$service does not accept photos from other apps. Open the '
                  'album and add them there.',
    );
  }

  Widget _action(PhotoAlbum album) {
    if (!_takesPhotos(album)) {
      return FilledButton.icon(
        key: const ValueKey('share_open_album'),
        onPressed: () => openPhotoAlbum(context, album),
        icon: const Icon(Icons.open_in_new_rounded, size: 20),
        label: const Text('Open album'),
      );
    }
    if (_done != null) {
      // Closing does not stop it
      return OutlinedButton(
        key: const ValueKey('share_in_background'),
        onPressed: () => Navigator.pop(context),
        child: const Text('Continue in the background'),
      );
    }
    final connected =
        ref.watch(photoConnectionProvider(album.provider)).value ?? false;
    return connected
        ? FilledButton(
            key: const ValueKey('share_upload'),
            onPressed: () => _upload(album),
            child: Text(_uploaded > 0
                ? 'Try the rest again'
                : 'Add ${_count(widget.photos.length)}'),
          )
        : FilledButton(
            key: const ValueKey('share_connect'),
            onPressed: () => connectPhotoService(context, ref, album.provider),
            child: Text('Connect ${album.provider.label}'),
          );
  }
}
