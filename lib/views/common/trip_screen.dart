import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/display_providers.dart';
import '../../state/group_trip_providers.dart';
import '../../state/photo_hub_providers.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../coordination/new_coordinator_note.dart';
import '../dashboard/group_trip_detail_screen.dart';
import '../dashboard/invite_people_sheet.dart';
import '../dashboard/trip_editor.dart';
import '../dashboard/trip_transfer.dart';
import '../photos/photo_hub_screen.dart';
import '../ui/ui.dart';
import '../wallet/travel_wallet_screen.dart';
import 'offline_sync_dialog.dart';
import 'participant_lens_bar.dart';
import 'trip_switcher.dart';
import 'user_account_button.dart';

/// Day, Itinerary and Plans: the trip in a header with a picture that folds
/// while scrolling, and the content below it.
class TripScreen extends ConsumerStatefulWidget {
  /// Shown large on the open header, such as "Monday in Lisbon"
  final String headline;

  /// Below the headline, only on the open header
  final Widget? underHeadline;

  /// The control of the screen, such as the days
  final Widget? control;
  final double controlWidth;

  /// Fixed between the header and the content
  final Widget? bar;
  final Widget body;

  /// With the picture in view. It can be pulled down either way.
  final bool startsOpen;

  const TripScreen(
      {super.key,
      required this.headline,
      this.underHeadline,
      this.control,
      this.controlWidth = 400,
      this.bar,
      this.startsOpen = true,
      required this.body});

