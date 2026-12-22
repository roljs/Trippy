import 'package:flutter/material.dart';

import '../../core/utils/attachment_upload_helper.dart';
import '../../models/models.dart';
import '../ui/ui.dart';
import 'attachment_card.dart';

/// Saves one added or changed attachment; [replaces] is its previous entry.
typedef SaveAttachment = Future<void> Function(
  String attachment, {
  String? replaces,
  AttachmentMeta? meta,
});

/// The documents and links of an item, with everything to add and change them.
class DocsAndLinksSection extends StatefulWidget {
  final List<String> links;
  final ValueChanged<List<String>> onLinksChanged;
  final List<String> attachments;
  final ValueChanged<List<String>> onAttachmentsChanged;
  final String? tripId;

  /// Whether the user may add files to the trip, which its viewers may not.
  final bool canUpload;

  /// Whether links and documents can be added, changed and removed.
  final bool canEdit;

  /// Saves uploads, names, types and pins right away. Null as long as the item
  /// itself is not saved: they are then saved together with it.
  final SaveAttachment? onSaveAttachment;

  /// Set for documents with a type and a pin.
  final ValueChanged<Map<String, AttachmentMeta>>? onAttachmentMetaChanged;
  final Map<String, AttachmentMeta> attachmentMeta;
  final AttachmentCategory defaultCategory;

  const DocsAndLinksSection({
    super.key,
    required this.links,
    required this.onLinksChanged,
    required this.attachments,
    required this.onAttachmentsChanged,
    this.tripId,
    this.canUpload = true,
    this.canEdit = true,
    this.onSaveAttachment,
    this.onAttachmentMetaChanged,
    this.attachmentMeta = const {},
    this.defaultCategory = AttachmentCategory.other,
  });

  @override
  State<DocsAndLinksSection> createState() => _DocsAndLinksSectionState();
}

class _DocsAndLinksSectionState extends State<DocsAndLinksSection> {
  String? _uploading;
  ({String title, String text})? _failure;

  Future<void> _addLink() async {
    final entry = await _editNamedEntry(
      context,
      title: 'Add link',
      targetLabel: 'Link',
      targetHint: 'https://…',
      action: 'Add',
      targetFirst: true,
    );
    if (entry != null) widget.onLinksChanged([...widget.links, entry]);
  }

  Future<void> _editLink(int index) async {
    final entry = await _editNamedEntry(
      context,
      title: 'Edit link',
      targetLabel: 'Link',
      targetHint: 'https://…',
      action: 'Save',
      current: widget.links[index],
    );
    if (entry != null) {
      widget.onLinksChanged([...widget.links]..[index] = entry);
    }
  }

  void _removeLink(int index) {
    final before = widget.links;
    widget.onLinksChanged([...before]..removeAt(index));
    showMessage(context,
        '${AttachmentUploadHelper.formatLinkLabel(before[index])} removed',
        action: 'Undo', onAction: () {
      if (mounted) widget.onLinksChanged(before);
    });
  }

  Future<void> _addByAddress() async {
    final entry = await _editNamedEntry(
      context,
      title: 'Add by address',
      targetLabel: 'File name or address',
      targetHint: 'Voucher.pdf or https://…',
      action: 'Add',
    );
    if (entry != null) {
      widget.onAttachmentsChanged([...widget.attachments, entry]);
    }
  }

  Future<void> _editAttachment(int index) async {
    final current = widget.attachments[index];
    final entry = await _editNamedEntry(
      context,
      title: 'Rename document',
      targetLabel: 'File name or address',
      action: 'Save',
      current: AttachmentUploadHelper.extractFriendlyName(current) == null
          ? AttachmentUploadHelper.encodeNamedEntry(
              urlOrPath: current,
              friendlyName:
                  AttachmentUploadHelper.formatAttachmentLabel(current))
          : current,
    );
    if (entry == null || entry == current || !mounted) return;
    widget.onAttachmentsChanged([...widget.attachments]..[index] = entry);
    AttachmentMeta? meta;
    // A new address is a new key: take the type and pin along.
    if (widget.attachmentMeta.containsKey(AttachmentMeta.keyFor(current))) {
      meta = widget.attachmentMeta.of(current);
      widget.onAttachmentMetaChanged
          ?.call(widget.attachmentMeta.withMeta(entry, meta));
    }
    _saveChange(entry, replaces: current, meta: meta);
  }

