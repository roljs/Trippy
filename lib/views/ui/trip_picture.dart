import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_parsing/path_parsing.dart';

import '../../core/theme/tide.dart';
import '../../core/utils/trip_scene.dart';
import '../../models/models.dart';
import '../../state/travel_wallet_providers.dart';

export '../../core/utils/trip_scene.dart';

part 'trip_scenes.g.dart';

enum _Tone {
  far,
  mid,
  near,
  wall,
  roof,
  window,
  sun,
  ground,
  warm;

  Color of(TideColors c) => switch (this) {
        far => c.sceneFar,
        mid => c.sceneMid,
        near => c.sceneNear,
        wall => c.sceneWall,
        roof => c.sceneRoof,
        window => c.sceneWindow,
        sun => c.sceneSun,
        ground => c.sceneGround,
        warm => c.sceneWarm,
      };
}

class _Shape {
  final String d;
  final _Tone tone;
  final double? stroke;
  final double opacity, x, y, scale;

  const _Shape(this.d, this.tone,
      {this.stroke, this.opacity = 1, this.x = 0, this.y = 0, this.scale = 1});

  static final _paths = <_Shape, Path>{};

  Path get path => _paths.putIfAbsent(this, () {
        final proxy = _PathBuilder();
        writeSvgPathDataToPath(d, proxy);
        return proxy.path;
      });
}

class _PathBuilder extends PathProxy {
  final path = Path();

  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
  @override
  void lineTo(double x, double y) => path.lineTo(x, y);
  @override
  void cubicTo(
          double x1, double y1, double x2, double y2, double x3, double y3) =>
      path.cubicTo(x1, y1, x2, y2, x3, y3);
  @override
  void close() => path.close();
}

/// The picture of a trip: its own photo, or a drawing that fits where it goes.
class TripPicture extends StatelessWidget {
  final TripScene scene;
  final String? photoUrl;

  /// Shows only the middle of the drawing, for a picture beside a name.
  final bool small;

  /// What the picture stands on. Lets it run into the header below it.
  final Color? ground;

  const TripPicture(
      {super.key,
      required this.scene,
      this.photoUrl,
      this.small = false,
      this.ground});

  TripPicture.of(Trip trip, {super.key, this.small = false, this.ground})
      : scene = TripScene.forDestination(trip.destination),
        photoUrl = trip.coverImageUrl;

  @override
  Widget build(BuildContext context) {
    final drawing = SizedBox.expand(
      child: CustomPaint(
        painter: _ScenePainter(scene, context.tide, small, ground),
      ),
    );
    final url = photoUrl;
    return ExcludeSemantics(
      child: ClipRect(
        child: url == null || url.isEmpty
            ? drawing
            : _TripPhoto(url, drawing),
      ),
    );
  }
}

/// The photo as it is saved on this device, or from the internet
class _TripPhoto extends ConsumerWidget {
  final String url;

  /// Until the photo is there, and when it cannot be loaded
  final Widget drawing;

  const _TripPhoto(this.url, this.drawing);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(attachmentThumbnailProvider(url));
    if (saved.isLoading && !saved.hasValue) return drawing;
    // Not decoded larger than any header is
    const width = 1600;
    final bytes = saved.value;
    return Image(
      image: ResizeImage.resizeIfNeeded(width, null,
          bytes != null ? MemoryImage(bytes) : NetworkImage(url)),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      gaplessPlayback: true,
      frameBuilder: (_, image, frame, _) => frame == null ? drawing : image,
      errorBuilder: (_, _, _) => drawing,
    );
  }
}

class _ScenePainter extends CustomPainter {
  final TripScene scene;
  final TideColors colors;
  final bool small;
  final Color? ground;

  const _ScenePainter(this.scene, this.colors, this.small, this.ground);

  @override
  void paint(Canvas canvas, Size size) {
    final (box, sunX) =
        small ? _small[scene]! : (const Rect.fromLTWH(0, 0, 375, 132), 300.0);
    final scale = [size.width / box.width, size.height / box.height]
        .reduce((a, b) => a > b ? a : b);
    canvas.clipRect(Offset.zero & size);
    canvas.drawColor(colors.sceneSky, BlendMode.src);
    // Fills the area from the middle and the ground up
    canvas.translate((size.width - box.width * scale) / 2 - box.left * scale,
        size.height - box.bottom * scale);
    canvas.scale(scale);
    canvas.drawCircle(Offset(sunX, 36), 20, Paint()..color = colors.sceneSun);
    for (final shape in _shapes[scene]!) {
      final tone = shape.tone == _Tone.ground && ground != null
          ? ground!
          : shape.tone.of(colors);
      final paint = Paint()
        ..isAntiAlias = true
        ..color = tone.withValues(alpha: tone.a * shape.opacity);
      if (shape.stroke case final width?) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = width;
      }
      canvas
        ..save()
        ..translate(shape.x, shape.y)
        ..scale(shape.scale)
        ..drawPath(shape.path, paint)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.scene != scene ||
      old.colors != colors ||
      old.small != small ||
      old.ground != ground;
}
