import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../state/onboarding_providers.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../onboarding/assistant_coach.dart';
import '../onboarding/assistant_flow.dart';
import '../onboarding/assistants.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';

/// Whether it was used, and when
String assistantUse(ConnectedAssistant assistant, DateTime now) {
  final used = assistant.lastUsedAt;
  return used == null
      ? 'Not used yet'
      : 'Used ${DateFormatters.ago(used, now: now)}';
}

/// The assistants that may see and change the trips, with a way to end it.
class AssistantsScreen extends ConsumerWidget {
  const AssistantsScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const AssistantsScreen()));

  Future<void> _disconnect(
      BuildContext context, WidgetRef ref, ConnectedAssistant one) async {
    final agreed = await confirm(context,
        title: 'Disconnect ${one.name}?',
        text: 'It can\'t see or change your trips anymore. What it added '
            'stays. You can connect it again at any time.',
        action: 'Disconnect',
        destructive: true);
    if (!agreed || !context.mounted) return;
    await attempt(
        context, () => ref.read(mcpTokenServiceProvider).disconnect(one),
        failed: '${one.name} could not be disconnected',
        done: '${one.name} is disconnected');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(currentTimeProvider);
    final assistants = ref.watch(connectedAssistantsProvider);
    final known = ref.watch(assistantsProvider).value;
    final list =
        knownAs(assistants.value ?? const <ConnectedAssistant>[], known);
    return PageFrame(
      key: const ValueKey('assistants_screen'),
      title: 'Assistants',
      body: assistants.hasError && !assistants.hasValue
          ? EmptyState.failed(
              what: 'Your assistants',
              onRetry: () => ref.invalidate(connectedAssistantsProvider))
          : PageList(maxWidth: 620, children: [
              // A connection or test that was left before the end
              const AssistantResumeCard(),
              if (assistants.isLoading && !assistants.hasValue)
                const LinearProgressIndicator()
              else if (list.isEmpty)
                const NoteBanner(
                  icon: Icons.smart_toy_outlined,
                  title: 'No assistant is connected',
                  text: 'Connect the one you already use. It can then plan '
                      'and change your trips when you ask it to.',
                )
              else
                RowBlock(children: [
                  for (final one in list)
                    RowEntry(
                      key: ValueKey('assistant_connection_${one.id}'),
                      icon: Icons.smart_toy_outlined,
                      title: one.name,
                      subtitle: [
                        if (one.connectedAt case final at?)
                          'Connected ${DateFormatters.ago(at, now: now)}',
                        if (one.lastUsedAt case final at?)
                          'used ${DateFormatters.ago(at, now: now)}',
                        ?sharedUse(one.name, known),
                        if (one.signsInAs case final other?)
                          'signs in as $other',
                      ].join(' · '),
                      subtitleLines: 3,
                      end: TextButton(
                        style: dangerTextButton(context),
                        onPressed: () => _disconnect(context, ref, one),
                        child: const Text('Disconnect'),
                      ),
                    ),
                ]),
              FilledButton.icon(
                key: const ValueKey('connect_assistant'),
                onPressed: () => AssistantFlow.open(context, fresh: true),
                icon: const Icon(Icons.add_rounded),
                label: Text(
                    list.isEmpty ? 'Connect an assistant' : 'Connect another'),
              ),
              RowBlock(children: [
                RowEntry(
                  key: const ValueKey('things_to_ask'),
                  icon: Icons.chat_bubble_outline_rounded,
                  title: 'Things to ask',
                  subtitle: 'Ideas for planning and changing trips',
                  onTap: () => showEditor<void>(
                      context, (_) => const ThingsToAskSheet()),
                ),
                RowEntry(
                  key: const ValueKey('access_keys'),
                  icon: Icons.key_rounded,
                  title: 'Access keys',
                  subtitle: 'For tools that can\'t sign in',
                  onTap: () => AccessKeysScreen.open(context),
                ),
              ]),
            ]),
    );
  }
}

/// Requests to copy
class ThingsToAskSheet extends StatelessWidget {
  const ThingsToAskSheet({super.key});

  @override
  Widget build(BuildContext context) => SheetFrame(
        title: 'Things to ask',
        children: [
          Text('Copy one, then paste it in your assistant.',
              style: TideText.body.copyWith(color: context.tide.inkMuted)),
          RowBlock(children: [
            for (final (title, text) in thingsToAsk)
              RowEntry(
                title: title,
                subtitle: '“$text”',
                subtitleLines: 4,
                onTap: () =>
                    copyText(context, text, message: 'Copied. Now paste it '
                        'in your assistant.'),
                end: Icon(Icons.copy_rounded,
                    size: 20, color: context.tide.inkMuted),
              ),
          ]),
        ],
      );
}

