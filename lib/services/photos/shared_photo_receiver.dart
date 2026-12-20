import 'dart:async';
import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Receives photos sent through the phone's share sheet. The native side
/// (MainActivity on Android) copies them into the app's cache first, because
/// access to the originals ends with the share.
class SharedPhotoReceiver {
  static const channel = MethodChannel('trippy/shared_photos');

  final void Function(List<XFile> photos) onPhotos;

  SharedPhotoReceiver({required this.onPhotos}) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'photosShared') await _take();
    });
    // The share may be what started the app.
    unawaited(_take());
  }

  Future<void> _take() async {
    try {
      final shared =
          await channel.invokeListMethod<Map<Object?, Object?>>('takePending');
      onPhotos([
        for (final photo in shared ?? const [])
          XFile(photo['path']! as String, mimeType: photo['mimeType'] as String?),
      ]);
    } on MissingPluginException {
      // Not running inside the Android app, such as in tests.
    }
  }

  void dispose() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    channel.setMethodCallHandler(null);
  }
}
