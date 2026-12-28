import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/coordination.dart';
import '../../services/offline/offline_sync_service.dart';
import '../../state/group_trip_providers.dart';
import '../../state/travel_documents.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../common/offline_sync_dialog.dart';
import '../common/trip_switcher.dart';
import '../common/user_account_button.dart';
import '../ui/ui.dart';
import 'group_trip_detail_screen.dart';
import 'group_trips_tab.dart';
import 'invite_people_sheet.dart';
import 'trip_editor.dart';
import 'trip_transfer.dart';

/// Trips and group trips, and everything that brings new ones.
class TripDashboardScreen extends ConsumerWidget {
  final VoidCallback? onTripSelected;

  const TripDashboardScreen({super.key, this.onTripSelected});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final section = ref.watch(tripsSectionProvider);
    return Column(children: [
      _Header(section: section),
      Expanded(
        // Both keep where they were scrolled to
        child: IndexedStack(index: section.index, children: [
          _MyTrips(onTripSelected: onTripSelected),
          const GroupTripsTab(),
        ]),
      ),
    ]);
  }
}

class _Header extends ConsumerWidget {
  final TripsSection section;
  const _Header({required this.section});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.tide;
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final sections = Segments<TripsSection>(
      onHeader: true,
      items: const {
        TripsSection.mine: 'My Trips',
        TripsSection.groups: 'Group Trips',
      },
      selected: section,
      onChanged: ref.read(tripsSectionProvider.notifier).open,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Theme(
        data: Theme.of(context).copyWith(
          iconTheme: IconThemeData(color: c.onHeader),
          iconButtonTheme: IconButtonThemeData(
              style: IconButton.styleFrom(foregroundColor: c.onHeader)),
        ),
        child: Material(
          color: c.header,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                wide ? 24 : 16,
                12 + MediaQuery.paddingOf(context).top,
                wide ? 12 : 16,
                12),
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('Trips',
                        style:
                            TideText.title.copyWith(color: c.onHeader)),
                  ),
                ),
                if (wide) SizedBox(width: 400, child: sections),
                const SizedBox(width: TideSpace.s2),
                ActionsButton(
                  key: const ValueKey('dashboard_more_menu'),
                  tooltip: 'More for Trips',
                  dropsDown: true,
                  actions: [
                    MenuAction(Icons.key_rounded, 'Join with a code',
                        () => JoinTripSheet.show(context)),
                    MenuAction(Icons.groups_outlined, 'New group trip',
                        () => GroupTripDetailScreen.createAndOpen(context)),
                    MenuAction(Icons.file_upload_outlined, 'Import trips',
                        () => ImportTripsSheet.show(context)),
                    MenuAction(Icons.file_download_outlined,
                        'Export all trips', () => exportAllTrips(context, ref)),
                  ],
                ),
                const UserAccountButton(),
              ]),
              if (!wide) ...[const SizedBox(height: TideSpace.s2), sections],
            ]),
          ),
        ),
      ),
    );
  }
}

class _MyTrips extends ConsumerWidget {
  final VoidCallback? onTripSelected;
  const _MyTrips({required this.onTripSelected});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(userTripsProvider);
    final trips = state.value;
    if (trips == null) {
      if (!state.hasError) return const LoadingCards();
      final denied = '${state.error}'.contains('permission');
      return denied
          ? EmptyState(
              icon: Icons.lock_outline_rounded,
              title: 'Sign in to see your trips',
              text: 'You may have been signed out. Your trips are still there.',
              actions: [
                Builder(
                  builder: (context) => FilledButton(
                      onPressed: () => showUserAccountMenu(context, ref),
                      child: const Text('Open account')),
                ),
              ],
            )
          : EmptyState.failed(
              what: 'Your trips',
              onRetry: () => ref.invalidate(userTripsProvider));
    }
    if (trips.isEmpty) {
      return EmptyState(
        icon: Icons.luggage_outlined,
        title: 'No trips yet',
        text: 'Create your first trip, or join one with a link or code.',
        actions: [
          FilledButton.icon(
            key: const ValueKey('empty_new_trip'),
            onPressed: () => openTripEditor(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('New trip'),
          ),
          TextButton(
            key: const ValueKey('empty_join_trip'),
            onPressed: () => JoinTripSheet.show(context),
            child: const Text('Join a trip'),
          ),
        ],
      );
    }

    final userId = ref.watch(currentUserIdProvider);
    final groups = tripsByTime(
        [...trips.where((t) => !t.isCoordinatedBy(userId))],
        ref.watch(currentTimeProvider));
    final coordinated = {
      for (final trip in trips)
        if (trip.isCoordinatedBy(userId)) trip.groupId!,
    };
    void open(Trip trip) {
      ref.read(activeTripIdProvider.notifier).selectTrip(trip.id);
      onTripSelected?.call();
    }

    final now = [
      for (final trip in groups.current)
        _TripCard(trip: trip, large: true, onOpen: () => open(trip)),
    ];
    final rest = [
      for (final (title, list) in [
        ('Upcoming', groups.upcoming),
        ('Past', groups.past),
      ])
        if (list.isNotEmpty) ...[
          GroupTitle(title),
          for (final trip in list)
            _TripCard(trip: trip, onOpen: () => open(trip)),
        ],
      if (coordinated.isNotEmpty) ...[
        const GroupTitle('Trips you coordinate'),
        for (final groupId in coordinated)
          _CoordinatedGroup(groupId: groupId, onOpen: open),
      ],
    ];
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < 860 || now.isEmpty || rest.isEmpty) {
        return PageList(clearOfButton: true, children: [...now, ...rest]);
      }
      // The current trip stays in view beside the others
      return Row(children: [
        Expanded(child: PageList(maxWidth: 560, children: now)),
        Expanded(child: PageList(maxWidth: 560, children: rest)),
      ]);
    });
  }
}

