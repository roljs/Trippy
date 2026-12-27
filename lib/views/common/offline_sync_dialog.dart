import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/attachment_upload_helper.dart';
import '../../models/models.dart';
import '../../services/offline/offline_sync_service.dart';
import '../../state/travel_documents.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../ui/ui.dart';

enum _Progress { waiting, saving, saved, failed }

/// A file or travel document of the trip
class _Item {
  final String id, title, source;
  final bool isSaved;
  final Future<bool> Function() save;
  const _Item(this.id,
      {required this.title,
      required this.source,
      required this.isSaved,
      required this.save});
}

/// Saves a trip on this device and shows how far it is. It starts by itself,
/// can be paused, and tries single files again.
class OfflineSyncDialog extends ConsumerStatefulWidget {
  final Trip trip;

  const OfflineSyncDialog({super.key, required this.trip});

  static Future<void> show(BuildContext context, {required Trip trip}) =>
      showEditor(context, (_) => OfflineSyncDialog(trip: trip));

  @override
  ConsumerState<OfflineSyncDialog> createState() => _OfflineSyncDialogState();
}

class _OfflineSyncDialogState extends ConsumerState<OfflineSyncDialog> {
  late final _service = ref.read(offlineSyncServiceProvider);
  late final _container = ProviderScope.containerOf(context, listen: false);

