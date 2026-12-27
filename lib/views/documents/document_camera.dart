import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/attachment_picker/picked_attachment_file.dart';
import '../../services/documents/remove_file.dart';
import '../ui/ui.dart';

/// Opens the camera for a document. Null if the user took no picture.
typedef TakePicture = Future<PickedAttachmentFile?> Function(
    BuildContext context, {bool ofPassport});

/// Null where Trippy does not use the camera, as in a browser
final documentCameraProvider = Provider<TakePicture?>((ref) => !kIsWeb &&
        const {TargetPlatform.android, TargetPlatform.iOS}
            .contains(defaultTargetPlatform)
    ? DocumentCamera.open
    : null);

/// Takes a picture of a document. It is only handed to the form it was opened
/// from: the copy of the camera is deleted, and nothing goes to the gallery.
class DocumentCamera extends StatefulWidget {
  final bool ofPassport;
  const DocumentCamera({super.key, this.ofPassport = false});

  static Future<PickedAttachmentFile?> open(BuildContext context,
          {bool ofPassport = false}) =>
      Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<PickedAttachmentFile>(
              fullscreenDialog: true,
              builder: (_) => DocumentCamera(ofPassport: ofPassport)));

  @override
  State<DocumentCamera> createState() => _DocumentCameraState();
}

class _DocumentCameraState extends State<DocumentCamera>
    with WidgetsBindingObserver {
  CameraController? _camera;
  bool _isStarting = false;
  bool _busy = false;

  /// Why there is no picture yet, in words
  String? _problem;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    super.dispose();
  }

  /// Other apps need the camera too, and settings may have allowed it.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      final camera = _camera;
      setState(() => _camera = null);
      camera?.dispose();
    } else if (state == AppLifecycleState.resumed && _camera == null) {
      _start();
    }
  }

  Future<void> _start() async {
    if (_isStarting) return;
    _isStarting = true;
    CameraController? camera;
    String? problem;
    try {
      final all = await availableCameras();
      final back = all
              .where((c) => c.lensDirection == CameraLensDirection.back)
              .firstOrNull ??
          all.firstOrNull;
      if (back == null) {
        problem = 'This device has no camera.';
      } else {
        // Large enough for the small print at the bottom of a passport
        camera = CameraController(back, ResolutionPreset.ultraHigh,
            enableAudio: false);
        await camera.initialize();
        await camera.lockCaptureOrientation(DeviceOrientation.portraitUp);
      }
    } on CameraException catch (e) {
      debugPrint('No camera: ${e.code}');
      problem = e.code.startsWith('CameraAccess')
          ? 'Trippy may not use the camera. Allow it in the settings of your '
              'phone, or go back and choose a picture.'
          : 'The camera did not start. Go back and choose a picture instead.';
      unawaited(camera?.dispose());
      camera = null;
    } finally {
      _isStarting = false;
    }
    if (!mounted) {
      unawaited(camera?.dispose());
      return;
    }
    setState(() {
      _camera = camera;
      _problem = problem;
    });
  }

  Future<void> _take() async {
    setState(() => _busy = true);
    try {
      final taken = await _camera!.takePicture();
      final Uint8List bytes;
      try {
        bytes = await taken.readAsBytes();
      } finally {
        await removeFile(taken.path);
      }
      if (!mounted) return;
      Navigator.pop(
          context,
          PickedAttachmentFile(
              name: widget.ofPassport ? 'passport.jpg' : 'document.jpg',
              bytes: bytes));
    } catch (e) {
      debugPrint('No picture: ${e.runtimeType}');
      if (!mounted) return;
      setState(() => _busy = false);
      showMessage(context, 'The picture didn\'t work. Try again.');
    }
  }

  /// Always dark, so that the picture stands out
  @override
  Widget build(BuildContext context) =>
      Theme(data: AppTheme.dark, child: Builder(builder: _screen));

  Widget _screen(BuildContext context) {
    final camera = _camera;
    final c = context.tide;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.ofPassport
            ? 'Picture of your passport'
            : 'Picture of the document'),
      ),
      body: Column(children: [
        Expanded(
          child: Center(
            child: camera != null
                ? CameraPreview(
                    camera,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(TideSpace.s4),
                        child: AspectRatio(
                          // An open passport page, or a sheet of paper
                          aspectRatio: widget.ofPassport ? 1.42 : 0.71,
                          child: DecoratedBox(
                            key: const ValueKey('camera_frame'),
                            decoration: BoxDecoration(
                              border: Border.all(color: c.ink, width: 3),
                              borderRadius: BorderRadius.circular(TideRadius.control),
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                : _problem == null
                    ? const CircularProgressIndicator()
                    : Padding(
                        padding: const EdgeInsets.all(TideSpace.s4),
                        child: Text(_problem!,
                            key: const ValueKey('camera_problem'),
                            textAlign: TextAlign.center,
                            style: TideText.body),
                      ),
          ),
        ),
        ColoredBox(
          color: c.surface,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(TideSpace.s4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: TideSpace.s3,
                children: [
                  Text(
                    widget.ofPassport
                        ? 'Fit the page with your photo in the frame. The two '
                            'lines at the bottom must be sharp.'
                        : 'Fit the document in the frame.',
                    textAlign: TextAlign.center,
                    style: TideText.body,
                  ),
                  if (camera != null)
                    BusyButton(
                      key: const ValueKey('camera_take'),
                      label: 'Take picture',
                      busyLabel: 'Taking the picture',
                      busy: _busy,
                      onPressed: _take,
                    )
                  else if (_problem != null)
                    FilledButton(
                      key: const ValueKey('camera_back'),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Go back'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
