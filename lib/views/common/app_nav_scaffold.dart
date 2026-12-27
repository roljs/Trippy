import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/assistant_flow_providers.dart';
import '../../state/dissolved_group_cleanup.dart';
import '../../state/group_trip_providers.dart';
import '../../state/onboarding_providers.dart';
import '../../state/photo_hub_providers.dart';
import '../../state/trip_invite_publisher.dart';
import '../../state/travel_documents.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../../state/waiting_invite.dart';
import '../dashboard/group_trip_detail_screen.dart';
import '../dashboard/trip_transfer.dart';
import '../dashboard/trip_dashboard_screen.dart';
import '../dashboard/trip_editor.dart';
import '../day_planner/day_planner_view.dart';
import '../documents/docs_view.dart';
import '../logistics/logistics_view.dart';
import '../onboarding/assistant_coach.dart';
import '../onboarding/assistant_flow.dart';
import '../onboarding/start_screen.dart';
import '../photos/share_to_trip_sheet.dart';
import '../plans/plans_view.dart';
import '../ui/ui.dart';
import 'open_editors.dart';

/// Holds the main destinations, and moves between them.
class AppNavScaffold extends ConsumerStatefulWidget {
  const AppNavScaffold({super.key});

  @override
  ConsumerState<AppNavScaffold> createState() => _AppNavScaffoldState();
}

class _AppNavScaffoldState extends ConsumerState<AppNavScaffold> {
  late final AppLifecycleListener _lifecycle;

  /// Keeps the destinations as they are when the window gets wide or narrow
  final _content = GlobalKey();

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
      _openFirst();
    });
  }

  /// An invite comes first, then what the address asks for, then the welcome.
  Future<void> _openFirst() async {
    if (ref.read(pendingGroupInviteCodeProvider) != null) {
      await _openInvite();
    } else if (ref.read(pendingAssistantFlowProvider)) {
      _openAssistantFlow();
    } else {
      await _welcome(onlyWithoutTrips: true);
    }
  }

  void _openAssistantFlow() {
    if (!ref.read(pendingAssistantFlowProvider)) return;
    ref.read(pendingAssistantFlowProvider.notifier).clear();
    AssistantFlow.open(context);
  }

  /// Shown once. Those who have trips already know Trippy from another device
  /// or are on their way to a trip, so they are not interrupted.
  Future<void> _welcome({bool onlyWithoutTrips = false}) async {
    final seen =
        await ref.read(welcomeTourCompletedProvider.notifier).isCompleted();
    if (seen || !mounted) return;
    if (onlyWithoutTrips) {
      try {
        final trips = await ref.read(userTripsProvider.future);
        if (trips.isNotEmpty || !mounted) return;
      } catch (_) {
        return;
      }
    }
    await StartScreen.open(context);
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
        showMessage(context, 'You are already in "${joined.title}".');
      } else {
        await JoinTripSheet.show(context, code: code, goesOn: true);
      }
      if (!mounted) return;
      ref.read(pendingGroupInviteCodeProvider.notifier).clear();
      await _welcome();
    } finally {
      _invitePending = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tripInvitePublisherProvider, (_, _) {});
    ref.listen(savedDocumentsCheckProvider, (_, _) {});
    // Keeps looking up a code typed without a connection
    ref.listen(waitingInviteProvider, (_, _) {});
    ref.listen(dissolvedGroupCleanupProvider, (previous, next) {
      for (final message in next.skip(previous?.length ?? 0)) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    });
    ref.listen(incomingPhotosProvider, (_, photos) => _openShared(photos));
    ref.listen(pendingGroupInviteCodeProvider, (_, _) => _openInvite());
    ref.listen(pendingAssistantFlowProvider, (_, _) => _openAssistantFlow());

    final place = ref.watch(navigationProvider);
    final wide = isWideWindow(context);
    final coached = ref.watch(assistantCoachShownProvider);
    // All tabs stay mounted, so hero tags would clash on navigation.
    final content = HeroMode(
      key: _content,
      enabled: false,
      child: Stack(alignment: Alignment.bottomCenter, children: [
        IndexedStack(
          sizing: StackFit.expand,
          index: place.index,
          children: [
            DayPlannerView(
              onActivityTap: (activity) =>
                  openActivityEditor(context, activity: activity),
              onStayTap: (stay) => openStayEditor(context, stay: stay),
              onFlightTap: (flight) =>
                  openFlightEditor(context, flight: flight),
            ),
            const LogisticsView(),
            const PlansView(),
            TripDashboardScreen(
              onTripSelected: () =>
                  ref.read(navigationProvider.notifier).openDay(),
            ),
          ],
        ),
        if (coached) const AssistantCoach(),
      ]),
    );

    return PopScope(
      canPop: place == Destination.day,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) ref.read(navigationProvider.notifier).openDay();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          body: wide
              ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const _SideRail(),
                  Expanded(
                    // Clear of the system's buttons, as on tablets
                    child: SafeArea(
                      top: false,
                      left: false,
                      right: false,
                      child: MediaQuery.removePadding(
                          context: context, removeLeft: true, child: content),
                    ),
                  ),
                ])
              : content,
          bottomNavigationBar: wide ? null : const _BottomBar(),
          floatingActionButton:
              wide || coached ? null : const AddButton(),
        ),
      ),
    );
  }
}

