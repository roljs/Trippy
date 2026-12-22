import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../models/models.dart';
import '../../services/photos/photo_provider_adapter.dart';
import '../../state/group_trip_providers.dart';
import '../../state/photo_hub_providers.dart';
import '../../state/trip_providers.dart';
import '../ui/ui.dart';
import 'photo_hub_screen.dart';

/// Links an external album to the active trip, or edits one.
class PhotoAlbumDialog extends ConsumerStatefulWidget {
  final PhotoAlbum? album;

  const PhotoAlbumDialog({super.key, this.album});

  static Future<void> show(BuildContext context, {PhotoAlbum? album}) =>
      showEditor<void>(context, (_) => PhotoAlbumDialog(album: album));

  @override
  ConsumerState<PhotoAlbumDialog> createState() => _PhotoAlbumDialogState();
}

class _PhotoAlbumDialogState extends ConsumerState<PhotoAlbumDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.album?.title);
  late final _url = TextEditingController(text: widget.album?.webUrl);
  late PhotoProviderType? _provider = widget.album?.provider;

  late bool _shared = widget.album?.isSharedWithGroup ?? true;

  /// The album picked from the connected account.
  late ExternalAlbumSummary? _external = switch (widget.album) {
    PhotoAlbum(:final externalAlbumId?, :final title, :final webUrl) =>
      ExternalAlbumSummary(id: externalAlbumId, title: title, webUrl: webUrl),
    _ => null,
  };
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _url.dispose();
    super.dispose();
  }

  String get _cleanUrl {
    final text = _url.text.trim();
    if (text.isEmpty || text.contains('://')) {
      return text.replaceFirst(RegExp('^https://', caseSensitive: false), 'https://');
    }
    return 'https://$text';
  }

  void _onUrlChanged(String _) {
    final guess = PhotoProviderType.fromUrl(_cleanUrl);
    if (guess != null && guess != _provider) {
      setState(() => _provider = guess);
    }
  }

  void _useExternal(ExternalAlbumSummary album) => setState(() {
        _external = album;
        _url.text = album.webUrl;
        if (_title.text.trim().isEmpty) _title.text = album.title;
      });

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final trip = ref.read(activeTripProvider);
    if (trip == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final provider = _provider ?? PhotoProviderType.other;
    final url = _cleanUrl;
    final externalId = _external?.webUrl == url
        ? _external!.id
        : ref.read(photoAdaptersProvider)[provider]!.albumIdFromUrl(url);
    final groupId =
        _shared ? ref.read(activeGroupProvider).value?.id : null;
    final now = DateTime.now();
    final old = widget.album;
    final siblings = ref
        .read(activeTripPhotoAlbumsProvider)
        .where((a) => a.groupId == groupId && a.id != old?.id);
    final moved = old != null && old.groupId != groupId;
    final album = PhotoAlbum(
      id: old?.id ?? const Uuid().v4(),
      title: _title.text.trim(),
      provider: provider,
      webUrl: url,
      externalAlbumId: externalId,
      ownerTripId: trip.id,
      // Whoever shares an album answers for it: the person who first linked it
      // may have left the trip since.
      ownerUserId: old == null || moved
          ? ref.read(currentUserIdProvider)
          : old.ownerUserId,
      ownerPartyName: trip.groupPartyName,
      // The first album is the primary one until somebody says otherwise.
      isPrimary: (old != null && !moved && old.isPrimary) ||
          !siblings.any((a) => a.isPrimary),
      groupId: groupId,
      createdAt: old?.createdAt ?? now,
      updatedAt: now,
    );
    try {
      await ref
          .read(tripRepositoryProvider)
          .savePhotoAlbum(album, previous: old);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint('Could not save an album: $e');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'The album couldn\'t be saved. Check your connection and try '
            'again.';
      });
    }
  }

  bool get _hasChanges =>
      !_saving &&
      (_title.text.trim() != (widget.album?.title ?? '') ||
          _url.text.trim() != (widget.album?.webUrl ?? '') ||
          (widget.album != null &&
              _shared != widget.album!.isSharedWithGroup));

  @override
  Widget build(BuildContext context) {
    final group = ref.watch(activeGroupProvider).value;
    final adapters = ref.watch(photoAdaptersProvider);
    final provider = _provider;
    final adapter = provider == null ? null : adapters[provider]!;
    final services = [
      for (final type in PhotoProviderType.values)
        if (adapters[type]!.supportsDirectUpload) type,
    ];

    return Form(
      key: _formKey,
      child: SheetFrame(
        key: const ValueKey('photo_album_dialog'),
        title: widget.album == null ? 'Link an album' : 'Edit album',
        hasChanges: () => _hasChanges,
        footer: BusyButton(
          key: const ValueKey('save_photo_album'),
          label: widget.album == null ? 'Link album' : 'Save',
          busyLabel: 'Saving',
          busy: _saving,
          onPressed: _save,
        ),
        children: [
          TextFormField(
            key: const ValueKey('photo_album_url'),
            controller: _url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            onChanged: _onUrlChanged,
            decoration: const InputDecoration(
              labelText: 'Album link',
              hintText: 'https://photos.app.goo.gl/...',
              suffixIcon: Icon(Icons.link_rounded, size: 20),
              helperText:
                  'Share the album in its own app, then paste the link here.',
              helperMaxLines: 3,
            ),
            validator: (_) => PhotoAlbum.isValidUrl(_cleanUrl)
                ? null
                : 'Paste the full link, starting with https://',
          ),
          if (adapter != null)
            NoteBanner(
              key: ValueKey('photo_capability_${provider!.id}'),
              icon: photoProviderIcon(provider),
              title: provider.label,
              text: _capability(adapter),
            ),
          TextFormField(
            key: const ValueKey('photo_album_title'),
            controller: _title,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Name',
              hintText: 'Our Lisbon photos',
              counterText: '',
            ),
            validator: (value) => (value ?? '').trim().isEmpty
                ? 'Give the album a name'
                : null,
          ),
          if (group != null)
            RowBlock(children: [
              SwitchEntry(
                key: const ValueKey('photo_album_share'),
                title: 'Share with the group',
                subtitle: _shared
                    ? 'Everyone in ${group.title} can open it'
                    : 'Only people on your own trip see it',
                value: _shared,
                onChanged: (value) => setState(() => _shared = value),
              ),
            ]),
          if (_error != null)
            NoteBanner(
                icon: Icons.warning_amber_rounded,
                tone: NoteTone.bad,
                title: 'Not saved',
                text: _error),
          if (services.isNotEmpty) ...[
            const GroupTitle('Or connect, to see photos here'),
            RowBlock(children: [
              for (final type in services) ...[
                RowEntry(
                  key: ValueKey('photo_provider_${type.id}'),
                  icon: photoProviderIcon(type),
                  title: type.label,
                  selected: provider == type,
                  onTap: () => setState(() => _provider = type),
                ),
                if (provider == type)
                  _AccountAlbums(
                    key: ValueKey('account_albums_${type.id}'),
                    adapter: adapters[type]!,
                    selectedId: _external?.id,
                    newAlbumTitle: () {
                      final typed = _title.text.trim();
                      return typed.isNotEmpty
                          ? typed
                          : ref.read(activeTripProvider)?.title ?? 'Trip';
                    },
                    onSelected: _useExternal,
                  ),
              ],
            ]),
          ],
        ],
      ),
    );
  }
}

