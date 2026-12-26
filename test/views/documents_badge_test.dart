import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/models/models.dart';
import 'package:trippy/views/common/documents_badge.dart';
import 'package:trippy/views/logistics/widgets/activity_card_widget.dart';
import 'package:trippy/views/plans/plan_parts.dart';

void main() {
  Activity activity({List<String> files = const [], List<String> links = const []}) =>
      Activity(
        id: 'a',
        tripId: 't',
        date: DateTime(2026, 12, 21),
        startTime: '10:00',
        title: 'Castle',
        attachments: files,
        links: links,
      );

  Future<void> show(WidgetTester tester, Widget child) =>
      tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: SizedBox(width: 220, child: child)),
        ),
      ));

  final clip = find.byIcon(Icons.attach_file_rounded);

  testWidgets('the board marks activities with files or links', (tester) async {
    await show(tester, ActivityCardWidget(activity: activity()));
    expect(clip, findsNothing);

    await show(
        tester, ActivityCardWidget(activity: activity(files: ['A|https://a.b/c.pdf'])));
    expect(clip, findsOneWidget);

    await show(tester, ActivityCardWidget(activity: activity(links: ['https://a.b'])));
    expect(clip, findsOneWidget);
    expect(find.textContaining('10:00'), findsOneWidget);
  });

  testWidgets('so do the plans of a flight or stay', (tester) async {
    await show(tester, LinkedPlan(activity()));
    expect(clip, findsNothing);
    await show(tester,
        LinkedPlan(activity(files: ['A|https://a.b/c.pdf'], links: ['https://a.b'])));
    expect(clip, findsOneWidget);
    expect(find.byTooltip(DocumentsBadge.text(2)), findsOneWidget);
  });
}