  Future<void> _removeAttachment(int index) async {
    final attachment = widget.attachments[index];
    if (!await confirm(
      context,
      title: 'Remove '
          '${AttachmentUploadHelper.formatAttachmentLabel(attachment)}?',
      text: 'It is taken off this item when you save.',
      action: 'Remove',
      destructive: true,
    )) {
      return;
    }
    if (!mounted) return;
    widget.onAttachmentsChanged(
        [for (final a in widget.attachments) if (a != attachment) a]);
  }

  /// Null when there is nothing to save to yet, false when it failed.
  Future<bool?> _save(
    String attachment, {
    String? replaces,
    AttachmentMeta? meta,
  }) async {
    final save = widget.onSaveAttachment;
    if (save == null) return null;
    try {
      await save(attachment, replaces: replaces, meta: meta)
          .timeout(const Duration(seconds: 15));
      return true;
    } catch (e) {
      debugPrint('Could not save an attachment: $e');
      return false;
    }
  }

  Future<void> _saveChange(
    String attachment, {
    String? replaces,
    AttachmentMeta? meta,
  }) async {
    if (await _save(attachment, replaces: replaces, meta: meta) == false &&
        mounted) {
      setState(() => _failure = (
            title: 'This change is not saved yet',
            text: 'Use the save button to try again.'
          ));
    }
  }

  void _onMetaChanged(Map<String, AttachmentMeta> updated) {
    final before = widget.attachmentMeta;
    widget.onAttachmentMetaChanged!(updated);
    for (final attachment in widget.attachments) {
      if (updated.of(attachment) != before.of(attachment)) {
        _saveChange(attachment, meta: updated.of(attachment));
      }
    }
  }

  Future<void> _upload({bool photo = false}) => _attach(
        ({tripId}) => AttachmentUploadHelper.pickAndUploadFile(
            tripId: tripId, photo: photo),
        status: photo ? 'Adding your photo' : 'Adding your file',
      );

  Future<void> _paste() => _attach(
        AttachmentUploadHelper.pasteAndUploadImage,
        status: 'Adding the copied image',
        ifNothing: 'There is no copied image. Copy one first.',
      );

