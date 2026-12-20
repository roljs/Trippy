import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../models/models.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../common/attachment_card.dart';
import '../common/offline_sync_dialog.dart';

/// Every travel document of the active trip, with what today needs on top.
class TravelWalletScreen extends ConsumerStatefulWidget {
  const TravelWalletScreen({super.key});

  static Future<void> open(BuildContext context, WidgetRef ref) {
    ref.invalidate(currentTimeProvider);
    return Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const TravelWalletScreen()),
    );
  }

  @override
  ConsumerState<TravelWalletScreen> createState() => _TravelWalletScreenState();
}

class _TravelWalletScreenState extends ConsumerState<TravelWalletScreen> {
  /// Both unset means "All".
  WalletSection? _section;
  bool _sharedOnly = false;

  void _filter({WalletSection? section, bool sharedOnly = false}) =>
      setState(() {
        _section = section;
        _sharedOnly = sharedOnly;
      });

  void _save(WalletDocument doc, AttachmentMeta meta) {
    // Not awaited: offline, Firestore only completes once it is back online,
    // while the change already shows.
    saveWalletDocumentMeta(ref, doc, meta).catchError((Object e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not update the document: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(activeTripProvider);
    final docs = ref.watch(activeTripWalletDocumentsProvider);
    final spotlight = ref.watch(walletSpotlightProvider);
    final isAll = _section == null && !_sharedOnly;

    return Scaffold(
      key: const ValueKey('travel_wallet_screen'),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Travel Wallet',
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
          if (trip != null && docs.isNotEmpty)
            IconButton(
              key: const ValueKey('wallet_offline_button'),
              icon: const Icon(Icons.cloud_download_outlined),
              tooltip: 'Save for offline',
              onPressed: () async {
                await OfflineSyncDialog.show(context, trip: trip);
                if (mounted) ref.invalidate(attachmentCachedProvider);
              },
            ),
        ],
      ),
      body: docs.isEmpty
          ? const _Message(
              icon: Icons.wallet_rounded,
              text: 'No documents yet.\nAdd boarding passes, vouchers and '
                  'tickets from the Docs & Links tab of a flight, stay or '
                  'activity.',
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    _buildFilters(docs),
                    const SizedBox(height: 8),
                    if (isAll) ...[
                      _buildGroup(
                        'Right Now / Today',
                        spotlight,
                        key: const ValueKey('wallet_spotlight'),
                        icon: Icons.bolt_rounded,
                      ),
                      for (final section in WalletSection.values)
                        _buildGroup(section.label, [
                          for (final doc in docs)
                            if (doc.section == section && !doc.isInSpotlight)
                              doc,
                        ]),
                    ] else
                      _buildFiltered(docs),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildFilters(List<WalletDocument> docs) {
    final chips = [
      _chip('all', 'All', docs.length, _section == null && !_sharedOnly,
          () => _filter()),
      for (final section in WalletSection.values)
        _chip(
          section.name,
          section.label,
          docs.where((d) => d.section == section).length,
          _section == section,
          () => _filter(section: section),
        ),
      _chip(
        'shared',
        'Shared by Group',
        docs.where((d) => d.isFromGroup).length,
        _sharedOnly,
        () => _filter(sharedOnly: true),
      ),
    ];
    if (MediaQuery.sizeOf(context).width >= 600) {
      return Wrap(spacing: 8, runSpacing: 4, children: chips);
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final chip in chips)
            Padding(padding: const EdgeInsets.only(right: 8), child: chip),
        ],
      ),
    );
  }

  Widget _chip(
    String id,
    String label,
    int count,
    bool selected,
    VoidCallback onTap,
  ) =>
      ChoiceChip(
        key: ValueKey('wallet_filter_$id'),
        label: Text(count == 0 ? label : '$label ($count)'),
        selected: selected,
        onSelected: (_) => onTap(),
      );

  Widget _buildFiltered(List<WalletDocument> docs) {
    final matches = [
      for (final doc in docs)
        if (_sharedOnly ? doc.isFromGroup : doc.section == _section) doc,
    ];
    if (matches.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 48),
        child: _Message(
          icon: Icons.folder_open_rounded,
          text: 'No documents here.',
        ),
      );
    }
    return _buildGroup(
      _sharedOnly ? 'Shared by Group' : _section!.label,
      matches,
    );
  }

  Widget _buildGroup(
    String title,
    List<WalletDocument> docs, {
    Key? key,
    IconData? icon,
  }) {
    if (docs.isEmpty) return const SizedBox.shrink();
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: AppColors.primary),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
        AttachmentCardLayout(
          children: [
            for (final (i, doc) in docs.indexed)
              AttachmentCard(
                attachment: doc.attachment,
                category: doc.category,
                isPinned: doc.isPinned,
                subtitle: doc.sourceTitle,
                badge: doc.ownerName ?? (doc.isFromGroup ? 'Group' : null),
                onOpen: () => openAttachmentCarousel(
                  context,
                  ref,
                  attachments: [for (final d in docs) d.attachment],
                  initialIndex: i,
                ),
                onTogglePin: doc.canEdit
                    ? () => _save(
                          doc,
                          doc.meta.copyWith(isPinned: !doc.isPinned),
                        )
                    : null,
                onCategoryChanged: doc.canEdit
                    ? (category) =>
                        _save(doc, doc.meta.copyWith(category: category))
                    : null,
              ),
          ],
        ),
      ],
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Message({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 44, color: AppColors.textSecondary),
              const SizedBox(height: 12),
              Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      );
}
