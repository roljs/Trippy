import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../models/models.dart';
import '../../state/dissolved_group_cleanup.dart';
import '../../state/group_trip_providers.dart';
import '../../state/onboarding_providers.dart';
import '../../state/photo_hub_providers.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_invite_publisher.dart';
import '../../state/trip_providers.dart';
import '../attractions/attractions_view.dart';
import '../dashboard/group_trip_dialogs.dart';
import '../dashboard/trip_dashboard_screen.dart';
import '../day_planner/day_planner_view.dart';
import '../flights/flights_view.dart';
import '../logistics/logistics_view.dart';
import '../photos/photo_hub_screen.dart';
import '../photos/share_to_trip_sheet.dart';
import '../stays/stays_view.dart';
import '../wallet/travel_wallet_screen.dart';
import 'add_activity_sheet.dart';
import 'add_flight_sheet.dart';
import 'add_stay_sheet.dart';
import 'offline_sync_dialog.dart';
import 'participant_lens_bar.dart';
import 'user_account_button.dart';
import 'welcome_tour_dialog.dart';

class AppNavScaffold extends ConsumerStatefulWidget {
  const AppNavScaffold({super.key});

  @override
  ConsumerState<AppNavScaffold> createState() => _AppNavScaffoldState();
}

class _AppNavScaffoldState extends ConsumerState<AppNavScaffold> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // The day may have changed while the app was in the background.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(currentTimeProvider),
    );
    // Photos may have been shared before this screen was there to show them.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openShared(ref.read(incomingPhotosProvider));
      _openInvite();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _openShared(List<XFile> photos) {
    if (photos.isEmpty) return;
    ref.read(incomingPhotosProvider.notifier).clear();
    ShareToTripSheet.show(context, photos);
  }

  bool _invitePending = false;

  /// Takes somebody who followed an invite link to joining the group, then
  /// shows new users around.
  Future<void> _openInvite() async {
    final code = ref.read(pendingGroupInviteCodeProvider);
    if (code == null || _invitePending) return;
    _invitePending = true;
    try {
      var groups = const <TripGroup>[];
      try {
        // Joining offers the user's own trips, so they have to be there first.
        await ref.read(userTripsProvider.future);
        groups = await ref.read(allUserGroupsProvider.future);
      } catch (_) {
        // The dialog still works, and reports its own problems.
      }
      if (!mounted) return;
      final joined = groups
          .where((g) => !g.isDissolved && g.inviteCode.toUpperCase() == code)
          .firstOrNull;
      if (joined != null) {
        final userId = ref.read(currentUserIdProvider);
        final party = joined.sortedParties
            .where((p) => p.memberIds.contains(userId))
            .firstOrNull;
        if (party != null) {
          ref.read(activeTripIdProvider.notifier).selectTrip(party.tripId);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('You are already in "${joined.title}".')),
        );
      } else {
        await JoinGroupTripDialog.show(context, initialInviteCode: code);
      }
      if (!mounted) return;
      ref.read(pendingGroupInviteCodeProvider.notifier).clear();
      final toured =
          await ref.read(welcomeTourCompletedProvider.notifier).isCompleted();
      if (!toured && mounted) {
        await WelcomeTourDialog.show(context, ref);
      }
    } finally {
      _invitePending = false;
    }
  }

  void _openAddActivity([Activity? activityToEdit, DateTime? initialDate]) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AddActivitySheet(
        activityToEdit: activityToEdit,
        initialDate: initialDate,
      ),
    );
  }

  void _openAddStay([Stay? stayToEdit, DateTime? initialCheckIn, DateTime? initialCheckOut]) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AddStaySheet(
        stayToEdit: stayToEdit,
        initialCheckInDate: initialCheckIn,
        initialCheckOutDate: initialCheckOut,
      ),
    );
  }

  void _openAddFlight([Flight? flightToEdit]) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AddFlightSheet(flightToEdit: flightToEdit),
    );
  }

  void _showQuickAddOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Add to Trip',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.attractionContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.event_note_rounded,
                      color: AppColors.attraction),
                ),
                title: const Text('Activity / Meal / Tour',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Add an activity inside a day column'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openAddActivity();
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.stayContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.hotel_rounded,
                      color: AppColors.stay),
                ),
                title: const Text('Stay / Transition Bridge',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle:
                    const Text('Hotel or overnight stay spanning days'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openAddStay();
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.flightContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.flight_takeoff_rounded,
                      color: AppColors.flight),
                ),
                title: const Text('Flight Booking',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Add airline leg to Flights view'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openAddFlight();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tripInvitePublisherProvider, (_, _) {});
    ref.listen(dissolvedGroupCleanupProvider, (previous, next) {
      for (final message in next.skip(previous?.length ?? 0)) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    });
    final activeTrip = ref.watch(activeTripProvider);
    final showsGroup = ref.watch(tripShowsGroupProvider(activeTrip?.groupId));
    final role = ref.watch(activeTripRoleProvider);
    final canEdit = ref.watch(canEditActiveTripProvider);
    final currentIndex = ref.watch(navTabIndexProvider);
    final isMobile = MediaQuery.sizeOf(context).width < 600;
    final stage = ref.watch(activeTripStageProvider);
    final isInTrip = stage == TripStage.inTrip;
    final isPostTrip = stage == TripStage.postTrip;
    ref.listen(incomingPhotosProvider, (_, photos) => _openShared(photos));
    ref.listen(pendingGroupInviteCodeProvider, (_, _) => _openInvite());

    final rolePill = Container(
      padding: const EdgeInsets.symmetric(
          horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: role.isOwner
            ? const Color(0xFFFEF3C7)
            : (role.canEdit
                ? const Color(0xFFDCFCE7)
                : const Color(0xFFF1F5F9)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        role.displayName.toUpperCase(),
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
          color: role.isOwner
              ? const Color(0xFFD97706)
              : (role.canEdit
                  ? const Color(0xFF15803D)
                  : AppColors.textSecondary),
        ),
      ),
    );

    return Scaffold(
      appBar: currentIndex == 5 // Dashboard has its own app bar
          ? null
          : AppBar(
              titleSpacing: 16,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          activeTrip?.title ?? 'Trippy',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (!isMobile) ...[
                        const SizedBox(width: 8),
                        rolePill,
                      ],
                      // Iteration 26: Trip sharing button next to trip title (only on web, hidden on mobile)
                      if (activeTrip != null && !isMobile) ...[
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: const Icon(Icons.share_rounded, size: 14),
                          label: Text(
                            activeTrip.inviteCode,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                          onPressed: () {
                            ref.read(navTabIndexProvider.notifier).setTab(5); // Switch to trips tab
                          },
                        ),
                      ],
                    ],
                  ),
                  if (activeTrip != null)
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            activeTrip.destination,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        // Leaves the first line to the title on a phone.
                        if (isMobile) ...[const SizedBox(width: 8), rolePill],
                      ],
                    ),
                ],
              ),
              actions: [
                if (activeTrip != null) ...[
                  if (isInTrip)
                    IconButton(
                      key: const ValueKey('travel_wallet_button'),
                      icon: const Icon(Icons.wallet_rounded,
                          color: AppColors.primary),
                      tooltip: 'Travel Wallet',
                      onPressed: () => TravelWalletScreen.open(context, ref),
                    ),
                  if (isPostTrip) const _PhotoHubButton(),
                  PopupMenuButton<String>(
                    key: const ValueKey('trip_header_more_menu'),
                    icon: Badge(
                      isLabelVisible: (activeTrip.notes != null &&
                              activeTrip.notes!.trim().isNotEmpty) ||
                          activeTrip.links.isNotEmpty ||
                          activeTrip.attachments.isNotEmpty,
                      smallSize: 8,
                      child: const Icon(Icons.more_vert),
                    ),
                    tooltip: 'More Options',
                    onSelected: (val) {
                      if (val == 'notes') {
                        EditTripDialog.show(context, ref, activeTrip);
                      } else if (val == 'offline') {
                        OfflineSyncDialog.show(context, trip: activeTrip);
                      } else if (val == 'wallet') {
                        TravelWalletScreen.open(context, ref);
                      } else if (val == 'photos') {
                        PhotoHubScreen.open(context);
                      } else if (val == 'group_settings') {
                        GroupSettingsDialog.show(context, activeTrip);
                      }
                    },
                    constraints: const BoxConstraints(minWidth: 220, maxWidth: 300),
                    itemBuilder: (ctx) => [
                      PopupMenuItem(
                        value: 'notes',
                        child: Row(
                          children: [
                            Badge(
                              isLabelVisible: (activeTrip.notes != null &&
                                      activeTrip.notes!.trim().isNotEmpty) ||
                                  activeTrip.links.isNotEmpty ||
                                  activeTrip.attachments.isNotEmpty,
                              smallSize: 7,
                              child: const Icon(Icons.description_outlined,
                                  size: 20, color: AppColors.primary),
                            ),
                            const SizedBox(width: 10),
                            const Expanded(child: Text('Trip Details & Notes')),
                          ],
                        ),
                      ),
                      if (!isInTrip)
                        const PopupMenuItem(
                          key: ValueKey('travel_wallet_menu_item'),
                          value: 'wallet',
                          child: _WalletMenuLabel(),
                        ),
                      if (!isPostTrip)
                        const PopupMenuItem(
                          key: ValueKey('photo_hub_menu_item'),
                          value: 'photos',
                          child: Row(
                            children: [
                              Icon(Icons.photo_library_outlined,
                                  size: 20, color: AppColors.primary),
                              SizedBox(width: 10),
                              Expanded(child: Text('Photo Hub')),
                            ],
                          ),
                        ),
                      if (showsGroup)
                        const PopupMenuItem(
                          value: 'group_settings',
                          child: Row(
                            children: [
                              Icon(Icons.groups_rounded,
                                  size: 20, color: AppColors.primary),
                              SizedBox(width: 10),
                              Expanded(child: Text('Group Trip Settings')),
                            ],
                          ),
                        ),
                      const PopupMenuItem(
                        value: 'offline',
                        child: Row(
                          children: [
                            Icon(Icons.cloud_sync_outlined,
                                size: 20, color: AppColors.primary),
                            SizedBox(width: 10),
                            Expanded(child: Text('Offline Travel Mode')),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
                const UserAccountButton(),
                const SizedBox(width: 8),
              ],
            ),
      body: Column(
        children: [
          if (currentIndex != 5) const ParticipantLensBar(),
          Expanded(
            // Every tab has its own floating button with the same hero tag, which
            // must not take part in the transition to another screen.
            child: HeroMode(
              enabled: false,
              child: IndexedStack(
              index: currentIndex,
              children: [
                DayPlannerView(
                  onOpenAddActivity: ([date, act]) => _openAddActivity(act, date),
                  onActivityTap: (act) => _openAddActivity(act),
                  onStayTap: _openAddStay,
                  onFlightTap: (f) => _openAddFlight(f),
                  onAddStayForDates: (inD, outD) => _openAddStay(null, inD, outD),
                ),
                LogisticsView(
                  onOpenAddActivity: ([date]) => _openAddActivity(null, date),
                  onActivityTap: (act) => _openAddActivity(act),
                  onStayTap: _openAddStay,
                  onFlightTap: (f) => _openAddFlight(f),
                  onAddStayForDates: (inD, outD) => _openAddStay(null, inD, outD),
                ),
                FlightsView(
                  onAddFlight: _openAddFlight,
                  onFlightTap: (f) => _openAddFlight(f),
                ),
                StaysView(
                  onAddStay: _openAddStay,
                  onStayTap: _openAddStay,
                ),
                AttractionsView(
                  onAddActivity: _openAddActivity,
                  onActivityTap: _openAddActivity,
                ),
                TripDashboardScreen(
                  onTripSelected: () =>
                      ref.read(navTabIndexProvider.notifier).setTab(0),
                ),
              ],
            ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentIndex,
        type: BottomNavigationBarType.fixed,
        selectedFontSize: 11,
        unselectedFontSize: 10,
        onTap: (idx) => ref.read(navTabIndexProvider.notifier).setTab(idx),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.view_agenda_outlined),
            activeIcon: Icon(Icons.view_agenda_rounded),
            label: 'Day',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_view_week_rounded),
            activeIcon: Icon(Icons.calendar_view_week_sharp),
            label: 'Itinerary',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.flight_rounded),
            activeIcon: Icon(Icons.flight_takeoff_rounded),
            label: 'Flights',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.hotel_outlined),
            activeIcon: Icon(Icons.hotel_rounded),
            label: 'Stays',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.explore_outlined),
            activeIcon: Icon(Icons.explore_rounded),
            label: 'Activities',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.luggage_outlined),
            activeIcon: Icon(Icons.luggage_rounded),
            label: 'Trips',
          ),
        ],
      ),
      floatingActionButton: canEdit && (currentIndex == 1)
          ? FloatingActionButton(
              onPressed: _showQuickAddOptions,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              tooltip: 'Add Booking or Activity',
              child: const Icon(Icons.add_rounded, size: 28),
            )
          : null,
    );
  }
}

/// Counts the documents only while the menu is open.
class _WalletMenuLabel extends ConsumerWidget {
  const _WalletMenuLabel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(activeTripWalletDocumentsProvider).length;
    return Row(
      children: [
        const Icon(Icons.wallet_rounded, size: 20, color: AppColors.primary),
        const SizedBox(width: 10),
        const Expanded(child: Text('Travel Wallet (Docs)')),
        if (count > 0)
          Badge(label: Text('$count'), backgroundColor: AppColors.primary),
      ],
    );
  }
}

class _PhotoHubButton extends ConsumerWidget {
  const _PhotoHubButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(activeTripPhotoAlbumsProvider).length;
    return IconButton(
      key: const ValueKey('photo_hub_button'),
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        backgroundColor: AppColors.primary,
        child: const Icon(Icons.photo_library_rounded, color: AppColors.primary),
      ),
      tooltip: 'Photo Hub',
      onPressed: () => PhotoHubScreen.open(context),
    );
  }
}