/// The exception: keys for tools that cannot sign in
class AccessKeysScreen extends ConsumerWidget {
  const AccessKeysScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const AccessKeysScreen()));

  Future<void> _remove(
      BuildContext context, WidgetRef ref, ConnectedAssistant key,
      {required bool ended}) async {
    final agreed = ended ||
        await confirm(context,
            title: 'End ${key.name}?',
            text: 'Tools with this key lose access to your trips at once. '
                'This can\'t be undone.',
            action: 'End key',
            destructive: true);
    if (!agreed || !context.mounted) return;
    await attempt(
        context, () => ref.read(mcpTokenServiceProvider).disconnect(key),
        failed: 'The key could not be removed',
        done: ended ? 'Key removed' : '${key.name} has ended');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(currentTimeProvider);
    final keys = ref.watch(accessKeysProvider);
    final list = keys.value ?? const <ConnectedAssistant>[];
    return PageFrame(
      key: const ValueKey('access_keys_screen'),
      title: 'Access keys',
      body: keys.hasError && !keys.hasValue
          ? EmptyState.failed(
              what: 'Your keys',
              onRetry: () => ref.invalidate(accessKeysProvider))
          : PageList(maxWidth: 620, children: [
              Text(
                  'Most assistants sign in and need no key. Use one only for a '
                  'tool that has a field for keys or headers in its settings.',
                  style:
                      TideText.body.copyWith(color: context.tide.inkMuted)),
              if (list.isNotEmpty)
                RowBlock(children: [
                  for (final key in list)
                    _row(context, ref, key, now, key.hasEnded(now)),
                ]),
              FilledButton.icon(
                key: const ValueKey('new_access_key'),
                onPressed: () =>
                    showEditor<void>(context, (_) => const NewAccessKeySheet()),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New access key'),
              ),
            ]),
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, ConnectedAssistant key,
          DateTime now, bool ended) =>
      RowEntry(
        key: ValueKey('access_key_${key.id}'),
        leading: Icon(ended ? Icons.key_off_rounded : Icons.key_rounded,
            size: 22,
            color: ended ? context.tide.inkMuted : context.tide.ink),
        title: key.name,
        subtitle: ended
            ? 'Ended. It no longer works.'
            : [
                assistantUse(key, now),
                if (key.endsAt case final at?)
                  'ends ${DateFormatters.fullDate.format(at)}',
              ].join(' · '),
        end: TextButton(
          style: dangerTextButton(context),
          onPressed: () => _remove(context, ref, key, ended: ended),
          child: Text(ended ? 'Remove' : 'End'),
        ),
      );
}

class NewAccessKeySheet extends ConsumerStatefulWidget {
  const NewAccessKeySheet({super.key});

  @override
  ConsumerState<NewAccessKeySheet> createState() => _NewAccessKeySheetState();
}

class _NewAccessKeySheetState extends ConsumerState<NewAccessKeySheet> {
  static const _choices = {30: '30 days', 90: '90 days', 365: '1 year'};
  final _name = TextEditingController();
  int _days = 90;
  bool _busy = false;
  String? _error;
  McpAccessToken? _created;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final typed = _name.text.trim();
      final created = await ref.read(mcpTokenServiceProvider).create(
            userId: ref.read(currentUserIdProvider),
            name: typed.isEmpty ? 'My tool' : typed,
            validFor: Duration(days: _days),
          );
      if (mounted) setState(() => _created = created);
    } catch (e) {
      debugPrint('Could not create a key: $e');
      if (mounted) {
        setState(() => _error =
            'The key couldn\'t be created. Check that you are online, then '
                'try again.');
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final created = _created;
    return SheetFrame(
      title: 'New access key',
      footer: created == null
          ? BusyButton(
              key: const ValueKey('create_access_key'),
              label: 'Create key',
              busyLabel: 'Creating',
              busy: _busy,
              onPressed: _create)
          : FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done')),
      children: [
        const NoteBanner(
          icon: Icons.warning_amber_rounded,
          tone: NoteTone.warn,
          title: 'Not for a chat',
          text: 'Paste this key only into a tool\'s settings, in a field for '
              'keys or headers. Never into a conversation.',
        ),
        if (created == null) ...[
          TextField(
            key: const ValueKey('access_key_name'),
            controller: _name,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'My laptop tool',
                counterText: ''),
          ),
          Builder(
            builder: (context) => ChoiceField(
              label: 'Ends after',
              value: _choices[_days],
              onTap: () => showActions(context, title: 'Ends after', [
                for (final MapEntry(key: days, value: text)
                    in _choices.entries)
                  MenuAction(Icons.event_outlined, text,
                      () => setState(() => _days = days),
                      checked: days == _days),
              ]),
            ),
          ),
          if (_error != null)
            NoteBanner(
                icon: Icons.wifi_off_rounded,
                tone: NoteTone.bad,
                title: 'No key yet',
                text: _error),
        ] else ...[
          TintPanel(
            icon: Icons.key_rounded,
            title: 'Your key',
            end: 'Shown once',
            children: [
              PanelPart(
                child: Text('${created.token.substring(0, 14)}••••••••••••',
                    style: TideText.subhead),
              ),
              OutlinedButton.icon(
                key: const ValueKey('copy_access_key'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: created.token));
                  if (context.mounted) showMessage(context, 'Key copied');
                },
                icon: const Icon(Icons.copy_rounded, size: 20),
                label: const Text('Copy key'),
              ),
            ],
          ),
          Text(
              'Address: ${McpTokenService.address}\n'
              'Send the key as the header “Authorization: Bearer” followed by '
              'the key.',
              style:
                  TideText.detail.copyWith(color: context.tide.inkMuted)),
        ],
      ],
    );
  }
}
