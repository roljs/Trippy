import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../services/auth/auth_service.dart';
import '../../state/assistant_flow_providers.dart';
import '../../state/onboarding_providers.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../auth/sign_in_screen.dart';
import '../common/user_account_button.dart';
import '../dashboard/trip_editor.dart';
import '../plans/plan_parts.dart';
import '../settings/assistants_screen.dart';
import '../ui/ui.dart';
import 'assistants.dart';
import 'flow_parts.dart';

part 'assistant_flow_connect.dart';
part 'assistant_flow_try.dart';

/// How long to wait before asking whether something went wrong
const _patience = Duration(minutes: 2);

/// Connects the user's assistant, then tries it out with a test trip. What is
/// waited for is noticed by itself.
class AssistantFlow extends ConsumerStatefulWidget {
  /// Starts with the choice of assistant instead of where it was left. What
  /// was left stays until another assistant is picked.
  final bool fresh;

  const AssistantFlow({super.key, this.fresh = false});

  static Future<void> open(BuildContext context, {bool fresh = false}) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => AssistantFlow(fresh: fresh)));

  @override
  ConsumerState<AssistantFlow> createState() => _AssistantFlowState();
}

/// Side steps of the first step, which are not remembered
enum _Aside { pick, none, computer }

class _AssistantFlowState extends ConsumerState<AssistantFlow> {
  _Aside? _aside;
  bool _starting = false;

  /// Runs out when nothing arrived for a while
  Timer? _waiting;
  DateTime? _waitingSince;
  bool _isLate = false;

  /// Lets several changes arrive before showing them
  Timer? _settling;
  int _arrived = 0;

  TestTrip? _trip = TestTrip.city;
  final _own = TextEditingController();
  int _change = 0;
  bool? _keepsTrip;

  AssistantProgressNotifier get _flow =>
      ref.read(assistantProgressProvider.notifier);

  /// Looks for apps again when the user comes back, say from the store
  late final _back = AppLifecycleListener(
      onResume: () => ref.invalidate(installedAssistantsProvider));

