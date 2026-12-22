import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/theme/tide.dart';
import '../../../core/utils/trip_map_helper.dart';

enum TripMapStyle {
  standard('Standard', Icons.map_outlined, 'm'),
  satellite('Satellite', Icons.satellite_alt_outlined, 'y'),
  terrain('Terrain', Icons.terrain_outlined, 'p'),
  dark('Dark', Icons.dark_mode_outlined, 'm');

  final String label;
  final IconData icon;
  final String layer;
  const TripMapStyle(this.label, this.icon, this.layer);
}

/// The map in its own size, before it is moved and zoomed
const mapCanvas = Size(3200, 2000);

const _south = -12.0;
const _north = 62.0;
double _west(bool crossesPacific) => crossesPacific ? 70 : -130;
double _east(bool crossesPacific) => crossesPacific ? 260 : 160;

double _mercator(double latitude) =>
    log(tan(pi / 4 + latitude.clamp(-80.0, 80.0) * pi / 360));

Offset projectOnMap(GeoPoint point, bool crossesPacific) {
  final lng =
      crossesPacific && point.lng < 0 ? point.lng + 360 : point.lng;
  final west = _west(crossesPacific), east = _east(crossesPacific);
  final north = _mercator(_north), south = _mercator(_south);
  return Offset(
    ((lng - west) / (east - west)).clamp(.01, .99) * mapCanvas.width,
    ((north - _mercator(point.lat)) / (north - south)).clamp(.02, .98) *
        mapCanvas.height,
  );
}

bool isLegPlaced(TripMapConnectionLeg leg) =>
    leg.fromCity.isPlaced && leg.toCity.isPlaced;

/// How a leg is drawn. Legs back to where one came from bow to the other side.
({Offset from, Offset control, Offset to, Offset middle}) legCurve(
    TripMapConnectionLeg leg, TripMapRoute route, double scale) {
  final from = projectOnMap(leg.fromCity.coordinates, route.crossesPacific);
  final to = projectOnMap(leg.toCity.coordinates, route.crossesPacific);
  final along = to - from;
  final length = max(along.distance, 1.0);

  String name(TripMapCityNode city) => city.cityName.toLowerCase();
  final again = route.legs.any((other) =>
      other.sequenceIndex < leg.sequenceIndex &&
      {name(other.fromCity), name(other.toCity)}
          .containsAll({name(leg.fromCity), name(leg.toCity)}));
  final depth =
      max(min(length * .22, 120.0), 38 / scale) * (again ? -1 : 1);
  final control =
      (from + to) / 2 + Offset(-along.dy, along.dx) / length * depth;
  return (
    from: from,
    control: control,
    to: to,
    middle: from * .25 + control * .5 + to * .25,
  );
}

/// The pictures of the map. Only those in view are loaded.
class TripMapTiles extends StatelessWidget {
  final TripMapStyle style;
  final bool crossesPacific;
  final TransformationController transform;
  final Size viewport;

  const TripMapTiles(
      {super.key,
      required this.style,
      required this.crossesPacific,
      required this.transform,
      required this.viewport});

  /// Turns the light map into a dark one
  static const _dark = ColorFilter.matrix([
    -.65, 0, 0, 0, 195, //
    0, -.65, 0, 0, 205, //
    0, 0, -.55, 0, 220, //
    0, 0, 0, 1, 0, //
  ]);

  @override
  Widget build(BuildContext context) {
    final tiles = ListenableBuilder(
      listenable: transform,
      builder: (context, _) =>
          SizedBox.fromSize(size: mapCanvas, child: Stack(children: _tiles())),
    );
    return RepaintBoundary(
      child: style == TripMapStyle.dark
          ? ColorFiltered(colorFilter: _dark, child: tiles)
          : tiles,
    );
  }

