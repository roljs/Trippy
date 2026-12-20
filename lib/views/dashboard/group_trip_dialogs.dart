import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/code_generator.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/dissolved_group_cleanup.dart';
import '../../state/group_trip_providers.dart';
import '../../state/onboarding_providers.dart';
import '../../state/trip_providers.dart';

class CreateGroupTripDialog extends ConsumerStatefulWidget {
  const CreateGroupTripDialog({super.key});

  static Future<TripGroup?> show(BuildContext context) {
    return showDialog<TripGroup>(
      context: context,
      builder: (_) => const CreateGroupTripDialog(),
    );
  }

  @override
  ConsumerState<CreateGroupTripDialog> createState() =>
      _CreateGroupTripDialogState();
}

class _CreateGroupTripDialogState extends ConsumerState<CreateGroupTripDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _destCtrl = TextEditingController();
  final _partyNameCtrl = TextEditingController(text: 'Me');
  DateTime? _startDate;
  DateTime? _endDate;
  String? _selectedTripId;
  String _selectedColorHex = kGroupPartyColorPalette.first;
  GroupVisibilityDefault _defaultVisibility = GroupVisibilityDefault.shared;
  bool _saving = false;

  void _selectTrip(String? tripId, List<Trip> trips) {
    setState(() {
      _selectedTripId = tripId;
      if (tripId == null) return;
      final trip = trips.firstWhere((t) => t.id == tripId);
      _startDate = trip.startDate;
      _endDate = trip.endDate;
      if (_titleCtrl.text.trim().isEmpty) {
        _titleCtrl.text = '${trip.title} (Group)';
      }
      if (_destCtrl.text.trim().isEmpty) _destCtrl.text = trip.destination;
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _destCtrl.dispose();
    _partyNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final repo = ref.read(tripRepositoryProvider);
      final userId = ref.read(currentUserIdProvider);
      final trips = ref.read(userTripsProvider).value ?? const <Trip>[];
      final now = DateTime.now();

      final linkedTrip = _selectedTripId == null
          ? null
          : trips.firstWhere((t) => t.id == _selectedTripId);

      final group = TripGroup(
        id: 'grp_${const Uuid().v4().substring(0, 8)}',
        title: _titleCtrl.text.trim(),
        destination: _destCtrl.text.trim(),
        startDate: _startDate!,
        endDate: _endDate!,
        inviteCode: CodeGenerator.generateInviteCode(prefix: 'GRP'),
        createdByUserId: userId,
        ownerUserId: userId,
        memberUserIds: [userId],
        partyTrips: const {},
        createdAt: now,
        updatedAt: now,
      );

      final created = await repo.createTripGroup(
        group: group,
        initialPartyTrip: linkedTrip,
        partyDisplayName: _partyNameCtrl.text.trim(),
        partyColorHex: _selectedColorHex,
        defaultVisibility: _defaultVisibility,
      );

      if (linkedTrip != null) {
        ref.read(activeTripIdProvider.notifier).selectTrip(linkedTrip.id);
      }
      if (mounted) {
        Navigator.pop(context, created);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Group "${created.title}" created! Code: ${created.inviteCode}'),
            // An action keeps it open by default, holding up later messages.
            persist: false,
            action: SnackBarAction(
              label: 'Copy Code',
              onPressed: () {
                Clipboard.setData(ClipboardData(text: created.inviteCode));
              },
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(groupErrorMessage('Could not create the group', e)),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final trips = _withSelected(ref, _selectedTripId);
    final isMobile = MediaQuery.sizeOf(context).width < 600;

    return Dialog(
      insetPadding: isMobile
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 24)
          : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: isMobile ? double.infinity : 480),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.groups_rounded, color: AppColors.primary),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Create Group Trip',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Plan together while each party keeps its own trip. You can link a trip now or later.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const ValueKey('create_group_title_field'),
                    controller: _titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Group Trip Name',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Enter a group name' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const ValueKey('create_group_dest_field'),
                    controller: _destCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Destination',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Enter a destination' : null,
                  ),
                  const SizedBox(height: 12),
                  _GroupDatesField(
                    startDate: _startDate,
                    endDate: _endDate,
                    onChanged: (start, end) => setState(() {
                      _startDate = start;
                      _endDate = end;
                    }),
                  ),
                  if (trips.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String?>(
                      key: const ValueKey('create_group_trip_dropdown'),
                      isExpanded: true,
                      initialValue: _selectedTripId,
                      decoration: const InputDecoration(
                        labelText: 'Link a trip (optional)',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem(child: Text('None')),
                        for (final t in trips)
                          DropdownMenuItem(
                            value: t.id,
                            child: Text(t.title, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (id) => _selectTrip(id, trips),
                    ),
                  ],
                  if (_selectedTripId != null) ...[
                    const SizedBox(height: 12),
                    _PartyFields(
                      nameController: _partyNameCtrl,
                      nameFieldKey:
                          const ValueKey('create_group_party_name_field'),
                      colorHex: _selectedColorHex,
                      onColorChanged: (hex) =>
                          setState(() => _selectedColorHex = hex),
                      visibility: _defaultVisibility,
                      onVisibilityChanged: (v) =>
                          setState(() => _defaultVisibility = v),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(
                        child: TextButton(
                          onPressed: _saving ? null : () => Navigator.pop(context),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: ElevatedButton(
                          key: const ValueKey('create_group_submit_button'),
                          onPressed: _saving ? null : _submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                          ),
                          child: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Create Group'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class JoinGroupTripDialog extends ConsumerStatefulWidget {
  final String? initialInviteCode;

  const JoinGroupTripDialog({super.key, this.initialInviteCode});

  static Future<TripGroup?> show(
    BuildContext context, {
    String? initialInviteCode,
  }) {
    return showDialog<TripGroup>(
      context: context,
      builder: (_) => JoinGroupTripDialog(initialInviteCode: initialInviteCode),
    );
  }

  @override
  ConsumerState<JoinGroupTripDialog> createState() =>
      _JoinGroupTripDialogState();
}

class _JoinGroupTripDialogState extends ConsumerState<JoinGroupTripDialog> {
  final _codeCtrl = TextEditingController();
  final _partyNameCtrl = TextEditingController(text: 'Me');
  GroupInvitePreview? _preview;
  String? _lookupError;
  bool _createNewTrip = true;
  String? _selectedExistingTripId;
  String _selectedColorHex = kGroupPartyColorPalette[1];
  GroupVisibilityDefault _defaultVisibility = GroupVisibilityDefault.shared;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    final eligible = ref.read(linkableTripsProvider);
    if (eligible.isNotEmpty) {
      _selectedExistingTripId = eligible.first.id;
      _createNewTrip = false;
    }
    if (widget.initialInviteCode != null &&
        widget.initialInviteCode!.trim().isNotEmpty) {
      _codeCtrl.text = widget.initialInviteCode!.trim().toUpperCase();
      WidgetsBinding.instance.addPostFrameCallback((_) => _lookupCode());
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _partyNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _lookupCode() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    if (code.isEmpty) return;
    setState(() {
      _loading = true;
      _lookupError = null;
    });
    try {
      final found =
          await ref.read(tripRepositoryProvider).getGroupInviteByCode(code);
      final preview = (found?.isDissolved ?? false) ? null : found;
      if (mounted) {
        setState(() {
          _preview = preview;
          _lookupError = preview == null ? _noGroupMessage(code) : null;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _lookupError = 'Lookup failed: $e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    if (code.isEmpty) {
      setState(() => _lookupError = 'Please enter a Group Invite Code.');
      return;
    }
    setState(() {
      _loading = true;
      _lookupError = null;
    });
    try {
      final repo = ref.read(tripRepositoryProvider);
      final userId = ref.read(currentUserIdProvider);
      final preview = _preview ?? await repo.getGroupInviteByCode(code);
      if (preview == null || preview.isDissolved) {
        if (mounted) {
          setState(() {
            _lookupError = _noGroupMessage(code);
            _loading = false;
          });
        }
        return;
      }

      final trips = ref.read(userTripsProvider).value ?? const <Trip>[];
      final now = DateTime.now();
      Trip partyTrip;
      if (!_createNewTrip && _selectedExistingTripId != null) {
        partyTrip = trips.firstWhere((t) => t.id == _selectedExistingTripId);
      } else {
        final homeLoc = ref.read(userHomeLocationProvider);
        partyTrip = Trip(
          id: const Uuid().v4(),
          title: preview.title,
          destination: preview.destination,
          startDate: preview.startDate,
          endDate: preview.endDate,
          ownerId: userId,
          inviteCode: CodeGenerator.generateInviteCode(prefix: 'TRP'),
          members: {userId: MemberRole.owner},
          startLocation: homeLoc != null ? 'Home' : null,
          endLocation: homeLoc != null ? 'Home' : null,
          createdAt: now,
          updatedAt: now,
        );
      }

      final joined = await repo.joinTripGroup(
        inviteCode: code,
        partyTrip: partyTrip,
        partyDisplayName: _partyNameCtrl.text.trim().isEmpty
            ? 'Traveler'
            : _partyNameCtrl.text.trim(),
        partyColorHex: _selectedColorHex,
        defaultVisibility: _defaultVisibility,
      );

      if (joined != null) {
        ref.read(activeTripIdProvider.notifier).selectTrip(partyTrip.id);
        if (mounted) {
          Navigator.pop(context, joined);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Joined group "${joined.title}"!')),
          );
        }
      } else if (mounted) {
        setState(() {
          _lookupError = 'Could not join group with code "$code".';
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _lookupError = groupErrorMessage('Could not join the group', e);
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final eligibleTrips = ref.watch(linkableTripsProvider);
    final isMobile = MediaQuery.sizeOf(context).width < 600;

    return Dialog(
      insetPadding: isMobile
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 24)
          : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: isMobile ? double.infinity : 480),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.group_add_rounded, color: AppColors.primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Join Group Trip',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('join_group_code_field'),
                        controller: _codeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Group Invite Code (e.g., GRP-7K9X)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      key: const ValueKey('join_group_lookup_button'),
                      onPressed: _loading ? null : _lookupCode,
                      child: const Text('Find'),
                    ),
                  ],
                ),
                if (_lookupError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _lookupError!,
                    style: TextStyle(fontSize: 12, color: Colors.red.shade700),
                  ),
                ],
                if (_preview != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _preview!.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_preview!.destination} • ${DateFormatters.formatTripDateRange(_preview!.startDate, _preview!.endDate)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Hosted by ${_preview!.hostPartyName} • ${_preview!.partyCount} ${_preview!.partyCount == 1 ? 'party' : 'parties'}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                if (eligibleTrips.isNotEmpty) ...[
                  SegmentedButton<bool>(
                    key: const ValueKey('join_group_trip_mode_toggle'),
                    segments: const [
                      ButtonSegment(value: false, label: Text('Link Existing Trip')),
                      ButtonSegment(value: true, label: Text('Create New Trip')),
                    ],
                    selected: {_createNewTrip},
                    onSelectionChanged: (s) =>
                        setState(() => _createNewTrip = s.first),
                  ),
                  if (!_createNewTrip) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: eligibleTrips
                              .any((t) => t.id == _selectedExistingTripId)
                          ? _selectedExistingTripId
                          : eligibleTrips.first.id,
                      decoration: const InputDecoration(
                        labelText: 'Select Your Trip to Link',
                        border: OutlineInputBorder(),
                      ),
                      items: eligibleTrips
                          .map((t) => DropdownMenuItem(
                                value: t.id,
                                child: Text(t.title, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _selectedExistingTripId = v),
                    ),
                  ],
                  const SizedBox(height: 12),
                ],
                TextField(
                  key: const ValueKey('join_group_party_name_field'),
                  controller: _partyNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Your Party Name (e.g., Maya or Alex & Sam)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Party Color',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                _PartyColorPicker(
                  selectedHex: _selectedColorHex,
                  onSelected: (hex) => setState(() => _selectedColorHex = hex),
                ),
                const SizedBox(height: 14),
                _VisibilityDefaultSelector(
                  value: _defaultVisibility,
                  onChanged: (v) => setState(() => _defaultVisibility = v),
                ),
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: _loading ? null : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton(
                      key: const ValueKey('join_group_submit_button'),
                      onPressed: _loading ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Join Group'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Unlinking a trip from a group, including the safeguard that makes the party
/// transfer or downgrade the Group Items it owns first.
mixin _LeaveGroupFlow<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  List<OwnedGroupItemRef>? _blockingItems;

  Trip get leavingTrip;

  Future<void> _attemptLeaveGroup(TripGroup group) async {
    final repo = ref.read(tripRepositoryProvider);
    final owned = await repo.getOwnedGroupItems(group.id, leavingTrip.id);
    if (owned.isNotEmpty) {
      setState(() => _blockingItems = owned);
      return;
    }

    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave Group Trip?'),
        content: Text(
          'Your personal trip "${leavingTrip.title}" will remain intact and private, detached from "${group.title}".',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Leave Group', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await repo.leaveTripGroup(groupId: group.id, tripId: leavingTrip.id);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Left group "${group.title}".')),
        );
      }
    }
  }

  Future<void> _resolveOwnedItem(
    TripGroup group,
    OwnedGroupItemRef item, {
    GroupPartySummary? transferTo,
  }) async {
    final repo = ref.read(tripRepositoryProvider);
    if (transferTo != null) {
      await repo.transferGroupItemOwnership(
        groupId: group.id,
        itemType: item.itemType,
        itemId: item.itemId,
        newOwnerTripId: transferTo.tripId,
        newOwnerPartyName: transferTo.displayName,
      );
    } else {
      switch (item.itemType) {
        case GroupItemType.activity:
          final acts = await repo.getGroupActivities(group.id);
          final target = acts.firstWhere((a) => a.id == item.itemId);
          await repo.downgradeGroupActivity(
            groupId: group.id,
            groupActivity: target,
            targetTripId: leavingTrip.id,
          );
        case GroupItemType.stay:
          final stays = await repo.getGroupStays(group.id);
          final target = stays.firstWhere((s) => s.id == item.itemId);
          await repo.downgradeGroupStay(
            groupId: group.id,
            groupStay: target,
            targetTripId: leavingTrip.id,
          );
        case GroupItemType.flight:
          final flights = await repo.getGroupFlights(group.id);
          final target = flights.firstWhere((f) => f.id == item.itemId);
          await repo.downgradeGroupFlight(
            groupId: group.id,
            groupFlight: target,
            targetTripId: leavingTrip.id,
          );
      }
    }
    final remaining = await repo.getOwnedGroupItems(group.id, leavingTrip.id);
    if (mounted) {
      setState(() => _blockingItems = remaining);
    }
  }

  Widget _buildBlockingPanel(TripGroup group) {
    final items = _blockingItems;
    if (items == null || items.isEmpty) return const SizedBox.shrink();
    final otherParties =
        group.sortedParties.where((p) => p.tripId != leavingTrip.id).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
      key: const ValueKey('leave_group_blocking_panel'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Transfer or downgrade your Group Items before leaving:',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF92400E),
            ),
          ),
          const SizedBox(height: 8),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${item.itemType.displayName}: ${item.title}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  if (otherParties.isNotEmpty)
                    PopupMenuButton<GroupPartySummary>(
                      tooltip: 'Transfer ownership',
                      onSelected: (p) => _resolveOwnedItem(
                        group,
                        item,
                        transferTo: p,
                      ),
                      itemBuilder: (_) => otherParties
                          .map((p) => PopupMenuItem(
                                value: p,
                                child: Text('Transfer to ${p.displayName}'),
                              ))
                          .toList(),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Text(
                          'Transfer',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  TextButton(
                    onPressed: () => _resolveOwnedItem(group, item),
                    child: const Text('Downgrade', style: TextStyle(fontSize: 12)),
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

class GroupSettingsDialog extends ConsumerStatefulWidget {
  final Trip trip;

  const GroupSettingsDialog({super.key, required this.trip});

  static Future<void> show(BuildContext context, Trip trip) {
    return showDialog<void>(
      context: context,
      builder: (_) => GroupSettingsDialog(trip: trip),
    );
  }

  @override
  ConsumerState<GroupSettingsDialog> createState() =>
      _GroupSettingsDialogState();
}

class _GroupSettingsDialogState extends ConsumerState<GroupSettingsDialog>
    with _LeaveGroupFlow<GroupSettingsDialog> {
  @override
  Trip get leavingTrip => widget.trip;

  late final TextEditingController _partyNameCtrl;
  late String _colorHex;
  late GroupVisibilityDefault _defaultVisibility;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _partyNameCtrl =
        TextEditingController(text: widget.trip.groupPartyName ?? 'Me');
    _colorHex = widget.trip.groupPartyColor ?? kGroupPartyColorPalette.first;
    _defaultVisibility = widget.trip.groupDefaultVisibility;
  }

  @override
  void dispose() {
    _partyNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
    final groupId = widget.trip.groupId;
    if (groupId == null) return;
    setState(() => _saving = true);
    try {
      await ref.read(tripRepositoryProvider).updatePartyGroupSettings(
            groupId: groupId,
            tripId: widget.trip.id,
            displayName: _partyNameCtrl.text.trim(),
            colorHex: _colorHex,
            defaultVisibility: _defaultVisibility,
          );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Group party settings updated.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final groupId = widget.trip.groupId;
    final groupAsync = groupId != null
        ? ref.watch(activeGroupProvider)
        : const AsyncValue<TripGroup?>.data(null);
    final isMobile = MediaQuery.sizeOf(context).width < 600;

    return Dialog(
      insetPadding: isMobile
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 24)
          : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: isMobile ? double.infinity : 500),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: groupAsync.when(
            loading: () => const SizedBox(
              height: 120,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Text('Failed to load group: $e'),
            data: (group) {
              if (group == null) {
                return const Text('This trip is not linked to a Group Trip.');
              }
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.groups_rounded, color: AppColors.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            group.title,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.primaryContainer.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Text(
                            'Group Invite Code:',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(width: 8),
                          SelectableText(
                            group.inviteCode,
                            key: const ValueKey('group_settings_invite_code'),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: AppColors.primary,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: 'Copy Invite Code',
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: group.inviteCode));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Copied ${group.inviteCode}')),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Participants (${group.partyTrips.length})',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: group.sortedParties.map((p) {
                        final color = parsePartyColor(p.colorHex);
                        return Chip(
                          avatar: CircleAvatar(
                            backgroundColor: color,
                            child: Text(
                              p.initials,
                              style: const TextStyle(fontSize: 10, color: Colors.white),
                            ),
                          ),
                          label: Text(
                            p.tripId == widget.trip.id
                                ? '${p.displayName} (You)'
                                : p.displayName,
                            style: const TextStyle(fontSize: 12),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _partyNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Your Party Name',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _PartyColorPicker(
                      selectedHex: _colorHex,
                      onSelected: (hex) => setState(() => _colorHex = hex),
                    ),
                    const SizedBox(height: 12),
                    _VisibilityDefaultSelector(
                      value: _defaultVisibility,
                      onChanged: (v) => setState(() => _defaultVisibility = v),
                      subtitle:
                          'Applies only to newly created items going forward. Existing items keep their current visibility.',
                    ),
                    _buildBlockingPanel(group),
                    const SizedBox(height: 18),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TextButton.icon(
                          key: const ValueKey('leave_group_button'),
                          onPressed: _saving ? null : () => _attemptLeaveGroup(group),
                          icon: const Icon(Icons.logout_rounded, size: 16, color: Colors.red),
                          label: const Text('Leave Group', style: TextStyle(color: Colors.red)),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: _saving ? null : () => Navigator.pop(context),
                              child: const Text('Cancel'),
                            ),
                            const SizedBox(width: 6),
                            ElevatedButton(
                              key: const ValueKey('save_group_settings_button'),
                              onPressed: _saving ? null : _saveSettings,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                              ),
                              child: const Text('Save'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PartyColorPicker extends StatelessWidget {
  final String selectedHex;
  final ValueChanged<String> onSelected;

  const _PartyColorPicker({
    required this.selectedHex,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: kGroupPartyColorPalette.map((hex) {
        final selected = hex.toUpperCase() == selectedHex.toUpperCase();
        return GestureDetector(
          onTap: () => onSelected(hex),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: parsePartyColor(hex),
              shape: BoxShape.circle,
              border: selected ? Border.all(color: Colors.black87, width: 2.5) : null,
            ),
            child: selected
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : null,
          ),
        );
      }).toList(),
    );
  }
}

class _VisibilityDefaultSelector extends StatelessWidget {
  final GroupVisibilityDefault value;
  final ValueChanged<GroupVisibilityDefault> onChanged;
  final String? subtitle;

  const _VisibilityDefaultSelector({
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Default Privacy for New Items',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        SegmentedButton<GroupVisibilityDefault>(
          key: const ValueKey('group_default_visibility_toggle'),
          segments: const [
            ButtonSegment(
              value: GroupVisibilityDefault.shared,
              label: Text('Shared'),
              icon: Icon(Icons.visibility_outlined, size: 16),
            ),
            ButtonSegment(
              value: GroupVisibilityDefault.private,
              label: Text('Private'),
              icon: Icon(Icons.lock_outline, size: 16),
            ),
          ],
          selected: {value},
          onSelectionChanged: (s) => onChanged(s.first),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle ??
              'Shared by default lets group peers view your items (with per-item Private toggle). You can change this later for future items.',
          style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

/// Linkable trips plus the one already chosen. Linking makes the chosen trip
/// unlinkable while the dialog is still closing, and a dropdown must keep an
/// item for its value.
List<Trip> _withSelected(WidgetRef ref, String? selectedTripId) {
  final linkable = ref.watch(linkableTripsProvider);
  if (selectedTripId == null || linkable.any((t) => t.id == selectedTripId)) {
    return linkable;
  }
  final all = ref.watch(userTripsProvider).value ?? const <Trip>[];
  return [...linkable, ...all.where((t) => t.id == selectedTripId)];
}

String _noGroupMessage(String code) =>
    'No group found with code "$code". It may have been deleted.';

/// User-facing text for a failed group action. The repositories' own checks
/// carry a readable reason; anything else is a backend error.
String groupErrorMessage(String action, Object error) {
  final reason = switch (error) {
    StateError(:final message) => message,
    ArgumentError(:final message) => '$message',
    _ => '$error',
  };
  return '$action: $reason';
}

/// Party name, color and default privacy for a trip being linked to a group.
class _PartyFields extends StatelessWidget {
  final TextEditingController nameController;
  final Key nameFieldKey;
  final String colorHex;
  final ValueChanged<String> onColorChanged;
  final GroupVisibilityDefault visibility;
  final ValueChanged<GroupVisibilityDefault> onVisibilityChanged;

  const _PartyFields({
    required this.nameController,
    required this.nameFieldKey,
    required this.colorHex,
    required this.onColorChanged,
    required this.visibility,
    required this.onVisibilityChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          key: nameFieldKey,
          controller: nameController,
          decoration: const InputDecoration(
            labelText: 'Your Party Display Name (e.g., Alex & Sam)',
            border: OutlineInputBorder(),
          ),
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Enter a party name' : null,
        ),
        const SizedBox(height: 12),
        const Text(
          'Party Color',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        _PartyColorPicker(selectedHex: colorHex, onSelected: onColorChanged),
        const SizedBox(height: 14),
        _VisibilityDefaultSelector(
          value: visibility,
          onChanged: onVisibilityChanged,
        ),
      ],
    );
  }
}

/// Required start and end dates with end ≥ start validation.
class _GroupDatesField extends StatelessWidget {
  final DateTime? startDate;
  final DateTime? endDate;
  final void Function(DateTime? start, DateTime? end) onChanged;

  const _GroupDatesField({
    required this.startDate,
    required this.endDate,
    required this.onChanged,
  });

  Future<DateTime?> _pick(BuildContext context, DateTime? current) {
    final initial = current ?? startDate ?? DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
  }

  @override
  Widget build(BuildContext context) {
    final start = startDate;
    final end = endDate;
    final dateFormat = MaterialLocalizations.of(context);

    Widget button(
      String label,
      Key key,
      DateTime? value,
      ValueChanged<DateTime> onPicked,
    ) {
      return Expanded(
        child: InkWell(
          key: key,
          onTap: () async {
            final picked = await _pick(context, value);
            if (picked != null) onPicked(picked);
          },
          child: InputDecorator(
            isEmpty: value == null,
            decoration: InputDecoration(
              labelText: label,
              border: const OutlineInputBorder(),
            ),
            child: value == null
                ? null
                : Text(
                    dateFormat.formatShortDate(value),
                    overflow: TextOverflow.ellipsis,
                  ),
          ),
        ),
      );
    }

    return FormField<void>(
      validator: (_) {
        if (start == null || end == null) return 'Choose start and end dates';
        if (DateUtils.dateOnly(end).isBefore(DateUtils.dateOnly(start))) {
          return 'The end date must be on or after the start date';
        }
        return null;
      },
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              button(
                'Start date',
                const ValueKey('group_start_date_field'),
                start,
                (d) => onChanged(d, end),
              ),
              const SizedBox(width: 10),
              button(
                'End date',
                const ValueKey('group_end_date_field'),
                end,
                (d) => onChanged(start, d),
              ),
            ],
          ),
          if (field.hasError)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 12),
              child: Text(
                field.errorText!,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Shared frame for the group management dialogs: mobile insets, title,
/// scrollable content and a primary action with busy and error states.
class _GroupActionDialog extends StatefulWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;
  final String? actionLabel;
  final Key? actionKey;
  final bool destructive;

  /// Returns false to stay open, for example when validation fails.
  final Future<bool> Function()? onAction;
  final String failureMessage;

  const _GroupActionDialog({
    required this.title,
    required this.icon,
    required this.children,
    this.actionLabel,
    this.actionKey,
    this.destructive = false,
    this.onAction,
    this.failureMessage = 'Something went wrong',
  });

  @override
  State<_GroupActionDialog> createState() => _GroupActionDialogState();
}

class _GroupActionDialogState extends State<_GroupActionDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final done = await widget.onAction!();
      if (!mounted) return;
      if (done) {
        Navigator.pop(context, true);
      } else {
        setState(() => _busy = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = groupErrorMessage(widget.failureMessage, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width < 600;
    final color = widget.destructive ? Colors.red : AppColors.primary;
    return Dialog(
      insetPadding: isMobile
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 24)
          : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: isMobile ? double.infinity : 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(widget.icon, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ...widget.children,
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: TextStyle(fontSize: 12.5, color: Colors.red.shade700),
                ),
              ],
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: _busy ? null : () => Navigator.pop(context),
                      child: Text(widget.onAction == null ? 'Close' : 'Cancel'),
                    ),
                    if (widget.onAction != null)
                      ElevatedButton(
                        key: widget.actionKey,
                        onPressed: _busy ? null : _run,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: color,
                          foregroundColor: Colors.white,
                        ),
                        child: Text(_busy ? 'Working…' : widget.actionLabel!),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EditGroupDetailsDialog extends ConsumerStatefulWidget {
  final TripGroup group;

  const EditGroupDetailsDialog({super.key, required this.group});

  static Future<bool?> show(BuildContext context, TripGroup group) =>
      showDialog<bool>(
        context: context,
        builder: (_) => EditGroupDetailsDialog(group: group),
      );

  @override
  ConsumerState<EditGroupDetailsDialog> createState() =>
      _EditGroupDetailsDialogState();
}

class _EditGroupDetailsDialogState
    extends ConsumerState<EditGroupDetailsDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _titleCtrl = TextEditingController(text: widget.group.title);
  late final _destCtrl = TextEditingController(text: widget.group.destination);
  late DateTime? _startDate = widget.group.startDate;
  late DateTime? _endDate = widget.group.endDate;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _destCtrl.dispose();
    super.dispose();
  }

  Future<bool> _save() async {
    if (!_formKey.currentState!.validate()) return false;
    await ref.read(tripRepositoryProvider).updateTripGroupDetails(
          widget.group.id,
          title: _titleCtrl.text,
          destination: _destCtrl.text,
          startDate: _startDate!,
          endDate: _endDate!,
        );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: _GroupActionDialog(
        title: 'Edit details',
        icon: Icons.edit_outlined,
        actionLabel: 'Save',
        actionKey: const ValueKey('edit_group_save_button'),
        failureMessage: 'Could not save the group',
        onAction: _save,
        children: [
          TextFormField(
            key: const ValueKey('edit_group_title_field'),
            controller: _titleCtrl,
            decoration: const InputDecoration(
              labelText: 'Group Trip Name',
              border: OutlineInputBorder(),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Enter a group name' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('edit_group_dest_field'),
            controller: _destCtrl,
            decoration: const InputDecoration(
              labelText: 'Destination',
              border: OutlineInputBorder(),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Enter a destination' : null,
          ),
          const SizedBox(height: 12),
          _GroupDatesField(
            startDate: _startDate,
            endDate: _endDate,
            onChanged: (start, end) => setState(() {
              _startDate = start;
              _endDate = end;
            }),
          ),
          const SizedBox(height: 8),
          const Text(
            'Linked trips keep their own dates.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class TransferGroupOwnershipDialog extends ConsumerStatefulWidget {
  final TripGroup group;

  const TransferGroupOwnershipDialog({super.key, required this.group});

  static Future<bool?> show(BuildContext context, TripGroup group) =>
      showDialog<bool>(
        context: context,
        builder: (_) => TransferGroupOwnershipDialog(group: group),
      );

  @override
  ConsumerState<TransferGroupOwnershipDialog> createState() =>
      _TransferGroupOwnershipDialogState();
}

class _TransferGroupOwnershipDialogState
    extends ConsumerState<TransferGroupOwnershipDialog> {
  String? _selectedTripId;

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    // The new owner is whoever owns the party's trip, so load those trips.
    final ownerByTripId = <String, String>{};
    bool loading = false;
    for (final party in group.sortedParties) {
      final trip = ref.watch(peerTripProvider(party.tripId));
      loading = loading || trip.isLoading;
      final ownerId = trip.value?.ownerId;
      if (ownerId != null && !group.isOwnedBy(ownerId)) {
        ownerByTripId[party.tripId] = ownerId;
      }
    }
    final targets = group.sortedParties
        .where((p) => ownerByTripId.containsKey(p.tripId))
        .toList();
    final selectedOwner = ownerByTripId[_selectedTripId];

    return _GroupActionDialog(
      title: 'Transfer ownership',
      icon: Icons.swap_horiz_rounded,
      actionLabel: 'Transfer',
      actionKey: const ValueKey('transfer_group_confirm_button'),
      failureMessage: 'Could not transfer ownership',
      onAction: targets.isEmpty
          ? null
          : () async {
              if (selectedOwner == null) return false;
              await ref
                  .read(tripRepositoryProvider)
                  .transferGroupOwnership(group.id, selectedOwner);
              return true;
            },
      children: [
        if (targets.isEmpty && loading)
          const Center(child: CircularProgressIndicator())
        else if (targets.isEmpty)
          const Text(
            'Ownership can only be transferred to a linked party. Invite someone to link their trip first.',
            key: ValueKey('transfer_group_no_targets'),
          )
        else ...[
          const Text(
            'The new owner can edit, transfer and delete this group. You will lose those actions.',
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          RadioGroup<String>(
            groupValue: _selectedTripId,
            onChanged: (id) => setState(() => _selectedTripId = id),
            child: Column(
              children: [
                for (final party in targets)
                  RadioListTile<String>(
                    key: ValueKey('transfer_target_${party.tripId}'),
                    contentPadding: EdgeInsets.zero,
                    value: party.tripId,
                    title: Text(party.displayName),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class DeleteGroupDialog extends ConsumerWidget {
  final TripGroup group;

  const DeleteGroupDialog({super.key, required this.group});

  static Future<bool?> show(BuildContext context, TripGroup group) =>
      showDialog<bool>(
        context: context,
        builder: (_) => DeleteGroupDialog(group: group),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final parties = group.sortedParties;
    return _GroupActionDialog(
      title: 'Delete group?',
      icon: Icons.delete_outline,
      destructive: true,
      actionLabel: 'Delete group',
      actionKey: const ValueKey('delete_group_confirm_button'),
      failureMessage: 'Could not delete the group',
      onAction: () async {
        await ref
            .read(dissolvedGroupCleanupProvider.notifier)
            .deleteOwnedGroup(group.id);
        return true;
      },
      children: [
        Text(
          '"${group.title}" will be deleted for everyone and its invite code will stop working. This cannot be undone.',
        ),
        if (parties.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            'These parties will be unlinked:',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          for (final party in parties) Text('• ${party.displayName}'),
          const SizedBox(height: 12),
          const Text(
            'Every party keeps its trip. Shared items return to the party that owns them, the next time that party opens Trippy.',
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
        ],
      ],
    );
  }
}

class LinkTripDialog extends ConsumerStatefulWidget {
  final TripGroup group;

  const LinkTripDialog({super.key, required this.group});

  static Future<bool?> show(BuildContext context, TripGroup group) =>
      showDialog<bool>(
        context: context,
        builder: (_) => LinkTripDialog(group: group),
      );

  @override
  ConsumerState<LinkTripDialog> createState() => _LinkTripDialogState();
}

class _LinkTripDialogState extends ConsumerState<LinkTripDialog> {
  final _formKey = GlobalKey<FormState>();
  final _partyNameCtrl = TextEditingController(text: 'Me');
  late bool _createNew = ref.read(linkableTripsProvider).isEmpty;
  String? _selectedTripId;
  late String _colorHex = kGroupPartyColorPalette[
      widget.group.partyTrips.length % kGroupPartyColorPalette.length];
  GroupVisibilityDefault _visibility = GroupVisibilityDefault.shared;

  /// Kept across retries so a failed link does not create a second trip.
  Trip? _newTrip;

  @override
  void dispose() {
    _partyNameCtrl.dispose();
    super.dispose();
  }

  Future<bool> _link() async {
    if (!_formKey.currentState!.validate()) return false;
    final repo = ref.read(tripRepositoryProvider);
    final group = widget.group;
    final Trip trip;
    if (_createNew) {
      final userId = ref.read(currentUserIdProvider);
      final home =
          ref.read(userHomeLocationProvider) != null ? 'Home' : null;
      final now = DateTime.now();
      trip = _newTrip ??= await repo.createTrip(Trip(
        id: const Uuid().v4(),
        title: group.title,
        destination: group.destination,
        startDate: group.startDate,
        endDate: group.endDate,
        ownerId: userId,
        inviteCode: CodeGenerator.generateInviteCode(prefix: 'TRP'),
        members: {userId: MemberRole.owner},
        startLocation: home,
        endLocation: home,
        createdAt: now,
        updatedAt: now,
      ));
    } else {
      trip = ref
          .read(linkableTripsProvider)
          .firstWhere((t) => t.id == _selectedTripId);
    }
    await repo.linkTripToGroup(
      groupId: group.id,
      trip: trip,
      partyDisplayName: _partyNameCtrl.text,
      partyColorHex: _colorHex,
      defaultVisibility: _visibility,
    );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final trips = _withSelected(ref, _selectedTripId);
    return Form(
      key: _formKey,
      child: _GroupActionDialog(
        title: 'Link a trip',
        icon: Icons.link_rounded,
        actionLabel: 'Link trip',
        actionKey: const ValueKey('link_trip_confirm_button'),
        failureMessage: 'Could not link the trip',
        onAction: _link,
        children: [
          if (trips.isNotEmpty) ...[
            SegmentedButton<bool>(
              key: const ValueKey('link_trip_mode_toggle'),
              segments: const [
                ButtonSegment(value: false, label: Text('Existing trip')),
                ButtonSegment(value: true, label: Text('Create new trip')),
              ],
              selected: {_createNew},
              onSelectionChanged: (s) => setState(() => _createNew = s.first),
            ),
            const SizedBox(height: 12),
          ],
          if (_createNew)
            Text(
              'Creates "${widget.group.title}" for ${DateFormatters.formatTripDateRange(widget.group.startDate, widget.group.endDate)} in ${widget.group.destination}.',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            )
          else
            DropdownButtonFormField<String>(
              key: const ValueKey('link_trip_dropdown'),
              isExpanded: true,
              initialValue: _selectedTripId,
              decoration: const InputDecoration(
                labelText: 'Your trip',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final t in trips)
                  DropdownMenuItem(
                    value: t.id,
                    child: Text(t.title, overflow: TextOverflow.ellipsis),
                  ),
              ],
              validator: (id) => id == null ? 'Choose a trip' : null,
              onChanged: (id) => setState(() => _selectedTripId = id),
            ),
          const SizedBox(height: 12),
          _PartyFields(
            nameController: _partyNameCtrl,
            nameFieldKey: const ValueKey('link_trip_party_name_field'),
            colorHex: _colorHex,
            onColorChanged: (hex) => setState(() => _colorHex = hex),
            visibility: _visibility,
            onVisibilityChanged: (v) => setState(() => _visibility = v),
          ),
        ],
      ),
    );
  }
}

/// Unlinks one of the user's trips from a group.
class UnlinkTripDialog extends ConsumerStatefulWidget {
  final TripGroup group;
  final Trip trip;

  const UnlinkTripDialog({super.key, required this.group, required this.trip});

  static Future<void> show(BuildContext context, TripGroup group, Trip trip) =>
      showDialog<void>(
        context: context,
        builder: (_) => UnlinkTripDialog(group: group, trip: trip),
      );

  @override
  ConsumerState<UnlinkTripDialog> createState() => _UnlinkTripDialogState();
}

class _UnlinkTripDialogState extends ConsumerState<UnlinkTripDialog>
    with _LeaveGroupFlow<UnlinkTripDialog> {
  @override
  Trip get leavingTrip => widget.trip;

  Future<bool> _unlink() async {
    final repo = ref.read(tripRepositoryProvider);
    final owned = await repo.getOwnedGroupItems(widget.group.id, widget.trip.id);
    if (owned.isNotEmpty) {
      if (mounted) setState(() => _blockingItems = owned);
      return false;
    }
    await repo.leaveTripGroup(
      groupId: widget.group.id,
      tripId: widget.trip.id,
    );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return _GroupActionDialog(
      title: 'Unlink my trip?',
      icon: Icons.link_off_rounded,
      destructive: true,
      actionLabel: 'Unlink',
      actionKey: const ValueKey('unlink_trip_confirm_button'),
      failureMessage: 'Could not unlink the trip',
      onAction: _unlink,
      children: [
        Text(
          '"${widget.trip.title}" stays yours and becomes private again. It will no longer be part of "${widget.group.title}".',
        ),
        _buildBlockingPanel(widget.group),
      ],
    );
  }
}

/// Asks before an invite code is replaced, as the old one stops working.
Future<bool> confirmNewInviteCode(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Replace the invite code?'),
        content: const Text(
          'The old code and links with it stop working. People who already '
          'joined stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('confirm_replace_code'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Replace'),
          ),
        ],
      ),
    ) ??
    false;

/// Invite code with copy and share actions.
class GroupInviteCodeRow extends ConsumerWidget {
  final TripGroup group;

  const GroupInviteCodeRow({super.key, required this.group});

  void _copy(BuildContext context, String text, String confirmation) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(confirmation)));
  }

  void _share(BuildContext context) {
    final dates =
        DateFormatters.formatTripDateRange(group.startDate, group.endDate);
    final message =
        'Join our group trip "${group.title}" (${group.destination}, $dates) on Trippy: '
        '${groupInviteLink(group.inviteCode)}\n'
        'Or choose Join Group Trip in the app and enter code ${group.inviteCode}.';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Share invite',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              SelectableText(message),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                key: const ValueKey('share_group_copy_link'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _copy(context, groupInviteLink(group.inviteCode),
                      'Invite link copied');
                },
                icon: const Icon(Icons.link_rounded, size: 16),
                label: const Text('Copy link'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey('share_group_copy_message'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _copy(context, message, 'Invite message copied');
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('Copy message'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  final subject = Uri.encodeComponent('Join "${group.title}"');
                  final body = Uri.encodeComponent(message);
                  launchUrl(Uri.parse('mailto:?subject=$subject&body=$body'));
                },
                icon: const Icon(Icons.mail_outline_rounded, size: 16),
                label: const Text('Email'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _replace(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(tripRepositoryProvider);
    if (!await confirmNewInviteCode(context)) return;
    var message = 'New invite code ready to share';
    try {
      await repo
          .resetGroupInviteCode(
              group, CodeGenerator.generateInviteCode(prefix: 'GRP'))
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('Could not replace the invite code: $e');
      message = 'The code could not be replaced. Check your connection.';
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              text: 'Invite code  ',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
              children: [
                TextSpan(
                  text: group.inviteCode,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          key: ValueKey('copy_group_code_${group.id}'),
          tooltip: 'Copy invite code',
          icon: const Icon(Icons.copy_rounded, size: 18),
          onPressed: () =>
              _copy(context, group.inviteCode, 'Copied ${group.inviteCode}'),
        ),
        IconButton(
          key: ValueKey('share_group_code_${group.id}'),
          tooltip: 'Share invite',
          icon: const Icon(Icons.share_rounded, size: 18),
          onPressed: () => _share(context),
        ),
        if (group.isOwnedBy(ref.watch(currentUserIdProvider)))
          IconButton(
            key: ValueKey('replace_group_code_${group.id}'),
            tooltip: 'Replace invite code',
            icon: const Icon(Icons.autorenew_rounded, size: 18),
            onPressed: () => _replace(context, ref),
          ),
      ],
    );
  }
}