/// The trips the user plans for others in one group, by traveler
class _CoordinatedGroup extends ConsumerStatefulWidget {
  final String groupId;
  final ValueChanged<Trip> onOpen;
  const _CoordinatedGroup({required this.groupId, required this.onOpen});

  @override
  ConsumerState<_CoordinatedGroup> createState() => _CoordinatedGroupState();
}

class _CoordinatedGroupState extends ConsumerState<_CoordinatedGroup> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(currentUserIdProvider);
    final all = [
      for (final t in ref.watch(userTripsProvider).value ?? const <Trip>[])
        if (t.groupId == widget.groupId && t.isCoordinatedBy(userId)) t,
    ];
    final group = ref
        .watch(userGroupTripsProvider)
        .value
        ?.where((g) => g.id == widget.groupId)
        .firstOrNull;
    final trips = group == null ? all : coordinatedTrips(group, all, userId);
    final now = ref.watch(currentTimeProvider);
    final active = ref.watch(activeTripProvider)?.id;
    return RowBlock(children: [
      RowEntry(
        key: ValueKey('coordinated_group_${widget.groupId}'),
        icon: Icons.groups_rounded,
        title: group?.title ?? 'Group trip',
        subtitle: [
          trips.length == 1 ? '1 trip' : '${trips.length} trips',
          if (group != null)
            DateFormatters.tripDates(group.startDate, group.endDate, now: now),
        ].join(' · '),
        end: IconButton(
          tooltip: _open ? 'Hide the trips' : 'Show the trips',
          icon: Icon(
              _open ? Icons.expand_less_rounded : Icons.expand_more_rounded),
          onPressed: () => setState(() => _open = !_open),
        ),
        onTap: () => GroupTripDetailScreen.open(context, widget.groupId),
      ),
      if (_open)
        for (final trip in trips)
          RowEntry(
            key: ValueKey('trip_card_${trip.id}'),
            leading: PersonMark(trip.travelerNames,
                color: parsePartyColor(trip.groupPartyColor)),
            title: trip.travelerNames,
            subtitle: trip.id == active ? 'Open now' : null,
            onTap: () => widget.onOpen(trip),
          ),
    ]);
  }
}

class _TripCard extends ConsumerWidget {
  final Trip trip;

  /// With its picture across the top, for a trip going on now
  final bool large;
  final VoidCallback onOpen;

