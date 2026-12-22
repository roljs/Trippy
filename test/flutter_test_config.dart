import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_memory.dart';
import 'package:trippy/services/offline/attachment_storage/attachment_storage_platform.dart';

/// Tests measure text with the font of the app. Without it every letter is a
/// square, and rows overflow that fit on a phone.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final font = File('assets/fonts/Figtree.ttf').readAsBytesSync();
  // Roboto is what widgets use that a test shows without the theme of the app.
  for (final family in ['Figtree', 'Roboto']) {
    await (FontLoader(family)
          ..addFont(Future.value(ByteData.sublistView(font))))
        .load();
  }
  // Choices are kept in files, which tests would leave to each other
  setUp(() => AttachmentStorage.testOverride = AttachmentStorageMemory());
  await testMain();
}