  Future<void> _attach(
    Future<String?> Function({String? tripId}) upload, {
    required String status,
    String? ifNothing,
  }) async {
    setState(() {
      _uploading = status;
      _failure = null;
    });
    try {
      final url = await upload(tripId: widget.tripId);
      if (!mounted) return;
      setState(() => _uploading = null);
      if (url == null || url.isEmpty) {
        if (ifNothing != null) showMessage(context, ifNothing);
        return;
      }
      final defaultName = AttachmentUploadHelper.formatAttachmentLabel(url);
      final entry = AttachmentUploadHelper.encodeNamedEntry(
        urlOrPath: url,
        friendlyName: defaultName,
      );
      widget.onAttachmentsChanged([...widget.attachments, entry]);
      // Saved before asking for a name, so that the file is safe by then.
      final saving = _save(entry);
      final name = await showDialog<String>(
          context: context, builder: (_) => _NameDialog(defaultName));
      var isSaved = await saving;
      if (!mounted) return;
      if (name != null && name.isNotEmpty && name != defaultName) {
        final named = AttachmentUploadHelper.encodeNamedEntry(
          urlOrPath: url,
          friendlyName: name,
        );
        widget.onAttachmentsChanged(
            [for (final a in widget.attachments) a == entry ? named : a]);
        isSaved = await _save(named, replaces: entry);
        if (!mounted) return;
      }
      if (isSaved == false) {
        setState(() => _failure = (
              title: 'The file is attached, but not saved yet',
              text: 'Use the save button to try again.'
            ));
      } else {
        showMessage(
            context,
            isSaved == true
                ? 'File attached and saved'
                : 'File attached. It will be saved together with the rest.');
      }
    } catch (e) {
      if (!mounted) return;
      final name = e is AttachmentUploadException ? e.fileName : null;
      setState(() => _failure =
          (title: '${name ?? 'The file'} wasn\'t added', text: '$e'));
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  Future<void> _openLink(String link) async {
    final target = AttachmentUploadHelper.extractUrlOrPath(link);
    final opened = await AttachmentUploadHelper.openLink(
        AttachmentUploadHelper.isUrl(target) ? target : 'https://$target');
    if (!opened && mounted) {
      showMessage(context, 'This link couldn\'t be opened.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final canAdd = widget.canEdit && widget.canUpload;
    final muted = TideText.body.copyWith(color: context.tide.inkMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_failure case final failure?) ...[
          Semantics(
            liveRegion: true,
            child: NoteBanner(
              key: const ValueKey('docs_failure'),
              icon: Icons.error_outline_rounded,
              tone: NoteTone.bad,
              title: failure.title,
              text: failure.text,
              action: IconButton(
                tooltip: 'Dismiss',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(() => _failure = null),
              ),
            ),
          ),
          const SizedBox(height: TideSpace.s3),
        ],
        TintPanel(
          icon: Icons.attach_file_rounded,
          title: 'Documents',
          children: [
            if (widget.attachments.isNotEmpty)
              AttachmentCardGrid(
                attachments: widget.attachments,
                attachmentMeta: widget.attachmentMeta,
                defaultCategory: widget.defaultCategory,
                onMetaChanged:
                    widget.canEdit && widget.onAttachmentMetaChanged != null
                        ? _onMetaChanged
                        : null,
                onRename: widget.canEdit ? _editAttachment : null,
                onRemove: widget.canEdit ? _removeAttachment : null,
              )
            else if (!canAdd)
              PanelPart(child: Text('No documents here.', style: muted)),
            if (_uploading != null)
              PanelPart(
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(_uploading!, style: TideText.bodyStrong),
                      const SizedBox(height: TideSpace.s2),
                      const LinearProgressIndicator(),
                    ],
                  ),
                ),
              )
            else if (canAdd)
              PanelPart(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ButtonRow(children: [
                      OutlinedButton.icon(
                        key: const ValueKey('attachment_photo_button'),
                        onPressed: () => _upload(photo: true),
                        icon: const Icon(Icons.photo_outlined),
                        label: const Text('Add photo'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('attachment_upload_button'),
                        onPressed: _upload,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add file'),
                      ),
                    ]),
                    const SizedBox(height: TideSpace.s1),
                    ButtonRow(children: [
                      TextButton(
                        key: const ValueKey('attachment_paste_button'),
                        onPressed: _paste,
                        child: const Text('Paste image'),
                      ),
                      TextButton(
                        key: const ValueKey('attachment_address_button'),
                        onPressed: _addByAddress,
                        child: const Text('By address'),
                      ),
                    ]),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: TideSpace.s3),
        TintPanel(
          icon: Icons.link_rounded,
          title: 'Links',
          children: [
            PanelPart(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, link) in widget.links.indexed)
                    _linkRow(i, link),
                  if (widget.links.isEmpty && !widget.canEdit)
                    Padding(
                      padding: const EdgeInsets.all(TideSpace.s4),
                      child: Text('No links here.', style: muted),
                    ),
                  if (widget.canEdit)
                    Padding(
                      padding: const EdgeInsets.all(TideSpace.s3),
                      child: OutlinedButton.icon(
                        key: const ValueKey('add_link_button'),
                        onPressed: _addLink,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Add link'),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _linkRow(int index, String link) {
    final label = AttachmentUploadHelper.formatLinkLabel(link);
    final host =
        Uri.tryParse(AttachmentUploadHelper.extractUrlOrPath(link))?.host;
    return RowEntry(
      key: ValueKey('link_$index'),
      padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
      icon: Icons.link_rounded,
      title: label,
      subtitle: host == label ? null : host,
      subtitleLines: 1,
      onTap: () => _openLink(link),
      end: !widget.canEdit
          ? null
          : ActionsButton(
              key: ValueKey('link_menu_$index'),
              tooltip: 'More for $label',
              title: label,
              actions: [
                MenuAction(
                    Icons.open_in_new_rounded, 'Open', () => _openLink(link)),
                MenuAction(
                    Icons.edit_outlined, 'Edit', () => _editLink(index)),
                MenuAction(Icons.delete_outline_rounded, 'Remove',
                    () => _removeLink(index),
                    destructive: true),
              ],
            ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  final String initial;
  const _NameDialog(this.initial);

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial)
    ..selection =
        TextSelection(baseOffset: 0, extentOffset: widget.initial.length);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _name.text.trim());

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Name this document'),
        content: TextField(
          controller: _name,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          decoration: const InputDecoration(
              labelText: 'Name', hintText: 'Such as Boarding pass'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Keep as it is')),
          FilledButton(onPressed: _submit, child: const Text('Save name')),
        ],
      );
}

/// Asks for a name and an address. Null if it is canceled.
Future<String?> _editNamedEntry(
  BuildContext context, {
  required String title,
  required String targetLabel,
  String? targetHint,
  required String action,
  String? current,
  bool targetFirst = false,
}) =>
    showDialog<String>(
      context: context,
      builder: (context) => _NamedEntryDialog(
          title: title,
          targetLabel: targetLabel,
          targetHint: targetHint,
          action: action,
          current: current ?? '',
          targetFirst: targetFirst),
    );

class _NamedEntryDialog extends StatefulWidget {
  final String title, targetLabel, action, current;
  final String? targetHint;
  final bool targetFirst;

  const _NamedEntryDialog(
      {required this.title,
      required this.targetLabel,
      required this.targetHint,
      required this.action,
      required this.current,
      required this.targetFirst});

  @override
  State<_NamedEntryDialog> createState() => _NamedEntryDialogState();
}

class _NamedEntryDialogState extends State<_NamedEntryDialog> {
  late final _name = TextEditingController(
      text: AttachmentUploadHelper.extractFriendlyName(widget.current));
  late final _target = TextEditingController(
      text: AttachmentUploadHelper.extractUrlOrPath(widget.current));
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  void _submit() {
    if (_target.text.trim().isEmpty) {
      setState(() => _error = 'Fill this in to go on.');
      return;
    }
    Navigator.pop(
        context,
        AttachmentUploadHelper.encodeNamedEntry(
            urlOrPath: _target.text, friendlyName: _name.text));
  }

  @override
  Widget build(BuildContext context) {
    final target = TextField(
      key: const ValueKey('entry_target_field'),
      controller: _target,
      autofocus: widget.targetFirst,
      keyboardType: TextInputType.url,
      autocorrect: false,
      decoration: InputDecoration(
          labelText: widget.targetLabel,
          hintText: widget.targetHint,
          errorText: _error),
    );
    final name = TextField(
      key: const ValueKey('entry_name_field'),
      controller: _name,
      autofocus: !widget.targetFirst,
      decoration: const InputDecoration(
          labelText: 'Name', hintText: 'Such as Boarding pass'),
    );
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          widget.targetFirst ? target : name,
          const SizedBox(height: TideSpace.s3),
          widget.targetFirst ? name : target,
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: Text(widget.action)),
      ],
    );
  }
}