  const _TripCard(
      {required this.trip, this.large = false, required this.onOpen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.tide;
    final now = ref.watch(currentTimeProvider);
    final role =
        trip.getRole(ref.watch(currentUserIdProvider)) ?? MemberRole.viewer;
    final open = ref.watch(activeTripProvider)?.id == trip.id;
    final inGroup = ref.watch(tripShowsGroupProvider(trip.groupId));
    final offline = ref.watch(tripOfflineStatusProvider(trip.id)).value;

    final start = DateTime.utc(
        trip.startDate.year, trip.startDate.month, trip.startDate.day);
    final days = DateTime.utc(
                trip.endDate.year, trip.endDate.month, trip.endDate.day)
            .difference(start)
            .inDays +
        1;
    final today =
        DateTime.utc(now.year, now.month, now.day).difference(start).inDays +
            1;
    final facts = [
      if (trip.destination.isNotEmpty && trip.destination != trip.title)
        trip.destination,
      DateFormatters.tripDates(trip.startDate, trip.endDate, now: now),
      large
          ? 'Day $today of $days'
          : days == 1
              ? '1 day'
              : '$days days',
    ].join(' · ');
    final documents = trip.attachments.length;
    final links = trip.links.length;

    final badges = Wrap(spacing: 6, runSpacing: 6, children: [
      if (open)
        const StatusBadge('Open now',
            icon: Icons.check_rounded, tone: BadgeTone.ok),
      StatusBadge(role.displayName, tone: BadgeTone.brand),
      if (inGroup)
        InkWell(
          key: ValueKey('trip_group_badge_${trip.id}'),
          onTap: () => GroupTripDetailScreen.open(context, trip.groupId!),
          child: StatusBadge(trip.groupPartyName ?? 'Group',
              icon: Icons.groups_rounded, tone: BadgeTone.brand),
        ),
      if (offline?.isDownloaded ?? false)
        offline!.hasMissingAttachments
            ? const StatusBadge('Partly offline',
                icon: Icons.cloud_queue_rounded, tone: BadgeTone.warn)
            : const StatusBadge('Offline ready',
                icon: Icons.cloud_done_outlined, tone: BadgeTone.ok),
      if (trip.notes?.trim().isNotEmpty ?? false)
        const StatusBadge('Notes', icon: Icons.notes_rounded),
      if (documents > 0)
        StatusBadge('$documents ${documents == 1 ? 'document' : 'documents'}',
            icon: Icons.attach_file_rounded),
      if (links > 0)
        StatusBadge('$links ${links == 1 ? 'link' : 'links'}',
            icon: Icons.link_rounded),
    ]);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(trip.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: large ? TideText.title : TideText.subhead),
        const SizedBox(height: 2),
        Text(facts, style: TideText.detail.copyWith(color: c.inkMuted)),
      ],
    );
    final invite = TideChip(trip.isCoordinated ? 'People' : 'Invite',
        key: ValueKey('trip_invite_${trip.id}'),
        icon: trip.isCoordinated
            ? Icons.people_outline_rounded
            : Icons.ios_share_rounded,
        onTap: () => InvitePeopleSheet.show(context, trip));
    final menu = ActionsButton(
      key: ValueKey('trip_card_actions_${trip.id}'),
      tooltip: 'More for ${trip.title}',
      title: trip.title,
      actions: [
        MenuAction(
            role.canEdit ? Icons.edit_outlined : Icons.description_outlined,
            'Trip details & notes',
            () => openTripEditor(context, trip: trip)),
        if (inGroup)
          MenuAction(Icons.groups_outlined, 'Group settings',
              () => GroupTripDetailScreen.open(context, trip.groupId!)),
        MenuAction(Icons.cloud_download_outlined, 'Save for offline',
            () => OfflineSyncDialog.show(context, trip: trip)),
        MenuAction(Icons.file_download_outlined, 'Export',
            () => exportTrip(context, ref, trip)),
        if (role.isOwner)
          MenuAction(Icons.delete_outline_rounded, 'Delete trip',
              () => _delete(context, ref),
              destructive: true),
      ],
    );

    return Semantics(
      selected: open,
      child: SurfaceBlock(
        key: ValueKey('trip_card_${trip.id}'),
        padding: EdgeInsets.zero,
        onTap: onOpen,
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: 150, child: TripPicture.of(trip)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 4, 0),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [Expanded(child: heading), menu]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          badges,
                          const SizedBox(height: TideSpace.s2),
                          invite,
                        ]),
                  ),
                ],
              )
            : Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 4, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(TideRadius.small),
                      child: SizedBox(
                          width: 76,
                          height: 76,
                          child: TripPicture.of(trip, small: true)),
                    ),
                    const SizedBox(width: TideSpace.s3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          heading,
                          const SizedBox(height: 6),
                          badges,
                          invite,
                        ],
                      ),
                    ),
                    menu,
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    if (!await confirmDelete(context, trip.title,
            action: 'Delete trip',
            text: 'Its flights, stays, activities, notes and documents are '
                'deleted for everyone on the trip. This can\'t be undone.') ||
        !context.mounted) {
      return;
    }
    final repo = ref.read(tripRepositoryProvider);
    final userId = ref.read(currentUserIdProvider);
    final wasOpen = ref.read(effectiveActiveTripIdProvider) == trip.id;
    final active = ref.read(activeTripIdProvider.notifier);
    final documents = ref.read(travelDocumentServerProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await repo.deleteTrip(trip.id);
      unawaited(documents.tidy(trip.id));
      if (wasOpen) {
        final left = await repo.getTripsForUser(userId);
        active.selectTrip(left.firstOrNull?.id);
      }
      messenger.showSnackBar(
          SnackBar(content: Text('${trip.title} was deleted')));
    } catch (e) {
      debugPrint('Could not delete a trip: $e');
      messenger.showSnackBar(const SnackBar(
          content: Text('The trip could not be deleted. Check your '
              'connection and try again.')));
    }
  }
}
