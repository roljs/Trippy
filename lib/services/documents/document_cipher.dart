import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';

/// AES-256-GCM for the copies of travel documents on a phone. What it seals
/// starts with 12 bytes chosen anew each time and ends with a 16-byte check.
abstract class DocumentCipher {
  /// On an iPhone only Apple's own encryption is used, as the app declares in
  /// `ITSAppUsesNonExemptEncryption`. Never fall back to [DartCipher] there.
  static DocumentCipher ofDevice() =>
      Platform.isIOS ? const AppleCipher() : const DartCipher();

  static Uint8List newKey() {
    final random = Random.secure();
    return Uint8List.fromList([for (var i = 0; i < 32; i++) random.nextInt(256)]);
  }

  /// [about] is not kept, but [open] needs the same
  Future<Uint8List> seal(Uint8List plain, Uint8List key, Uint8List about);

  /// Null if [sealed] was changed, or belongs to another key or [about]
  Future<Uint8List?> open(Uint8List sealed, Uint8List key, Uint8List about);
}

/// CryptoKit, through `ios/Runner/DocumentCipher.swift`
class AppleCipher implements DocumentCipher {
  static const channel = MethodChannel('trippy/document_cipher');

  const AppleCipher();

  @override
  Future<Uint8List> seal(
          Uint8List plain, Uint8List key, Uint8List about) async =>
      (await channel.invokeMethod<Uint8List>(
          'seal', {'data': plain, 'key': key, 'about': about}))!;

  @override
  Future<Uint8List?> open(Uint8List sealed, Uint8List key, Uint8List about) =>
      channel.invokeMethod<Uint8List>(
          'open', {'data': sealed, 'key': key, 'about': about});
}

class DartCipher implements DocumentCipher {
  const DartCipher();

  @override
  Future<Uint8List> seal(Uint8List plain, Uint8List key, Uint8List about) =>
      Isolate.run(() async {
        final box = await AesGcm.with256bits()
            .encrypt(plain, secretKey: SecretKey(key), aad: about);
        return box.concatenation();
      });

  @override
  Future<Uint8List?> open(Uint8List sealed, Uint8List key, Uint8List about) =>
      Isolate.run(() async {
        if (sealed.length < 28) return null;
        try {
          return Uint8List.fromList(await AesGcm.with256bits().decrypt(
              SecretBox.fromConcatenation(sealed,
                  nonceLength: 12, macLength: 16),
              secretKey: SecretKey(key),
              aad: about));
        } on SecretBoxAuthenticationError {
          return null;
        }
      });
}
