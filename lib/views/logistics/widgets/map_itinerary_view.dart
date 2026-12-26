import 'dart:math';

import 'package:flutter/material.dart';

import '../../common/documents_badge.dart';
import '../../../core/utils/city_color_helper.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../core/utils/trip_map_helper.dart';
import '../../../models/models.dart';
import '../../common/open_editors.dart';
import '../../plans/plan_parts.dart';
import '../../ui/ui.dart';
import 'trip_map_layers.dart';
import 'trip_numbers_dialog.dart';

/// The cities of the trip in order, and how it goes from one to the next.
///
/// The map keeps its light look in both themes, as people know it. A dark map
/// is one of the styles.
class MapItineraryView extends StatefulWidget {
  final Trip trip;
  final List<Stay> stays;
  final List<Flight> flights;
  final Map<DateTime, List<Activity>> activitiesByDay;
  final ValueChanged<Stay>? onStayTap;
  final ValueChanged<Flight>? onFlightTap;

  const MapItineraryView({
    super.key,
    required this.trip,
    required this.stays,
    required this.flights,
    required this.activitiesByDay,
    this.onStayTap,
    this.onFlightTap,
  });

  @override
  State<MapItineraryView> createState() => _MapItineraryViewState();
}

class _MapItineraryViewState extends State<MapItineraryView> {
  static const _minScale = .25;
  static const _maxScale = 14.0;

  final _transform = TransformationController();
  TripMapStyle _style = TripMapStyle.standard;
  TripMapCityNode? _city;
  TripMapConnectionLeg? _leg;
  double _scale = 1;
  Size _size = Size.zero;
  late TripMapRoute _route = _findRoute();

  @override
  void initState() {
    super.initState();
    _transform.addListener(_onTransform);
  }

