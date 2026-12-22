import 'package:flutter/material.dart';

import '../../../core/utils/date_formatters.dart';
import '../../../models/models.dart';
import '../../day_planner/day_checks.dart';
import '../../ui/ui.dart';
import 'activity_card_widget.dart';
import 'flight_day_card_widget.dart';

/// A day of the board: its date, its places and its plans in order.
class DayColumnWidget extends StatelessWidget {
  final DateTime date;
  final int dayNumber;
  final List<Activity> activities;

  /// Those that depart on this day
  final List<Flight> flights;
  final List<String> locations;
  final bool canEdit;
  final bool isToday;

  /// A day of the group before or after the user's own trip
  final bool isExpandedGroupDate;

  /// Scrolls by itself, below stays that stay in view
  final bool scrolls;
  final void Function(DateTime date)? onAddActivity;
  final ValueChanged<Activity>? onActivityTap;
  final ValueChanged<Flight>? onFlightTap;
  final VoidCallback? onManageLocations;
  final VoidCallback? onPlanDay;

  const DayColumnWidget({
    super.key,
    required this.date,
    required this.dayNumber,
    required this.activities,
    this.flights = const [],
    this.locations = const [],
    this.canEdit = true,
    this.isToday = false,
    this.isExpandedGroupDate = false,
    this.scrolls = true,
    this.onAddActivity,
    this.onActivityTap,
    this.onFlightTap,
    this.onManageLocations,
    this.onPlanDay,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final plans = [
      for (final activity in activities)
        (
          minutesOf(activity.startTime),
          ActivityCardWidget(
              activity: activity,
              dayActivities: activities,
              onTap: onActivityTap == null
                  ? null
                  : () => onActivityTap!(activity)),
        ),
      for (final flight in flights)
        (
          flight.departureTime.hour * 60 + flight.departureTime.minute,
          FlightDayCardWidget(
              flight: flight,
              onTap: onFlightTap == null ? null : () => onFlightTap!(flight)),
        ),
    ];
    // Sorting must not change the order of plans at the same time.
    final order = [for (var i = 0; i < plans.length; i++) i]..sort((a, b) {
        final byTime = plans[a].$1.compareTo(plans[b].$1);
        return byTime == 0 ? a.compareTo(b) : byTime;
      });
    final children = <Widget>[
      for (final i in order) ...[
        plans[i].$2,
        const SizedBox(height: TideSpace.s2),
      ],
      if (plans.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: TideSpace.s2),
          child: Text('Nothing planned yet',
              style: TideText.body.copyWith(color: c.inkMuted)),
        ),
      if (canEdit)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: ValueKey('board_add_${Trip.dateToKey(date)}'),
            onPressed: () => onAddActivity?.call(date),
            icon: const Icon(Icons.add_rounded, size: 20),
            label: const Text('Add'),
          ),
        ),
    ];
    const padding = EdgeInsets.fromLTRB(10, 0, 10, 12);

    return CustomPaint(
      foregroundPainter: _Outline(
        color: isToday
            ? c.primary
            : isExpandedGroupDate
                ? c.lineStrong
                : c.line,
        width: isToday
            ? 2
            : isExpandedGroupDate
                ? 1.5
                : 1,
        dashed: isExpandedGroupDate,
      ),
      child: Material(
        color: isExpandedGroupDate ? Colors.transparent : c.surface,
        borderRadius: BorderRadius.circular(TideRadius.card),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _head(context),
            if (scrolls)
              Expanded(
                child: ListView(
                    primary: false,
                    padding: padding.copyWith(bottom: 88),
                    children: children),
              )
            else
              Padding(
                padding: padding,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children),
              ),
          ],
        ),
      ),
    );
  }

  Widget _head(BuildContext context) {
    final c = context.tide;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Day $dayNumber',
                        style: TideText.label.copyWith(color: c.inkMuted)),
                    if (isToday)
                      const StatusBadge('Today', tone: BadgeTone.brand),
                    if (isExpandedGroupDate)
                      StatusBadge('Group',
                          key: ValueKey(
                              'itinerary_group_day_badge_${Trip.dateToKey(date)}'),
                          icon: Icons.groups_outlined),
                  ],
                ),
                Text(DateFormatters.dayHeader.format(date),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TideText.heading.copyWith(color: c.ink)),
              ],
            ),
          ),
          if (onPlanDay != null)
            IconButton(
              key: ValueKey('board_open_day_${Trip.dateToKey(date)}'),
              icon: const Icon(Icons.view_day_outlined, size: 20),
              color: c.inkMuted,
              tooltip: 'Open in Day',
              onPressed: onPlanDay,
            ),
        ]),
        if (locations.isNotEmpty || (canEdit && onManageLocations != null))
          Semantics(
            button: canEdit && onManageLocations != null,
            child: InkWell(
              key: ValueKey('board_places_${Trip.dateToKey(date)}'),
              onTap: canEdit ? onManageLocations : null,
              borderRadius: BorderRadius.circular(TideRadius.small),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    minHeight: canEdit ? TideSpace.touch : TideSpace.s8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                      locations.isEmpty
                          ? Icons.add_location_alt_outlined
                          : Icons.place_outlined,
                      size: 18,
                      color: c.inkMuted),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                        locations.isEmpty ? 'Add a place' : locations.join(', '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TideText.label.copyWith(color: c.inkMuted)),
                  ),
                ]),
              ),
            ),
          )
        else
          const SizedBox(height: TideSpace.s2),
      ]),
    );
  }
}

/// The edge of a day, dashed for days that only the group travels
class _Outline extends CustomPainter {
  final Color color;
  final double width;
  final bool dashed;

  const _Outline(
      {required this.color, required this.width, required this.dashed});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final edge = Path()
      ..addRRect(RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(width / 2),
          const Radius.circular(TideRadius.card)));
    if (!dashed) {
      canvas.drawPath(edge, paint);
      return;
    }
    for (final part in edge.computeMetrics()) {
      for (var at = 0.0; at < part.length; at += 9) {
        canvas.drawPath(part.extractPath(at, at + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Outline old) =>
      old.color != color || old.width != width || old.dashed != dashed;
}
