import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/deep_links/url_bar.dart';
import '../../state/allow_providers.dart';
import '../../state/trip_providers.dart';
import '../auth/sign_in_screen.dart';
import '../common/user_account_button.dart';
import '../ui/ui.dart';
import 'assistants.dart';
import 'hero_page.dart';

/// Asks whether an assistant may use Trippy for the user. This is the only
/// place where access is given, so it says who gets it and what it opens, and
/// needs a choice every time.
class AllowScreen extends ConsumerStatefulWidget {
  /// Sends the user on. For tests.
  final void Function(Uri address) onLeave;

  const AllowScreen({super.key, this.onLeave = leaveTo});

  @override
  ConsumerState<AllowScreen> createState() => _AllowScreenState();
}

enum _Step { asking, sending, left }

class _AllowScreenState extends ConsumerState<AllowScreen> {
  _Step _step = _Step.asking;
  bool _allowed = false;
  String? _problem;

  @override
  Widget build(BuildContext context) {
    final asked = ref.watch(assistantRequestProvider);
    if (asked.isLoading) {
      return const HeroPage(
        scene: TripScene.road,
        title: 'Checking who asks',
        footer: [],
        children: [LinearProgressIndicator()],
      );
    }
    if (asked.hasError) return _failed(asked.error!);
    final assistant = asked.requireValue;

    ref.watch(authStateChangesProvider);
    final auth = ref.watch(authServiceProvider);
    final user = auth.currentUser;
    if (user == null || user.isAnonymous) {
      return SignInScreen(
        title: 'Let ${assistant.name} plan in Trippy?',
        text: 'Sign in first, so that Trippy knows whose trips this is about. '
            'Then you can allow it.',
        allowsGuests: false,
      );
    }
    if (_step == _Step.left) {
      return HeroPage(
        key: const ValueKey('allow_done'),
        scene: TripScene.road,
        title: _allowed
            ? 'Going back to ${assistant.name}'
            : '${assistant.name} got no access',
        footer: const [],
        children: const [HeroText('You can close this page.')],
      );
    }
    return _question(assistant, accountName(auth), user.email ?? '',
        user.photoURL);
  }

  Widget _failed(Object error) {
    final refused = error is AllowRefused;
    return HeroPage(
      key: const ValueKey('allow_failed'),
      scene: TripScene.road,
      title: refused
          ? 'This app can\'t be connected'
          : 'Trippy couldn\'t check who asks',
      footer: [
        if (!refused)
          FilledButton(
            key: const ValueKey('allow_retry'),
            onPressed: () => ref.invalidate(assistantRequestProvider),
            child: const Text('Try again'),
          ),
      ],
      children: [
        HeroText(refused
            ? '${error.reason} Nothing was shared with it. Start again from '
                'the app that sent you here.'
            : 'Check your connection, then try again.'),
      ],
    );
  }

  Widget _question(
      AssistantRequest assistant, String name, String email, String? photo) {
    final c = context.tide;
    final who = assistant.name;
    final sending = _step == _Step.sending;
    Widget can(String title, [String? detail]) => RowEntry(
        leading: Icon(Icons.check_rounded, size: 22, color: c.onSuccessTint),
        title: title,
        subtitle: detail);
    Widget cannot(String title) => RowEntry(
        leading: Icon(Icons.close_rounded, size: 22, color: c.inkMuted),
        title: title);
    final muted = TideText.detail.copyWith(color: c.inkMuted);

    return HeroPage(
      key: const ValueKey('allow_screen'),
      scene: TripScene.road,
      lowPicture: true,
      title: 'Let $who plan in Trippy?',
      footer: [
        if (_problem case final problem?)
          Semantics(
            liveRegion: true,
            child: NoteBanner(
                icon: Icons.error_outline_rounded,
                tone: NoteTone.bad,
                title: problem),
          ),
        BusyButton(
          key: const ValueKey('allow_yes'),
          label: 'Allow',
          busyLabel: 'Connecting',
          busy: sending,
          onPressed: () => _answer(true),
        ),
        TextButton(
          key: const ValueKey('allow_no'),
          onPressed: sending ? null : () => _answer(false),
          child: const Text('Don\'t allow'),
        ),
      ],
      children: [
        Text.rich(
          TextSpan(children: [
            const TextSpan(text: 'Asked by '),
            TextSpan(
                text: assistant.website ?? 'a program on this computer',
                style: muted.copyWith(fontWeight: FontWeight.w700)),
            const TextSpan(
                text: '. Only allow this if you just started it yourself. You '
                    'can end it at any time in Settings.'),
          ]),
          style: muted,
        ),
        if (signingInAs(who, assistant.website,
                ref.watch(assistantsProvider).value)
            case final app?)
          NoteBanner(
            key: const ValueKey('allow_signs_in_as'),
            icon: Icons.info_outline_rounded,
            title: 'This may be ${app.name}',
            text: '${app.name} signs in as $who. Trippy will show it as '
                '${app.name}.',
          ),
        if (!assistant.isKnown)
          NoteBanner(
            key: const ValueKey('allow_unknown'),
            icon: Icons.warning_amber_rounded,
            tone: NoteTone.warn,
            title: assistant.website == null
                ? 'A program on this computer asks'
                : 'Trippy doesn\'t know this app',
            text: assistant.website == null
                ? 'It calls itself $who. Allow it only if you just started '
                    'it.'
                : 'It calls itself $who and belongs to ${assistant.website}. '
                    'Allow it only if you know that website.',
          ),
        RowBlock(children: [
          RowEntry(
            leading: PersonMark(name, photoUrl: photo, size: 36),
            title: email,
            subtitle: 'Your Trippy account',
            end: TextButton(
              key: const ValueKey('allow_change_account'),
              onPressed: sending ? null : () => chooseSignIn(context, ref),
              child: const Text('Change'),
            ),
          ),
        ]),
        GroupTitle('$who can'),
        RowBlock(children: [
          can('See your trips', 'With notes, booking codes and document names'),
          if (assistant.canChange)
            can('Create trips, add, change and remove plans',
                'Also in groups, and in trips you plan for others'),
        ]),
        GroupTitle('$who can\'t'),
        RowBlock(children: [
          if (!assistant.canChange) cannot('Change anything'),
          cannot('Delete trips, send invitations or let others in, unless you '
              'confirm it'),
          cannot('See your password or sign in as you'),
        ]),
      ],
    );
  }

  Future<void> _answer(bool allow) async {
    setState(() {
      _step = _Step.sending;
      _problem = null;
    });
    try {
      final request = ref.read(pendingAllowProvider)!;
      final token = allow
          ? await ref.read(authServiceProvider).currentUser?.getIdToken()
          : null;
      if (allow && token == null) throw StateError('Signed out');
      final to = await ref
          .read(allowServiceProvider)
          .answer(request, idToken: token);
      if (!mounted) return;
      setState(() {
        _allowed = allow;
        _step = _Step.left;
      });
      widget.onLeave(to);
    } catch (e) {
      debugPrint('The answer did not arrive: ${e.runtimeType}');
      if (!mounted) return;
      setState(() {
        _step = _Step.asking;
        _problem = allow
            ? 'It could not be connected. Check your connection, then try '
                'again.'
            : 'Nothing was allowed. You can close this page.';
      });
    }
  }
}
