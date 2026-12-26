import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;

import '../../../core/utils/city_color_helper.dart';
import '../../../models/models.dart';
import '../../day_planner/day_places.dart';
import '../../plans/plan_parts.dart';
import '../../common/documents_badge.dart';
import '../../ui/ui.dart';

/// The days of the trip side by side, with the stays and night flights above
/// them. The days scroll up and down on their own, the stays stay in view.
class TripBoard extends StatefulWidget {
  final List<DateTime> days;
  final List<Stay> stays;
  final List<Flight> flights;

  /// Where the trip starts and finishes. Null if it is not known.
  final String? start;
  final String? finish;

  /// The day shown at the left
  final DateTime day;

  /// The user scrolled to another day.
  final ValueChanged<DateTime> onDayShown;
  final Widget Function(DateTime day, int index) column;
  final ValueChanged<Stay> onStayTap;
  final ValueChanged<Flight> onFlightTap;

  /// Null for users who cannot change the trip
  final VoidCallback? onEditEnds;
  final void Function(DateTime checkIn, DateTime checkOut)? onAddStay;

  const TripBoard({
    super.key,
    required this.days,
    required this.stays,
    required this.flights,
    this.start,
    this.finish,
    required this.day,
    required this.onDayShown,
    required this.column,
    required this.onStayTap,
    required this.onFlightTap,
    this.onEditEnds,
    this.onAddStay,
  });

  @override
  State<TripBoard> createState() => _TripBoardState();
}

class _TripBoardState extends State<TripBoard> {
  ScrollController? _scroll;
  double _columnWidth = 0;
  DateTime? _shown;

  int _indexOf(DateTime day) =>
      max(0, widget.days.indexWhere((d) => isSameDay(d, day)));

