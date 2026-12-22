import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/utils/attachment_picker/attachment_picker.dart';
import '../../core/utils/attachment_upload_helper.dart';
import '../ui/ui.dart';

/// How wide the picture of a trip is for its height
const double kTripPhotoShape = 2.4;
const int _photoWidth = 1200;

/// Lets the user pick a photo, place it, and uploads what is visible.
/// Returns its address, or null if it is canceled.
///
/// The visible part is drawn anew. Nothing the camera wrote into the file,
/// such as the location, is in the result.
Future<String?> pickTripPhoto(BuildContext context, String tripId) async {
  final Uint8List bytes;
  if (TripPhotoEditor.photoOverride case final photo?) {
    bytes = photo;
  } else {
    final picked = await pickAttachmentFilePlatform(photo: true);
    if (picked == null || !context.mounted) return null;
    bytes = picked.bytes;
  }
  return Navigator.of(context, rootNavigator: true).push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => TripPhotoEditor(photo: bytes, tripId: tripId),
    ),
  );
}

class TripPhotoEditor extends StatefulWidget {
  final Uint8List photo;
  final String tripId;

  const TripPhotoEditor(
      {super.key, required this.photo, required this.tripId});

  /// Stands in for choosing a photo in tests.
  @visibleForTesting
  static Uint8List? photoOverride;

  @override
  State<TripPhotoEditor> createState() => _TripPhotoEditorState();
}

class _TripPhotoEditorState extends State<TripPhotoEditor> {
  final _view = TransformationController();
  ui.Image? _image;
  Size _frame = Size.zero;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void dispose() {
    _view.dispose();
    _image?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(widget.photo);
      // Larger photos would only cost memory
      final codec = await ui.instantiateImageCodecWithSize(buffer,
          getTargetSize: (width, height) => width > 3000
              ? const ui.TargetImageSize(width: 3000)
              : const ui.TargetImageSize());
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) return frame.image.dispose();
      setState(() => _image = frame.image);
    } catch (e) {
      debugPrint('Could not read a photo: $e');
      if (mounted) {
        setState(() => _error =
            'This photo can\'t be read. Choose a JPEG, PNG or WebP photo.');
      }
    }
  }

  /// How large the photo is drawn when it just fills the frame
  Size _covering(ui.Image image) {
    final scale = [_frame.width / image.width, _frame.height / image.height]
        .reduce((a, b) => a > b ? a : b);
    return Size(image.width * scale, image.height * scale);
  }

  Future<Uint8List> _visiblePart(ui.Image image) async {
    final scale = _photoWidth / _frame.width;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(scale)
      ..transform(_view.value.storage);
    final size = _covering(image);
    canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.high);
    final picture = recorder.endRecording();
    final result = await picture.toImage(
        _photoWidth, (_photoWidth / kTripPhotoShape).round());
    picture.dispose();
    final data = await result.toByteData(format: ui.ImageByteFormat.png);
    result.dispose();
    return data!.buffer.asUint8List();
  }

  Future<void> _use() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final bytes = await _visiblePart(_image!);
      final url = await AttachmentUploadHelper.uploadBytes(
          bytes: bytes, fileName: 'trip_photo.png', tripId: widget.tripId);
      if (mounted) Navigator.pop(context, url);
    } catch (e) {
      debugPrint('Could not use a trip photo: $e');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e is AttachmentUploadException
            ? e.message
            : 'The photo could not be used. Try another one.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return PopScope(
      canPop: !_saving,
      child: PageFrame(
        title: 'Place your photo',
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(TideSpace.s4),
              shrinkWrap: true,
              children: [
                if (_error != null) ...[
                  NoteBanner(
                      icon: Icons.error_outline_rounded,
                      tone: NoteTone.bad,
                      title: _error!),
                  const SizedBox(height: TideSpace.s3),
                ],
                ClipRRect(
                  borderRadius: BorderRadius.circular(TideRadius.card),
                  child: AspectRatio(
                    aspectRatio: kTripPhotoShape,
                    child: image == null
                        ? ColoredBox(
                            color: context.tide.primaryTint,
                            child: _error == null
                                ? const Center(
                                    child: CircularProgressIndicator())
                                : null,
                          )
                        : LayoutBuilder(builder: (context, box) {
                            _frame = box.biggest;
                            final size = _covering(image);
                            return InteractiveViewer(
                              key: const ValueKey('trip_photo_frame'),
                              transformationController: _view,
                              constrained: false,
                              minScale: 1,
                              maxScale: 4,
                              panEnabled: !_saving,
                              scaleEnabled: !_saving,
                              child: SizedBox.fromSize(
                                size: size,
                                child: RawImage(
                                    image: image, fit: BoxFit.fill),
                              ),
                            );
                          }),
                  ),
                ),
                const SizedBox(height: TideSpace.s3),
                Text(
                  'Drag the photo and zoom in until you like it. Everyone on '
                  'the trip sees it. Where it was taken is not shared.',
                  style: TideText.body
                      .copyWith(color: context.tide.inkMuted),
                ),
              ],
            ),
          ),
        ),
        footer: BusyButton(
          key: const ValueKey('use_trip_photo'),
          label: 'Use photo',
          busyLabel: 'Uploading',
          busy: _saving,
          onPressed: image == null ? null : _use,
        ),
      ),
    );
  }
}