  @override
  void didUpdateWidget(MapItineraryView old) {
    super.didUpdateWidget(old);
    final before = _route;
    _route = _findRoute();
    bool same(TripMapRoute a, TripMapRoute b) =>
        a.crossesPacific == b.crossesPacific &&
        a.cities.length == b.cities.length &&
        a.cities.indexed.every((c) => c.$2.cityName == b.cities[c.$1].cityName);
    if (!same(before, _route)) {
      _city = null;
      _leg = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
      return;
    }
    // The same place, with what is planned there now
    if (_city case final city?) {
      _city = _route.cities
          .where((c) => c.sequenceNumber == city.sequenceNumber)
          .firstOrNull;
    }
    if (_leg case final leg?) {
      _leg = _route.legs
          .where((l) => l.sequenceIndex == leg.sequenceIndex)
          .firstOrNull;
    }
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  TripMapRoute _findRoute() => TripMapHelper.extractRoute(
        trip: widget.trip,
        stays: widget.stays,
        flights: widget.flights,
        activitiesByDay: widget.activitiesByDay,
      );

  void _onTransform() {
    final scale = _transform.value.getMaxScaleOnAxis();
    if ((scale - _scale).abs() > _scale * .03) setState(() => _scale = scale);
  }

  /// Where the trip starts, also when it comes back there
  bool _isHome(TripMapCityNode city) =>
      city.isOriginOrReturn ||
      _route.cities.any((c) =>
          c.isOriginOrReturn &&
          c.cityName.toLowerCase() == city.cityName.toLowerCase());

  /// The number of a city in the order of the trip, without home
  int _numberOf(TripMapCityNode city) =>
      _route.cities
          .takeWhile((c) => c.sequenceNumber != city.sequenceNumber)
          .where((c) => !_isHome(c))
          .length +
      1;

  Offset _on(TripMapCityNode city) =>
      projectOnMap(city.coordinates, _route.crossesPacific);

  void _move(Offset center, double scale) {
    // The list of cities covers the lower edge.
    final middle = Offset(_size.width / 2, (_size.height - 60) / 2);
    _transform.value = Matrix4.diagonal3Values(scale, scale, scale)
      ..setTranslationRaw(middle.dx - center.dx * scale,
          middle.dy - center.dy * scale, 0);
  }

  /// Shows the cities of the trip. Home, if far away, is where flights lead.
  void _fit() {
    if (!mounted || _route.isEmpty || _size.isEmpty) return;
    final visited = [
      for (final city in _route.cities)
        if (!_isHome(city) && city.isPlaced) city,
    ];
    final all = [
      for (final city in _route.cities)
        if (city.isPlaced) city,
    ];
    if (all.isEmpty) return;
    final points = [
      for (final city in visited.isEmpty ? all : visited) _on(city),
    ];
    var bounds = Rect.fromPoints(points.first, points.first);
    for (final point in points) {
      bounds = bounds.expandToInclude(Rect.fromPoints(point, point));
    }
    // Room for the names around the pins
    final width = max(80.0, _size.width - 150);
    final height = max(80.0, _size.height - 60 - 170);
    final scale = min(width / max(bounds.width, 1), height / max(bounds.height, 1))
        .clamp(_minScale, points.length == 1 ? 4.0 : 9.0);
    _move(bounds.center, scale.toDouble());
  }

  void _zoom(double by) {
    final scale = _transform.value.getMaxScaleOnAxis();
    final to = (scale * by).clamp(_minScale, _maxScale);
    final shift = _transform.value.getTranslation();
    final middle = Offset(_size.width / 2, (_size.height - 60) / 2);
    _move((middle - Offset(shift.x, shift.y)) / scale, to);
  }

  void _choose(TripMapCityNode city, {bool center = false}) {
    final same = !center && _city?.sequenceNumber == city.sequenceNumber;
    setState(() {
      _city = same ? null : city;
      _leg = null;
    });
    if (center && city.isPlaced) _move(_on(city), max(_scale, 3));
  }

  void _chooseLeg(TripMapConnectionLeg leg) => setState(() {
        _leg = _leg?.sequenceIndex == leg.sequenceIndex ? null : leg;
        _city = null;
      });

  void _openStay(Stay stay) => widget.onStayTap == null
      ? openStayEditor(context, stay: stay)
      : widget.onStayTap!(stay);

  void _openFlight(Flight flight) => widget.onFlightTap == null
      ? openFlightEditor(context, flight: flight)
      : widget.onFlightTap!(flight);

  @override
  Widget build(BuildContext context) {
    // What lies on the map has the colors of the map, not of the app.
    final c = _style == TripMapStyle.dark ? TideColors.dark : TideColors.light;
    return LayoutBuilder(builder: (context, box) {
      if (_size.isEmpty && !box.biggest.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
      }
      _size = box.biggest;
      final wide = box.maxWidth >= kWideWindow;
      return ColoredBox(
        color: c.primaryTint,
        child: Stack(children: [
          Positioned.fill(
            child: InteractiveViewer(
              transformationController: _transform,
              minScale: _minScale,
              maxScale: _maxScale,
              boundaryMargin: const EdgeInsets.all(1200),
              constrained: false,
              child: SizedBox.fromSize(
                size: mapCanvas,
                child: Stack(clipBehavior: Clip.none, children: [
                  TripMapLand(crossesPacific: _route.crossesPacific, colors: c),
                  TripMapTiles(
                    style: _style,
                    crossesPacific: _route.crossesPacific,
                    transform: _transform,
                    viewport: _size,
                  ),
                  CustomPaint(
                    size: mapCanvas,
                    painter: TripRoutePainter(
                        route: _route, colors: c, scale: _scale),
                  ),
                  for (final leg in _route.legs)
                    if (isLegPlaced(leg)) _legBadge(leg, c),
                  for (final city in _route.cities)
                    if (city.isPlaced) _pin(city, c),
                ]),
              ),
            ),
          ),
          Positioned(top: 12, right: 12, child: _controls(c)),
          Positioned(
            left: 12,
            right: wide ? null : 12,
            width: wide ? 360 : null,
            bottom: 8,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _attribution(c),
                if (_city case final city?)
                  Padding(
                    padding: const EdgeInsets.only(top: TideSpace.s2),
                    child: _cityCard(city),
                  )
                else if (_leg case final leg?)
                  Padding(
                    padding: const EdgeInsets.only(top: TideSpace.s2),
                    child: _legCard(leg),
                  ),
                const SizedBox(height: 56),
              ],
            ),
          ),
          Positioned(left: 0, right: 0, bottom: 4, child: _cities()),
        ]),
      );
    });
  }

  Widget _controls(TideColors c) {
    Widget button(IconData icon, String tooltip, VoidCallback onPressed,
            {Key? key}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: TideSpace.s2),
          child: Material(
            color: c.surfaceRaised,
            elevation: 2,
            shape: const CircleBorder(),
            child: IconButton(
              key: key,
              icon: Icon(icon, color: c.ink),
              tooltip: tooltip,
              onPressed: onPressed,
            ),
          ),
        );
    return Column(children: [
      button(Icons.add_rounded, 'Zoom in', () => _zoom(1.5)),
      button(Icons.remove_rounded, 'Zoom out', () => _zoom(1 / 1.5)),
      button(Icons.center_focus_strong_outlined, 'Show the whole trip', _fit),
      Builder(
        builder: (context) => button(
          Icons.layers_outlined,
          'Map style',
          () => showActions(
            context,
            title: 'Map style',
            [
              for (final style in TripMapStyle.values)
                MenuAction(style.icon, style.label,
                    () => setState(() => _style = style),
                    key: ValueKey('map_style_${style.name}'),
                    checked: style == _style),
            ],
          ),
          key: const ValueKey('map_style'),
        ),
      ),
      button(
        Icons.insights_rounded,
        'Trip in numbers',
        () => showTripInNumbers(context,
            trip: widget.trip,
            stays: widget.stays,
            flights: widget.flights,
            activitiesByDay: widget.activitiesByDay),
        key: const ValueKey('map_itinerary_stats_button'),
      ),
    ]);
  }

  /// What the terms of the map ask for
  Widget _attribution(TideColors c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: c.surface.withValues(alpha: .85),
          borderRadius: BorderRadius.circular(TideRadius.small),
        ),
        child: Text('Google · Map data ©${DateTime.now().year}',
            style: TideText.caption.copyWith(color: c.inkMuted)),
      );

  static PlacePalette _palette(TripMapCityNode city, List<Stay> stays) =>
      CityColorHelper.getPaletteForCity(city.cityName, allStaysInTrip: stays);

  Widget _pin(TripMapCityNode city, TideColors c) {
    final palette = _palette(city, widget.stays);
    final chosen = _city?.sequenceNumber == city.sequenceNumber;
    final at = _on(city);
    const width = 128.0, pin = 30.0;
    final halo = [
      for (final blur in const [3.0, 6.0]) Shadow(color: c.surface, blurRadius: blur),
    ];
    return Positioned(
      left: at.dx - width / 2,
      top: at.dy - pin / 2,
      width: width,
      child: Transform.scale(
        scale: 1 / _scale,
        alignment: const Alignment(0, -1),
        origin: const Offset(0, pin / 2),
        child: Semantics(
          button: true,
          selected: chosen,
          child: GestureDetector(
            key: ValueKey('map_city_${city.sequenceNumber}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _choose(city),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: pin,
                height: pin,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _isHome(city) ? c.ink : palette.strong(c),
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: chosen ? c.ink : c.surface,
                      width: chosen ? 3 : 2),
                ),
                child: _isHome(city)
                    ? Icon(Icons.home_outlined, size: 16, color: c.surface)
                    : Text('${_numberOf(city)}',
                        style: TideText.label.copyWith(
                            color: palette.on(c), height: 1)),
              ),
              Text(city.cityName,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TideText.label.copyWith(color: c.ink, shadows: halo)),
              if (city.totalNights > 0)
                Text(nightsText(city.totalNights),
                    style: TideText.caption
                        .copyWith(color: c.inkMuted, shadows: halo)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _legBadge(TripMapConnectionLeg leg, TideColors c) {
    final at = legCurve(leg, _route, _scale).middle;
    final chosen = _leg?.sequenceIndex == leg.sequenceIndex;
    final color = leg.isFlight ? c.onFlight : c.onTransport;
    return Positioned(
      left: at.dx - 80,
      top: at.dy - 14,
      width: 160,
      child: Transform.scale(
        scale: 1 / _scale,
        child: Center(
          child: Semantics(
            button: true,
            child: GestureDetector(
              key: ValueKey('map_leg_${leg.sequenceIndex}'),
              onTap: () => _chooseLeg(leg),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: chosen ? color : c.surface,
                  borderRadius: BorderRadius.circular(TideRadius.full),
                  border: Border.all(color: color),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                      leg.isFlight
                          ? Icons.flight_rounded
                          : Icons.directions_bus_outlined,
                      size: 14,
                      color: chosen ? c.surface : color),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(leg.moniker,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TideText.caption.copyWith(
                            fontWeight: FontWeight.w600,
                            color: chosen ? c.surface : c.ink)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(String title, String subtitle, List<Widget> children) => Material(
        key: const ValueKey('map_card'),
        color: context.tide.surfaceRaised,
        elevation: 3,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(TideRadius.card),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: max(140, _size.height * .5)),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: TideText.subhead),
                        Text(subtitle,
                            style: TideText.detail
                                .copyWith(color: context.tide.inkMuted)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Close',
                    onPressed: () => setState(() {
                      _city = null;
                      _leg = null;
                    }),
                  ),
                ]),
              ),
              ...children,
              const SizedBox(height: TideSpace.s1),
            ]),
          ),
        ),
      );

  Widget _cityCard(TripMapCityNode city) => _card(
        city.cityName,
        [
          if (_isHome(city))
            'Start or finish of the trip'
          else
            city.totalNights > 0 ? nightsText(city.totalNights) : 'No night here',
          if (city.activities.isNotEmpty)
            '${city.activities.length} '
                '${city.activities.length == 1 ? 'activity' : 'activities'}',
        ].join(' · '),
        [
          for (final stay in city.stays)
            RowEntry(
              leading: const KindIcon(PlanKind.stay, size: 36),
              title: stay.name,
              titleTag: DocumentsBadge(stay.documentCount),
              subtitle: '${DateFormatters.shortDate.format(stay.checkInDate)} – '
                  '${DateFormatters.shortDate.format(stay.checkOutDate)}, '
                  '${nightsText(max(1, stay.nights))}',
              onTap: () => _openStay(stay),
            ),
        ],
      );

  Widget _legCard(TripMapConnectionLeg leg) => _card(
        '${leg.fromCity.cityName} to ${leg.toCity.cityName}',
        leg.isFlight ? 'By plane' : 'Over land or water',
        [
          if (leg.flight case final flight?)
            RowEntry(
              leading: const KindIcon(PlanKind.flight, size: 36),
              title: flightName(flight),
              titleTag: DocumentsBadge(flight.documentCount),
              subtitle:
                  '${DateFormatters.shortDate.format(flight.departureTime)}, '
                  '${DateFormatters.time12.format(flight.departureTime)}, '
                  '${flight.departureAirport} to ${flight.arrivalAirport}',
              onTap: () => _openFlight(flight),
            )
          else if (leg.transportActivity case final activity?)
            RowEntry(
              leading: const KindIcon(PlanKind.transport, size: 36),
              title: activity.title,
              titleTag: DocumentsBadge(activity.documentCount),
              subtitle: '${DateFormatters.shortDate.format(activity.date)}, '
                  '${activityTime(activity)}',
              onTap: () => openActivityEditor(context, activity: activity),
            ),
        ],
      );

  /// The cities in order, to go to each on the map
  Widget _cities() => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 0, 88, 0),
        child: Row(children: [
          for (final (index, city) in _route.cities.indexed) ...[
            if (index > 0) const SizedBox(width: TideSpace.s2),
            TideChip(
              city.cityName,
              key: ValueKey('map_go_to_${city.sequenceNumber}'),
              icon: city.isPlaced ? null : Icons.location_off_outlined,
              tooltip: city.isPlaced ? null : 'Not on the map',
              outlined: true,
              selected: _city?.sequenceNumber == city.sequenceNumber,
              onTap: () => _choose(city, center: true),
            ),
          ],
        ]),
      );
}
