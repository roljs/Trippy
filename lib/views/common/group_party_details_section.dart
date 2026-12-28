import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'docs_and_links_section.dart';

/// The user's own seat, room, code, notes and documents for an item of the
/// group, and what other parties share about theirs
class GroupPartyDetailsSection extends ConsumerStatefulWidget {
  final String groupId;
  final GroupItemType itemType;
  final String itemId;

  const GroupPartyDetailsSection(
      {super.key,
      required this.groupId,
      required this.itemType,
      required this.itemId});

  @override
  ConsumerState<GroupPartyDetailsSection> createState() =>
      _GroupPartyDetailsSectionState();
}

class _GroupPartyDetailsSectionState
    extends ConsumerState<GroupPartyDetailsSection> {
  final _seat = TextEditingController();
  final _code = TextEditingController();
  final _notes = TextEditingController();
  List<String> _links = [];
  List<String> _attachments = [];
  Map<String, AttachmentMeta> _meta = {};
  bool _open = false;
  bool _loaded = false;
  bool _saving = false;
  bool _shared = false;

  @override
  void dispose() {
    _seat.dispose();
    _code.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _load(GroupPartyDetails? details) {
    if (_loaded) return;
    _loaded = true;
    if (details == null) return;
    _shared = details.isSharedWithGroup;
    _seat.text = details.seat ?? '';
    _code.text = details.confirmationRef ?? '';
    _notes.text = details.notes ?? '';
    _links = [...details.links];
    _attachments = [...details.attachments];
    _meta = details.attachmentMeta;
    _open = details.hasAnyContent;
  }

  Future<void> _save(Trip trip) async {
    String? text(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    await attempt(
      context,
      () => ref.read(tripRepositoryProvider).saveGroupPartyDetails(
            GroupPartyDetails(
              partyTripId: trip.id,
              partyDisplayName: trip.groupPartyName ?? 'You',
              groupId: widget.groupId,
              itemType: widget.itemType,
              itemId: widget.itemId,
              isSharedWithGroup: _shared,
              seat: text(_seat),
              confirmationRef: text(_code),
              notes: text(_notes),
              links: _links,
              attachments: _attachments,
              attachmentMeta: _meta.keepFor(_attachments),
              updatedAt: DateTime.now(),
            ),
          ),
      failed: 'Your details could not be saved',
      done: _shared
          ? 'Your details are saved and shared with the group'
          : 'Your details are saved. Only ${trip.privateTo} can see them.',
    );
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(activeTripProvider);
    if (trip == null || !trip.isInGroup) return const SizedBox.shrink();
    final mine = myGroupPartyDetailsProvider((
      groupId: widget.groupId,
      itemType: widget.itemType,
      itemId: widget.itemId,
      partyTripId: trip.id,
    ));
    final loaded = ref.watch(mine);
    if (loaded.hasValue) _load(loaded.value);
    final canEdit = ref.watch(canEditActiveTripProvider);
    final others = [
      for (final d in ref
              .watch(sharedGroupPartyDetailsProvider((
                groupId: widget.groupId,
                itemType: widget.itemType,
                itemId: widget.itemId,
              )))
              .value ??
          const <GroupPartyDetails>[])
        if (d.partyTripId != trip.id && d.hasAnyContent) d,
    ];

    return Column(
      key: const ValueKey('group_party_details_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_open)
          _details(trip, canEdit, loaded.hasValue ? mine : null)
        else if (canEdit)
          OutlinedButton.icon(
            key: const ValueKey('add_my_personal_details_btn'),
            onPressed: () => setState(() => _open = true),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add my details'),
          ),
        if (others.isNotEmpty) ...[
          const SizedBox(height: TideSpace.s3),
          const GroupTitle('Shared by others'),
          Wrap(spacing: TideSpace.s2, children: [
            for (final other in others)
              TideChip(
                [
                  other.partyDisplayName,
                  if (other.summaryHint.isNotEmpty) other.summaryHint,
                ].join(', '),
                key:
                    ValueKey('peer_shared_details_chip_${other.partyTripId}'),
                leading: PersonMark(other.partyDisplayName, size: 24),
                outlined: true,
                onTap: () => _showOthers(other),
              ),
          ]),
        ],
      ],
    );
  }

  Widget _details(Trip trip, bool canEdit,
      StreamProvider<GroupPartyDetails?>? stored) {
    final stay = widget.itemType == GroupItemType.stay;
    return TintPanel(
      icon: Icons.edit_outlined,
      title: 'My details',
      children: [
        PanelPart(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: TideSpace.s3,
            children: [
              FieldPair(
                TextField(
                  key: const ValueKey('personal_details_seat_field'),
                  controller: _seat,
                  enabled: canEdit,
                  decoration:
                      InputDecoration(labelText: stay ? 'Room' : 'Seat'),
                ),
                TextField(
                  key: const ValueKey('personal_details_ref_field'),
                  controller: _code,
                  enabled: canEdit,
                  decoration: const InputDecoration(labelText: 'Booking code'),
                ),
              ),
              TextField(
                key: const ValueKey('personal_details_notes_field'),
                controller: _notes,
                enabled: canEdit,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              DocsAndLinksSection(
                links: _links,
                attachments: _attachments,
                attachmentMeta: _meta,
                tripId: trip.id,
                canUpload: canEdit,
                canEdit: canEdit,
                defaultCategory: switch (widget.itemType) {
                  GroupItemType.flight => AttachmentCategory.boardingPass,
                  GroupItemType.stay => AttachmentCategory.hotelConfirmation,
                  GroupItemType.activity => AttachmentCategory.ticket,
                },
                onSaveAttachment: !canEdit || stored == null
                    ? null
                    : (attachment, {replaces, meta}) => saveAttachment(
                          ref.read(tripRepositoryProvider),
                          ref.read(stored).value ??
                              GroupPartyDetails(
                                partyTripId: trip.id,
                                partyDisplayName: trip.groupPartyName ?? 'You',
                                groupId: widget.groupId,
                                itemType: widget.itemType,
                                itemId: widget.itemId,
                                updatedAt: DateTime.now(),
                              ),
                          attachment,
                          replaces: replaces,
                          meta: meta,
                        ),
                onLinksChanged: (v) => setState(() => _links = v),
                onAttachmentsChanged: (v) => setState(() => _attachments = v),
                onAttachmentMetaChanged: (v) => setState(() => _meta = v),
              ),
            ],
          ),
        ),
        SwitchEntry(
          key: const ValueKey('my_personal_details_share_toggle'),
          title: 'Share with the group',
          subtitle: _shared
              ? 'The others see these details'
              : 'Only ${trip.privateTo} can see this',
          value: _shared,
          onChanged: canEdit ? (v) => setState(() => _shared = v) : null,
        ),
        if (canEdit)
          PanelPart(
            child: BusyButton(
              key: const ValueKey('save_my_personal_details_btn'),
              label: 'Save my details',
              busyLabel: 'Saving',
              busy: _saving,
              onPressed: () => _save(trip),
            ),
          ),
      ],
    );
  }

  void _showOthers(GroupPartyDetails other) => showEditor<void>(
        context,
        (context) {
          final stay = widget.itemType == GroupItemType.stay;
          final chips =
              documentChips(context, other.attachments, other.links);
          return SheetFrame(
            key: ValueKey('peer_shared_details_dialog_${other.partyTripId}'),
            title: 'Shared by ${other.partyDisplayName}',
            children: [
              RowBlock(children: [
                for (final (label, value) in [
                  (stay ? 'Room' : 'Seat', other.seat),
                  ('Booking code', other.confirmationRef),
                ])
                  if (value != null && value.isNotEmpty)
                    RowEntry(
                      title: value,
                      subtitle: label,
                      end: const Icon(Icons.copy_rounded, size: 20),
                      onTap: () => copyText(context, value,
                          message: '$value copied'),
                    ),
              ]),
              if (other.notes?.isNotEmpty ?? false) ...[
                const SizedBox(height: TideSpace.s3),
                Text(other.notes!, style: TideText.body),
              ],
              if (chips.isNotEmpty) ...[
                const SizedBox(height: TideSpace.s3),
                Wrap(spacing: TideSpace.s2, children: chips),
              ],
            ],
          );
        },
      );
}
