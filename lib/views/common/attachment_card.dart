import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/utils/attachment_upload_helper.dart';
import '../../models/models.dart';
import '../../services/offline/attachment_cache_service.dart';
import '../../state/travel_wallet_providers.dart';
import '../ui/ui.dart';
import 'document_viewer.dart';

extension AttachmentCategoryStyle on AttachmentCategory {
  IconData get icon => switch (this) {
        AttachmentCategory.boardingPass => Icons.airplane_ticket_rounded,
        AttachmentCategory.visa => Icons.approval_rounded,
        AttachmentCategory.hotelConfirmation => Icons.hotel_rounded,
        AttachmentCategory.ticket => Icons.confirmation_number_rounded,
        AttachmentCategory.idPassport => Icons.badge_rounded,
        AttachmentCategory.insurance => Icons.health_and_safety_rounded,
        AttachmentCategory.other => Icons.description_rounded,
      };

  Color color(TideColors c) => switch (this) {
        AttachmentCategory.boardingPass => c.onFlight,
        AttachmentCategory.hotelConfirmation => c.onStay,
        AttachmentCategory.ticket => c.onAttraction,
        _ => c.primary,
      };
}

/// Asks for a document category. Null when dismissed.
Future<AttachmentCategory?> pickAttachmentCategory(
  BuildContext context,
  AttachmentCategory current,
) =>
    showDialog<AttachmentCategory>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Document type'),
        children: [
          for (final category in AttachmentCategory.values)
            RowEntry(
              key: ValueKey('attachment_category_${category.id}'),
              icon: category.icon,
              title: category.displayName,
              selected: category == current,
              onTap: () => Navigator.pop(ctx, category),
            ),
        ],
      ),
    );

/// A document as a card: preview, name, category, and whether it opens offline.
/// Actions without a callback are not shown.
class AttachmentCard extends ConsumerWidget {
  final String attachment;
  final AttachmentCategory category;
  final bool isPinned;

  /// Is shown beside the list
  final bool isOpen;
  final VoidCallback onOpen;
  final String? subtitle;

  /// Who shared it, or "Group".
  final String? badge;
  final VoidCallback? onTogglePin;
  final ValueChanged<AttachmentCategory>? onCategoryChanged;
  final VoidCallback? onRename;
  final VoidCallback? onRemove;

  const AttachmentCard({
    super.key,
    required this.attachment,
    required this.category,
    required this.isPinned,
    this.isOpen = false,
    required this.onOpen,
    this.subtitle,
    this.badge,
    this.onTogglePin,
    this.onCategoryChanged,
    this.onRename,
    this.onRemove,
  });

  Future<void> _changeCategory(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final picked = await pickAttachmentCategory(context, category);
    if (picked != category &&
        (picked == AttachmentCategory.visa ||
            picked == AttachmentCategory.idPassport)) {
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
            content: Text('Everybody on the trip can open it here. Plans, Docs '
                'offers to move it, so that only its traveler and Editors '
                'can.')));
    }
    if (picked != null) onCategoryChanged!(picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.tide;
    final isOffline =
        ref.watch(attachmentCachedProvider(attachment)).value ?? false;
    final name = AttachmentUploadHelper.formatAttachmentLabel(attachment);
    final actions = [
      if (onTogglePin != null)
        MenuAction(
            isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
            isPinned ? 'Unpin' : 'Pin to the top',
            onTogglePin!),
      if (onRename != null)
        MenuAction(Icons.edit_outlined, 'Rename', onRename!),
      if (onCategoryChanged != null)
        MenuAction(Icons.label_outline_rounded, 'Change type',
            () => _changeCategory(context)),
      if (onRemove != null)
        MenuAction(Icons.delete_outline_rounded, 'Remove', onRemove!,
            destructive: true),
    ];
    return Material(
      color: c.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TideRadius.control),
        side: isOpen
            ? BorderSide(color: c.primary, width: 2)
            : BorderSide(color: c.line),
      ),
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _Thumbnail(attachment: attachment, category: category),
                  Positioned(
                    left: 8,
                    top: 8,
                    right: 8,
                    child: Wrap(spacing: 4, runSpacing: 4, children: [
                      if (isPinned)
                        const StatusBadge('Pinned',
                            icon: Icons.push_pin_rounded,
                            tone: BadgeTone.solid),
                      if (badge != null)
                        StatusBadge(badge!,
                            icon: Icons.groups_rounded,
                            tone: BadgeTone.solid),
                    ]),
                  ),
                ],
              ),
            ),
            Padding(
              padding:
                  EdgeInsets.fromLTRB(12, 6, actions.isEmpty ? 12 : 0, 6),
              child: Row(children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          style: TideText.bodyStrong,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      Row(children: [
                        if (isOffline) ...[
                          Tooltip(
                            message: 'Saved on this device',
                            child: Icon(Icons.offline_pin_rounded,
                                size: 14, color: c.onSuccessTint),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            subtitle ?? category.displayName,
                            style:
                                TideText.caption.copyWith(color: c.inkMuted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ]),
                    ],
                  ),
                ),
                if (actions.isNotEmpty)
                  ActionsButton(
                      tooltip: 'More for $name',
                      title: name,
                      actions: actions),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _Thumbnail extends ConsumerWidget {
  final String attachment;
  final AttachmentCategory category;

  const _Thumbnail({required this.attachment, required this.category});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPdf = AttachmentCacheService.isPdf(attachment);
    final placeholder = ColoredBox(
      color: category.color(context.tide).withValues(alpha: 0.10),
      child: Center(
        child: Icon(
          isPdf ? Icons.picture_as_pdf_rounded : category.icon,
          size: 34,
          color: isPdf ? context.tide.danger : category.color(context.tide),
        ),
      ),
    );
    if (isPdf) {
      final page = ref.watch(pdfPreviewProvider(attachment)).value;
      if (page == null) return placeholder;
      return Image.memory(
        page,
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => placeholder,
      );
    }
    if (!AttachmentCacheService.isImage(attachment)) return placeholder;

    // Decoded at card size, so large photos do not fill up memory.
    const decodeWidth = 480;
    Widget onError(BuildContext _, Object _, StackTrace? _) => placeholder;
    return ref.watch(attachmentThumbnailProvider(attachment)).when(
          loading: () => placeholder,
          error: (_, _) => placeholder,
          data: (Uint8List? bytes) {
            if (bytes != null) {
              return Image.memory(
                bytes,
                fit: BoxFit.cover,
                cacheWidth: decodeWidth,
                gaplessPlayback: true,
                errorBuilder: onError,
              );
            }
            if (!AttachmentUploadHelper.isUrl(attachment)) return placeholder;
            return Image.network(
              AttachmentUploadHelper.extractUrlOrPath(attachment),
              fit: BoxFit.cover,
              cacheWidth: decodeWidth,
              errorBuilder: onError,
            );
          },
        );
  }
}

/// Cards side by side: two on a phone, more on wider screens. Pinned ones are
/// larger.
class AttachmentCardLayout extends StatelessWidget {
  final List<AttachmentCard> children;

  const AttachmentCardLayout({super.key, required this.children});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          const spacing = 10.0;
          final text = MediaQuery.textScalerOf(context).scale(1);
          final columns = (box.maxWidth / (200 * text)).floor().clamp(
              // Two fit on any phone unless the text is large
              text <= 1.3 && box.maxWidth > 250 ? 2 : 1,
              5);
          final width = (box.maxWidth - spacing * (columns - 1)) / columns;
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final child in children)
                SizedBox(
                  width: child.isPinned && columns > 1
                      ? width * 2 + spacing
                      : width,
                  height: (child.isPinned ? 150 : 108) + 58 * text,
                  child: child,
                ),
            ],
          );
        },
      );
}

