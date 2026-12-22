import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/utils/attachment_upload_helper.dart';
import '../ui/ui.dart';

/// The most characters of notes that can be stored
const int kNotesLimit = 5000;

final _heading = RegExp(r'^#{1,6}\s+(.+)$');
final _bullet = RegExp(r'^(\s*)[-*•]\s+(.+)$');
final _numbered = RegExp(r'^(\s*)(\d{1,3}[.)])\s+(.+)$');
final _link =
    RegExp(r'\[([^\]\n]+)\]\((https?://[^\s)]+)\)|(https?://[^\s<>]+)');

/// Notes in one paragraph, without the signs of headings and lists
String notesPreview(String notes) => notes
    .split('\n')
    .map((line) =>
        _heading.firstMatch(line)?[1] ??
        _bullet.firstMatch(line)?[2] ??
        line)
    .map((line) => line
        .replaceAllMapped(_link, (m) => m[1] ?? m[0]!)
        .trim())
    .where((line) => line.isNotEmpty)
    .join(' · ');

/// Notes as text to read. Headings, lists and links are shown as such, and
/// everything else as it was written.
class NotesText extends StatefulWidget {
  final String text;
  const NotesText(this.text, {super.key});

  @override
  State<NotesText> createState() => _NotesTextState();
}

class _NotesTextState extends State<NotesText> {
  final _taps = <TapGestureRecognizer>[];

  void _dropTaps() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _dropTaps();
    super.dispose();
  }

  TextSpan _spans(String line, TextStyle style) {
    final parts = <InlineSpan>[];
    var at = 0;
    for (final match in _link.allMatches(line)) {
      if (match.start > at) {
        parts.add(TextSpan(text: line.substring(at, match.start)));
      }
      var url = match[2] ?? match[3]!;
      var after = '';
      if (match[1] == null) {
        // The end of a sentence is not part of its link
        final trimmed = url.replaceFirst(RegExp(r'[.,;:!?)]+$'), '');
        after = url.substring(trimmed.length);
        url = trimmed;
      }
      final tap = TapGestureRecognizer()
        ..onTap = () => AttachmentUploadHelper.openLink(url);
      _taps.add(tap);
      parts.add(TextSpan(
        text: match[1] ?? url,
        recognizer: tap,
        mouseCursor: SystemMouseCursors.click,
        style: TextStyle(
            color: context.tide.primary,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline),
      ));
      if (after.isNotEmpty) parts.add(TextSpan(text: after));
      at = match.end;
    }
    if (at < line.length) parts.add(TextSpan(text: line.substring(at)));
    return TextSpan(style: style, children: parts);
  }

  @override
  Widget build(BuildContext context) {
    _dropTaps();
    final style = TideText.reading.copyWith(color: context.tide.ink);
    Widget item(String indent, String mark, String text) => Padding(
          padding: EdgeInsets.only(left: 4 + indent.length * 6, bottom: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 20),
              child: Text(mark, style: style),
            ),
            const SizedBox(width: 4),
            Expanded(child: Text.rich(_spans(text, style))),
          ]),
        );
    return SelectionArea(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, line) in widget.text.trim().split('\n').indexed)
              if (_heading.firstMatch(line) case final match?)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 12, bottom: 4),
                  child: Semantics(
                    header: true,
                    child: Text.rich(_spans(
                        match[1]!,
                        TideText.heading.copyWith(color: context.tide.ink))),
                  ),
                )
              else if (_bullet.firstMatch(line) case final match?)
                item(match[1]!, '•', match[2]!)
              else if (_numbered.firstMatch(line) case final match?)
                item(match[1]!, match[2]!, match[3]!)
              else
                Text.rich(_spans(line, style)),
          ],
        ),
      ),
    );
  }
}