  @override
  void didUpdateWidget(TripBoard old) {
    super.didUpdateWidget(old);
    if (_shown != null && isSameDay(_shown!, widget.day)) return;
    _shown = widget.day;
    WidgetsBinding.instance.addPostFrameCallback((_) => _goTo(widget.day));
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  void _goTo(DateTime day) {
    final scroll = _scroll;
    if (!mounted || scroll == null || !scroll.hasClients) return;
    final to = (_indexOf(day) * _columnWidth)
        .clamp(0.0, scroll.position.maxScrollExtent);
    if ((scroll.offset - to).abs() < 1) return;
    final duration = calmMotion(context);
    if (duration == Duration.zero) {
      scroll.jumpTo(to);
    } else {
      scroll.animateTo(to, duration: duration, curve: TideMotion.ease);
    }
  }

  /// The day at the left becomes the day of the bar.
  bool _onScrollEnd(UserScrollNotification notification) {
    if (notification.metrics.axis != Axis.horizontal ||
        notification.direction != ScrollDirection.idle) {
      return false;
    }
    final index = (notification.metrics.pixels / _columnWidth)
        .round()
        .clamp(0, widget.days.length - 1);
    final day = widget.days[index];
    if (!isSameDay(day, widget.day)) {
      _shown = day;
      widget.onDayShown(day);
    }
    return false;
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    // Days with more plans than fit take the wheel first.
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final scroll = _scroll;
      if (scroll == null || !scroll.hasClients) return;
      final delta = (event as PointerScrollEvent).scrollDelta;
      scroll.jumpTo(
          (scroll.offset + (delta.dy != 0 ? delta.dy : delta.dx))
              .clamp(0.0, scroll.position.maxScrollExtent));
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final count = widget.days.length;
        final width = count == 1
            ? min(box.maxWidth, 480.0)
            : box.maxWidth < kWideWindow
                ? min(292.0, box.maxWidth * .8)
                : (box.maxWidth / count).clamp(222.0, 320.0);
        if (width != _columnWidth) {
          final scroll = _scroll;
          if (scroll != null && scroll.hasClients) {
            final at = scroll.offset / _columnWidth;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && scroll.hasClients) {
                scroll.jumpTo((at * width)
                    .clamp(0.0, scroll.position.maxScrollExtent));
              }
            });
          }
          _columnWidth = width;
        }
        _shown ??= widget.day;
        final scroll = _scroll ??=
            ScrollController(initialScrollOffset: _indexOf(widget.day) * width);
        final wide = box.maxWidth >= kWideWindow;

        Widget board = SingleChildScrollView(
          key: const ValueKey('trip_board'),
          controller: scroll,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width * count,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (count > 1) ...[
                  _Nights(
                      days: widget.days,
                      stays: widget.stays,
                      flights: widget.flights,
                      columnWidth: width),
                  _bars(context, width, scroll),
                ],
                const SizedBox(height: 6),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (index, day) in widget.days.indexed)
                        Container(
                          key: ValueKey('board_day_${Trip.dateToKey(day)}'),
                          width: width,
                          padding: EdgeInsets.fromLTRB(4, 0, 4, wide ? 14 : 8),
                          child: widget.column(day, index),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
        if (wide) {
          board = Scrollbar(
              controller: scroll, thumbVisibility: true, child: board);
        }
        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
              scrollbars: false, dragDevices: PointerDeviceKind.values.toSet()),
          child: Listener(
            onPointerSignal: _onPointerSignal,
            child: NotificationListener<UserScrollNotification>(
              onNotification: _onScrollEnd,
              child: board,
            ),
          ),
        );
      });

  /// How many columns from the left the middle of [day] is, on the board
  double _middle(DateTime day) {
    final first = widget.days.first;
    final days = DateTime.utc(day.year, day.month, day.day)
        .difference(DateTime.utc(first.year, first.month, first.day))
        .inDays;
    return (days + .5).clamp(0.0, widget.days.length.toDouble());
  }

  Widget _bars(BuildContext context, double width, ScrollController scroll) {
    final count = widget.days.length;
    final edit = widget.onEditEnds;
    final bars = <({double from, double to, Widget Function(double) child})>[];
    void add(double from, double to, Widget Function(double width) child) {
      if (to - from > .01) bars.add((from: from, to: to, child: child));
    }

    add(
        0,
        .5,
        (_) => StayBar.end(
              key: const ValueKey('board_start'),
              title: widget.start ?? (edit == null ? 'Start' : 'Set start'),
              detail: 'Start',
              onTap: edit,
            ));

    final covered = <int>{};
    void cover(double from, double to) {
      for (var night = (from - .5).ceil(); night < to - .5; night++) {
        covered.add(night);
      }
    }

    final flightsOfStays = {
      for (final stay in widget.stays) ?stay.overnightFlight?.id,
    };
    for (final stay in widget.stays) {
      final from = _middle(stay.checkInDate);
      final to = _middle(stay.checkOutDate);
      cover(from, to);
      final flight = stay.overnightFlight;
      add(from, to, (_) {
        if (flight != null) return _flightBar(flight, scroll, from * width);
        final city = CityColorHelper.extractCityForStay(stay) ?? '';
        return StayBar(
          key: ValueKey('board_stay_${stay.id}'),
          palette: CityColorHelper.getStayPalette(
              stay: stay, allStaysInTrip: widget.stays),
          title: stay.name,
          detail: [
            if (city.isNotEmpty) city,
            nightsText(max(1, stay.nights)),
          ].join(' · '),
          left: from * width,
          scroll: scroll,
          documents: stay.documentCount,
          onTap: () => widget.onStayTap(stay),
        );
      });
    }
    for (final flight in widget.flights) {
      if (flightsOfStays.contains(flight.id)) continue;
      final departs = dayOf(flight.departureTime);
      final arrives = lastDayOf(flight);
      if (!arrives.isAfter(departs)) continue;
      final from = _middle(departs), to = _middle(arrives);
      cover(from, to);
      add(from, to, (_) => _flightBar(flight, scroll, from * width));
    }
    for (var night = 0; night < count - 1; night++) {
      if (covered.contains(night)) continue;
      add(
          night + .5,
          night + 1.5,
          (_) => StayBar.missing(
                key: ValueKey('board_no_stay_${night + 1}'),
                onTap: widget.onAddStay == null
                    ? null
                    : () => widget.onAddStay!(
                        widget.days[night], widget.days[night + 1]),
              ));
    }
    add(
        count - .5,
        count.toDouble(),
        (_) => StayBar.end(
              key: const ValueKey('board_finish'),
              title: widget.finish ?? (edit == null ? 'Finish' : 'Set finish'),
              detail: 'Finish',
              onTap: edit,
            ));

    // Stays at the same time go below each other.
    bars.sort((a, b) => a.from.compareTo(b.from));
    final lanes = <double>[];
    final height = MediaQuery.textScalerOf(context).scale(52);
    final placed = <Widget>[];
    for (final bar in bars) {
      var lane = lanes.indexWhere((end) => end <= bar.from + .01);
      if (lane == -1) {
        lane = lanes.length;
        lanes.add(0);
      }
      lanes[lane] = bar.to;
      placed.add(Positioned(
        left: bar.from * width + 2,
        width: (bar.to - bar.from) * width - 4,
        top: lane * (height + 4),
        height: height,
        child: bar.child(width),
      ));
    }
    return SizedBox(
      height: lanes.length * (height + 4),
      child: Stack(children: placed),
    );
  }

  Widget _flightBar(Flight flight, ScrollController scroll, double left) =>
      StayBar(
        key: ValueKey('board_flight_${flight.id}'),
        palette: PlacePalette.flight,
        icon: Icons.flight_rounded,
        title: flightName(flight),
        detail: '${flight.departureAirport} to ${flight.arrivalAirport}',
        left: left,
        scroll: scroll,
        documents: flight.documentCount,
        onTap: () => widget.onFlightTap(flight),
      );
}

