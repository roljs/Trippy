import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('trippy/share');

/// Opens the phone's share menu with [text]. False where there is none, so
/// the caller can copy it instead.
Future<bool> shareText(String text, {String? subject}) async {
  if (defaultTargetPlatform != TargetPlatform.android) return false;
  try {
    return await _channel.invokeMethod<bool>(
            'text', {'text': text, 'subject': subject}) ??
        false;
  } catch (e) {
    debugPrint('Could not open the share menu: $e');
    return false;
  }
}
