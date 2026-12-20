import 'dart:math';

class CodeGenerator {
  static const _chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // No O, 0, 1, I to avoid confusion

  /// Generates a human-friendly invite code that cannot be guessed, such as
  /// "TRIP-7K9XM4QP".
  static String generateInviteCode({String prefix = 'TRIP'}) {
    final random = Random.secure();
    final buffer = StringBuffer();
    for (int i = 0; i < 8; i++) {
      buffer.write(_chars[random.nextInt(_chars.length)]);
    }
    return '$prefix-${buffer.toString()}';
  }
}
