import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/views/ui/ui.dart';

Future<void> show(WidgetTester tester, Widget child,
    {double width = 360, double scale = 1, bool dark = false}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: dark ? AppTheme.dark : AppTheme.light,
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!),
    home: Scaffold(body: child),
  ));
  await tester.pump();
}

Widget samples({VoidCallback? onTap}) => SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          BusyButton(label: 'Save flight', onPressed: onTap ?? () {}),
          Wrap(spacing: 8, runSpacing: 8, children: [
            TideChip('Boarding pass', icon: Icons.attach_file, onTap: () {}),
            TideChip('Stays', outlined: true, selected: true, onTap: () {}),
            TideChip('Tickets', outlined: true, selected: false, onTap: () {}),
            const StatusBadge('Today', tone: BadgeTone.brand),
          ]),
          Segments(
              items: const {1: 'Full', 2: 'Compact', 3: 'Calendar', 4: 'Map'},
              selected: 1,
              onChanged: (_) {}),
          const GroupTitle('Tomorrow'),
          PlanCard(
            kind: PlanKind.stay,
            title: 'A guesthouse with a name that is longer than one line',
            subtitle: 'Dec 21 – 24 · 3 nights',
            chips: [TideChip('AH-20931', icon: Icons.copy, onTap: () {})],
            onTap: () {},
          ),
          RowBlock(children: [
            RowEntry(icon: Icons.home, title: 'Home', onTap: () {}),
          ]),
          const NoteBanner(
              icon: Icons.warning,
              tone: NoteTone.warn,
              title: 'You are offline',
              text: 'Changes are saved when you are back.'),
          EmptyState(
              icon: Icons.bed,
              title: 'No stays yet',
              text: 'Add where you sleep.',
              actions: [
                FilledButton(onPressed: () {}, child: const Text('Add stay')),
              ]),
          EmptyState.failed(what: 'your trips', onRetry: () {}),
          const FieldPair(
            TextField(decoration: InputDecoration(labelText: 'From')),
            TextField(decoration: InputDecoration(labelText: 'To')),
          ),
          ButtonRow(children: [
            OutlinedButton(onPressed: () {}, child: const Text('Directions')),
            OutlinedButton(onPressed: () {}, child: const Text('Website')),
          ]),
        ],
      ),
    );

void main() {
  for (final dark in [false, true]) {
    testWidgets('components are large enough and named, dark: $dark',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, samples(), dark: dark);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semantics.dispose();
    });
  }

  testWidgets('components fit at 360 with text at 200%', (tester) async {
    await show(tester, samples(), scale: 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a choice says that it is chosen', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, samples());
    expect(tester.getSemantics(find.text('Stays')),
        isSemantics(isButton: true, isSelected: true, label: 'Stays'));
    expect(tester.getSemantics(find.text('Full')),
        isSemantics(isSelected: true));
    semantics.dispose();
  });

  testWidgets('buttons work with the keyboard, but not twice while busy',
      (tester) async {
    var taps = 0;
    await show(tester, BusyButton(label: 'Save', onPressed: () => taps++));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(taps, 1);
    await show(
        tester,
        BusyButton(
            label: 'Save',
            busyLabel: 'Saving',
            busy: true,
            onPressed: () => taps++));
    await tester.tap(find.text('Saving'));
    expect(taps, 1);
  });

  testWidgets('a row without buttons takes no room', (tester) async {
    await show(tester, const Center(child: ButtonRow(children: [])));
    expect(tester.getSize(find.byType(ButtonRow)).height, 0);
    expect(tester.takeException(), isNull);
  });

  group('The bar with the system\'s buttons', bottomBarTests);

  group('Editors', () {
    Future<void> open(WidgetTester tester, double width,
        {bool Function()? hasChanges}) async {
      await show(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showEditor<void>(
                context,
                (_) => SheetFrame(
                  title: 'Edit stay',
                  hasChanges: hasChanges,
                  footer: BusyButton(label: 'Save stay', onPressed: () {}),
                  children: [
                    for (var i = 0; i < 20; i++)
                      TextField(
                          decoration: InputDecoration(labelText: 'Field $i')),
                  ],
                ),
              ),
              child: const Text('Open'),
            ),
          ),
          width: width);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    testWidgets('are a sheet on phones, with the action above the keyboard',
        (tester) async {
      await open(tester, 375);
      expect(tester.getSize(find.byType(SheetFrame)).width, 375);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('Save stay')).bottom,
          lessThanOrEqualTo(500));
      expect(find.text('Edit stay').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('are a panel at the side of wide windows', (tester) async {
      await open(tester, 1280);
      final panel = tester.getRect(find.byType(SheetFrame));
      expect(panel.width, 460);
      expect(panel.right, 1280 - TideSpace.s4);
      await tester.tapAt(const Offset(100, 400));
      await tester.pumpAndSettle();
      expect(find.byType(SheetFrame), findsNothing);

      await open(tester, 1280, hasChanges: () => true);
      await tester.tapAt(const Offset(100, 400));
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsOneWidget);
    });

    testWidgets('ask before changes are lost, in every way to leave',
        (tester) async {
      var changed = true;
      await open(tester, 375, hasChanges: () => changed);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byType(SheetFrame), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(SheetFrame), findsNothing);

      changed = false;
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(SheetFrame), findsNothing);
    });

    testWidgets('do not move when the device asks for less motion',
        (tester) async {
      late Duration motion;
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Builder(builder: (context) {
          motion = calmMotion(context);
          return const SizedBox();
        }),
      ));
      expect(motion, Duration.zero);
    });
  });
}

/// Nothing ends up under the bar with Android's buttons
void bottomBarTests() {
  const bar = 48.0;

  void withBar(WidgetTester tester) {
    tester.view.padding = const FakeViewPadding(bottom: bar);
    tester.view.viewPadding = const FakeViewPadding(bottom: bar);
  }

  testWidgets('a sheet without a footer ends above the bar', (tester) async {
    withBar(tester);
    await show(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showEditor<void>(
              context,
              (_) => const SheetFrame(title: 'About Trippy', children: [
                SizedBox(height: 40),
                Text('Licenses'),
              ]),
            ),
            child: const Text('Open'),
          ),
        ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Licenses')).bottom,
        lessThanOrEqualTo(800 - bar));
  });

  testWidgets('a long sheet scrolls its end above the bar', (tester) async {
    withBar(tester);
    await show(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showEditor<void>(
              context,
              (_) => SheetFrame(title: 'Suggestions', children: [
                for (var i = 0; i < 30; i++) Text('Idea $i'),
              ]),
            ),
            child: const Text('Open'),
          ),
        ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Idea 29'), 200,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Idea 29')).bottom,
        lessThanOrEqualTo(800 - bar));
  });

  testWidgets('a page without a footer ends above the bar', (tester) async {
    withBar(tester);
    await show(
        tester,
        const PageFrame(
          title: 'Place your photo',
          body: Align(
              alignment: Alignment.bottomCenter, child: Text('Last line')),
        ));
    expect(tester.getRect(find.text('Last line')).bottom,
        lessThanOrEqualTo(800 - bar));
  });
}
