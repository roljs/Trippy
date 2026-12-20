import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/attachment_upload_helper.dart';
import '../../models/models.dart';
import '../../services/offline/attachment_cache_service.dart';
import '../../state/travel_wallet_providers.dart';
import 'attachment_preview_dialog.dart';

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

  Color get color => switch (this) {
        AttachmentCategory.boardingPass => AppColors.flight,
        AttachmentCategory.hotelConfirmation => AppColors.stay,
        AttachmentCategory.ticket => AppColors.attraction,
        _ => AppColors.primary,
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
        title: const Text('Document type', style: TextStyle(fontSize: 16)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
        children: [
          for (final category in AttachmentCategory.values)
            ListTile(
              key: ValueKey('attachment_category_${category.id}'),
              leading: Icon(category.icon, color: category.color, size: 20),
              title: Text(category.displayName),
              trailing: category == current
                  ? const Icon(Icons.check_rounded, color: AppColors.primary)
                  : null,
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
    required this.onOpen,
    this.subtitle,
    this.badge,
    this.onTogglePin,
    this.onCategoryChanged,
    this.onRename,
    this.onRemove,
  });

  Future<void> _changeCategory(BuildContext context) async {
    final picked = await pickAttachmentCategory(context, category);
    if (picked != null) onCategoryChanged!(picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOffline =
        ref.watch(attachmentCachedProvider(attachment)).value ?? false;
    final hasMenu =
        onCategoryChanged != null || onRename != null || onRemove != null;

    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isPinned ? AppColors.primary : AppColors.border,
        ),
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
                  if (badge != null)
                    Positioned(
                      left: 6,
                      top: 6,
                      right: 6,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _GroupBadge(label: badge!),
                      ),
                    ),
                  if (isOffline)
                    const Positioned(
                      right: 6,
                      bottom: 6,
                      child: Tooltip(
                        message: 'Offline Ready',
                        child: CircleAvatar(
                          radius: 10,
                          backgroundColor: Colors.white,
                          child: Icon(
                            Icons.offline_pin_rounded,
                            size: 18,
                            color: AppColors.success,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: Text(
                AttachmentUploadHelper.formatAttachmentLabel(attachment),
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  subtitle!,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            SizedBox(
              height: 40,
              child: Row(
                children: [
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      category.displayName,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                        color: category.color,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (onTogglePin != null)
                    IconButton(
                      tooltip: isPinned ? 'Unpin' : 'Pin to the top',
                      constraints:
                          const BoxConstraints.tightFor(width: 36, height: 40),
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        isPinned
                            ? Icons.push_pin_rounded
                            : Icons.push_pin_outlined,
                        size: 18,
                        color: isPinned
                            ? AppColors.primary
                            : AppColors.textSecondary,
                      ),
                      onPressed: onTogglePin,
                    ),
                  if (hasMenu)
                    SizedBox(
                      width: 36,
                      child: PopupMenuButton<VoidCallback>(
                        tooltip: 'Document options',
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.more_vert_rounded, size: 18),
                        onSelected: (action) => action(),
                        itemBuilder: (_) => [
                          if (onCategoryChanged != null)
                            PopupMenuItem(
                              value: () => _changeCategory(context),
                              child: const Text('Change type'),
                            ),
                          if (onRename != null)
                            PopupMenuItem(
                              value: onRename,
                              child: const Text('Edit name or URL'),
                            ),
                          if (onRemove != null)
                            PopupMenuItem(
                              value: onRemove,
                              child: const Text('Remove'),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupBadge extends StatelessWidget {
  final String label;

  const _GroupBadge({required this.label});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.groups_rounded, size: 12, color: AppColors.primary),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
}

class _Thumbnail extends ConsumerWidget {
  final String attachment;
  final AttachmentCategory category;

  const _Thumbnail({required this.attachment, required this.category});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPdf = AttachmentCacheService.isPdf(attachment);
    final placeholder = ColoredBox(
      color: category.color.withValues(alpha: 0.10),
      child: Center(
        child: Icon(
          isPdf ? Icons.picture_as_pdf_rounded : category.icon,
          size: 34,
          color: isPdf ? Colors.red.shade600 : category.color,
        ),
      ),
    );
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

/// Cards side by side: two on a phone, more on wider screens.
class AttachmentCardLayout extends StatelessWidget {
  final List<Widget> children;

  const AttachmentCardLayout({super.key, required this.children});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          const spacing = 10.0;
          final columns = (constraints.maxWidth / 200).floor().clamp(2, 5);
          final width =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final child in children)
                SizedBox(width: width, height: 190, child: child),
            ],
          );
        },
      );
}

/// Opens [attachments] in the full-screen viewer, then refreshes the offline
/// badges, because viewing a document also saves it for offline use.
Future<void> openAttachmentCarousel(
  BuildContext context,
  WidgetRef ref, {
  required List<String> attachments,
  required int initialIndex,
}) async {
  await AttachmentPreviewDialog.showAll(
    context,
    attachments: attachments,
    initialIndex: initialIndex,
  );
  if (!context.mounted) return;
  ref.invalidate(attachmentCachedProvider);
  ref.invalidate(attachmentThumbnailProvider);
}

/// Editable cards for the attachments of one item.
class AttachmentCardGrid extends ConsumerWidget {
  final List<String> attachments;
  final Map<String, AttachmentMeta> attachmentMeta;
  final AttachmentCategory defaultCategory;
  final ValueChanged<Map<String, AttachmentMeta>> onMetaChanged;
  final ValueChanged<int> onRename;
  final ValueChanged<int> onRemove;

  const AttachmentCardGrid({
    super.key,
    required this.attachments,
    required this.attachmentMeta,
    required this.defaultCategory,
    required this.onMetaChanged,
    required this.onRename,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void update(String attachment, AttachmentMeta meta) => onMetaChanged(
          attachmentMeta.withMeta(
            attachment,
            meta.copyWith(
              mimeType: AttachmentCacheService.resolveMimeType(attachment),
            ),
          ),
        );

    return AttachmentCardLayout(
      children: [
        for (final (i, attachment) in attachments.indexed)
          AttachmentCard(
            key: ValueKey('attachment_card_$i'),
            attachment: attachment,
            category: attachmentMeta.of(attachment).category ?? defaultCategory,
            isPinned: attachmentMeta.of(attachment).isPinned,
            onOpen: () => openAttachmentCarousel(
              context,
              ref,
              attachments: attachments,
              initialIndex: i,
            ),
            onTogglePin: () {
              final meta = attachmentMeta.of(attachment);
              update(attachment, meta.copyWith(isPinned: !meta.isPinned));
            },
            onCategoryChanged: (category) => update(
              attachment,
              attachmentMeta.of(attachment).copyWith(category: category),
            ),
            onRename: () => onRename(i),
            onRemove: () => onRemove(i),
          ),
      ],
    );
  }
}
