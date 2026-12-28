import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/utils/passport_lines.dart';

export '../../core/utils/passport_lines.dart';

/// Reads the details of a passport from its picture, on the phone itself. The
/// picture goes to the recognition as bytes, without being written to a file.
class PassportReader {
  static const channel = MethodChannel('trippy/passport_text');

  const PassportReader();

  /// Only the Android app has the recognition
  bool get canRead => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Null if there are no details that are certain
  Future<PassportLines?> read(Uint8List picture) async {
    if (!canRead) return null;
    try {
      final lines = await channel
          .invokeListMethod<String>('lines', picture)
          .timeout(const Duration(seconds: 20));
      return readPassportLines(lines ?? const []);
    } catch (e) {
      // Never the text itself
      debugPrint('The passport could not be read: ${e.runtimeType}');
      return null;
    }
  }
}
