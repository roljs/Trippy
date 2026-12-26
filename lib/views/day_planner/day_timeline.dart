import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../common/documents_badge.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/assistant_flow_providers.dart';
import '../../state/group_trip_providers.dart';
import '../../state/plan_actions.dart';
import '../../state/trip_providers.dart';
import '../common/activity_directions_dialog.dart';
import '../common/modification_source_badge.dart';
import '../common/participant_lens_bar.dart';
import '../flights/flights_view.dart' show airportCode;
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'day_checks.dart';
import 'day_places.dart';

/// Height of an hour, which makes a minute as high as a pixel
const _hourHeight = 60.0;

/// The least height of a plan, so that short ones can be read
const _leastHeight = 30.0;

/// Moves and new ends snap to this many minutes.
const _step = 15;

/// Which minutes of [date] a flight takes
({int start, int end}) flightSpanOn(Flight flight, DateTime date) {
  final departs = flight.departureTime.hour * 60 + flight.departureTime.minute;
  final lands = flight.arrivalTime.hour * 60 + flight.arrivalTime.minute;
  final last = lastDayOf(flight);
  if (isSameDay(last, flight.departureTime)) {
    final end = lands > departs
        ? lands
        : min<int>(minutesOfDay, departs + max<int>(45, flight.duration.inMinutes));
    return (start: departs, end: end);
  }
  if (isSameDay(date, flight.departureTime)) {
    return (start: departs, end: minutesOfDay);
  }
  return (
    start: 0,
    end: isSameDay(date, last) ? max<int>(45, lands) : minutesOfDay,
  );
}

/// Side by side: where a plan is among those at the same time
typedef _Lane = ({int lane, int of});

Map<String, _Lane> _lanesOf(Map<String, ({double top, double bottom})> plans) {
  final sorted = plans.entries.toList()
    ..sort((a, b) {
      final first = a.value.top.compareTo(b.value.top);
      return first != 0 ? first : b.value.bottom.compareTo(a.value.bottom);
    });
  final result = <String, _Lane>{};
  var cluster = <String, int>{};
  var ends = <double>[];

  void close() {
    for (final MapEntry(:key, :value) in cluster.entries) {
      result[key] = (lane: value, of: ends.length);
    }
    cluster = {};
    ends = [];
  }

  for (final MapEntry(:key, :value) in sorted) {
    if (ends.isNotEmpty && value.top >= ends.reduce(max) - 1) close();
    var lane = ends.indexWhere((end) => value.top >= end - 1);
    if (lane < 0) {
      lane = ends.length;
      ends.add(value.bottom);
    } else {
      ends[lane] = value.bottom;
    }
    cluster[key] = lane;
  }
  close();
  return result;
}

/// The 24 hours of a day. A plan is moved by holding it or with its handle,
/// and made longer at its lower edge.
class DayTimeline extends ConsumerStatefulWidget {
  final DateTime date;
  final List<ScopedItem<Activity>> activities;
  final List<ScopedItem<Flight>> flights;
  final ScrollController controller;
  final bool canEdit;

  /// The minute it is, on today only
  final int? now;

  /// Shown above the hours and scrolls with them
  final Widget? top;

  /// Shown in the morning of a day without plans
  final Widget empty;
  final ValueChanged<Activity> onActivityTap;
  final ValueChanged<Flight> onFlightTap;
  final ValueChanged<TimeOfDay> onAdd;

  const DayTimeline(
      {super.key,
      required this.date,
      required this.activities,
      required this.flights,
      required this.controller,
      required this.canEdit,
      required this.now,
      this.top,
      required this.empty,
      required this.onActivityTap,
      required this.onFlightTap,
      required this.onAdd});

  /// Where to scroll to so that [minute] is near the top
  static double offsetOf(int minute) =>
      max(0, (minute - 30) * _hourHeight / 60);

  @override
  ConsumerState<DayTimeline> createState() => _DayTimelineState();
}

class _DayTimelineState extends ConsumerState<DayTimeline> {
  final _hours = GlobalKey();
  Offset _tap = Offset.zero;

  Activity? _moving;
  final _target = ValueNotifier<int?>(null);

  Activity? _resizing;
  int _newLength = 0;
  int _oldLength = 0;
  double _pulled = 0;

  @override
  void didUpdateWidget(DayTimeline old) {
    super.didUpdateWidget(old);
    if (!isSameDay(old.date, widget.date)) {
      _moving = _resizing = null;
      _target.value = null;
    }
  }

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  int? _minuteAt(Offset global) {
    final box = _hours.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return null;
    final minutes = box.globalToLocal(global).dy / _hourHeight * 60;
    return ((minutes / _step).round() * _step).clamp(0, minutesOfDay - _step);
  }

