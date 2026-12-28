import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The app, Google Play and the App Store link to these pages. The website
/// answers unknown addresses with the app, so a missing page would not show.
void main() {
  final rewrites = [
    for (final r in (jsonDecode(File('firebase.json').readAsStringSync())
        as Map)['hosting']['rewrites'] as List)
      (r['source'] as String, r['destination'] as String),
  ];

  for (final page in ['privacy', 'delete-account']) {
    test('/$page has its own page', () {
      final own = rewrites.indexOf(('/$page', '/$page.html'));
      expect(own, isNonNegative);
      expect(own, lessThan(rewrites.indexOf(('**', '/index.html'))));

      final text = File('web/$page.html').readAsStringSync();
      expect(text, contains('mailto:'));
      expect(text, isNot(contains('**')));
      expect(text.toLowerCase(), isNot(contains('draft')));
      expect(RegExp(r'\[[^\]]*\]').hasMatch(text), isFalse,
          reason: 'nothing may be left to fill in');
    });
  }

  test('Settings opens the privacy policy', () {
    expect(
        File('lib/views/settings/settings_screen.dart').readAsStringSync(),
        contains(r"'$appWebOrigin/privacy'"));
  });
}