  /// Null until the plans were read
  List<_Item>? _files;
  final _progress = <String, _Progress>{};
  bool _failed = false;
  bool _paused = false;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() => _failed = false);
    try {
      final files = [
        for (final f in await _service.prepareTrip(widget.trip.id))
          _Item(
            f.attachment,
            title: f.source == OfflineFile.tripPhoto
                ? 'Trip photo'
                : AttachmentUploadHelper.formatAttachmentLabel(f.attachment),
            source: f.source == OfflineFile.tripPhoto ? 'Saved' : f.source,
            isSaved: f.isSaved,
            save: () => _service.saveFile(f),
          ),
        ...await _travelDocuments(),
      ];
      if (!mounted) return;
      setState(() {
        _files = files;
        for (final file in files) {
          _progress[file.id] =
              file.isSaved ? _Progress.saved : _Progress.waiting;
        }
      });
      await _run();
    } catch (e) {
      debugPrint('Could not save a trip for offline: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  /// One after the other, so that a slow connection finishes some of them
  Future<void> _run() async {
    if (_running) return;
    _running = true;
    for (final file in _files!) {
      if (!mounted || _paused) break;
      if (_progress[file.id] == _Progress.waiting) await _save(file);
    }
    _running = false;
    if (mounted) setState(() {});
  }

  /// Those the user may open. Only on phones, where they are encrypted.
  Future<List<_Item>> _travelDocuments() async {
    final files = ref.read(travelDocumentFilesProvider);
    if (!files.canSave) return const [];
    final trip = widget.trip;
    final me = ref.read(currentUserIdProvider);
    final rights = documentRights(trip, me);
    if (rights == DocumentRights.none) return const [];
    final names = {for (final t in trip.documentTravelers) t.id: t.name};
    final found = await files.data
        .watchTrip(trip.id,
            travelerId:
                rights == DocumentRights.all ? null : trip.travelerIdOf(me))
        .first;
    return [
      for (final d in found)
        _Item(
          'travel_document:${d.id}',
          title: d.name,
          source: names[d.travelerId] ?? 'Travel document',
          isSaved: await files.isSaved(d),
          save: () => files.save(d),
        ),
    ];
  }

  Future<void> _save(_Item file) async {
    setState(() => _progress[file.id] = _Progress.saving);
    final saved = await file.save();
    _container.invalidate(attachmentCachedProvider);
    _container.invalidate(attachmentThumbnailProvider);
    _container.invalidate(tripOfflineStatusProvider(widget.trip.id));
    if (!mounted) return;
    setState(() => _progress[file.id] =
        saved ? _Progress.saved : _Progress.failed);
  }

  void _togglePause() {
    setState(() => _paused = !_paused);
    if (!_paused) _run();
  }

  Future<void> _remove() async {
    final agreed = await confirm(context,
        title: 'Remove the saved files?',
        text: 'The files of ${widget.trip.title} are removed from this '
            'device. They stay in your trip and can be saved again.',
        action: 'Remove files',
        destructive: true);
    if (!agreed || !mounted) return;
    await _service.removeTripOfflineCache(widget.trip.id);
    await ref.read(documentVaultProvider).remove(widget.trip.id);
    _container.invalidate(attachmentCachedProvider);
    _container.invalidate(attachmentThumbnailProvider);
    _container.invalidate(tripOfflineStatusProvider(widget.trip.id));
    if (mounted) Navigator.pop(context);
  }

  int _count(_Progress state) =>
      _progress.values.where((one) => one == state).length;

  @override
  Widget build(BuildContext context) {
    final files = _files;
    final c = context.tide;
    if (_failed) {
      return SheetFrame(title: 'Save for offline', children: [
        EmptyState.failed(what: 'Your trip', onRetry: _start),
      ]);
    }
    if (files == null) {
      return SheetFrame(title: 'Save for offline', children: [
        TintPanel(icon: Icons.cloud_download_outlined, title: 'Saving', children: [
          const LinearProgressIndicator(),
          Text('Reading your plans and notes',
              style: TideText.detail.copyWith(color: c.inkMuted)),
        ]),
      ]);
    }
    final saved = _count(_Progress.saved);
    final failed = _count(_Progress.failed);
    final open = _count(_Progress.waiting) + _count(_Progress.saving);
    return SheetFrame(
      title: 'Save for offline',
      footer: Row(children: [
        if (saved > 0 && open == 0)
          Expanded(
            child: TextButton(
                key: const ValueKey('offline_remove'),
                style: dangerTextButton(context),
                onPressed: _remove,
                child: const Text('Remove files')),
          ),
        Expanded(
          child: open > 0
              ? OutlinedButton(
                  key: const ValueKey('offline_pause'),
                  onPressed: _togglePause,
                  child: Text(_paused ? 'Continue' : 'Pause'))
              : FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done')),
        ),
      ]),
      children: [
        TintPanel(
          key: const ValueKey('offline_progress'),
          icon: open == 0 && failed == 0
              ? Icons.cloud_done_outlined
              : Icons.cloud_download_outlined,
          title: files.isEmpty
              ? 'Your plans are saved'
              : open == 0 && failed == 0
                  ? 'Everything is saved'
                  : '$saved of ${files.length} saved',
          children: [
            if (files.isNotEmpty)
              Semantics(
                label: '${(100 * saved / files.length).round()} percent',
                child: LinearProgressIndicator(value: saved / files.length),
              ),
            Text(
                open > 0
                    ? _paused
                        ? 'Paused. Plans and notes are already saved.'
                        : 'Keep Trippy open until it\'s done. Plans and notes '
                            'are already saved.'
                    : failed > 0
                        ? 'Plans and notes are saved. Some files are missing.'
                        : 'Plans, notes and files open without a connection.',
                style: TideText.detail.copyWith(color: c.inkMuted)),
          ],
        ),
        if (files.isNotEmpty)
          RowBlock(children: [for (final file in files) _row(file)]),
      ],
    );
  }

  Widget _row(_Item file) {
    final c = context.tide;
    final state = _progress[file.id]!;
    return RowEntry(
      leading: switch (state) {
        _Progress.saved =>
          Icon(Icons.check_rounded, size: 22, color: c.onSuccessTint),
        _Progress.saving => const SizedBox.square(
            dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
        _Progress.waiting =>
          Icon(Icons.schedule_rounded, size: 22, color: c.inkMuted),
        _Progress.failed =>
          Icon(Icons.warning_amber_rounded, size: 22, color: c.onWarningTint),
      },
      title: file.title,
      subtitle: switch (state) {
        _Progress.waiting => 'Waiting',
        _Progress.saving => 'Saving',
        _Progress.failed => 'Couldn\'t be downloaded',
        _Progress.saved => file.source,
      },
      end: state != _Progress.failed
          ? null
          : TextButton(
              onPressed: () => _save(file), child: const Text('Try again')),
    );
  }
}