/// The first lines of notes on a card, with a way to all of them.
class NotesPeek extends StatelessWidget {
  final String notes;
  final VoidCallback onOpen;
  const NotesPeek(this.notes, {super.key, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final style = TideText.body.copyWith(color: context.tide.inkMuted);
    final text = notes.trim();
    return LayoutBuilder(builder: (context, box) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
        maxLines: 3,
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
      )..layout(maxWidth: box.maxWidth);
      final cut = painter.didExceedMaxLines;
      painter.dispose();
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text,
            maxLines: 3, overflow: TextOverflow.ellipsis, style: style),
        if (cut)
          TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: onOpen,
            child: const Text('Read all notes'),
          ),
      ]);
    });
  }
}

/// What the `Notes` tab of a sheet shows.
class NotesTab extends StatelessWidget {
  final String notes;

  /// Null for those who can only read
  final VoidCallback? onEdit;

  const NotesTab({super.key, required this.notes, required this.onEdit});

  @override
  Widget build(BuildContext context) => notes.trim().isEmpty
      ? EmptyState(
          icon: Icons.notes_rounded,
          title: 'No notes yet',
          text: onEdit == null
              ? null
              : 'Keep tips, codes and anything worth remembering here.',
          actions: [
            if (onEdit != null)
              FilledButton.icon(
                key: const ValueKey('write_notes'),
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Write notes'),
              ),
          ],
        )
      : Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child:
              Align(alignment: Alignment.topLeft, child: NotesText(notes)),
        );
}

/// The button below notes. Null when there is nothing to edit yet or no right
/// to do so.
Widget? editNotesFooter(String notes, VoidCallback? onEdit) =>
    onEdit == null || notes.trim().isEmpty
        ? null
        : SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const ValueKey('edit_notes'),
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit notes'),
            ),
          );

/// Opens the full-screen editor. Returns the new notes, or null if they stay
/// as they were.
///
/// [onSave] saves them right away. Without it, as for an item that is not
/// saved yet, they are saved together with the item.
Future<String?> openNotesEditor(BuildContext context,
        {required String title,
        required String notes,
        Future<void> Function(String notes)? onSave}) =>
    Navigator.of(context, rootNavigator: true).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) =>
            NotesEditor(title: title, notes: notes, onSave: onSave),
      ),
    );

class NotesEditor extends StatefulWidget {
  final String title;
  final String notes;
  final Future<void> Function(String notes)? onSave;

  const NotesEditor(
      {super.key, required this.title, required this.notes, this.onSave});

  @override
  State<NotesEditor> createState() => _NotesEditorState();
}

class _NotesEditorState extends State<NotesEditor> {
  late final _text = TextEditingController(text: widget.notes)
    ..addListener(() => setState(() {}));
  final _focus = FocusNode();
  bool _saving = false;
  String? _error;

  bool get _changed => _text.text.trim() != widget.notes.trim();
  int get _length => _text.text.trim().length;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Starts the current line with [mark], or takes it away again.
  void _mark(String mark) {
    final value = _text.value;
    final at = value.selection.isValid
        ? value.selection.start
        : value.text.length;
    final start = at == 0 ? 0 : value.text.lastIndexOf('\n', at - 1) + 1;
    final line = value.text.substring(start);
    final old = RegExp(r'^(#{1,6}\s+|\s*[-*•]\s+|\s*\d{1,3}[.)]\s+)')
            .firstMatch(line)?[0] ??
        '';
    final now = old == mark ? '' : mark;
    _text.value = TextEditingValue(
      text: value.text.replaceRange(start, start + old.length, now),
      selection: TextSelection.collapsed(
          offset: (at + now.length - old.length)
              .clamp(start + now.length, value.text.length + now.length)),
    );
    _focus.requestFocus();
  }

  Future<void> _save() async {
    final notes = _text.text.trim();
    if (widget.onSave case final save?) {
      setState(() {
        _saving = true;
        _error = null;
      });
      try {
        await save(notes).timeout(const Duration(seconds: 20));
      } catch (e) {
        debugPrint('Could not save notes: $e');
        if (mounted) {
          setState(() {
            _saving = false;
            _error = 'Your notes could not be saved. Check your connection '
                'and try again.';
          });
        }
        return;
      }
    }
    if (mounted) Navigator.pop(context, notes);
  }

