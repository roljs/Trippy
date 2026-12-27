// Tries on an Android phone or emulator how Trippy reads a passport, with the
// specimen of ICAO 9303. No real passport is needed.
//
//   flutter build apk --debug -t test/e2e/passport_reader_app.dart
//   adb install build/app/outputs/flutter-apk/app-debug.apk
//   adb logcat -s flutter     prints PASSPORT PASS or FAIL
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/services/documents/document_vault.dart';
import 'package:trippy/services/documents/passport_reader.dart';
import 'package:trippy/views/documents/document_camera.dart';

const _lines = [
  'P<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<',
  'L898902C36UTO7408122F1204159ZE184226B<<<<<10',
];

/// A page as wide as a picture of a phone, with [lines] at the bottom
Future<Uint8List> _page(List<String> lines) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(const Color(0xFFF2EFE6), BlendMode.src);
  void write(String text, double x, double y, double size, String family) =>
      TextPainter(
        text: TextSpan(
            text: text,
            style: TextStyle(
                color: const Color(0xFF111111),
                fontSize: size,
                fontFamily: family)),
        textDirection: TextDirection.ltr,
      )
        ..layout()
        ..paint(canvas, Offset(x, y));
  write('PASSPORT  UTOPIA', 120, 100, 60, 'sans-serif');
  write('ERIKSSON\nANNA MARIA\n12 AUG 1974', 900, 300, 50, 'sans-serif');
  for (final (i, line) in lines.indexed) {
    write(line, 100, 1200 + i * 110, 73, 'monospace');
  }
  final image = await recorder.endRecording().toImage(2160, 1520);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!
      .buffer
      .asUint8List();
}

/// Saves a passport as the app does for trips without a connection
Future<void> _offlineCopies(Uint8List page) async {
  final vault = DocumentVault.create();
  final passport = TravelDocument(
      id: 'specimen',
      tripId: 'trip',
      kind: TravelDocumentKind.passport,
      updatedAt: DateTime.now());
  await vault.save(passport, (
    secrets: (number: 'L898902C3', birthDate: DateTime(1974, 8, 12)),
    file: page,
  ));
  final back = await DocumentVault.create().read('trip', 'specimen');
  final folder = await getApplicationSupportDirectory();
  var readable = 0, files = 0;
  for (final f in folder.parent.listSync(recursive: true)) {
    if (f is! File || f.path.contains('/lib/')) continue;
    // This program itself has the specimen in it
    if (f.path.endsWith('kernel_blob.bin')) continue;
    final text = latin1.decode(await f.readAsBytes());
    if (text.contains('L898902C3') || text.startsWith('\x89PNG')) {
      debugPrint('PASSPORT readable: ${f.path}');
      readable++;
    }
    if (f.path.contains('specimen')) files++;
  }
  debugPrint('PASSPORT ${back?.secrets.number == 'L898902C3' && listEquals(back?.file, page) ? 'PASS' : 'FAIL'} saved and read again');
  debugPrint('PASSPORT ${readable == 0 && files == 1 ? 'PASS' : 'FAIL'} '
      'only encrypted: $files saved, $readable readable');
  await vault.clear();
  final gone = await vault.read('trip', 'specimen');
  debugPrint('PASSPORT ${gone == null && (await vault.saved()).isEmpty ? 'PASS' : 'FAIL'} cleared');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const reader = PassportReader();
  final watch = Stopwatch()..start();
  final page = await _page(_lines);
  debugPrint('PASSPORT text: '
      '${await PassportReader.channel.invokeListMethod<String>('lines', page)}');
  final found = await reader.read(page);
  final isRight = found?.number == 'L898902C3' &&
      found?.fullName == 'Anna Maria Eriksson' &&
      found?.birthDate == DateTime(1974, 8, 12) &&
      found?.validUntil == DateTime(2012, 4, 15);
  debugPrint('PASSPORT ${isRight ? 'PASS' : 'FAIL'} $found, '
      '${watch.elapsedMilliseconds} ms');
  // A wrong digit, and something that is no picture
  final wrong =
      await reader.read(await _page([_lines[0], _lines[1].replaceAll('740', '741')]));
  debugPrint('PASSPORT ${wrong == null ? 'PASS' : 'FAIL'} a wrong digit');
  final none = await reader.read(Uint8List.fromList([1, 2, 3]));
  debugPrint('PASSPORT ${none == null ? 'PASS' : 'FAIL'} no picture');
  await _offlineCopies(page);
  runApp(MaterialApp(
    theme: AppTheme.light,
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () async {
              final taken =
                  await DocumentCamera.open(context, ofPassport: true);
              debugPrint('PASSPORT picture: ${taken?.bytes.length} bytes');
            },
            child: const Text('Camera'),
          ),
        ),
      ),
    ),
  ));
}