extension on Destination {
  (IconData, IconData, String) get look => switch (this) {
        Destination.day => (
            Icons.view_day_outlined,
            Icons.view_day_rounded,
            'Day'
          ),
        Destination.itinerary => (
            Icons.view_week_outlined,
            Icons.view_week_rounded,
            'Itinerary'
          ),
        Destination.plans => (
            Icons.confirmation_number_outlined,
            Icons.confirmation_number_rounded,
            'Plans'
          ),
        Destination.trips => (
            Icons.luggage_outlined,
            Icons.luggage_rounded,
            'Trips'
          ),
      };
}

class _BottomBar extends ConsumerWidget {
  const _BottomBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.tide;
    return Material(
      key: const ValueKey('bottom_bar'),
      color: c.surfaceRaised,
      child: DecoratedBox(
        decoration:
            BoxDecoration(border: Border(top: BorderSide(color: c.line))),
        child: SafeArea(
          top: false,
          child: Row(children: [
            for (final place in Destination.values)
              Expanded(child: _PlaceButton(place)),
          ]),
        ),
      ),
    );
  }
}

class _SideRail extends ConsumerWidget {
  const _SideRail();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Material(
        key: const ValueKey('side_rail'),
        color: context.tide.header,
        child: SafeArea(
          right: false,
          child: SizedBox(
            width: 92,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(children: [
                const SizedBox(height: 56, child: AddButton()),
                const SizedBox(height: TideSpace.s6),
                for (final place in Destination.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _PlaceButton(place, onHeader: true),
                  ),
              ]),
            ),
          ),
        ),
      );
}

class _PlaceButton extends ConsumerWidget {
  final Destination place;
  final bool onHeader;
  const _PlaceButton(this.place, {this.onHeader = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.tide;
    final on = ref.watch(navigationProvider) == place;
    final (icon, chosenIcon, label) = place.look;
    final (pill, onPill, text) = onHeader
        ? (
            c.headerSelected,
            c.onHeaderSelected,
            on ? c.onHeader : c.onHeaderMuted
          )
        : (c.primaryTint, c.onPrimaryTint, on ? c.ink : c.inkMuted);
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        key: ValueKey('nav_${place.name}'),
        onTap: () => ref.read(navigationProvider.notifier).open(place),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: calmMotion(context),
                width: 58,
                height: 32,
                decoration: ShapeDecoration(
                    shape: const StadiumBorder(),
                    color: on ? pill : pill.withValues(alpha: 0)),
                child: Icon(on ? chosenIcon : icon,
                    size: 24, color: on ? onPill : text),
              ),
              const SizedBox(height: 2),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TideText.caption.copyWith(
                      color: text,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Adds to the trip, or a trip on [Destination.trips]. Not there for those who
/// cannot.
class AddButton extends ConsumerWidget {
  const AddButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final place = ref.watch(navigationProvider);
    if (place == Destination.trips) {
      final groups = ref.watch(tripsSectionProvider) == TripsSection.groups;
      return _button(
        context,
        key: ValueKey(groups ? 'create_group_fab' : 'create_trip_fab'),
        tooltip: groups ? 'New group trip' : 'New trip',
        onPressed: () => groups
            ? GroupTripDetailScreen.createAndOpen(context)
            : openTripEditor(context),
      );
    }
    if (place == Destination.plans &&
        ref.watch(plansSectionProvider) == PlansSection.docs) {
      return ref.watch(participantLensProvider).isPeek
          ? const SizedBox.shrink()
          : const AddDocumentButton();
    }
    if (ref.watch(activeTripProvider) == null ||
        !ref.watch(canEditActiveTripProvider) ||
        ref.watch(participantLensProvider).isPeek) {
      return const SizedBox.shrink();
    }
    return Builder(
      builder: (context) => _button(
        context,
        key: const ValueKey('add_to_trip'),
        tooltip: 'Add Booking or Activity',
        onPressed: () => showAddMenu(context, ref),
      ),
    );
  }

  Widget _button(BuildContext context,
          {required Key key,
          required String tooltip,
          required VoidCallback onPressed}) =>
      FloatingActionButton(
        key: key,
        heroTag: null,
        tooltip: tooltip,
        onPressed: onPressed,
        child: const Icon(Icons.add_rounded, size: 28),
      );
}

/// What can be added, starting with what fits the screen
Future<void> showAddMenu(BuildContext context, WidgetRef ref) {
  final place = ref.read(navigationProvider);
  final day =
      place == Destination.day ? ref.read(openDayProvider) : null;
  final activity = MenuAction(Icons.explore_outlined, 'Activity',
      () => openActivityEditor(context, date: day),
      key: const ValueKey('add_activity'));
  final flight = MenuAction(
      Icons.flight_rounded, 'Flight', () => openFlightEditor(context),
      key: const ValueKey('add_flight'));
  final stay = MenuAction(Icons.bed_outlined, 'Stay',
      () => openStayEditor(context, checkIn: day),
      key: const ValueKey('add_stay'));
  return showActions(
    context,
    title: day == null
        ? 'Add to ${ref.read(activeTripProvider)?.title ?? 'your trip'}'
        : 'Add to ${DateFormatters.dayHeader.format(day)}',
    switch ((place, ref.read(plansSectionProvider))) {
      (Destination.plans, PlansSection.flights) => [flight, activity, stay],
      (Destination.plans, PlansSection.stays) => [stay, activity, flight],
      _ => [activity, flight, stay],
    },
  );
}