  Future<void> _leave() async {
    if (_changed &&
        !await confirm(
          context,
          title: 'Discard your changes?',
          text: 'What you wrote here is not saved yet.',
          action: 'Discard',
          cancel: 'Keep writing',
          destructive: true,
          prefersCancel: true,
        )) {
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final over = _length - kNotesLimit;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _leave();
      },
      child: Scaffold(
        backgroundColor: c.surface,
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close_rounded),
            onPressed: _leave,
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Notes'),
              if (widget.title.isNotEmpty)
                Text(widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TideText.detail.copyWith(color: c.onHeaderMuted)),
            ],
          ),
          actions: [
            TextButton(
              key: const ValueKey('save_notes'),
              style: TextButton.styleFrom(
                  foregroundColor: c.onHeader,
                  disabledForegroundColor: c.onHeaderMuted),
              onPressed: _saving || over > 0 || !_changed ? null : _save,
              child: Text(_saving
                  ? 'Saving'
                  : widget.onSave == null
                      ? 'Done'
                      : 'Save'),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          child: Column(children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(12),
                child: NoteBanner(
                    icon: Icons.error_outline_rounded,
                    tone: NoteTone.bad,
                    title: _error!),
              ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 660),
                  child: TextField(
                    key: const ValueKey('notes_field'),
                    controller: _text,
                    focusNode: _focus,
                    autofocus: true,
                    readOnly: _saving,
                    expands: true,
                    maxLines: null,
                    textAlignVertical: TextAlignVertical.top,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    inputFormatters: [_ContinuesLists()],
                    style: TideText.reading.copyWith(color: c.ink),
                    decoration: const InputDecoration(
                      hintText: 'Tips, codes, what to remember',
                      filled: false,
                      contentPadding: EdgeInsets.fromLTRB(20, 16, 20, 16),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                  color: c.surfaceRaised,
                  border: Border(top: BorderSide(color: c.line))),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Row(children: [
                IconButton(
                    tooltip: 'Heading',
                    onPressed: () => _mark('# '),
                    icon: const Icon(Icons.title_rounded)),
                IconButton(
                    tooltip: 'List',
                    onPressed: () => _mark('- '),
                    icon: const Icon(Icons.format_list_bulleted_rounded)),
                IconButton(
                    tooltip: 'Numbered list',
                    onPressed: () => _mark('1. '),
                    icon: const Icon(Icons.format_list_numbered_rounded)),
                const SizedBox(width: 8),
                Expanded(
                  child: _length < kNotesLimit * .9
                      ? const SizedBox()
                      : Semantics(
                          liveRegion: true,
                          child: Text(
                            over > 0
                                ? '$over ${over == 1 ? 'character' : 'characters'} too many'
                                : '$_length of $kNotesLimit',
                            key: const ValueKey('notes_count'),
                            textAlign: TextAlign.end,
                            style: TideText.label.copyWith(
                                color: over > 0 ? c.danger : c.inkMuted),
                          ),
                        ),
                ),
                const SizedBox(width: 8),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A new line in a list is the next entry. Twice ends the list.
class _ContinuesLists extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue before, TextEditingValue after) {
    final at = after.selection.baseOffset;
    if (after.text.length != before.text.length + 1 ||
        at < 1 ||
        after.text[at - 1] != '\n') {
      return after;
    }
    final start = at < 2 ? 0 : after.text.lastIndexOf('\n', at - 2) + 1;
    final line = after.text.substring(start, at - 1);
    final mark =
        RegExp(r'^(\s*)(?:([-*•])|(\d{1,3})([.)]))\s+').firstMatch(line);
    if (mark == null) return after;
    if (mark.end == line.length) {
      return TextEditingValue(
        text: after.text.replaceRange(start, at, ''),
        selection: TextSelection.collapsed(offset: start),
      );
    }
    final next = mark[2] != null
        ? '${mark[1]}${mark[2]} '
        : '${mark[1]}${int.parse(mark[3]!) + 1}${mark[4]} ';
    return TextEditingValue(
      text: after.text.replaceRange(at, at, next),
      selection: TextSelection.collapsed(offset: at + next.length),
    );
  }
}