/// "Night 2, Lisbon" between the days
class _Nights extends StatelessWidget {
  final List<DateTime> days;
  final List<Stay> stays;
  final List<Flight> flights;
  final double columnWidth;

  const _Nights(
      {required this.days,
      required this.stays,
      required this.flights,
      required this.columnWidth});

  String? _place(DateTime night) {
    final places = {
      for (final stay in stays)
        if (!dayOf(stay.checkInDate).isAfter(night) &&
            dayOf(stay.checkOutDate).isAfter(night))
          CityColorHelper.extractCityForStay(stay) ?? 'in the air',
      for (final flight in flights)
        if (!dayOf(flight.departureTime).isAfter(night) &&
            lastDayOf(flight).isAfter(night))
          'in the air',
    }..remove('');
    return places.length == 1 ? places.first : null;
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: MediaQuery.textScalerOf(context).scale(26),
        child: Stack(children: [
          for (var night = 1; night < days.length; night++)
            Positioned(
              left: (night - .5) * columnWidth,
              width: columnWidth,
              top: 5,
              child: Text(
                  ['Night $night', ?_place(days[night - 1])].join(', '),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TideText.caption
                      .copyWith(color: context.tide.inkMuted)),
            ),
        ]),
      );
}

/// A stay or night flight above the days it reaches over
class StayBar extends StatelessWidget {
  final PlacePalette? palette;
  final IconData? icon;
  final String title;
  final String detail;
  final int documents;

  /// Where the bar starts, so that its text stays in view with [scroll]
  final double left;
  final ScrollController? scroll;
  final bool missing;
  final VoidCallback? onTap;

  const StayBar(
      {super.key,
      required PlacePalette this.palette,
      this.icon,
      required this.title,
      required this.detail,
      this.documents = 0,
      this.left = 0,
      this.scroll,
      this.onTap})
      : missing = false;

  /// Where the trip starts or finishes
  const StayBar.end(
      {super.key, required this.title, required this.detail, this.onTap})
      : palette = null,
        icon = null,
        documents = 0,
        left = 0,
        scroll = null,
        missing = false;

  /// A night without a stay
  const StayBar.missing({super.key, this.onTap})
      : palette = null,
        icon = onTap == null ? null : Icons.add_rounded,
        title = onTap == null ? 'No stay yet' : 'Add a stay',
        detail = '',
        documents = 0,
        left = 0,
        scroll = null,
        missing = true;

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final (background, color) = missing
        ? (Colors.transparent, c.inkMuted)
        : palette == null
            ? (c.other, c.onOther)
            : palette == PlacePalette.flight
                ? (c.flight, c.onFlight)
                : (palette!.strong(c), palette!.on(c));
    final text = Row(children: [
      if (icon != null) ...[
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
      ],
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Flexible(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TideText.bodyStrong
                        .copyWith(color: color, height: 1.3)),
              ),
              DocumentsBadge(documents, inText: color),
            ]),
            if (detail.isNotEmpty && detail != title)
              Text(detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TideText.label
                      .copyWith(color: color, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    ]);
    return Semantics(
      button: onTap != null,
      child: Material(
        color: background,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TideRadius.control),
          side:
              missing ? BorderSide(color: c.lineStrong) : BorderSide.none,
        ),
        child: InkWell(
          onTap: onTap,
          child: LayoutBuilder(builder: (context, box) {
            const side = 12.0;
            if (scroll == null) {
              return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: side),
                  child: text);
            }
            return ListenableBuilder(
              listenable: scroll!,
              builder: (context, child) {
                final hidden = scroll!.hasClients
                    ? scroll!.offset
                    : scroll!.initialScrollOffset;
                return Padding(
                  padding: EdgeInsets.only(
                      left: side +
                          (hidden - left)
                              .clamp(0.0, max(0.0, box.maxWidth - 150)),
                      right: side),
                  child: child,
                );
              },
              child: text,
            );
          }),
        ),
      ),
    );
  }
}