  void _stopMoving() {
    if (_moving == null) return;
    setState(() => _moving = null);
    _target.value = null;
  }

  Future<void> _move(Activity activity, Offset offset) async {
    final start = _minuteAt(offset);
    _stopMoving();
    final old = spanOf(activity);
    if (start == null || start == old.start) return;
    await _save(activity, start, _endAfterMove(activity, start));
  }

  int _endAfterMove(Activity activity, int start) {
    final old = spanOf(activity);
    final end = start + old.end - old.start;
    return old.end > minutesOfDay ? end : min(minutesOfDay - 1, end);
  }

  Future<void> _save(Activity activity, int start, int end) {
    final hasEnd = activity.endTime != null || start == spanOf(activity).start;
    final changed = activity.copyWith(
      startTime: timeOfMinutes(start),
      endTime: hasEnd ? timeOfMinutes(end) : null,
    );
    return attempt(
      context,
      () => ref.read(planActionsProvider).save(changed),
      failed: 'The time could not be changed',
      done: '${activity.title}: ${activityTime(changed)}',
    );
  }

  void _startResize(Activity activity) {
    final span = spanOf(activity);
    _pulled = 0;
    setState(() {
      _resizing = activity;
      _oldLength = _newLength = span.end - span.start;
    });
  }

  void _resizeTo(double pulled) {
    final start = spanOf(_resizing!).start;
    final length = _oldLength + (pulled * 60 / _hourHeight).round();
    final snapped = ((length / _step).round() * _step)
        .clamp(_step, max<int>(_step, minutesOfDay - 1 - start));
    if (snapped != _newLength) setState(() => _newLength = snapped);
  }

