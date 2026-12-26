import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:pdfrx/pdfrx.dart';

/// Draws the top of the first page of a PDF, where tickets and bookings say
/// what they are. Null if it cannot be shown, for example with a password.
Future<Uint8List?> drawPdfPreview(Uint8List pdf) async {
  // Wide enough for a pinned card on a phone
  const width = 900.0;
  try {
    await pdfrxFlutterInitialize();
    final document = await PdfDocument.openData(pdf, sourceName: 'preview');
    try {
      final page = document.pages.first;
      final height = width * page.height / page.width;
      final image = await page.renderForDisplay(
        fullWidth: width,
        fullHeight: height,
        width: width.round(),
        height: max(1, min(height, width).round()),
        backgroundColor: 0xffffffff,
      );
      if (image == null) return null;
      try {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        return png?.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } finally {
      await document.dispose();
    }
  } catch (e) {
    debugPrint('No preview of a PDF: ${e.runtimeType}');
    return null;
  }
}
