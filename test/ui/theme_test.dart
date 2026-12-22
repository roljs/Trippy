import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/views/ui/ui.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

void main() {
  for (final (name, c) in [
    ('light', TideColors.light),
    ('dark', TideColors.dark)
  ]) {
    test('all text can be read in the $name theme', () {
      final pairs = <String, (Color, Color, double)>{
        for (final (where, ground) in [
          ('background', c.background),
          ('surface', c.surface),
          ('raised', c.surfaceRaised),
        ]) ...{
          'ink on $where': (c.ink, ground, 4.5),
          'muted on $where': (c.inkMuted, ground, 4.5),
          'primary on $where': (c.primary, ground, 4.5),
          'danger on $where': (c.danger, ground, 4.5),
          'border on $where': (c.lineStrong, ground, 3),
          'now on $where': (c.now, ground, 3),
        },
        'primary': (c.onPrimary, c.primary, 4.5),
        'primary pressed': (c.onPrimary, c.primaryPressed, 4.5),
        'primary tint': (c.onPrimaryTint, c.primaryTint, 4.5),
        'muted on primary tint': (c.inkMuted, c.primaryTint, 4.5),
        'header': (c.onHeader, c.header, 4.5),
        'header muted': (c.onHeaderMuted, c.header, 4.5),
        'header well': (c.onHeader, c.headerWell, 4.5),
        'header selected': (c.onHeaderSelected, c.headerSelected, 4.5),
        'danger': (c.onDanger, c.danger, 4.5),
        'danger pressed': (c.onDanger, c.dangerPressed, 4.5),
        'danger tint': (c.onDangerTint, c.dangerTint, 4.5),
        'success tint': (c.onSuccessTint, c.successTint, 4.5),
        'warning tint': (c.onWarningTint, c.warningTint, 4.5),
        'now': (c.onNow, c.now, 4.5),
        'message': (c.onMessage, c.message, 4.5),
        'message action': (c.messageAction, c.message, 4.5),
        'flight': (c.onFlight, c.flight, 4.5),
        'stay': (c.onStay, c.stay, 4.5),
        'transport': (c.onTransport, c.transport, 4.5),
        'dining': (c.onDining, c.dining, 4.5),
        'attraction': (c.onAttraction, c.attraction, 4.5),
        'entertainment': (c.onEntertainment, c.entertainment, 4.5),
        'other': (c.onOther, c.other, 4.5),
        for (final palette in PlacePalette.values) ...{
          '${palette.name} strong': (palette.on(c), palette.strong(c), 4.5),
          '${palette.name} tint': (c.ink, palette.tint(c), 4.5),
          '${palette.name} tint, muted': (c.inkMuted, palette.tint(c), 4.5),
        },
      };
      final wrong = [
        for (final MapEntry(:key, value: (text, ground, least))
            in pairs.entries)
          if (contrast(text, ground) < least)
            '$key: ${contrast(text, ground).toStringAsFixed(2)}, needs $least',
      ];
      expect(wrong, isEmpty);
    });
  }

  test('a trip has eight different city colors in each theme', () {
    for (final c in [TideColors.light, TideColors.dark]) {
      expect({for (final tone in c.cities) tone.strong}, hasLength(8));
      expect({for (final tone in c.cities) tone.tint}, hasLength(8));
    }
    expect(PlacePalette.city(8), PlacePalette.city1);
  });

  test('letters on a color of somebody else can be read', () {
    for (var hue = 0.0; hue < 360; hue += 15) {
      for (final light in [.1, .3, .5, .7, .9]) {
        final color = HSLColor.fromAHSL(1, hue, .7, light).toColor();
        expect(contrast(readableOn(color), color), greaterThan(4.5));
      }
    }
  });

  test('both themes carry their colors and the font', () {
    for (final (theme, c) in [
      (AppTheme.light, TideColors.light),
      (AppTheme.dark, TideColors.dark),
    ]) {
      expect(theme.extension<TideColors>(), c);
      expect(theme.colorScheme.primary, c.primary);
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Figtree');
    }
  });

  test('nothing in web/ replaces the assets of the build', () {
    // An old list of fonts there once hid the font of the app on the web
    expect(Directory('web/assets').existsSync(), isFalse);
  });

  test('screens take colors, sizes and corners from the theme', () {
    final raw = {
      'color': RegExp(r'\bColor\(0x|\bColor\.from|\bColors\.(?!transparent)\w'),
      'text size': RegExp(r'fontSize:\s*[\d.]'),
      'corner': RegExp(r'Radius\.circular\(\s*[1-9.]'),
    };
    String? problem(String line) {
      if (line.trimLeft().startsWith('//')) return null;
      for (final MapEntry(key: what, value: pattern) in raw.entries) {
        if (pattern.hasMatch(line)) return what;
      }
      return null;
    }

    // The check itself works
    expect(problem('color: const Color(0xFF112233)'), 'color');
    expect(problem('color: Colors.red'), 'color');
    expect(problem('fontSize: 11'), 'text size');
    expect(problem('BorderRadius.circular(7)'), 'corner');
    expect(problem('color: Colors.transparent'), isNull);

    final found = [
      for (final file in Directory('lib/views').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          for (final (i, line) in file.readAsLinesSync().indexed)
            if (problem(line) case final what?)
              '${file.path}:${i + 1} has its own $what',
    ];
    expect(found, isEmpty);
  });
}
