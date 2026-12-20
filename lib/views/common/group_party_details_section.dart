import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/attachment_upload_helper.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import 'attachment_preview_dialog.dart';
import 'notes_and_attachments_section.dart';

/// Pay-as-you-go Shareable Personal Details section shown on Group Items.
/// Collapsed to a single subtle button when empty; shows always-visible
/// Private vs Shared with Group status pill and clickable peer shared chips.
class GroupPartyDetailsSection extends ConsumerStatefulWidget {
  final String groupId;
  final GroupItemType itemType;
  final String itemId;

  const GroupPartyDetailsSection({
    super.key,
    required this.groupId,
    required this.itemType,
    required this.itemId,
  });

  @override
  ConsumerState<GroupPartyDetailsSection> createState() =>
      _GroupPartyDetailsSectionState();
}

class _GroupPartyDetailsSectionState
    extends ConsumerState<GroupPartyDetailsSection> {
  bool _expanded = false;
  bool _hydrated = false;
  bool _saving = false;
  bool _isSharedWithGroup = false;
  final _seatCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  List<String> _links = [];
  List<String> _attachments = [];
  Map<String, AttachmentMeta> _attachmentMeta = {};

  @override
  void dispose() {
    _seatCtrl.dispose();
    _refCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _hydrateFrom(GroupPartyDetails? details, Trip activeTrip) {
    if (_hydrated) return;
    _hydrated = true;
    if (details != null) {
      _isSharedWithGroup = details.isSharedWithGroup;
      _seatCtrl.text = details.seat ?? '';
      _refCtrl.text = details.confirmationRef ?? '';
      _notesCtrl.text = details.notes ?? '';
      _links = List<String>.from(details.links);
      _attachments = List<String>.from(details.attachments);
      _attachmentMeta = details.attachmentMeta;
      if (details.hasAnyContent) {
        _expanded = true;
      }
    } else {
      _isSharedWithGroup = false; // Default private until explicitly shared
    }
  }

  Future<void> _save(Trip activeTrip) async {
    setState(() => _saving = true);
    try {
      final details = GroupPartyDetails(
        partyTripId: activeTrip.id,
        partyDisplayName: activeTrip.groupPartyName ?? 'You',
        groupId: widget.groupId,
        itemType: widget.itemType,
        itemId: widget.itemId,
        isSharedWithGroup: _isSharedWithGroup,
        seat: _seatCtrl.text.trim().isNotEmpty ? _seatCtrl.text.trim() : null,
        confirmationRef:
            _refCtrl.text.trim().isNotEmpty ? _refCtrl.text.trim() : null,
        notes: _notesCtrl.text.trim().isNotEmpty ? _notesCtrl.text.trim() : null,
        links: _links,
        attachments: _attachments,
        attachmentMeta: _attachmentMeta.keepFor(_attachments),
        updatedAt: DateTime.now(),
      );
      await ref.read(tripRepositoryProvider).saveGroupPartyDetails(details);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isSharedWithGroup
                  ? 'Personal details saved & shared with group.'
                  : 'Personal details saved (Private to your party).',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _openPeerDetailsSheet(BuildContext context, GroupPartyDetails peer) {
    final isMobile = MediaQuery.sizeOf(context).width < 600;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        key: ValueKey('peer_shared_details_dialog_${peer.partyTripId}'),
        insetPadding: isMobile
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 24)
            : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: isMobile ? double.infinity : 440),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.person_outline, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "${peer.partyDisplayName}'s Shared Details",
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Divider(),
                  if (peer.seat != null && peer.seat!.isNotEmpty)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.airline_seat_recline_normal, size: 18),
                      title: const Text('Seat', style: TextStyle(fontSize: 12)),
                      subtitle: Text(
                        peer.seat!,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  if (peer.confirmationRef != null &&
                      peer.confirmationRef!.isNotEmpty)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.confirmation_number_outlined, size: 18),
                      title: const Text('Confirmation Ref', style: TextStyle(fontSize: 12)),
                      subtitle: Text(
                        peer.confirmationRef!,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (peer.notes != null && peer.notes!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    const Text(
                      'Notes',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(peer.notes!, style: const TextStyle(fontSize: 13)),
                  ],
                  if (peer.links.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Links',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: peer.links.map((raw) {
                        return ActionChip(
                          avatar: const Icon(Icons.link_rounded, size: 14),
                          label: Text(
                            AttachmentUploadHelper.formatLinkLabel(raw),
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () =>
                              AttachmentUploadHelper.openLink(raw),
                        );
                      }).toList(),
                    ),
                  ],
                  if (peer.attachments.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Attachments',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: peer.attachments.map((raw) {
                        return ActionChip(
                          avatar: const Icon(Icons.attach_file_rounded, size: 14),
                          label: Text(
                            AttachmentUploadHelper.formatAttachmentLabel(raw),
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () => AttachmentPreviewDialog.show(
                            ctx,
                            rawAttachment: raw,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeTrip = ref.watch(activeTripProvider);
    if (activeTrip == null || !activeTrip.isInGroup) {
      return const SizedBox.shrink();
    }

    final myDetails = myGroupPartyDetailsProvider((
      groupId: widget.groupId,
      itemType: widget.itemType,
      itemId: widget.itemId,
      partyTripId: activeTrip.id,
    ));
    final myDetailsAsync = ref.watch(myDetails);
    final sharedDetailsAsync = ref.watch(
      sharedGroupPartyDetailsProvider((
        groupId: widget.groupId,
        itemType: widget.itemType,
        itemId: widget.itemId,
      )),
    );

    if (myDetailsAsync.hasValue) {
      _hydrateFrom(myDetailsAsync.value, activeTrip);
    }

    final otherShared = (sharedDetailsAsync.value ?? const <GroupPartyDetails>[])
        .where((d) => d.partyTripId != activeTrip.id && d.hasAnyContent)
        .toList();

    return Column(
      key: const ValueKey('group_party_details_section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!_expanded)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('add_my_personal_details_btn'),
              onPressed: () => setState(() => _expanded = true),
              icon: const Icon(Icons.add_circle_outline, size: 16),
              label: const Text(
                'Add my personal details (seat, ref, private/shared files)',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _isSharedWithGroup
                    ? AppColors.primary.withValues(alpha: 0.45)
                    : AppColors.border,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'My Personal Details',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    ChoiceChip(
                      key: const ValueKey('my_personal_details_share_toggle'),
                      avatar: Icon(
                        _isSharedWithGroup
                            ? Icons.groups_rounded
                            : Icons.lock_outline,
                        size: 14,
                        color: _isSharedWithGroup
                            ? AppColors.primary
                            : AppColors.textSecondary,
                      ),
                      label: Text(
                        _isSharedWithGroup ? 'Shared with Group' : 'Private',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      selected: _isSharedWithGroup,
                      onSelected: (val) =>
                          setState(() => _isSharedWithGroup = val),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (widget.itemType != GroupItemType.stay) ...[
                      Expanded(
                        child: TextField(
                          key: const ValueKey('personal_details_seat_field'),
                          controller: _seatCtrl,
                          decoration: const InputDecoration(
                            labelText: 'My Seat',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: TextField(
                        key: const ValueKey('personal_details_ref_field'),
                        controller: _refCtrl,
                        decoration: const InputDecoration(
                          labelText: 'My Booking Ref',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                NotesAndAttachmentsSection(
                  notesController: _notesCtrl,
                  links: _links,
                  attachments: _attachments,
                  tripId: activeTrip.id,
                  canUpload: ref.watch(canEditActiveTripProvider),
                  onSaveAttachment: !ref.watch(canEditActiveTripProvider) ||
                          !myDetailsAsync.hasValue
                      ? null
                      : (attachment, {replaces, meta}) => saveAttachment(
                            ref.read(tripRepositoryProvider),
                            ref.read(myDetails).value ??
                                GroupPartyDetails(
                                  partyTripId: activeTrip.id,
                                  partyDisplayName:
                                      activeTrip.groupPartyName ?? 'You',
                                  groupId: widget.groupId,
                                  itemType: widget.itemType,
                                  itemId: widget.itemId,
                                  updatedAt: DateTime.now(),
                                ),
                            attachment,
                            replaces: replaces,
                            meta: meta,
                          ),
                  onLinksChanged: (l) => setState(() => _links = l),
                  onAttachmentsChanged: (a) => setState(() => _attachments = a),
                  attachmentMeta: _attachmentMeta,
                  defaultCategory: switch (widget.itemType) {
                    GroupItemType.flight => AttachmentCategory.boardingPass,
                    GroupItemType.stay => AttachmentCategory.hotelConfirmation,
                    GroupItemType.activity => AttachmentCategory.ticket,
                  },
                  onAttachmentMetaChanged: (m) =>
                      setState(() => _attachmentMeta = m),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton.icon(
                    key: const ValueKey('save_my_personal_details_btn'),
                    onPressed: _saving ? null : () => _save(activeTrip),
                    icon: const Icon(Icons.save_outlined, size: 16),
                    label: Text(
                      _isSharedWithGroup
                          ? 'Save & Share Details'
                          : 'Save Private Details',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),

        // Shared by Others row (only shown when >= 1 peer shared details)
        if (otherShared.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Shared by others (${otherShared.length})',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: otherShared.map((peer) {
              final hint = peer.summaryHint;
              return ActionChip(
                key: ValueKey('peer_shared_details_chip_${peer.partyTripId}'),
                avatar: const Icon(Icons.groups_rounded, size: 14, color: AppColors.primary),
                label: Text(
                  hint.isNotEmpty
                      ? '${peer.partyDisplayName} • $hint'
                      : peer.partyDisplayName,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
                onPressed: () => _openPeerDetailsSheet(context, peer),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}
