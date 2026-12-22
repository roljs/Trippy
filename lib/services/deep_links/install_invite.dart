import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('trippy/install');

/// The invite code Google Play passed along when Trippy was installed from an
/// invite link. Given once; null after that, and everywhere but Android.
Future<String?> inviteFromInstall() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    return await _channel.invokeMethod<String>('invite');
  } catch (e) {
    debugPrint('Could not ask Google Play for an invite: $e');
    return null;
  }
}
