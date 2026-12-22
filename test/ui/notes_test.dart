import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/core/theme/app_theme.dart';
import 'package:trippy/views/common/notes_view.dart';

void main() {
  Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: Scaffold(body: child)));

  test('a preview has the text without signs', () {
    expect(
        notesPreview('# Arrival\n- Key at the bar\n2) Wifi: '
            '[Router](https://example.com/w)\n\nPlain'),
        'Arrival · Key at the bar · 2) Wifi: Router · Plain');
  });

  testWidgets('older plain notes look as they were written', (tester) async {
    await show(tester, const NotesText('Room 12\n\nCode #44, 3 - 5 PM'));
    expect(find.text('Room 12', findRichText: true), findsOneWidget);
    expect(find.text('Code #44, 3 - 5 PM', findRichText: true),
        findsOneWidget);
  });

  testWidgets('headings, lists and links are shown as such', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(
        tester,
        const NotesText('# Arrival\n- Key\n1. Door\nSee '
            'https://example.com/map. Or [menu](https://example.com/m)'));
    expect(tester.getSemantics(find.text('Arrival', findRichText: true)),
        isSemantics(isHeader: true));
    expect(find.text('•'), findsOneWidget);
    expect(find.text('1.'), findsOneWidget);
    // The period is not part of the link
    expect(
        find.text('See https://example.com/map. Or menu', findRichText: true),
        findsOneWidget);
    semantics.dispose();
  });

  group('The editor', () {
    final field = find.byKey(const ValueKey('notes_field'));
    final save = find.byKey(const ValueKey('save_notes'));
    late List<String> saved;
    late bool fails;
    String? result;

    Future<void> open(WidgetTester tester, String notes,
        {bool saves = true}) async {
      saved = [];
      fails = false;
      result = null;
      await show(
          tester,
          Builder(
              builder: (context) => TextButton(
                  onPressed: () async => result = await openNotesEditor(
                      context,
                      title: 'Alfama House',
                      notes: notes,
                      onSave: !saves
                          ? null
                          : (notes) async {
                              if (fails) throw StateError('offline');
                              saved.add(notes);
                            }),
                  child: const Text('Open'))));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    TextEditingController text(WidgetTester tester) =>
        tester.widget<TextField>(field).controller!;
    bool canSave(WidgetTester tester) =>
        tester.widget<TextButton>(save).onPressed != null;

    testWidgets('saves only changes, and says when it could not',
        (tester) async {
      await open(tester, 'Old');
      expect(canSave(tester), isFalse);
      await tester.enterText(field, 'New');
      await tester.pump();
      fails = true;
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.textContaining('could not be saved'), findsOneWidget);
      expect(text(tester).text, 'New');
      fails = false;
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(saved, ['New']);
      expect(result, 'New');
      expect(find.byType(NotesEditor), findsNothing);
    });

    testWidgets('gives the text back for an item that is not saved yet',
        (tester) async {
      await open(tester, '', saves: false);
      await tester.enterText(field, 'Later');
      await tester.pump();
      expect(find.text('Done'), findsOneWidget);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(result, 'Later');
      expect(saved, isEmpty);
    });

    testWidgets('counts near the limit and does not save beyond it',
        (tester) async {
      await open(tester, '');
      await tester.enterText(field, 'a' * 4000);
      await tester.pump();
      expect(find.byKey(const ValueKey('notes_count')), findsNothing);
      await tester.enterText(field, 'a' * kNotesLimit);
      await tester.pump();
      expect(find.text('5000 of 5000'), findsOneWidget);
      expect(canSave(tester), isTrue);
      await tester.enterText(field, 'a' * (kNotesLimit + 1));
      await tester.pump();
      expect(find.text('1 character too many'), findsOneWidget);
      expect(canSave(tester), isFalse);
    });

    testWidgets('asks before the text is lost', (tester) async {
      await open(tester, 'Old');
      await tester.enterText(field, 'New');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep writing'));
      await tester.pumpAndSettle();
      expect(find.byType(NotesEditor), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(saved, isEmpty);
    });

    testWidgets('marks lines and continues lists', (tester) async {
      await open(tester, '');
      await tester.enterText(field, 'Key');
      await tester.tap(find.byTooltip('List'));
      await tester.pump();
      expect(text(tester).text, '- Key');
      await tester.tap(find.byTooltip('Heading'));
      await tester.pump();
      expect(text(tester).text, '# Key');
      await tester.tap(find.byTooltip('Heading'));
      await tester.pump();
      expect(text(tester).text, 'Key');

      await tester.enterText(field, '1. One');
      await tester.enterText(field, '1. One\n');
      expect(text(tester).text, '1. One\n2. ');
      await tester.enterText(field, '1. One\n2. \n');
      expect(text(tester).text, '1. One\n');
    });
  });
}
