import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The server is built from a part of this project, without Flutter. A file or
/// package that is missing there would only show when it is released.
void main() {
  final recipe =
      File('Dockerfile').readAsStringSync().replaceAll('\r\n', '\n');
  final programs = [
    for (final m
        in RegExp(r'dart compile exe (\S+)').allMatches(recipe))
      m[1]!,
  ];
  final copied = [
    for (final m
        in RegExp(r'^COPY (?!--from)(\S+)', multiLine: true).allMatches(recipe))
      m[1]!,
  ];
  final packages = {
    for (final m
        in RegExp(r'\\n  (\w+): \^').allMatches(recipe))
      m[1]!,
  };

  /// All files that [programs] need, and the packages they import
  (Set<String>, Map<String, String>) needs() {
    final files = <String>{};
    final from = <String, String>{};
    final open = [...programs];
    final directive = RegExp(r"^(?:import|export|part)\s[^;]*;", multiLine: true);
    while (open.isNotEmpty) {
      final file = open.removeLast();
      if (!files.add(file)) continue;
      final text = File(file).readAsStringSync();
      for (final found in directive.allMatches(text)) {
        // Conditional imports name several
        for (final m in RegExp("'([^']+)'").allMatches(found[0]!)) {
          final uri = Uri.parse(m[1]!);
          if (uri.scheme == 'dart') {
            if (uri.path.startsWith('ui')) from['dart:ui'] = file;
          } else if (uri.scheme != 'package') {
            open.add(Uri.parse(file).resolveUri(uri).path);
          } else if (uri.pathSegments.first == 'trippy') {
            open.add('lib/${uri.pathSegments.skip(1).join('/')}');
          } else {
            from[uri.pathSegments.first] = file;
          }
        }
      }
    }
    return (files, from);
  }

  test('the image has the server and the daily job', () {
    expect(programs, [
      'bin/trippy_mcp_server.dart',
      'bin/tidy_travel_documents.dart',
    ]);
    for (final p in programs) {
      final name = p.substring('bin/'.length, p.length - '.dart'.length);
      expect(recipe, contains('COPY --from=build /app/$name /app/$name'));
    }
  });

  test('every file and package they need is copied', () {
    final (files, from) = needs();
    // The check itself works
    expect(files, contains('lib/core/logistics/document_checks.dart'));
    expect([
      for (final f in files)
        if (!copied.any((c) => c.endsWith('/') ? f.startsWith(c) : f == c)) f,
    ], isEmpty);
    expect({
      for (final MapEntry(:key, :value) in from.entries)
        if (!packages.contains(key)) key: value,
    }, isEmpty);
  });
}