/// Opens one of [documents], with the others a swipe away, then refreshes the offline
/// badges, because viewing a document also saves it for offline use.
Future<void> openAttachmentCarousel(
  BuildContext context,
  WidgetRef ref, {
  required List<ViewedDocument> documents,
  required int initialIndex,
}) async {
  await DocumentViewerScreen.open(context, documents,
      initialIndex: initialIndex);
  if (!context.mounted) return;
  ref.invalidate(attachmentCachedProvider);
  ref.invalidate(attachmentThumbnailProvider);
  for (final document in documents) {
    // Only those without one, as nothing else can have changed
    if (ref.exists(pdfPreviewProvider(document.attachment)) &&
        ref.read(pdfPreviewProvider(document.attachment)).value == null) {
      ref.invalidate(pdfPreviewProvider(document.attachment));
    }
  }
}

/// The documents of one item, pinned ones first.
class AttachmentCardGrid extends ConsumerWidget {
  final List<String> attachments;
  final Map<String, AttachmentMeta> attachmentMeta;
  final AttachmentCategory defaultCategory;

  /// Null where documents have no type and pin, or cannot be changed.
  final ValueChanged<Map<String, AttachmentMeta>>? onMetaChanged;
  final ValueChanged<int>? onRename;
  final ValueChanged<int>? onRemove;

  const AttachmentCardGrid({
    super.key,
    required this.attachments,
    required this.attachmentMeta,
    required this.defaultCategory,
    this.onMetaChanged,
    this.onRename,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void update(String attachment, AttachmentMeta meta) => onMetaChanged!(
          attachmentMeta.withMeta(
            attachment,
            meta.copyWith(
              mimeType: AttachmentCacheService.resolveMimeType(attachment),
            ),
          ),
        );

    final order = [
      for (final pinned in [true, false])
        for (final (i, attachment) in attachments.indexed)
          if (attachmentMeta.of(attachment).isPinned == pinned) i,
    ];
    final shown = [for (final i in order) attachments[i]];
    AttachmentCard card(int at, int i) {
      final attachment = attachments[i];
      final meta = attachmentMeta.of(attachment);
      final changes = onMetaChanged != null;
      return AttachmentCard(
        key: ValueKey('attachment_card_$i'),
        attachment: attachment,
        category: meta.category ?? defaultCategory,
        isPinned: meta.isPinned,
        onOpen: () => openAttachmentCarousel(context, ref,
            documents: [for (final one in shown) ViewedDocument(one)],
            initialIndex: at),
        onTogglePin: changes
            ? () => update(attachment, meta.copyWith(isPinned: !meta.isPinned))
            : null,
        onCategoryChanged: changes
            ? (category) =>
                update(attachment, meta.copyWith(category: category))
            : null,
        onRename: onRename == null ? null : () => onRename!(i),
        onRemove: onRemove == null ? null : () => onRemove!(i),
      );
    }

    return AttachmentCardLayout(
        children: [for (final (at, i) in order.indexed) card(at, i)]);
  }
}