  @override
  void initState() {
    super.initState();
    _back;
    if (widget.fresh) _aside = _Aside.pick;
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  @override
  void dispose() {
    _waiting?.cancel();
    _settling?.cancel();
    _own.dispose();
    _back.dispose();
    super.dispose();
  }

  void _show(_Aside? aside) => setState(() => _aside = aside);

  /// Starts the time after which help is offered.
  void _waitFrom(DateTime since) {
    if (since == _waitingSince) return;
    _waitingSince = since;
    _waiting?.cancel();
    _isLate = false;
    final left = _patience - DateTime.now().difference(since);
    if (left <= Duration.zero) {
      _isLate = true;
    } else {
      _waiting = Timer(left, () {
        if (mounted) setState(() => _isLate = true);
      });
    }
  }

  /// Whether what is waited for has arrived
  void _look() {
    if (!mounted) return;
    final now = ref.read(assistantProgressProvider);
    if (now == null) return;
    switch (now.stage) {
      case AssistantStage.connect:
        final added = ref
            .read(connectionsProvider)
            ?.any((one) => !now.known.contains(one.id));
        if (added ?? false) {
          _aside = null;
          _flow.go(AssistantStage.connected);
        }
      case AssistantStage.trip:
        final trips = ref.read(userTripsProvider).value ?? <Trip>[];
        final added = [
          for (final trip in trips)
            if (now.sent && !now.known.contains(trip.id)) trip,
        ];
        // An assistant may plan in a test trip that is there already
        final changed = [
          for (final trip in trips)
            if (now.sent &&
                now.known.contains(trip.id) &&
                trip.isModifiedByMcp &&
                (trip.lastModifiedAt?.isAfter(now.since) ?? false) &&
                TestTrip.isTestName(trip.title))
              trip,
        ];
        if (added.isEmpty && changed.isEmpty) return;
        final trip = added
                .where((t) => TestTrip.isTestName(t.title))
                .firstOrNull ??
            added.firstOrNull ??
            changed.first;
        _arrived = 0;
        _flow.go(AssistantStage.watch, tripId: trip.id);
      case AssistantStage.change:
        final changes = ref.read(assistantChangesProvider);
        if (changes == null || changes.isEmpty) return;
        _settling?.cancel();
        _settling = Timer(const Duration(seconds: 3), _showChanges);
      default:
    }
  }

  void _showChanges() {
    if (!mounted) return;
    final now = ref.read(assistantProgressProvider);
    final day = ref.read(assistantChangesProvider)?.firstDay;
    if (now?.stage != AssistantStage.change) return;
    _flow.go(AssistantStage.changed, plans: now!.plans);
    _openTrip(now.tripId!, day);
  }

  void _openTrip(String tripId, DateTime? day) {
    ref.read(activeTripIdProvider.notifier).selectTrip(tripId);
    ref.read(navigationProvider.notifier).openDay(day);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _copy(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  Future<void> _openPage(Uri page, String name,
      {bool inBrowser = false}) async {
    if (!await ref
            .read(assistantAppsProvider)
            .openPage(page, inBrowser: inBrowser) &&
        mounted) {
      showMessage(context, '$name couldn\'t be opened. Open it yourself.');
    }
  }

  Future<void> _openApp(AssistantInfo who) async {
    if (!await ref.read(assistantAppsProvider).open(who) && mounted) {
      showMessage(context, 'Switch to ${who.called} yourself.');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(connectionsProvider, (_, _) => _look());
    ref.listen(userTripsProvider, (_, _) => _look());
    ref.listen(assistantChangesProvider, (_, _) => _look());

    final progress = ref.watch(assistantProgressProvider);
    final assistants = ref.watch(assistantsProvider);
    if (!ref.watch(canConnectAssistantProvider)) return _signIn();
    final all = assistants.value;
    if (all == null) {
      return _frame(null, assistants.hasError
          ? [
              EmptyState.failed(
                  what: 'The assistants',
                  onRetry: () => ref.invalidate(assistantsProvider)),
            ]
          : const [LinearProgressIndicator()]);
    }
    if (_aside == _Aside.none) return _noAssistant(all);
    final who = all.where((a) => a.id == progress?.assistant).firstOrNull;
    if (progress == null || who == null || _aside == _Aside.pick) {
      return _pick(all);
    }
    if (progress.sent || progress.stage == AssistantStage.connect) {
      _waitFrom(progress.since);
    }
    if (_aside == _Aside.computer) return _computer(who);
    return switch (progress.stage) {
      AssistantStage.install => _install(who),
      AssistantStage.connect => _connect(who, progress),
      AssistantStage.connected => _connected(who),
      AssistantStage.trip => _askForTrip(who, progress),
      AssistantStage.watch => _watch(who, progress),
      AssistantStage.planned ||
      AssistantStage.change ||
      AssistantStage.changed =>
        _askForChange(who, progress),
      AssistantStage.finish => _finish(who, progress),
    };
  }

  /// [step] counts from 1; null where there are no steps yet.
  Widget _frame(int? step, List<Widget> children,
          {String? title,
          String? subtitle,
          List<Widget> footer = const [],
          bool leaves = true}) =>
      PageFrame(
        key: const ValueKey('assistant_flow'),
        title: 'Plan with your AI',
        subtitle:
            subtitle ?? (step == null ? 'About 3 minutes' : 'Step $step of 3'),
        actions: [
          if (leaves)
            TextButton(
              key: const ValueKey('assistant_flow_later'),
              style: TextButton.styleFrom(
                  foregroundColor: context.tide.onHeader),
              onPressed: () => Navigator.pop(context),
              child: const Text('Later'),
            ),
        ],
        footer: footer.isEmpty
            ? null
            : Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: TideSpace.s1,
                    children: footer,
                  ),
                ),
              ),
        body: PageList(
          // A new step starts at its top
          key: ValueKey('$step $title'),
          maxWidth: 520,
          children: [
            if (step != null) StepsBar(step, 3),
            if (title != null)
              Semantics(
                  header: true, child: Text(title, style: TideText.title)),
            ...children,
          ],
        ),
      );

  Widget _muted(String text) => Text(text,
      style: TideText.body.copyWith(color: context.tide.inkMuted));

  Widget _signIn() => _frame(
        null,
        [
          _muted('Your assistant gets access to the trips of your account. '
              'Guests have none, so sign in first. Your trips stay.'),
        ],
        title: 'Sign in to connect an assistant',
        footer: [
          FilledButton(
            key: const ValueKey('assistant_flow_sign_in'),
            onPressed: () => signInWithGoogle(context, ref),
            child: const Text('Continue with Google'),
          ),
          if (AuthService.offersApple)
            AppleSignInButton(onPressed: () => signInWithApple(context, ref)),
        ],
      );

  /// The three things to do for each request, which Trippy cannot do itself
  Widget _carry(AssistantInfo who, String what, String back, {int now = 0}) =>
      NumberedSteps(now: now, [
        'Copy $what here in **Trippy**',
        'Switch to **${who.called}** yourself, paste it and send',
        'Switch back to **Trippy** $back',
      ]);

  /// After copying: what to do in the other app
  List<Widget> _copied(AssistantInfo who, String what, String back,
          String waitingFor) =>
      [
        _carry(who, what, back, now: 1),
        TintPanel(
          icon: Icons.smart_toy_outlined,
          title: 'In ${who.called}',
          children: [
            RichLine(isPhone
                ? 'Press and hold in the message field, choose **Paste**, '
                    'then send.'
                : 'Click in the message field, paste with '
                    '**${defaultTargetPlatform == TargetPlatform.macOS ? '⌘V' : 'Ctrl+V'}**, '
                    'then send.'),
          ],
        ),
        if (_isLate)
          NoteBanner(
            key: const ValueKey('assistant_nothing_yet'),
            icon: Icons.help_outline_rounded,
            tone: NoteTone.warn,
            title: 'Did you send it in ${who.called}?',
            text: 'Nothing has arrived yet. If it asked you something there, '
                'answer it. Or copy the text again and send it once more. '
                'If it says it can\'t reach Trippy, connect it again.',
          ),
        if (_isLate)
          Wrap(spacing: TideSpace.s2, children: [
            TextButton(
              key: const ValueKey('assistant_reconnect'),
              onPressed: () => _start(who),
              child: Text('Connect ${who.name} again'),
            ),
            TextButton(
              key: const ValueKey('assistant_other'),
              onPressed: () => _show(_Aside.pick),
              child: const Text('Another assistant'),
            ),
          ]),
        WaitingLine('Waiting for $waitingFor. This page moves on by itself.'),
      ];

  List<Widget> _copiedFooter(AssistantInfo who, String text) => [
        if (who.package != null || who.app != null)
          FilledButton.icon(
            key: const ValueKey('assistant_open'),
            onPressed: () => _openApp(who),
            icon: const Icon(Icons.open_in_new_rounded, size: 20),
            label: Text('Open ${who.name}'),
          ),
        TextButton.icon(
          key: const ValueKey('assistant_copy_again'),
          onPressed: () async {
            await _copy(text);
            await _flow.sent();
            if (mounted) showMessage(context, 'Copied again');
          },
          icon: const Icon(Icons.copy_rounded, size: 20),
          label: const Text('Copy again'),
        ),
      ];
}