  @override
  ConsumerState<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends ConsumerState<TripScreen>
    with SingleTickerProviderStateMixin {
  static const _pictureHeight = 128.0;

  /// 0 is open, 1 is folded, which looks as if there was no picture.
  late final AnimationController _fold;
  bool _dragging = false;
  bool _towardsTop = false;

  @override
  void initState() {
    super.initState();
    _fold = AnimationController(
        vsync: this, value:
            widget.startsOpen && ref.read(tripPictureShownProvider) ? 0 : 1);
  }

  @override
  void dispose() {
    _fold.dispose();
    super.dispose();
  }

  bool get _hasPicture => !isWideWindow(context);
  bool get _shown => _hasPicture && ref.read(tripPictureShownProvider);

  double get _underHeight => widget.underHeadline == null ? 0 : 86;

  /// How much lower the header gets
  double get _range =>
      _pictureHeight +
      MediaQuery.textScalerOf(context).scale(46 + _underHeight);

  void _settle(double to) {
    if (_fold.value == to) return;
    _fold.animateTo(to,
        duration: calmMotion(context), curve: TideMotion.ease);
  }

  void _choosePicture(bool shown) {
    ref.read(tripPictureShownProvider.notifier).choose(shown);
    _settle(shown ? 0 : 1);
  }

  /// Takes what the header needs of a finger's movement; the rest scrolls.
  double _takeDrag(ScrollMetrics position, double offset) {
    if (!_shown || position.axis != Axis.vertical) return offset;
    final free = offset < 0
        ? (1 - _fold.value) * _range
        : position.pixels <= position.minScrollExtent
            ? _fold.value * _range
            : 0.0;
    final taken = offset.sign * min(offset.abs(), free);
    if (taken != 0) _fold.value -= taken / _range;
    return offset - taken;
  }

  bool _onScroll(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical || !_shown) return false;
    if (notification is ScrollStartNotification) {
      _dragging = notification.dragDetails != null;
    } else if (notification is ScrollUpdateNotification) {
      _towardsTop = (notification.scrollDelta ?? 0) < 0;
      // A mouse wheel, a fling, or the app going to the current time. Content
      // that would fit without the picture must not make it come and go.
      if (notification.dragDetails == null &&
          !_towardsTop &&
          metrics.pixels > metrics.minScrollExtent + 4 &&
          metrics.maxScrollExtent > _range) {
        _settle(1);
      }
    } else if (notification is ScrollEndNotification) {
      final atTop = metrics.pixels <= metrics.minScrollExtent;
      if (atTop && _towardsTop) {
        _settle(0);
      } else if (_dragging || !_fold.isAnimating) {
        _settle(_fold.value > .5 ? 1 : 0);
      }
      _dragging = false;
      _towardsTop = false;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tripPictureShownProvider, (_, shown) => _settle(shown ? 0 : 1));
    final scrolling = ScrollConfiguration.of(context);
    return Column(
      children: [
        _header(context),
        const ParticipantLensBar(),
        const NewCoordinatorNote(),
        ?widget.bar,
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: _hasPicture
                ? ScrollConfiguration(
                    behavior: scrolling.copyWith(
                        physics: _FoldingPhysics(_takeDrag,
                            parent: scrolling.getScrollPhysics(context))),
                    child: widget.body,
                  )
                : widget.body,
          ),
        ),
      ],
    );
  }

  Widget _header(BuildContext context) {
    final c = context.tide;
    final trip = ref.watch(activeTripProvider);
    final width = MediaQuery.sizeOf(context).width;
    final top = MediaQuery.paddingOf(context).top;
    final header = Theme.of(context).copyWith(
      iconTheme: IconThemeData(color: c.onHeader),
      iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(foregroundColor: c.onHeader)),
      badgeTheme: BadgeThemeData(
          backgroundColor: c.headerSelected, textColor: c.onHeaderSelected),
    );

    if (width >= 1000) {
      return Theme(
        data: header,
        child: Material(
          color: c.header,
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 12 + top, 12, 12),
            child: Row(children: [
              const Expanded(child: _TripName()),
              const SizedBox(width: 24),
              if (widget.control != null) ...[
                SizedBox(width: widget.controlWidth, child: widget.control),
                const SizedBox(width: 12),
              ],
              const _HeaderButtons(),
            ]),
          ),
        ),
      );
    }

    final folded = <Widget>[
      const Row(children: [Expanded(child: _TripName()), _HeaderButtons()]),
      if (widget.control != null) ...[
        const SizedBox(height: TideSpace.s2),
        widget.control!,
      ],
    ];
    if (!_hasPicture) {
      return Theme(
        data: header,
        child: Material(
          color: c.header,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 12 + top, 16, 12),
            child: Column(children: folded),
          ),
        ),
      );
    }

    return AnimatedBuilder(
      animation: _fold,
      builder: (context, plain) {
        final open = 1 - _fold.value;
        final dark = Theme.of(context).brightness == Brightness.dark;
        final photo = trip?.coverImageUrl?.isNotEmpty ?? false;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: open > .5 && !dark && !photo
              ? SystemUiOverlayStyle.dark
              : SystemUiOverlayStyle.light,
          child: Theme(
            data: header,
            child: Material(
              color: c.header,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onVerticalDragUpdate: (d) =>
                    _fold.value -= d.primaryDelta! / _range,
                onVerticalDragEnd: (_) => _choosePicture(_fold.value < .5),
                child: Stack(children: [
                  // Behind the buttons, so that they do not wait for a second
                  // tap
                  Positioned.fill(
                    child: GestureDetector(
                      key: const ValueKey('trip_header_space'),
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      onDoubleTap: () => _choosePicture(_fold.value > .5),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: top + _pictureHeight * open,
                        child: open == 0
                            ? null
                            : IgnorePointer(
                                child: Opacity(
                                  opacity: min(1, open * 3),
                                  child: ClipRect(
                                    child: OverflowBox(
                                      alignment: Alignment.bottomCenter,
                                      maxHeight: top + _pictureHeight,
                                      minHeight: top + _pictureHeight,
                                      child: trip == null
                                          ? TripPicture(
                                              scene: TripScene.road,
                                              ground: c.header)
                                          : TripPicture.of(trip,
                                              ground: c.header),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (open > 0) _headline(context, open),
                            plain!,
                          ],
                        ),
                      ),
                    ],
                  ),
                ]),
              ),
            ),
          ),
        );
      },
      child: Column(children: folded),
    );
  }

  Widget _headline(BuildContext context, double open) {
    final scaler = MediaQuery.textScalerOf(context);
    final seen = max(0.0, 1 - (1 - open) * 1.6);
    Widget part(double height, Widget child) => SizedBox(
          height: scaler.scale(height) * open,
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minHeight: scaler.scale(height),
              maxHeight: scaler.scale(height),
              child: child,
            ),
          ),
        );
    return Opacity(
      opacity: seen,
      child: Column(children: [
        IgnorePointer(
          child: part(
            46,
            Align(
              alignment: Alignment.topLeft,
              child: Text(widget.headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TideText.display
                      .copyWith(color: context.tide.onHeader)),
            ),
          ),
        ),
        if (widget.underHeadline case final under?) part(_underHeight, under),
      ]),
    );
  }
}

