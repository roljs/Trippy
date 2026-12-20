import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/theme/app_colors.dart';
import '../../models/models.dart';
import '../../services/photos/photo_provider_adapter.dart';
import '../../state/group_trip_providers.dart';
import '../../state/photo_hub_providers.dart';
import '../../state/trip_providers.dart';
import 'photo_hub_screen.dart';

/// Links an external album to the active trip, or edits one.
class PhotoAlbumDialog extends ConsumerStatefulWidget {
  final PhotoAlbum? album;

  const PhotoAlbumDialog({super.key, this.album});

  static Future<void> show(BuildContext context, {PhotoAlbum? album}) =>
      showDialog<void>(
        context: context,
        builder: (_) => PhotoAlbumDialog(album: album),
      );

  @override
  ConsumerState<PhotoAlbumDialog> createState() => _PhotoAlbumDialogState();
}

class _PhotoAlbumDialogState extends ConsumerState<PhotoAlbumDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.album?.title);
  late final _url = TextEditingController(text: widget.album?.webUrl);
  late PhotoProviderType? _provider = widget.album?.provider;

  /// Set once the user picks a service, so a pasted link no longer changes it.
  late bool _pickedProvider = widget.album != null;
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
    if (!_pickedProvider && guess != null && guess != _provider) {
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
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save the album: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width < 600;
    final inGroup = ref.watch(activeGroupProvider).value != null;
    final adapters = ref.watch(photoAdaptersProvider);
    final provider = _provider;

    return Dialog(
      key: const ValueKey('photo_album_dialog'),
      insetPadding:
          EdgeInsets.symmetric(horizontal: isMobile ? 12 : 40, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: isMobile ? double.infinity : 500),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.album == null ? 'Link an album' : 'Edit album',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: isMobile ? 0 : 6,
                  children: [
                    for (final type in PhotoProviderType.values)
                      ChoiceChip(
                        key: ValueKey('photo_provider_${type.id}'),
                        avatar: Icon(photoProviderIcon(type), size: 16),
                        showCheckmark: false,
                        label: Text(type.label),
                        selected: provider == type,
                        onSelected: (_) => setState(() {
                          _provider = type;
                          _pickedProvider = true;
                        }),
                      ),
                  ],
                ),
                if (provider != null) ...[
                  const SizedBox(height: 10),
                  _CapabilityNote(
                    key: ValueKey('photo_capability_${provider.id}'),
                    adapter: adapters[provider]!,
                  ),
                  if (adapters[provider]!.supportsDirectUpload)
                    _AccountAlbums(
                      key: ValueKey('account_albums_${provider.id}'),
                      adapter: adapters[provider]!,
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
                const SizedBox(height: 14),
                TextFormField(
                  key: const ValueKey('photo_album_url'),
                  controller: _url,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  onChanged: _onUrlChanged,
                  decoration: const InputDecoration(
                    labelText: 'Album link',
                    hintText: 'https://photos.app.goo.gl/...',
                    helperText:
                        'Share the album in its own app, then paste the link. '
                        'Anyone you share this album with can open it.',
                    helperMaxLines: 3,
                  ),
                  validator: (_) => PhotoAlbum.isValidUrl(_cleanUrl)
                      ? null
                      : 'Paste the full link, starting with https://',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('photo_album_title'),
                  controller: _title,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    hintText: 'Our Lisbon photos',
                    counterText: '',
                  ),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? 'Give the album a name'
                      : null,
                ),
                if (inGroup)
                  SwitchListTile(
                    key: const ValueKey('photo_album_share'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Share with the group',
                        style: TextStyle(fontSize: 14)),
                    subtitle: Text(
                      _shared
                          ? 'Every party sees this album.'
                          : 'Only people on your own trip see it.',
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: _shared,
                    onChanged: (value) => setState(() => _shared = value),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: TextStyle(color: Colors.red.shade700, fontSize: 13),
                    ),
                  ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    key: const ValueKey('save_photo_album'),
                    onPressed: _saving ? null : _save,
                    child: Text(widget.album == null ? 'Link album' : 'Save'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Says honestly what Trippy can do with albums of this service.
class _CapabilityNote extends StatelessWidget {
  final PhotoProviderAdapter adapter;

  const _CapabilityNote({super.key, required this.adapter});

  @override
  Widget build(BuildContext context) {
    final label = adapter.provider.label;
    final connected = adapter.supportsDirectUpload;
    final text = connected
        ? 'Connect your account to upload from Trippy and see the photos by '
            'trip day.'
        : adapter.provider == PhotoProviderType.other
            ? 'Opens with one tap. Trippy cannot show or add photos here.'
            : adapter.provider.hasApi
                ? 'Opens in $label with one tap. Uploading and showing photos '
                    'inside Trippy are not available yet.'
                : '$label does not let other apps add or show photos of shared '
                    'albums, so this one opens in $label with one tap.';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          connected ? Icons.cloud_upload_outlined : Icons.info_outline_rounded,
          size: 16,
          color: AppColors.textSecondary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style:
                const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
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
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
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
                  OutlinedButton(
                    onPressed: _busy ? null : _create,
                    child: const Text('Create a new album'),
                  ),
              ],
            ],
          ),
          if (_busy) const LinearProgressIndicator(),
          if (albums != null && albums.isEmpty && !_busy)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('No albums found.', style: TextStyle(fontSize: 12)),
            ),
          if (albums != null && albums.isNotEmpty)
            DropdownButtonFormField<String>(
              key: const ValueKey('account_album_picker'),
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Your albums'),
              initialValue: albums.any((a) => a.id == widget.selectedId)
                  ? widget.selectedId
                  : null,
              items: [
                for (final album in albums)
                  DropdownMenuItem(
                    value: album.id,
                    child: Text(album.title, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (id) =>
                  widget.onSelected(albums.firstWhere((a) => a.id == id)),
            ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Colors.red.shade700, fontSize: 12),
            ),
        ],
      ),
    );
  }
}
