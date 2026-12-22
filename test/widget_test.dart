import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/main.dart';
import 'package:trippy/views/day_planner/day_planner_view.dart';
import 'package:trippy/views/logistics/widgets/day_column_widget.dart';

void main() {
  testWidgets('Trippy app loads and renders navigation scaffold with Day Planner default', (WidgetTester tester) async {
    // Increase test surface size so horizontal and vertical widgets layout cleanly
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const ProviderScope(
        child: TrippyApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Verify top bar and bottom nav exist
    expect(find.text('Japan Odyssey: Tokyo & Kyoto'), findsOneWidget);
    expect(find.text('Day'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('nav_itinerary')),
        findsOneWidget);
    expect(find.text('Plans'), findsOneWidget);
    expect(find.text('Trips'), findsOneWidget);

    // Verify DayPlannerView is rendered as the first and default view
    expect(find.byType(DayPlannerView), findsOneWidget);

    // Switch to Itinerary tab
    await tester.tap(find.byKey(const ValueKey('nav_itinerary')));
    await tester.pumpAndSettle();

    // Verify day columns and stay bridges render
    expect(find.byType(DayColumnWidget), findsWidgets);
    expect(find.byKey(const ValueKey('board_start')), findsOneWidget);
    expect(find.byKey(const ValueKey('board_finish')), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('Finish'), findsOneWidget);

    // Verify hotel stay bridge text and night segmentation
    expect(find.text('Grand Hyatt Tokyo'), findsOneWidget);
    expect(find.textContaining('2 nights'), findsWidgets);
    expect(find.text('Night 1, Tokyo'), findsWidgets);
    expect(find.text('Night 2, Tokyo'), findsWidgets);

    // Verify day locations render in day headers
    expect(find.textContaining('Japan'), findsWidgets);
    expect(find.textContaining('Tokyo'), findsWidgets);

    // Plans has flights, stays and activities
    await tester.tap(find.byKey(const ValueKey('nav_plans')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flights'));
    await tester.pumpAndSettle();

    expect(find.textContaining('All Nippon Airways'), findsOneWidget);
    expect(find.textContaining('Japan Airlines'), findsOneWidget);

    // Tap on Stays tab
    await tester.tap(find.text('Stays'));
    await tester.pumpAndSettle();

    expect(find.text('Grand Hyatt Tokyo'), findsOneWidget);
    expect(find.text('The Celestine Kyoto Gion'), findsOneWidget);
    expect(find.textContaining('2 nights'), findsWidgets);

    // Tap on Activities tab
    await tester.tap(find.text('Activities'));
    await tester.pumpAndSettle();

    expect(find.text('Tsukiji Outer Market Food Crawl'), findsOneWidget);
    expect(find.text('Senso-ji Temple & Asakusa Walking Tour'), findsOneWidget);

    // Tap on Trips tab
    await tester.tap(find.text('Trips'));
    await tester.pumpAndSettle();

    expect(find.text('Italian Dolce Vita: Rome, Florence & Amalfi'), findsWidgets);
    expect(
        find.byKey(const ValueKey('trip_card_actions_trip_japan_2026')),
        findsOneWidget);
  });
}
