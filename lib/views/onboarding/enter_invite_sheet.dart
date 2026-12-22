import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/onboarding_providers.dart';
import '../ui/ui.dart';

/// For somebody who got an invite but installed Trippy some other way, so it
/// did not come along: the link or code they got opens it.
class EnterInviteSheet extends ConsumerStatefulWidget {
  const EnterInviteSheet({super.key});

  static Future<void> show(BuildContext context) =>
      showEditor(context, (_) => const EnterInviteSheet());

  @override
  ConsumerState<EnterInviteSheet> createState() => _EnterInviteSheetState();
}

class _EnterInviteSheetState extends ConsumerState<EnterInviteSheet> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final pasted = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    final code = inviteCodeIn(pasted);
    if (!mounted) return;
    setState(() {
      _text.text = code ?? pasted.trim();
      _error = code == null ? _notAnInvite : null;
    });
  }

  static const _notAnInvite = 'There\'s no invite link or code in this. '
      'Check what you got and try again.';

  void _find() {
    final code = inviteCodeIn(_text.text);
    if (code == null) {
      setState(() => _error = _text.text.trim().isEmpty
          ? 'Paste the link or type the code you got.'
          : _notAnInvite);
      return;
    }
    Navigator.pop(context);
    ref.read(pendingGroupInviteCodeProvider.notifier).open(code);
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
        title: 'Join with an invite',
        footer: FilledButton(
          key: const ValueKey('enter_invite_find'),
          onPressed: _find,
          child: const Text('Find it'),
        ),
        children: [
          TextField(
            key: const ValueKey('enter_invite_field'),
            controller: _text,
            autofocus: true,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            onSubmitted: (_) => _find(),
            decoration: InputDecoration(
              labelText: 'Invite link or code',
              hintText: 'Such as GRP-7K9XQ2M4',
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ActionChip(
              key: const ValueKey('enter_invite_paste'),
              avatar: const Icon(Icons.content_paste_rounded, size: 18),
              label: const Text('Paste'),
              onPressed: _paste,
            ),
          ),
        ],
      );
}
