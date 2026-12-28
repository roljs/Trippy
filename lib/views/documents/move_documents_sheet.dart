import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/models.dart';
import '../../state/movable_documents.dart';
import '../../state/travel_documents.dart';
import '../common/attachment_card.dart';
import '../ui/ui.dart';
import 'document_parts.dart';

/// Offers to move passports and visas that are kept as attachments, where
/// everybody on the trip can open them.
class MoveDocumentsNote extends ConsumerWidget {
  const MoveDocumentsNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(movableDocumentsProvider).length;
    if (count == 0) return const SizedBox.shrink();
    return NoteBanner(
      key: const ValueKey('move_documents'),
      icon: Icons.drive_file_move_outline,
      title: count == 1
          ? 'Move 1 passport or visa here?'
          : 'Move $count passports and visas here?',
      text: 'As attachments, everybody on the trip can open them.',
      action: TextButton(
        onPressed: () => MoveDocumentsSheet.show(context),
        child: const Text('Move'),
      ),
    );
  }
}

/// The passports and visas among the attachments of the open trip, to move
/// one by one
class MoveDocumentsSheet extends ConsumerStatefulWidget {
  const MoveDocumentsSheet({super.key});

  static Future<void> show(BuildContext context) =>
      showEditor(context, (_) => const MoveDocumentsSheet());

  @override
  ConsumerState<MoveDocumentsSheet> createState() =>
      _MoveDocumentsSheetState();
}

class _MoveDocumentsSheetState extends ConsumerState<MoveDocumentsSheet> {
  final _travelers = <String, String>{};
  String? _moving;

  Future<void> _move(
      TripDocuments docs, MovableDocument m, String travelerId) async {
    setState(() => _moving = m.attachment);
    await attemptWithDocuments(
      context,
      () => ref.read(travelDocumentServerProvider).move(
            docs.trip.id,
            targetType: m.targetType,
            targetId: m.targetId,
            attachment: m.attachment,
            kind: m.category == AttachmentCategory.visa
                ? TravelDocumentKind.visa
                : TravelDocumentKind.passport,
            travelerId: travelerId,
          ),
      failed: 'It could not be moved',
      done: 'Moved to Docs. Add its dates there.',
    );
    if (mounted) setState(() => _moving = null);
  }

  @override
  Widget build(BuildContext context) {
    final docs = ref.watch(activeTripDocumentsProvider);
    final found = ref.watch(movableDocumentsProvider);
    return SheetFrame(
      title: 'Move to Docs',
      footer: found.isNotEmpty
          ? null
          : FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done')),
      children: [
        if (docs == null || found.isEmpty)
          const Text('No passports or visas are left among the attachments.')
        else ...[
          const Text('In Docs, only the traveler, Editors and coordinators '
              'can open them. Links to them that were shared before stop '
              'working.'),
          for (final m in found)
            RowBlock(children: [
              RowEntry(
                icon: m.category.icon,
                title: m.title,
                subtitle: '${m.category.displayName}, in ${m.source}',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: TideSpace.s3,
                  children: [
                    if (docs.travelers.length > 1)
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final t in docs.travelers)
                          TideChip(
                            t.name,
                            key: ValueKey('move_for_${t.id}_${m.targetId}'),
                            outlined: true,
                            selected: _travelers[m.attachment] == t.id,
                            onTap: _moving != null
                                ? null
                                : () => setState(
                                    () => _travelers[m.attachment] = t.id),
                          ),
                      ]),
                    BusyButton(
                      key: ValueKey('move_${m.targetId}'),
                      label: docs.travelers.length > 1 &&
                              _travelers[m.attachment] == null
                          ? 'Choose whose it is'
                          : 'Move',
                      busyLabel: 'Moving',
                      busy: _moving == m.attachment,
                      onPressed: _moving != null
                          ? null
                          : switch (docs.travelers.length == 1
                                ? docs.travelers.single.id
                                : _travelers[m.attachment]) {
                              null => null,
                              final id => () => _move(docs, m, id),
                            },
                    ),
                  ],
                ),
              ),
            ]),
        ],
      ],
    );
  }
}
