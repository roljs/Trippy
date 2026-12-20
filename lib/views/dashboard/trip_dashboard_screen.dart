import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/code_generator.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../services/export_import/file_upload_helper.dart';
import '../../services/export_import/trip_export_service.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../../data/samples/thailandia_sample_trip.dart';
import '../../data/repositories/firestore_trip_repository.dart';
import '../common/details_docs_tabs.dart';
import '../common/notes_and_attachments_section.dart';
import '../common/offline_sync_dialog.dart';
import '../common/user_account_button.dart';
import 'group_trip_detail_screen.dart';
import 'group_trip_dialogs.dart';
import 'group_trips_tab.dart';
import '../../state/group_trip_providers.dart';
import '../logistics/widgets/transport_header_bridge_widget.dart';
import '../../services/offline/offline_sync_service.dart';

class TripDashboardScreen extends ConsumerStatefulWidget {
  final VoidCallback? onTripSelected;

  const TripDashboardScreen({super.key, this.onTripSelected});

  @override
  ConsumerState<TripDashboardScreen> createState() =>
      _TripDashboardScreenState();
}

class _TripDashboardScreenState extends ConsumerState<TripDashboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this)
    ..addListener(_onTabChanged);
  int _tabIndex = 0;

  VoidCallback? get onTripSelected => widget.onTripSelected;

  void _onTabChanged() {
    if (_tabs.index != _tabIndex) setState(() => _tabIndex = _tabs.index);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _showCreateTripDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => _CreateTripDialog(ref: ref),
    );
  }

  void _showEditTripModal(BuildContext context, WidgetRef ref, Trip trip) {
    EditTripDialog.show(context, ref, trip);
  }

  void _showJoinTripDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => _JoinTripDialog(ref: ref),
    );
  }

  void _showShareTripModal(BuildContext context, Trip trip, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ShareTripSheet(trip: trip, ref: ref),
    );
  }

  void _showImportDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => _ImportTripDialog(ref: ref),
    );
  }

  void _confirmDeleteTrip(BuildContext context, WidgetRef ref, Trip trip) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Trip'),
        content: Text(
          'Are you sure you want to delete "${trip.title}"?\n\nThis will permanently remove the trip, including all its stays, flights, and activities. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true && context.mounted) {
      final repo = ref.read(tripRepositoryProvider);
      final userId = ref.read(currentUserIdProvider);
      final activeTripId = ref.read(effectiveActiveTripIdProvider);

      await repo.deleteTrip(trip.id);

      // If deleted trip was the active trip, switch active trip to another remaining trip or null
      if (activeTripId == trip.id) {
        final remaining = await repo.getTripsForUser(userId);
        if (remaining.isNotEmpty) {
          ref.read(activeTripIdProvider.notifier).selectTrip(remaining.first.id);
        } else {
          ref.read(activeTripIdProvider.notifier).selectTrip(null);
        }
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Trip "${trip.title}" was deleted.'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  void _exportSingleTrip(BuildContext context, WidgetRef ref, Trip trip) async {
    final repo = ref.read(tripRepositoryProvider);
    final bundle = await TripExportService.exportSingleTrip(repo, trip.id);
    if (bundle != null) {
      TripExportService.downloadSingleTrip(bundle);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Exported "${trip.title}" JSON file!'),
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: 'Copy JSON',
              onPressed: () {
                Clipboard.setData(
                    ClipboardData(text: bundle.toJson(pretty: true)));
              },
            ),
          ),
        );
      }
    }
  }

  void _exportAllTrips(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(tripRepositoryProvider);
    final userId = ref.read(currentUserIdProvider);
    final dbBundle = await TripExportService.exportAllTrips(repo, userId);
    TripExportService.downloadAllTrips(dbBundle);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Exported ${dbBundle.trips.length} trip(s) JSON database file!'),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'Copy JSON',
            onPressed: () {
              Clipboard.setData(
                  ClipboardData(text: dbBundle.toJson(pretty: true)));
            },
          ),
        ),
      );
    }
  }

  void _loadThailandSample(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(tripRepositoryProvider);
    final userId = ref.read(currentUserIdProvider);

    if (userId.isEmpty && repo is FirestoreTripRepository) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please sign in to save trips to your account.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      final result = await TripExportService.importFromJson(repo, thailandiaSampleJson, userId);
      ref.read(activeTripIdProvider.notifier).selectTrip('trip_thailandia_2026');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.message),
            backgroundColor: const Color(0xFF15803D),
          ),
        );
        onTripSelected?.call();
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load sample: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tripsAsync = ref.watch(userTripsProvider);
    final activeTrip = ref.watch(activeTripProvider);
    final currentUserId = ref.watch(currentUserIdProvider);

    return Scaffold(
      floatingActionButton: _tabIndex == 1
          ? null
          : MediaQuery.sizeOf(context).width < 600
          ? FloatingActionButton(
              key: const ValueKey('create_trip_fab'),
              heroTag: 'create_trip_fab',
              tooltip: 'Create New Trip',
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              onPressed: () => _showCreateTripDialog(context, ref),
              child: const Icon(Icons.add, color: Colors.white),
            )
          : FloatingActionButton.extended(
              key: const ValueKey('create_trip_fab'),
              heroTag: 'create_trip_fab',
              tooltip: 'Create New Trip',
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              onPressed: () => _showCreateTripDialog(context, ref),
              icon: const Icon(Icons.add, color: Colors.white),
              label: const Text(
                'Create Trip',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
      appBar: AppBar(
        title: const Text('Trips'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(key: ValueKey('my_trips_tab'), text: 'My Trips'),
            Tab(key: ValueKey('group_trips_tab'), text: 'Group Trips'),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            key: const ValueKey('dashboard_more_menu'),
            tooltip: 'Trip Options',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) {
              if (value == 'create_group') {
                GroupTripDetailScreen.createAndOpen(context);
              } else if (value == 'join_group') {
                JoinGroupTripDialog.show(context);
              } else if (value == 'join') {
                _showJoinTripDialog(context, ref);
              } else if (value == 'import') {
                _showImportDialog(context, ref);
              } else if (value == 'export_all') {
                _exportAllTrips(context, ref);
              } else if (value == 'load_thailand_sample') {
                _loadThailandSample(context, ref);
              }
            },
            constraints: const BoxConstraints(minWidth: 230, maxWidth: 300),
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'create_group',
                child: Row(
                  children: [
                    Icon(Icons.groups_rounded, size: 18, color: AppColors.primary),
                    SizedBox(width: 8),
                    Expanded(child: Text('Create Group Trip')),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'join_group',
                child: Row(
                  children: [
                    Icon(Icons.group_add_outlined, size: 18, color: AppColors.primary),
                    SizedBox(width: 8),
                    Expanded(child: Text('Join Group Trip')),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'join',
                child: Row(
                  children: [
                    Icon(Icons.group_add_rounded, size: 18, color: AppColors.primary),
                    SizedBox(width: 8),
                    Expanded(child: Text('Join a Trip')),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'import',
                child: Row(
                  children: [
                    Icon(Icons.file_upload_rounded, size: 18, color: AppColors.primary),
                    SizedBox(width: 8),
                    Expanded(child: Text('Import Trip(s) from JSON')),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'export_all',
                child: Row(
                  children: [
                    Icon(Icons.file_download_rounded, size: 18),
                    SizedBox(width: 8),
                    Expanded(child: Text('Export All Trips (.json)')),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'load_thailand_sample',
                child: Row(
                  children: [
                    Icon(Icons.auto_awesome_rounded, size: 18, color: AppColors.textSecondary),
                    SizedBox(width: 8),
                    Expanded(child: Text('Load Thailand 2026 Sample')),
                  ],
                ),
              ),
            ],
          ),
          const UserAccountButton(),
          const SizedBox(width: 8),
        ],
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          tripsAsync.when(
        data: (trips) {
          if (trips.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.luggage_outlined,
                      size: 64, color: AppColors.textMuted),
                  const SizedBox(height: 16),
                  const Text(
                    'No trips yet',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Create your first trip or join one with an invite code!',
                    style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () => _showCreateTripDialog(context, ref),
                        icon: const Icon(Icons.add),
                        label: const Text('New Trip'),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        onPressed: () => _showJoinTripDialog(context, ref),
                        icon: const Icon(Icons.key_rounded),
                        label: const Text('Join Trip'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: trips.length,
            itemBuilder: (context, index) {
              final trip = trips[index];
              final isActive = trip.id == activeTrip?.id;
              final role = trip.getRole(currentUserId) ?? MemberRole.viewer;

              return Card(
                margin: const EdgeInsets.only(bottom: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: isActive ? AppColors.primary : AppColors.border,
                    width: isActive ? 2 : 1,
                  ),
                ),
                child: InkWell(
                  onTap: () {
                    ref.read(activeTripIdProvider.notifier).selectTrip(trip.id);
                    onTripSelected?.call();
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: isActive
                                    ? AppColors.primaryContainer
                                    : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.flight_takeoff_rounded,
                                color: isActive
                                    ? AppColors.primary
                                    : AppColors.textSecondary,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          trip.title,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (isActive)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: AppColors.primary,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: const Text(
                                            'ACTIVE',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    trip.destination,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Date range & Days count
                        Row(
                          children: [
                            const Icon(Icons.calendar_month_outlined,
                                size: 14, color: AppColors.textMuted),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                DateFormatters.formatTripDateRange(
                                    trip.startDate, trip.endDate),
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${trip.daysCount} Days',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),

                        // Trip-level Notes, Links & Attachments Summary Badges
                        if ((trip.notes != null && trip.notes!.isNotEmpty) ||
                            trip.links.isNotEmpty ||
                            trip.attachments.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (trip.notes != null && trip.notes!.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.amber.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                        color: Colors.amber.shade200, width: 0.8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.notes_rounded,
                                          size: 13, color: Colors.amber.shade900),
                                      const SizedBox(width: 4),
                                      const Text(
                                        'Notes',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF78350F),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (trip.links.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                        color: Colors.blue.shade200, width: 0.8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.link_rounded,
                                          size: 13, color: Colors.blue.shade800),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${trip.links.length} ${trip.links.length == 1 ? 'Link' : 'Links'}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.blue.shade900,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (trip.attachments.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.purple.shade50,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                        color: Colors.purple.shade200, width: 0.8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.attach_file_rounded,
                                          size: 13, color: Colors.purple.shade800),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${trip.attachments.length} ${trip.attachments.length == 1 ? 'File' : 'Files'}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.purple.shade900,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              Consumer(
                                builder: (context, ref, _) {
                                  final offlineStatus = ref.watch(tripOfflineStatusProvider(trip.id));
                                  return offlineStatus.when(
                                    data: (status) {
                                      if (!status.isDownloaded) return const SizedBox.shrink();
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: AppColors.success.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(
                                              color: AppColors.success.withValues(alpha: 0.3),
                                              width: 0.8),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.cloud_done_rounded,
                                                size: 13, color: AppColors.success),
                                            const SizedBox(width: 4),
                                            Text(
                                              'Offline Ready',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.green.shade800,
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                    loading: () => const SizedBox.shrink(),
                                    error: (_, _) => const SizedBox.shrink(),
                                  );
                                },
                              ),
                            ],
                          ),
                        ],

                        const Divider(height: 24),

                        // Bottom Line 1: Role Badge + Invite Code
                        Row(
                          children: [
                            // Role Badge
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: role.isOwner
                                    ? const Color(0xFFFEF3C7)
                                    : const Color(0xFFEDE9FE),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                role.displayName.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: role.isOwner
                                      ? const Color(0xFFD97706)
                                      : AppColors.stay,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Invite Code
                            Flexible(
                              child: Text(
                                'Code: ${trip.inviteCode}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                            if (ref.watch(tripShowsGroupProvider(trip.groupId))) ...[
                              const SizedBox(width: 8),
                              InkWell(
                                key: ValueKey('trip_group_badge_${trip.id}'),
                                onTap: () {
                                  ref.read(activeTripIdProvider.notifier).selectTrip(trip.id);
                                  GroupSettingsDialog.show(context, trip);
                                },
                                borderRadius: BorderRadius.circular(6),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: parsePartyColor(trip.groupPartyColor)
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: parsePartyColor(trip.groupPartyColor)
                                          .withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.groups_rounded,
                                        size: 12,
                                        color: parsePartyColor(trip.groupPartyColor),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        trip.groupPartyName ?? 'Group',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: parsePartyColor(trip.groupPartyColor),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),

                        // Bottom Line 2: Dedicated line for card action buttons
                        const SizedBox(height: 8),
                        Row(
                          key: ValueKey('trip_card_actions_${trip.id}'),
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (ref.watch(tripShowsGroupProvider(trip.groupId))) ...[
                              IconButton(
                                key: ValueKey('trip_group_settings_btn_${trip.id}'),
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.all(5),
                                constraints: const BoxConstraints(),
                                icon: const Icon(Icons.groups_rounded,
                                    size: 20, color: AppColors.primary),
                                tooltip: 'Group Trip Settings',
                                onPressed: () {
                                  ref.read(activeTripIdProvider.notifier).selectTrip(trip.id);
                                  GroupSettingsDialog.show(context, trip);
                                },
                              ),
                              const SizedBox(width: 6),
                            ],
                            if (role.canEdit)
                              IconButton(
                                key: ValueKey('trip_edit_btn_${trip.id}'),
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.all(5),
                                constraints: const BoxConstraints(),
                                icon: const Icon(Icons.edit_note_rounded, size: 20),
                                tooltip: 'Edit Trip Details, Notes & Attachments',
                                onPressed: () =>
                                    _showEditTripModal(context, ref, trip),
                              ),
                            const SizedBox(width: 6),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.all(5),
                              constraints: const BoxConstraints(),
                              icon: const Icon(Icons.cloud_sync_outlined, size: 19),
                              tooltip: 'Offline Travel Mode',
                              onPressed: () =>
                                  OfflineSyncDialog.show(context, trip: trip),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.all(5),
                              constraints: const BoxConstraints(),
                              icon: const Icon(Icons.share_rounded, size: 19),
                              tooltip: 'Share & Invite Co-Travelers',
                              onPressed: () =>
                                  _showShareTripModal(context, trip, ref),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.all(5),
                              constraints: const BoxConstraints(),
                              icon: const Icon(Icons.file_download_outlined, size: 19),
                              tooltip: 'Export Trip Details (.json)',
                              onPressed: () =>
                                  _exportSingleTrip(context, ref, trip),
                            ),
                            if (role.isOwner) ...[
                              const SizedBox(width: 6),
                              IconButton(
                                key: ValueKey('trip_delete_btn_${trip.id}'),
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.all(5),
                                constraints: const BoxConstraints(),
                                icon: const Icon(Icons.delete_outline,
                                    size: 19, color: Colors.red),
                                tooltip: 'Delete Trip',
                                onPressed: () =>
                                    _confirmDeleteTrip(context, ref, trip),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) {
          final isPermission = e.toString().contains('permission-denied') ||
              e.toString().contains('permission');
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isPermission
                        ? Icons.lock_outline_rounded
                        : Icons.error_outline_rounded,
                    size: 48,
                    color: isPermission ? Colors.amber.shade700 : Colors.red,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    isPermission
                        ? 'Authentication or Permission Required'
                        : 'Failed to Load Trips',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isPermission
                        ? 'Your session may have expired or requires an authenticated account to access trips.'
                        : e.toString(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => ref.invalidate(userTripsProvider),
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Retry'),
                      ),
                      if (isPermission) ...[
                        const SizedBox(width: 12),
                        FilledButton.icon(
                          onPressed: () => showUserAccountDialog(context, ref),
                          icon: const Icon(Icons.account_circle_outlined, size: 16),
                          label: const Text('Manage Account'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          );
        },
          ),
          const GroupTripsTab(),
        ],
      ),
    );
  }
}

class _CreateTripDialog extends StatefulWidget {
  final WidgetRef ref;

  const _CreateTripDialog({required this.ref});

  @override
  State<_CreateTripDialog> createState() => _CreateTripDialogState();
}

class _CreateTripDialogState extends State<_CreateTripDialog> {
  final _titleController = TextEditingController();
  final _destinationController = TextEditingController();
  final _startLocationController = TextEditingController();
  final _endLocationController = TextEditingController();
  final _notesController = TextEditingController();
  List<String> _links = [];
  List<String> _attachments = [];
  DateTime _startDate = DateTime.now().add(const Duration(days: 7));
  DateTime _endDate = DateTime.now().add(const Duration(days: 14));
  MemberRole _defaultRole = MemberRole.editor;
  TransportType _arrivalMethod = TransportType.flight;
  TransportType _departureMethod = TransportType.flight;

  @override
  void initState() {
    super.initState();
    final homeLoc = widget.ref.read(userHomeLocationProvider);
    if (homeLoc != null && homeLoc.trim().isNotEmpty) {
      _startLocationController.text = 'Home';
      _endLocationController.text = 'Home';
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _destinationController.dispose();
    _startLocationController.dispose();
    _endLocationController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create New Trip'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Trip Name',
                hintText: 'e.g. Summer in Italy',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _destinationController,
              decoration: const InputDecoration(
                labelText: 'Destination',
                hintText: 'e.g. Rome & Florence, Italy',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _startLocationController,
              decoration: const InputDecoration(
                labelText: 'Starting Location',
                hintText: 'e.g. San Francisco or Origin City',
                helperText: 'Where does your journey begin?',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _endLocationController,
              decoration: const InputDecoration(
                labelText: 'Finishing Location',
                hintText: 'e.g. San Francisco or Return City',
                helperText: 'Where does your journey end?',
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Trip Dates',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () async {
                final range = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2025),
                  lastDate: DateTime(2030),
                  initialDateRange:
                      DateTimeRange(start: _startDate, end: _endDate),
                );
                if (range != null) {
                  setState(() {
                    _startDate = range.start;
                    _endDate = range.end;
                  });
                }
              },
              icon: const Icon(Icons.date_range_rounded, size: 18),
              label: Text(
                DateFormatters.formatTripDateRange(_startDate, _endDate),
                style: const TextStyle(fontSize: 13),
              ),
            ),
            const SizedBox(height: 16),

            // Primary Arrival Method
            const Text(
              'Primary Arrival Method (Day 1)',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'How will you get to your initial destination?',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final method in TransportType.values)
                  ChoiceChip(
                    avatar: Icon(
                      method.icon,
                      size: 16,
                      color: _arrivalMethod == method
                          ? Colors.white
                          : AppColors.primary,
                    ),
                    label: Text(
                      method.displayName,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: _arrivalMethod == method
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _arrivalMethod == method
                            ? Colors.white
                            : Colors.grey.shade800,
                      ),
                    ),
                    selected: _arrivalMethod == method,
                    selectedColor: AppColors.primary,
                    backgroundColor: Colors.grey.shade100,
                    showCheckmark: false,
                    onSelected: (selected) {
                      if (selected) setState(() => _arrivalMethod = method);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),

            // Return Departure Method
            const Text(
              'Return Departure Method (Final Day)',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'How will you depart or return home?',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final method in TransportType.values)
                  ChoiceChip(
                    avatar: Icon(
                      method.icon,
                      size: 16,
                      color: _departureMethod == method
                          ? Colors.white
                          : AppColors.primary,
                    ),
                    label: Text(
                      method.displayName,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: _departureMethod == method
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _departureMethod == method
                            ? Colors.white
                            : Colors.grey.shade800,
                      ),
                    ),
                    selected: _departureMethod == method,
                    selectedColor: const Color(0xFFBE123C),
                    backgroundColor: Colors.grey.shade100,
                    showCheckmark: false,
                    onSelected: (selected) {
                      if (selected) setState(() => _departureMethod = method);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),

            const Text(
              'Default Role for Joining Co-Travelers',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            SegmentedButton<MemberRole>(
              segments: const [
                ButtonSegment(
                  value: MemberRole.editor,
                  label: Text('Editor'),
                  icon: Icon(Icons.edit_rounded, size: 16),
                ),
                ButtonSegment(
                  value: MemberRole.viewer,
                  label: Text('Viewer'),
                  icon: Icon(Icons.visibility_rounded, size: 16),
                ),
              ],
              selected: {_defaultRole},
              onSelectionChanged: (set) {
                setState(() => _defaultRole = set.first);
              },
            ),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            NotesAndAttachmentsSection(
              notesController: _notesController,
              notesLabel: 'Trip Notes & Overview',
              notesHint:
                  'Add packing lists, overall trip notes, guidance, or tips...',
              links: _links,
              onLinksChanged: (updated) => setState(() => _links = updated),
              attachments: _attachments,
              onAttachmentsChanged: (updated) =>
                  setState(() => _attachments = updated),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () async {
            if (_titleController.text.trim().isEmpty) return;

            final currentUserId =
                widget.ref.read(currentUserIdProvider);
            final repo = widget.ref.read(tripRepositoryProvider);

            final targetDest = _destinationController.text.trim().isEmpty
                ? _titleController.text.trim()
                : _destinationController.text.trim();

            final startLoc = _startLocationController.text.trim().isNotEmpty
                ? _startLocationController.text.trim()
                : null;
            final endLoc = _endLocationController.text.trim().isNotEmpty
                ? _endLocationController.text.trim()
                : null;

            final newTrip = Trip(
              id: 'trip_${DateTime.now().millisecondsSinceEpoch}',
              title: _titleController.text.trim(),
              destination: targetDest,
              startDate: _startDate,
              endDate: _endDate,
              ownerId: currentUserId,
              inviteCode: CodeGenerator.generateInviteCode(),
              defaultInviteRole: _defaultRole,
              members: {currentUserId: MemberRole.owner},
              startLocation: startLoc,
              endLocation: endLoc,
              notes: _notesController.text.trim().isNotEmpty
                  ? _notesController.text.trim()
                  : null,
              links: _links,
              attachments: _attachments,
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            );

            await repo.createTrip(newTrip);

            // Create Arrival Placeholder Entry
            if (_arrivalMethod == TransportType.flight) {
              final placeholderFlight = Flight(
                id: 'flt_arr_${newTrip.id}',
                tripId: newTrip.id,
                airline: 'Arrival Airline (TBD)',
                flightNumber: 'FLIGHT TBD',
                departureAirport: 'Origin City',
                arrivalAirport: targetDest,
                departureTime: DateTime(
                    _startDate.year, _startDate.month, _startDate.day, 8, 0),
                arrivalTime: DateTime(
                    _startDate.year, _startDate.month, _startDate.day, 11, 30),
                bookingRef: 'PENDING',
                notes:
                    'Primary arrival flight placeholder. Tap to update flight numbers and schedule.',
              );
              await repo.addFlight(placeholderFlight);
            } else {
              final placeholderActivity = Activity(
                id: 'act_arr_${newTrip.id}',
                tripId: newTrip.id,
                date: _startDate,
                startTime: '11:30',
                title: 'Arrival by ${_arrivalMethod.displayName}',
                category: ActivityCategory.transport,
                location: targetDest,
                bookingStatus: BookingStatus.planned,
                notes:
                    'Primary arrival transport placeholder. Tap to update details.',
              );
              await repo.addActivity(placeholderActivity);
            }

            // Create Departure Placeholder Entry
            if (_departureMethod == TransportType.flight) {
              final placeholderFlight = Flight(
                id: 'flt_dep_${newTrip.id}',
                tripId: newTrip.id,
                airline: 'Return Airline (TBD)',
                flightNumber: 'FLIGHT TBD',
                departureAirport: targetDest,
                arrivalAirport: 'Home City',
                departureTime: DateTime(
                    _endDate.year, _endDate.month, _endDate.day, 18, 0),
                arrivalTime: DateTime(
                    _endDate.year, _endDate.month, _endDate.day, 21, 30),
                bookingRef: 'PENDING',
                notes:
                    'Return departure flight placeholder. Tap to update flight numbers and schedule.',
              );
              await repo.addFlight(placeholderFlight);
            } else {
              final placeholderActivity = Activity(
                id: 'act_dep_${newTrip.id}',
                tripId: newTrip.id,
                date: _endDate,
                startTime: '18:00',
                title: 'Departure by ${_departureMethod.displayName}',
                category: ActivityCategory.transport,
                location: targetDest,
                bookingStatus: BookingStatus.planned,
                notes:
                    'Return departure transport placeholder. Tap to update details.',
              );
              await repo.addActivity(placeholderActivity);
            }

            widget.ref
                .read(activeTripIdProvider.notifier)
                .selectTrip(newTrip.id);

            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Create Trip'),
        ),
      ],
    );
  }
}

class EditTripDialog extends ConsumerStatefulWidget {
  final Trip trip;

  const EditTripDialog({super.key, required this.trip});

  static Future<void> show(BuildContext context, WidgetRef ref, Trip trip) {
    return showDialog(
      context: context,
      builder: (ctx) => EditTripDialog(trip: trip),
    );
  }

  @override
  ConsumerState<EditTripDialog> createState() => _EditTripDialogState();
}

class _EditTripDialogState extends ConsumerState<EditTripDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _destinationController;
  late final TextEditingController _startLocationController;
  late final TextEditingController _endLocationController;
  late final TextEditingController _notesController;
  late DateTime _startDate;
  late DateTime _endDate;
  late List<String> _links;
  late List<String> _attachments;
  late Map<String, AttachmentMeta> _attachmentMeta;
  bool _showDocs = false;
  bool _isSaving = false;

  /// The trip as it is stored now.
  Trip _latestTrip(List<Trip>? trips) =>
      trips?.where((t) => t.id == widget.trip.id).firstOrNull ?? widget.trip;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.trip.title);
    _destinationController = TextEditingController(text: widget.trip.destination);
    _startLocationController =
        TextEditingController(text: widget.trip.startLocation ?? '');
    _endLocationController =
        TextEditingController(text: widget.trip.endLocation ?? '');
    _notesController = TextEditingController(text: widget.trip.notes ?? '');
    _startDate = widget.trip.startDate;
    _endDate = widget.trip.endDate;
    _links = List<String>.from(widget.trip.links);
    _attachments = List<String>.from(widget.trip.attachments);
    _attachmentMeta = widget.trip.attachmentMeta;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _destinationController.dispose();
    _startLocationController.dispose();
    _endLocationController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width < 600;
    final trip = _latestTrip(ref.watch(userTripsProvider).value);
    final canEdit =
        trip.getRole(ref.watch(currentUserIdProvider))?.canEdit ?? false;
    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 40,
        vertical: 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.primaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.edit_note_rounded,
                color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Edit Trip Details & Notes',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SizedBox(
        // Finite, as the document cards cannot be measured by the dialog.
        width: isMobile ? MediaQuery.sizeOf(context).width : 540,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DetailsDocsTabs(
                showDocs: _showDocs,
                docsCount: _links.length + _attachments.length,
                onChanged: (docs) => setState(() => _showDocs = docs),
              ),
              const SizedBox(height: 14),
              // Kept alive behind the other tab, so nothing typed gets lost.
              Visibility(
                visible: !_showDocs,
                maintainState: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _titleController,
                      decoration: const InputDecoration(
                        labelText: 'Trip Name',
                        hintText: 'e.g. Summer in Italy',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _destinationController,
                      decoration: const InputDecoration(
                        labelText: 'Destination',
                        hintText: 'e.g. Rome & Florence, Italy',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _startLocationController,
                      decoration: const InputDecoration(
                        labelText: 'Starting Location',
                        hintText: 'e.g. San Francisco or Origin City',
                        helperText: 'Where does your journey begin?',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _endLocationController,
                      decoration: const InputDecoration(
                        labelText: 'Finishing Location',
                        hintText: 'e.g. San Francisco or Return City',
                        helperText: 'Where does your journey end?',
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Trip Dates',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final range = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime(2025),
                          lastDate: DateTime(2030),
                          initialDateRange:
                              DateTimeRange(start: _startDate, end: _endDate),
                        );
                        if (range != null) {
                          setState(() {
                            _startDate = range.start;
                            _endDate = range.end;
                          });
                        }
                      },
                      icon: const Icon(Icons.date_range_rounded, size: 18),
                      label: Text(
                        DateFormatters.formatTripDateRange(_startDate, _endDate),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const ValueKey('trip_notes_field'),
                      controller: _notesController,
                      minLines: 4,
                      maxLines: 10,
                      decoration: const InputDecoration(
                        labelText: 'Trip Notes & Overview',
                        hintText:
                            'Add packing lists, overall trip notes, guidance, or tips...',
                        alignLabelWithHint: true,
                      ),
                    ),
                  ],
                ),
              ),
              if (_showDocs)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 260),
                  child: NotesAndAttachmentsSection(
                    notesController: _notesController,
                    showNotes: false,
                    links: _links,
                    attachments: _attachments,
                    attachmentMeta: _attachmentMeta,
                    tripId: widget.trip.id,
                    canUpload: canEdit,
                    onSaveAttachment: !canEdit
                        ? null
                        : (attachment, {replaces, meta}) => saveAttachment(
                              ref.read(tripRepositoryProvider),
                              _latestTrip(ref.read(userTripsProvider).value),
                              attachment,
                              replaces: replaces,
                              meta: meta,
                            ),
                    onLinksChanged: (updated) =>
                        setState(() => _links = updated),
                    onAttachmentsChanged: (updated) =>
                        setState(() => _attachments = updated),
                    onAttachmentMetaChanged: (updated) =>
                        setState(() => _attachmentMeta = updated),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _isSaving
              ? null
              : () async {
                  if (_titleController.text.trim().isEmpty) return;

                  setState(() => _isSaving = true);
                  final repo = ref.read(tripRepositoryProvider);

                  final updated = trip.copyWith(
                    title: _titleController.text.trim(),
                    destination: _destinationController.text.trim().isEmpty
                        ? _titleController.text.trim()
                        : _destinationController.text.trim(),
                    startLocation:
                        _startLocationController.text.trim().isNotEmpty
                            ? _startLocationController.text.trim()
                            : null,
                    endLocation: _endLocationController.text.trim().isNotEmpty
                        ? _endLocationController.text.trim()
                        : null,
                    startDate: _startDate,
                    endDate: _endDate,
                    // Empty rather than null, which would keep the old notes.
                    notes: _notesController.text.trim(),
                    links: _links,
                    attachments: _attachments,
                    attachmentMeta: _attachmentMeta.keepFor(_attachments),
                    updatedAt: DateTime.now(),
                    lastModifiedAt: DateTime.now(),
                    lastModifiedSource: 'ui',
                  );

                  try {
                    await repo.updateTrip(updated);
                    if (context.mounted) {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content:
                              Text('Trip details and notes updated successfully!'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    }
                  } catch (e) {
                    setState(() => _isSaving = false);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Failed to update trip: $e'),
                          backgroundColor: Colors.red.shade700,
                        ),
                      );
                    }
                  }
                },
          icon: _isSaving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check_rounded, size: 18),
          label: const Text('Save Changes'),
        ),
      ],
    );
  }
}

class _JoinTripDialog extends StatefulWidget {
  final WidgetRef ref;

  const _JoinTripDialog({required this.ref});

  @override
  State<_JoinTripDialog> createState() => _JoinTripDialogState();
}

class _JoinTripDialogState extends State<_JoinTripDialog> {
  final _codeController = TextEditingController();
  bool _isLoading = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Join a Trip'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Enter the invite code you got from the trip owner:',
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _codeController,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\-]')),
            ],
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
              fontFamily: 'monospace',
            ),
            decoration: InputDecoration(
              labelText: 'Invite Code',
              hintText: 'e.g. TYO-8821',
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isLoading
              ? null
              : () async {
                  final code = _codeController.text.trim();
                  if (code.isEmpty) return;

                  setState(() {
                    _isLoading = true;
                    _error = null;
                  });

                  final repo = widget.ref.read(tripRepositoryProvider);
                  final userId = widget.ref.read(currentUserIdProvider);

                  final activeTrip =
                      widget.ref.read(activeTripIdProvider.notifier);
                  String error;
                  try {
                    if (await repo
                        .joinTripWithCode(code, userId)
                        .timeout(const Duration(seconds: 20))) {
                      final joinedTrip = await repo.getTripByInviteCode(code);
                      if (joinedTrip != null) {
                        activeTrip.selectTrip(joinedTrip.id);
                      }
                      if (context.mounted) Navigator.pop(context);
                      return;
                    }
                    error = 'This code does not work. Check it, or ask the '
                        'trip owner to open Trippy and send it again.';
                  } catch (e) {
                    debugPrint('Could not join a trip: $e');
                    error = 'Could not join. Check your connection and try '
                        'again.';
                  }
                  if (!mounted) return;
                  setState(() {
                    _isLoading = false;
                    _error = error;
                  });
                },
          child: _isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Join Trip'),
        ),
      ],
    );
  }
}

class _ShareTripSheet extends StatefulWidget {
  final Trip trip;
  final WidgetRef ref;

  const _ShareTripSheet({required this.trip, required this.ref});

  @override
  State<_ShareTripSheet> createState() => _ShareTripSheetState();
}

class _ShareTripSheetState extends State<_ShareTripSheet> {
  late Trip _trip = widget.trip;
  late MemberRole _currentRole = widget.trip.defaultInviteRole;
  bool _replacing = false;

  Future<void> _replaceCode() async {
    if (!await confirmNewInviteCode(context)) return;
    setState(() => _replacing = true);
    var message = 'New invite code ready to share';
    try {
      _trip = await widget.ref
          .read(tripRepositoryProvider)
          .resetTripInviteCode(_trip, CodeGenerator.generateInviteCode())
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('Could not replace the invite code: $e');
      message = 'The code could not be replaced. Check your connection.';
    }
    if (!mounted) return;
    setState(() => _replacing = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.ref.read(tripRepositoryProvider);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Invite Co-Travelers',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Share this code with friends or family traveling on "${widget.trip.title}".',
            style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 20),

          // Big Code Display Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: AppColors.primaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'TRIP INVITATION CODE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _trip.inviteCode,
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          fontFamily: 'monospace',
                          letterSpacing: 2,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _trip.inviteCode));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Invite code copied to clipboard!'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copy'),
                ),
              ],
            ),
          ),
          if (_trip.ownerId == widget.ref.read(currentUserIdProvider))
            TextButton.icon(
              key: const ValueKey('replace_trip_code'),
              onPressed: _replacing ? null : _replaceCode,
              icon: const Icon(Icons.autorenew_rounded, size: 16),
              label: const Text('Replace this code'),
            ),
          const SizedBox(height: 16),

          // Owner Configures the Default Joining Role (Single Code with configurable role!)
          const Text(
            'Configured Role for This Code',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<MemberRole>(
            segments: const [
              ButtonSegment(
                value: MemberRole.editor,
                label: Text('Editor (Can edit itinerary)'),
                icon: Icon(Icons.edit_rounded, size: 16),
              ),
              ButtonSegment(
                value: MemberRole.viewer,
                label: Text('Viewer (Read-only)'),
                icon: Icon(Icons.visibility_rounded, size: 16),
              ),
            ],
            selected: {_currentRole},
            onSelectionChanged: (set) async {
              setState(() => _currentRole = set.first);
              final updated = _trip = _trip.copyWith(
                defaultInviteRole: _currentRole,
                updatedAt: DateTime.now(),
              );
              await repo.updateTrip(updated);
            },
          ),
          const SizedBox(height: 16),

          // Current Trip Members List
          const Text(
            'Current Trip Collaborators',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          ...widget.trip.members.entries.map((entry) {
            final userId = entry.key;
            final role = entry.value;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4.0),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: Colors.grey.shade200,
                    child: const Icon(Icons.person, size: 16, color: Colors.grey),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    userId == 'user_current' ? 'You (Current User)' : userId,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: role.isOwner
                          ? const Color(0xFFFEF3C7)
                          : const Color(0xFFEDE9FE),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      role.displayName,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: role.isOwner ? const Color(0xFFD97706) : AppColors.stay,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _ImportTripDialog extends StatefulWidget {
  final WidgetRef ref;

  const _ImportTripDialog({required this.ref});

  @override
  State<_ImportTripDialog> createState() => _ImportTripDialogState();
}

class _ImportTripDialogState extends State<_ImportTripDialog> {
  final _jsonController = TextEditingController();
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _jsonController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      final content = await pickJsonFile();
      if (content != null && content.isNotEmpty) {
        setState(() {
          _jsonController.text = content;
          _error = null;
        });
      }
    } catch (e) {
      setState(() {
        _error = 'Could not read selected file: $e';
      });
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && data!.text!.isNotEmpty) {
      setState(() {
        _jsonController.text = data.text!;
        _error = null;
      });
    }
  }

  Future<void> _performImport() async {
    final text = _jsonController.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Please upload a JSON file or paste JSON text');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final repo = widget.ref.read(tripRepositoryProvider);
      final userId = widget.ref.read(currentUserIdProvider);

      if (userId.isEmpty && repo is FirestoreTripRepository) {
        setState(() {
          _isLoading = false;
          _error = 'You must be signed in to import trips to your account. Please sign in via the account menu.';
        });
        return;
      }

      final result = await TripExportService.importFromJson(repo, text, userId);

      if (result.importedTripIds.isNotEmpty) {
        widget.ref
            .read(activeTripIdProvider.notifier)
            .selectTrip(result.importedTripIds.first);
      }

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.message),
            duration: const Duration(seconds: 4),
            backgroundColor: const Color(0xFF15803D),
          ),
        );
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _error = 'Import error: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 40,
        vertical: 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Row(
        children: [
          Icon(Icons.file_upload_outlined, color: AppColors.primary),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Import Trip(s) from JSON',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: isMobile ? double.infinity : 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Upload a .json file exported from Trippy, or paste JSON content below. Both single trip bundles and full multi-trip exports are supported.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: _isLoading ? null : _pickFile,
                    icon: const Icon(Icons.folder_open_rounded, size: 16),
                    label: const Text('Choose .json File'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _isLoading ? null : _pasteFromClipboard,
                    icon: const Icon(Icons.paste_rounded, size: 16),
                    label: const Text('Paste from Clipboard'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _isLoading
                        ? null
                        : () {
                            setState(() {
                              _jsonController.text = thailandiaSampleJson;
                              _error = null;
                            });
                          },
                    icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                    label: const Text('Load Thailand 2026 Sample'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _jsonController,
                maxLines: 9,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                ),
                decoration: InputDecoration(
                  hintText: '{\n  "version": 1,\n  "trip": { ... },\n  "stays": [ ... ]\n}',
                  labelText: 'Trip JSON Payload',
                  alignLabelWithHint: true,
                  errorText: _error,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          onPressed: _isLoading ? null : _performImport,
          icon: _isLoading
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.check_rounded, size: 16),
          label: const Text('Import Trips'),
        ),
      ],
    );
  }
}