/// Says honestly what Trippy can do with albums of this service.
String _capability(PhotoProviderAdapter adapter) {
  final label = adapter.provider.label;
  if (adapter.supportsDirectUpload) {
    return 'Connect your account to add photos from Trippy and see them by '
        'day.';
  }
  if (adapter.provider == PhotoProviderType.other) {
    return 'The album opens with one tap. Its photos can\'t be shown inside '
        'Trippy.';
  }
  return adapter.provider.hasApi
      ? 'The album opens in $label with one tap. Adding and showing photos '
          'inside Trippy isn\'t available yet.'
      : 'The album opens with one tap. $label does not let other apps add or '
          'show photos of shared albums.';
}

/// Lets the user pick, or create, an album in their connected account.
class _AccountAlbums extends ConsumerStatefulWidget {
  final PhotoProviderAdapter adapter;
  final String? selectedId;
  final String Function() newAlbumTitle;
  final ValueChanged<ExternalAlbumSummary> onSelected;

  const _AccountAlbums({
    super.key,
    required this.adapter,
    required this.selectedId,
    required this.newAlbumTitle,
    required this.onSelected,
  });

  @override
  ConsumerState<_AccountAlbums> createState() => _AccountAlbumsState();
}

class _AccountAlbumsState extends ConsumerState<_AccountAlbums> {
  List<ExternalAlbumSummary>? _albums;
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _connect() async {
    if (await connectPhotoService(context, ref, widget.adapter.provider)) {
      await _load();
    }
  }

  Future<void> _load() =>
      _run(() async => _albums = await widget.adapter.listUserAlbums());

  Future<void> _create() => _run(() async {
        final album = await widget.adapter.createAlbum(widget.newAlbumTitle());
        _albums = [album, ...?_albums];
        if (mounted) widget.onSelected(album);
      });

  @override
  Widget build(BuildContext context) {
    final service = widget.adapter.provider;
    final connected =
        ref.watch(photoConnectionProvider(service)).value ?? false;
    final albums = _albums;
    final chosen =
        albums?.where((a) => a.id == widget.selectedId).firstOrNull;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: TideSpace.s2,
        children: [
          if (!connected)
            OutlinedButton(
              onPressed: _busy ? null : _connect,
              child: Text('Connect ${service.label}'),
            )
          else ...[
            if (albums == null)
              OutlinedButton(
                onPressed: _busy ? null : _load,
                child: const Text('Choose from my albums'),
              ),
            if (widget.adapter.canCreateAlbums)
              TextButton(
                onPressed: _busy ? null : _create,
                child: const Text('Create a new album'),
              ),
          ],
          if (_busy) const LinearProgressIndicator(),
          if (albums != null && albums.isEmpty && !_busy)
            Text('No albums found.',
                style: TideText.detail.copyWith(color: context.tide.inkMuted)),
          if (albums != null && albums.isNotEmpty)
            Builder(
              builder: (context) => ChoiceField(
                key: const ValueKey('account_album_picker'),
                label: 'Your albums',
                value: chosen?.title,
                onTap: () => showActions(context, [
                  for (final album in albums)
                    MenuAction(Icons.photo_library_outlined, album.title,
                        () => widget.onSelected(album),
                        checked: album.id == widget.selectedId),
                ]),
              ),
            ),
          if (_error != null)
            Text(_error!,
                style: TideText.detail.copyWith(color: context.tide.danger)),
        ],
      ),
    );
  }
}
