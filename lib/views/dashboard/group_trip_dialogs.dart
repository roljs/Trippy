import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/code_generator.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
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
  String? _selectedTripId;
  String _selectedColorHex = kGroupPartyColorPalette.first;
  GroupVisibilityDefault _defaultVisibility = GroupVisibilityDefault.shared;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final trips = ref.read(userTripsProvider).value ?? const <Trip>[];
    final eligible = trips.where((t) => !t.isInGroup).toList();
    if (eligible.isNotEmpty) {
      final active = ref.read(activeTripProvider);
      final initial = (active != null && !active.isInGroup)
          ? active
          : eligible.first;
      _selectedTripId = initial.id;
      _titleCtrl.text = '${initial.title} (Group)';
      _destCtrl.text = initial.destination;
    }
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

      Trip hostTrip;
      if (_selectedTripId != null) {
        hostTrip = trips.firstWhere((t) => t.id == _selectedTripId);
      } else {
        final tripId = const Uuid().v4();
        hostTrip = Trip(
          id: tripId,
          title: _titleCtrl.text.trim(),
          destination: _destCtrl.text.trim(),
          startDate: DateTime(now.year, now.month, now.day + 7),
          endDate: DateTime(now.year, now.month, now.day + 12),
          ownerId: userId,
          inviteCode: CodeGenerator.generateInviteCode(prefix: 'TRP'),
          members: {userId: MemberRole.owner},
          createdAt: now,
          updatedAt: now,
        );
      }

      final group = TripGroup(
        id: 'grp_${const Uuid().v4().substring(0, 8)}',
        title: _titleCtrl.text.trim(),
        destination: _destCtrl.text.trim(),
        startDate: hostTrip.startDate,
        endDate: hostTrip.endDate,
        inviteCode: CodeGenerator.generateInviteCode(prefix: 'GRP'),
        createdByUserId: userId,
        memberUserIds: <String>{userId, hostTrip.ownerId, ...hostTrip.members.keys}.toList(),
        partyTrips: const {},
        createdAt: now,
        updatedAt: now,
      );

      final created = await repo.createTripGroup(
        group: group,
        initialPartyTrip: hostTrip,
        partyDisplayName: _partyNameCtrl.text.trim(),
        partyColorHex: _selectedColorHex,
        defaultVisibility: _defaultVisibility,
      );

      ref.read(activeTripIdProvider.notifier).selectTrip(hostTrip.id);
      if (mounted) {
        Navigator.pop(context, created);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Group "${created.title}" created! Code: ${created.inviteCode}'),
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
          SnackBar(content: Text('Failed to create group: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final trips = (ref.watch(userTripsProvider).value ?? const <Trip>[])
        .where((t) => !t.isInGroup)
        .toList();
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
                    'Link independent solo, couple, or family trips into one collaborative group view.',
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
                  if (trips.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: const ValueKey('create_group_trip_dropdown'),
                      isExpanded: true,
                      initialValue: trips.any((t) => t.id == _selectedTripId)
                          ? _selectedTripId
                          : trips.first.id,
                      decoration: const InputDecoration(
                        labelText: 'Link Your Party Trip',
                        border: OutlineInputBorder(),
                      ),
                      items: trips
                          .map((t) => DropdownMenuItem(
                                value: t.id,
                                child: Text(t.title, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (val) => setState(() => _selectedTripId = val),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const ValueKey('create_group_party_name_field'),
                    controller: _partyNameCtrl,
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
    final eligible = (ref.read(userTripsProvider).value ?? const <Trip>[])
        .where((t) => !t.isInGroup)
        .toList();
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
      final preview =
          await ref.read(tripRepositoryProvider).getGroupInviteByCode(code);
      if (mounted) {
        setState(() {
          _preview = preview;
          _lookupError = preview == null ? 'No group found with code "$code".' : null;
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
      if (preview == null) {
        if (mounted) {
          setState(() {
            _lookupError = 'Invalid Group Invite Code "$code".';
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
          _lookupError = 'Join failed: $e';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final eligibleTrips = (ref.watch(userTripsProvider).value ?? const <Trip>[])
        .where((t) => !t.isInGroup)
        .toList();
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

class _GroupSettingsDialogState extends ConsumerState<GroupSettingsDialog> {
  late final TextEditingController _partyNameCtrl;
  late String _colorHex;
  late GroupVisibilityDefault _defaultVisibility;
  bool _saving = false;
  List<OwnedGroupItemRef>? _blockingItems;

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

  Future<void> _attemptLeaveGroup(TripGroup group) async {
    final repo = ref.read(tripRepositoryProvider);
    final owned = await repo.getOwnedGroupItems(group.id, widget.trip.id);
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
          'Your personal trip "${widget.trip.title}" will remain intact and private, detached from "${group.title}".',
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
      await repo.leaveTripGroup(groupId: group.id, tripId: widget.trip.id);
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
            targetTripId: widget.trip.id,
          );
        case GroupItemType.stay:
          final stays = await repo.getGroupStays(group.id);
          final target = stays.firstWhere((s) => s.id == item.itemId);
          await repo.downgradeGroupStay(
            groupId: group.id,
            groupStay: target,
            targetTripId: widget.trip.id,
          );
        case GroupItemType.flight:
          final flights = await repo.getGroupFlights(group.id);
          final target = flights.firstWhere((f) => f.id == item.itemId);
          await repo.downgradeGroupFlight(
            groupId: group.id,
            groupFlight: target,
            targetTripId: widget.trip.id,
          );
      }
    }
    final remaining = await repo.getOwnedGroupItems(group.id, widget.trip.id);
    if (mounted) {
      setState(() => _blockingItems = remaining);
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
              final otherParties = group.sortedParties
                  .where((p) => p.tripId != widget.trip.id)
                  .toList();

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
                    if (_blockingItems != null && _blockingItems!.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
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
                            for (final item in _blockingItems!)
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
                    ],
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
