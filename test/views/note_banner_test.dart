import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/views/ui/ui.dart';

void main() {
  for (final (scale, below) in [(1.0, false), (1.6, true), (2.0, true)]) {
    testWidgets('a banner fits its buttons with text at $scale', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(
              size: const Size(360, 780), textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: ListView(padding: const EdgeInsets.all(12), children: [
              NoteBanner(
                icon: Icons.auto_awesome_outlined,
                title: 'New to Trippy?',
                text: 'Plan with your AI assistant.',
                action: Wrap(spacing: 8, children: [
                  TextButton(onPressed: () {}, child: const Text('Show me')),
                  TextButton(onPressed: () {}, child: const Text('No, thanks')),
                ]),
              ),
            ]),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      final text = tester.getRect(find.text('Plan with your AI assistant.'));
      final button = tester.getRect(find.text('Show me'));
      expect(button.top >= text.bottom, below);
      if (below) expect(text.width, greaterThan(200));
    });
  }
}