  List<Widget> _tiles() {
    if (viewport.isEmpty) return const [];
    final scale = transform.value.getMaxScaleOnAxis();
    final zoom = (4 + log(max(scale, .25)) / ln2).round().clamp(3, 9);
    final count = 1 << zoom;
    final world = count * 256.0;

    final west = (_west(crossesPacific) + 180) / 360 * world;
    final east = (_east(crossesPacific) + 180) / 360 * world;
    final north = (.5 - _mercator(_north) / (2 * pi)) * world;
    final south = (.5 - _mercator(_south) / (2 * pi)) * world;
    final perX = mapCanvas.width / (east - west);
    final perY = mapCanvas.height / (south - north);

    final view = MatrixUtils.transformRect(
            Matrix4.inverted(transform.value), Offset.zero & viewport)
        .intersect(Offset.zero & mapCanvas);
    if (view.isEmpty || view.width <= 0 || view.height <= 0) return const [];

    return [
      for (var y = max(0, ((north + view.top / perY) / 256).floor());
          y < min(count, ((north + view.bottom / perY) / 256).ceil());
          y++)
        for (var x = ((west + view.left / perX) / 256).floor();
            x < ((west + view.right / perX) / 256).ceil();
            x++)
          Positioned(
            key: ValueKey((style.layer, zoom, x, y)),
            left: (x * 256 - west) * perX,
            top: (y * 256 - north) * perY,
            width: 256 * perX + .5,
            height: 256 * perY + .5,
            child: Image.network(
              'https://mt1.google.com/vt/lyrs=${style.layer}'
              '&x=${x % count}&y=$y&z=$zoom',
              fit: BoxFit.fill,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
    ];
  }
}

/// The lines between the cities
class TripRoutePainter extends CustomPainter {
  final TripMapRoute route;
  final TideColors colors;

  /// Lines keep their width while zooming.
  final double scale;

  const TripRoutePainter(
      {required this.route, required this.colors, required this.scale});

  @override
  void paint(Canvas canvas, Size size) {
    for (final leg in route.legs.where(isLegPlaced)) {
      final curve = legCurve(leg, route, scale);
      final path = Path()
        ..moveTo(curve.from.dx, curve.from.dy)
        ..quadraticBezierTo(curve.control.dx, curve.control.dy, curve.to.dx,
            curve.to.dy);
      void line(Color color, double width) => canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = width / scale);
      line(colors.surface, 5);
      line(leg.isFlight ? colors.onFlight : colors.onTransport, 2.5);
    }
  }

  @override
  bool shouldRepaint(TripRoutePainter old) =>
      old.colors != colors || old.route != route || old.scale != scale;
}

/// A sketch of the land, seen until the map is loaded or without a connection
class TripMapLand extends StatelessWidget {
  final bool crossesPacific;
  final TideColors colors;

  const TripMapLand(
      {super.key, required this.crossesPacific, required this.colors});

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: mapCanvas,
        painter: _LandPainter(crossesPacific, colors),
      );
}

class _LandPainter extends CustomPainter {
  final bool crossesPacific;
  final TideColors colors;

  const _LandPainter(this.crossesPacific, this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = colors.background;
    final edge = Paint()
      ..color = colors.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (final land in _land) {
      final path = Path()
        ..addPolygon(
            [for (final point in land) projectOnMap(point, crossesPacific)],
            true);
      canvas
        ..drawPath(path, fill)
        ..drawPath(path, edge);
    }
  }

  @override
  bool shouldRepaint(_LandPainter old) =>
      old.crossesPacific != crossesPacific || old.colors != colors;
}

const _land = [
  // Mainland East & Southeast Asia
  [
    GeoPoint(45, 115),
    GeoPoint(40, 120),
    GeoPoint(35, 120),
    GeoPoint(30, 122),
    GeoPoint(22, 114),
    GeoPoint(21, 107), // Ha Long
    GeoPoint(16, 108), // Da Nang
    GeoPoint(11, 109),
    GeoPoint(8, 105), // S. Vietnam
    GeoPoint(10, 100), // Gulf of Thailand
    GeoPoint(1, 104),  // Singapore
    GeoPoint(3, 101),  // Malaysia
    GeoPoint(8, 98),   // Phuket
    GeoPoint(14, 100), // Bangkok
    GeoPoint(13, 103), // Cambodia
    GeoPoint(21, 105), // Hanoi
    GeoPoint(25, 100),
    GeoPoint(35, 105),
    GeoPoint(45, 110),
  ],
  // Korean Peninsula
  [
    GeoPoint(40, 124),
    GeoPoint(38, 128),
    GeoPoint(35, 129),
    GeoPoint(34, 126),
    GeoPoint(37, 125),
  ],
  // Japan Archipelago
  [
    GeoPoint(44, 142),
    GeoPoint(41, 141),
    GeoPoint(36, 140),
    GeoPoint(35, 137),
    GeoPoint(34, 132),
    GeoPoint(31, 131),
    GeoPoint(33, 130),
    GeoPoint(36, 136),
    GeoPoint(38, 139),
  ],
  // North America West Coast (Seattle to California)
  [
    GeoPoint(60, -145),
    GeoPoint(54, -130),
    GeoPoint(48, -123), // Seattle / Vancouver
    GeoPoint(42, -124),
    GeoPoint(37, -122), // SFO
    GeoPoint(33, -118), // LAX
    GeoPoint(25, -110),
    GeoPoint(30, -100),
    GeoPoint(45, -100),
    GeoPoint(60, -110),
  ],
];