  void _endResize({bool save = true}) {
    final activity = _resizing;
    if (activity == null) return;
    setState(() => _resizing = null);
    if (!save || _newLength == _oldLength) return;
    final start = spanOf(activity).start;
    _save(activity, start, min(minutesOfDay - 1, start + _newLength));
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        key: const ValueKey('day_planner_timeline_scroll_view'),
        controller: widget.controller,
        child: Column(children: [
          ?widget.top,
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: DragTarget<Activity>(
              key: const ValueKey('timeline_drag_target'),
              onWillAcceptWithDetails: (_) => widget.canEdit,
              onMove: (details) {
                _target.value = _minuteAt(details.offset);
                if (_moving?.id != details.data.id) {
                  setState(() => _moving = details.data);
                }
              },
              onLeave: (_) => _stopMoving(),
              onAcceptWithDetails: (details) =>
                  _move(details.data, details.offset),
              builder: (context, _, _) => Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 88),
                child: SizedBox(
                  key: _hours,
                  height: 24 * _hourHeight,
                  child: LayoutBuilder(builder: _hoursOfDay),
                ),
              ),
            ),
          ),
        ]),
      );

  Widget _hoursOfDay(BuildContext context, BoxConstraints box) {
    final c = context.tide;
    final left = 12 + MediaQuery.textScalerOf(context).scale(50);
    final width = max(0.0, box.maxWidth - left - 12);

    final places = <String, ({double top, double bottom})>{};
    void place(String id, int start, int end) {
      final top = start * _hourHeight / 60;
      final height = max(_leastHeight, (end - start) * _hourHeight / 60);
      places[id] = (top: top, bottom: min(24 * _hourHeight, top + height));
    }

    for (final scoped in widget.activities) {
      final activity = scoped.item;
      final span = spanOf(activity);
      place(
          activity.id,
          span.start,
          _resizing?.id == activity.id
              ? span.start + _newLength
              : min(minutesOfDay, span.end));
    }
    for (final scoped in widget.flights) {
      final span = flightSpanOn(scoped.item, widget.date);
      place(scoped.item.id, span.start, span.end);
    }
    final lanes = _lanesOf(places);

    Widget at(String id, Widget Function(double width, double height) child) {
      final (:lane, :of) = lanes[id]!;
      final (:top, :bottom) = places[id]!;
      final each = (width - (of - 1) * 4) / of;
      return Positioned(
        key: ValueKey('timeline_plan_$id'),
        left: left + lane * (each + 4),
        width: each,
        top: top + 1,
        height: bottom - top - 2,
        child: child(each, bottom - top - 2),
      );
    }

    return Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(
        child: GestureDetector(
          key: const ValueKey('timeline_double_tap_detector'),
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onDoubleTapDown:
              widget.canEdit ? (details) => _tap = details.localPosition : null,
          onDoubleTap: widget.canEdit
              ? () => widget.onAdd(TimeOfDay(
                  hour: (_tap.dy / _hourHeight).floor().clamp(0, 23),
                  minute: 0))
              : null,
        ),
      ),
      for (var hour = 0; hour <= 24; hour++) ...[
        Positioned(
          left: left - 4,
          right: 0,
          top: hour * _hourHeight,
          height: 1,
          child: IgnorePointer(child: ColoredBox(color: c.line)),
        ),
        // The marker of the current time would cover part of a close label
        if (hour < 24 &&
            !(widget.now != null &&
                (widget.now! - hour * 60).abs() * _hourHeight / 60 < 18))
          Positioned(
            left: 12,
            width: left - 18,
            top: hour * _hourHeight - 10,
            height: 20,
            child: IgnorePointer(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(_hourLabel(hour),
                    maxLines: 1,
                    softWrap: false,
                    style: TideText.caption.copyWith(color: c.inkMuted)),
              ),
            ),
          ),
      ],
      if (widget.now case final now?) _nowLine(context, now, left),
      for (final scoped in widget.flights)
        at(scoped.item.id, (width, height) => _flight(scoped, width, height)),
      for (final scoped in widget.activities)
        at(scoped.item.id,
            (width, height) => _activity(scoped, width, height)),
      if (widget.activities.isEmpty && widget.flights.isEmpty)
        Positioned(
          left: left + 8,
          right: 20,
          top: 8 * _hourHeight + 16,
          child: widget.empty,
        ),
      if (_moving case final moving?) _ghost(context, moving, left),
    ]);
  }

  static String _hourLabel(int hour) => switch (hour) {
        0 => '12 AM',
        12 => 'Noon',
        < 12 => '$hour AM',
        _ => '${hour - 12} PM',
      };

  Widget _nowLine(BuildContext context, int now, double left) {
    final c = context.tide;
    final time = DateFormatters.formatTimeString(timeOfMinutes(now));
    return Positioned(
      key: const ValueKey('timeline_now'),
      left: 0,
      right: 0,
      top: now * _hourHeight / 60 - 10,
      height: 20,
      child: IgnorePointer(
        child: Semantics(
          label: 'It is $time',
          excludeSemantics: true,
          child: Row(children: [
            SizedBox(
              width: left - 4,
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: ShapeDecoration(
                      color: c.now, shape: const StadiumBorder()),
                  child: Text(time.split(' ').first,
                      style: TideText.caption.copyWith(
                          color: c.onNow, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
            Expanded(child: Container(height: 2, color: c.now)),
          ]),
        ),
      ),
    );
  }

  /// Where a plan goes when it is released
  Widget _ghost(BuildContext context, Activity activity, double left) {
    final c = context.tide;
    final kind = PlanKind.of(activity.category);
    return ValueListenableBuilder(
      valueListenable: _target,
      builder: (context, start, _) {
        if (start == null) return const SizedBox.shrink();
        final end = min(minutesOfDay, _endAfterMove(activity, start));
        return Positioned(
          key: const ValueKey('timeline_ghost_card'),
          left: left,
          right: 12,
          top: start * _hourHeight / 60,
          height: max(_leastHeight, (end - start) * _hourHeight / 60),
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: kind.tint(c).withValues(alpha: .7),
                border: Border.all(color: c.primary, width: 2),
                borderRadius: BorderRadius.circular(TideRadius.small),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _activity(ScopedItem<Activity> scoped, double width, double height) {
    final activity = scoped.item;
    final resizing = _resizing?.id == activity.id;
    final span = spanOf(activity);
    final wide = isWideWindow(context);
    final hasPlace = (activity.location?.trim().isNotEmpty ?? false) ||
        activity.locations.isNotEmpty ||
        activity.category == ActivityCategory.transport;
    final meal = activity.mealType?.trim() ?? '';

    final card = _PlanOnTimeline(
      key: ValueKey('activity_card_${activity.id}'),
      kind: PlanKind.of(activity.category),
      title: activity.title,
      time: resizing
          ? '${DateFormatters.timeRange(activity.startTime, timeOfMinutes(span.start + _newLength))}'
              ' · ${durationText(Duration(minutes: _newLength))}'
          : [
              activityTime(activity),
              if (meal.isNotEmpty &&
                  !activity.title.toLowerCase().contains(meal.toLowerCase()))
                '${meal[0].toUpperCase()}${meal.substring(1)}',
            ].join(' · '),
      places: activity.locations.length > 1
          ? activity.locations
          : [?activity.location],
      owner: scoped,
      ownerKey: 'day_planner_party_badge_${activity.id}',
      width: width,
      height: height,
      selected: resizing ||
          (ref.watch(assistantChangesProvider)?.ids.contains(activity.id) ??
              false),
      onTap: () => widget.onActivityTap(activity),
      documents: activity.documentCount,
      actions: [
        if (activity.lastModifiedSource != null)
          ModificationSourceBadge(
              lastModifiedAt: activity.lastModifiedAt,
              lastModifiedSource: activity.lastModifiedSource,
              isCompact: true,
              showTime: false),
        if (hasPlace && height >= 46 && width >= 200)
          IconButton(
            key: ValueKey('day_planner_activity_directions_${activity.id}'),
            icon: const Icon(Icons.directions_outlined, size: 20),
            tooltip: 'Directions',
            onPressed: () => ActivityDirectionsDialog.openDirectionsForActivity(
              context: context,
              activity: activity,
              dayActivities: [for (final a in widget.activities) a.item],
              configuredHomeAddress: ref.read(userHomeLocationProvider),
            ),
          ),
        if (scoped.isEditable && widget.canEdit && wide)
          Draggable<Activity>(
            key: ValueKey('activity_drag_handle_${activity.id}'),
            data: activity,
            feedback: _dragged(activity, width, height),
            childWhenDragging: const SizedBox.shrink(),
            onDragEnd: (_) => _stopMoving(),
            child: const Tooltip(
              message: 'Drag to another time',
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: Icon(Icons.drag_indicator_rounded, size: 20),
              ),
            ),
          ),
      ],
    );
    if (!scoped.isEditable || !widget.canEdit) return card;

    final withEdge = Stack(children: [
      Positioned.fill(child: card),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: min(14, height / 2),
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeUpDown,
          child: GestureDetector(
            key: ValueKey('activity_resize_handle_${activity.id}'),
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            // On a phone a drag scrolls, so the edge has to be held first.
            onVerticalDragStart: wide ? (_) => _startResize(activity) : null,
            onVerticalDragUpdate: wide
                ? (details) => _resizeTo(_pulled += details.delta.dy)
                : null,
            onVerticalDragEnd: wide ? (_) => _endResize() : null,
            onVerticalDragCancel: wide ? () => _endResize(save: false) : null,
            onLongPressStart: (_) => _startResize(activity),
            onLongPressMoveUpdate: (details) =>
                _resizeTo(details.offsetFromOrigin.dy),
            onLongPressEnd: (_) => _endResize(),
            onLongPressCancel: () => _endResize(save: false),
            child: height < 44
                ? null
                : Align(
                    alignment: const Alignment(0, .4),
                    child: Container(
                      width: 28,
                      height: 3,
                      decoration: ShapeDecoration(
                        color: PlanKind.of(activity.category)
                            .on(context.tide)
                            .withValues(alpha: resizing ? 1 : .35),
                        shape: const StadiumBorder(),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    ]);
    return LongPressDraggable<Activity>(
      key: ValueKey('activity_draggable_${activity.id}'),
      data: activity,
      feedback: _dragged(activity, width, height),
      childWhenDragging: Opacity(opacity: .35, child: withEdge),
      onDragEnd: (_) => _stopMoving(),
      child: withEdge,
    );
  }

  /// The plan under the finger
  Widget _dragged(Activity activity, double width, double height) {
    final c = context.tide;
    final kind = PlanKind.of(activity.category);
    return Material(
      color: Colors.transparent,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: kind.tint(c),
              elevation: 8,
              borderRadius: BorderRadius.circular(TideRadius.small),
              child: SizedBox(
                height: height,
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(children: [
                    Icon(kind.icon, size: 20, color: kind.on(c)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(activity.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              TideText.bodyStrong.copyWith(color: kind.on(c))),
                    ),
                  ]),
                ),
              ),
            ),
            ValueListenableBuilder(
              valueListenable: _target,
              builder: (context, start, _) => start == null
                  ? const SizedBox.shrink()
                  : Container(
                      key: const ValueKey('drag_feedback_target_time'),
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: ShapeDecoration(
                          color: c.message, shape: const StadiumBorder()),
                      child: Text(
                        'Release to move to '
                        '${DateFormatters.formatTimeString(timeOfMinutes(start))}',
                        style: TideText.label.copyWith(color: c.onMessage),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _flight(ScopedItem<Flight> scoped, double width, double height) {
    final flight = scoped.item;
    final leaves = isSameDay(widget.date, flight.departureTime);
    final lands = isSameDay(widget.date, lastDayOf(flight));
    final from = DateFormatters.time12.format(flight.departureTime);
    final to = DateFormatters.time12.format(flight.arrivalTime);
    return _PlanOnTimeline(
      key: ValueKey('timeline_flight_${flight.id}'),
      kind: PlanKind.flight,
      title: '${flightName(flight)}, ${airportCode(flight.departureAirport)}'
          ' to ${airportCode(flight.arrivalAirport)}',
      time: leaves && lands
          ? '$from – $to · ${durationText(flight.duration)}'
          : leaves
              ? '$from – $to, ${DateFormatters.weekdayShort.format(lastDayOf(flight))}'
                  ' · ${durationText(flight.duration)}'
              : lands
                  ? 'Lands at $to'
                  : 'In the air all day',
      owner: scoped,
      ownerKey: 'day_planner_flight_party_${flight.id}',
      width: width,
      height: height,
      documents: flight.documentCount,
      onTap: () => widget.onFlightTap(flight),
    );
  }
}

/// A plan in its color, with as much of its details as fit
class _PlanOnTimeline extends StatelessWidget {
  final PlanKind kind;
  final String title;
  final String time;
  final List<String> places;
  final ScopedItem<Object> owner;
  final String ownerKey;
  final double width;
  final double height;
  final bool selected;
  final VoidCallback onTap;
  final int documents;
  final List<Widget> actions;

  const _PlanOnTimeline(
      {super.key,
      required this.kind,
      required this.title,
      required this.time,
      this.places = const [],
      required this.owner,
      required this.ownerKey,
      required this.width,
      required this.height,
      this.selected = false,
      required this.onTap,
      this.documents = 0,
      this.actions = const []});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final peer = !owner.isOwnParty && !owner.isGroupItem;
    final ink = peer ? c.ink : kind.on(c);
    final scaler = MediaQuery.textScalerOf(context);
    final short = height < scaler.scale(40) + 6;
    final narrow = width < 120;
    final titleLine = Text.rich(
        TextSpan(children: [
          // Little room: with the title, which gets shorter
          if (narrow && documents > 0)
            WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: DocumentsBadge(documents, inText: ink)),
          TextSpan(text: title),
        ]),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TideText.bodyStrong.copyWith(color: ink, height: 1.3));
    final free = height - 14 - scaler.scale(38);
    final lines = max(0, (free / scaler.scale(18)).floor());
    final count = places.length > 1 ? '${places.length} places' : null;
    final timeLine = Text(
        short || lines > 0 ? time : [time, ?count].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TideText.label.copyWith(color: ink, fontWeight: FontWeight.w500));
    final place =
        lines == 1 && count != null ? count : places.join('\n').trim();

    return Semantics(
      button: true,
      label: '$title, $time',
      child: Material(
        color: peer ? c.surface : kind.tint(c),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TideRadius.small),
          side: selected
              ? BorderSide(color: c.primary, width: 2)
              : peer
                  ? BorderSide(color: owner.color, width: 2)
                  : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.fromLTRB(10, short ? 0 : 6, 6, 0),
            child: Row(
              crossAxisAlignment:
                  short ? CrossAxisAlignment.center : CrossAxisAlignment.start,
              children: [
                if (!narrow) ...[
                  Icon(kind.icon, size: 20, color: ink),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: short
                      ? Row(children: [
                          Flexible(child: titleLine),
                          if (width >= 240) ...[
                            const SizedBox(width: 8),
                            Flexible(child: timeLine),
                          ],
                        ])
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            titleLine,
                            timeLine,
                            if (place.isNotEmpty && lines > 0)
                              Text(place,
                                  maxLines: min(lines, 6),
                                  overflow: TextOverflow.ellipsis,
                                  style: TideText.detail.copyWith(color: ink)),
                          ],
                        ),
                ),
                if (owner.isGroupItem || peer)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: width * .4),
                      child: width < 160
                          ? Icon(
                              owner.isGroupItem
                                  ? Icons.groups_rounded
                                  : Icons.person_outline_rounded,
                              key: ValueKey(ownerKey),
                              size: 18,
                              color: ink)
                          : PartyAttributionBadge(
                              key: ValueKey(ownerKey),
                              label: owner.partyName,
                              color: owner.color,
                              isGroupItem: owner.isGroupItem,
                            ),
                    ),
                  ),
                if (!narrow && documents > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: DocumentsBadge(documents),
                  ),
                for (final action in actions)
                  IconTheme(
                    data: IconThemeData(color: ink, size: 20),
                    child: action,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