class _FoldingPhysics extends ScrollPhysics {
  final double Function(ScrollMetrics position, double offset) take;

  const _FoldingPhysics(this.take, {super.parent});

  @override
  _FoldingPhysics applyTo(ScrollPhysics? ancestor) =>
      _FoldingPhysics(take, parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    final rest = take(position, offset);
    return rest == 0 ? 0 : super.applyPhysicsToUserOffset(position, rest);
  }
}

/// The name of the trip, which switches trips
class _TripName extends ConsumerWidget {
  const _TripName();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.tide;
    final trip = ref.watch(activeTripProvider);
    final role = ref.watch(activeTripRoleProvider);
    final userId = ref.watch(currentUserIdProvider);
    if (trip == null) {
      return Text('Trippy',
          style: TideText.heading.copyWith(color: c.onHeader));
    }
    return Semantics(
      button: true,
      label: 'Switch trips',
      child: InkWell(
        key: const ValueKey('trip_switcher'),
        borderRadius: BorderRadius.circular(TideRadius.small),
        onTap: () => showTripSwitcher(context, ref),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: TideSpace.touch),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                  child: Text(trip.titleFor(userId),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TideText.heading.copyWith(color: c.onHeader)),
                ),
                const SizedBox(width: 4),
                Icon(Icons.expand_more_rounded, size: 18, color: c.onHeader),
              ]),
              Text(
                [
                  if (trip.isCoordinatedBy(userId))
                    'You coordinate'
                  else if (!role.isOwner)
                    role.displayName,
                  DateFormatters.tripDates(trip.startDate, trip.endDate,
                      now: ref.watch(currentTimeProvider)),
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TideText.detail.copyWith(color: c.onHeaderMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderButtons extends ConsumerWidget {
  const _HeaderButtons();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(activeTripProvider);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (trip != null) ...[
        if (ref.watch(activeTripStageProvider) == TripStage.postTrip)
          const _PhotosButton(),
        IconButton(
          key: const ValueKey('travel_wallet_button'),
          icon: const Icon(Icons.wallet_outlined),
          tooltip: 'Travel Wallet',
          onPressed: () => TravelWalletScreen.open(context, ref),
        ),
        TripMenuButton(trip: trip),
      ],
      const UserAccountButton(),
    ]);
  }
}

class _PhotosButton extends ConsumerWidget {
  const _PhotosButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) => CountedIconButton(
        key: const ValueKey('photo_hub_button'),
        icon: Icons.photo_library_outlined,
        tooltip: 'Photo Hub',
        count: ref.watch(activeTripPhotoAlbumsProvider).length,
        onPressed: () => PhotoHubScreen.open(context),
      );
}

/// Everything about the open trip
class TripMenuButton extends ConsumerWidget {
  final Trip trip;
  const TripMenuButton({super.key, required this.trip});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pictureShown = ref.watch(tripPictureShownProvider);
    final postTrip =
        ref.watch(activeTripStageProvider) == TripStage.postTrip;
    return ActionsButton(
      key: const ValueKey('trip_header_more_menu'),
      tooltip: 'More Options',
      dropsDown: true,
      actions: [
        MenuAction(Icons.description_outlined, 'Trip details & notes',
            () => openTripEditor(context, trip: trip)),
        MenuAction(
            Icons.ios_share_rounded,
            trip.isCoordinated ? 'On this trip' : 'Invite people',
            () => InvitePeopleSheet.show(context, trip)),
        if (ref.watch(tripShowsGroupProvider(trip.groupId)))
          MenuAction(Icons.groups_outlined, 'Group settings',
              () => GroupTripDetailScreen.open(context, trip.groupId!)),
        if (!postTrip)
          MenuAction(Icons.photo_library_outlined, 'Photos',
              () => PhotoHubScreen.open(context),
              key: const ValueKey('photo_hub_menu_item')),
        MenuAction(Icons.cloud_download_outlined, 'Save for offline',
            () => OfflineSyncDialog.show(context, trip: trip)),
        MenuAction(Icons.file_download_outlined, 'Export',
            () => exportTrip(context, ref, trip)),
        if (!isWideWindow(context))
          MenuAction(
              Icons.image_outlined,
              pictureShown ? 'Hide picture' : 'Show picture',
              () => ref
                  .read(tripPictureShownProvider.notifier)
                  .choose(!pictureShown)),
      ],
    );
  }
}
