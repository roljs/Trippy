import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/auth/auth_service.dart';
import '../../state/trip_providers.dart';
import '../onboarding/enter_invite_sheet.dart';
import '../onboarding/hero_page.dart';
import '../ui/ui.dart';

class SignInScreen extends ConsumerStatefulWidget {
  /// Whether the last session could not be restored
  final String? initialError;
  final String title;
  final String text;
  final bool allowsGuests;
  final TripScene scene;

  /// Shown below [text], such as the dates of a group somebody is invited to
  final List<Widget> details;

  /// Offers to go on without signing in, such as declining an invite
  final VoidCallback? onNotNow;

  const SignInScreen(
      {super.key,
      this.initialError,
      this.title = 'Your whole trip, in one place',
      this.text = 'Plans, flights, stays and documents. Shared with the '
          'people you travel with, and there when you\'re offline.',
      this.allowsGuests = true,
      this.scene = TripScene.oldtown,
      this.details = const [],
      this.onNotNow});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  bool _busy = false;
  late String? _failed = widget.initialError == null
      ? null
      : 'Trippy couldn\'t check who you are. Sign in again.';

  @override
  void initState() {
    super.initState();
    if (AuthService.appleFailed) {
      AuthService.appleFailed = false;
      _failed = _retry;
    }
  }

  Future<void> _signIn(Future<Object?> Function() signIn) async {
    setState(() {
      _busy = true;
      _failed = null;
    });
    String? failed;
    try {
      await signIn();
    } catch (e) {
      debugPrint('Could not sign in: $e');
      // Closing the sign-in window is not a problem to report
      if (!AuthService.isCanceled(e)) failed = _retry;
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _failed = failed;
      });
    }
  }

  static const _retry = 'Check your connection, then try again.';

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authServiceProvider);
    return HeroPage(
      key: const ValueKey('sign_in_screen'),
      scene: widget.scene,
      title: widget.title,
      footer: [
        BusyButton(
          key: const ValueKey('sign_in_google'),
          label: 'Continue with Google',
          busyLabel: 'Signing in',
          busy: _busy,
          onPressed: () => _signIn(auth.signInWithGoogle),
        ),
        if (AuthService.offersApple)
          AppleSignInButton(
            onPressed: _busy ? null : () => _signIn(auth.signInWithApple),
          ),
        if (widget.allowsGuests)
          OutlinedButton(
            key: const ValueKey('sign_in_have_invite'),
            onPressed: _busy ? null : () => EnterInviteSheet.show(context),
            child: const Text('I have an invite'),
          ),
        if (widget.onNotNow != null)
          TextButton(
            key: const ValueKey('sign_in_not_now'),
            onPressed: _busy ? null : widget.onNotNow,
            child: const Text('Not now'),
          ),
        if (widget.allowsGuests)
          TextButton(
            key: const ValueKey('sign_in_guest'),
            onPressed: _busy ? null : () => _signIn(auth.signInAnonymously),
            child: const Text('Look around as a guest'),
          ),
      ],
      children: [
        HeroText(widget.text),
        ...widget.details,
        if (_failed != null)
          Semantics(
            liveRegion: true,
            child: NoteBanner(
              icon: Icons.error_outline_rounded,
              tone: NoteTone.bad,
              title: 'Signing in didn\'t work',
              text: _failed,
            ),
          ),
      ],
    );
  }
}

/// Apple's button: black on light, white on dark, with Apple's logo, as
/// Apple's guidelines ask.
class AppleSignInButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String label;
  const AppleSignInButton(
      {super.key,
      required this.onPressed,
      this.label = 'Continue with Apple'});

  @override
  Widget build(BuildContext context) {
    final colors = appleButtonColors(Theme.of(context).brightness);
    return FilledButton.icon(
      key: const ValueKey('sign_in_apple'),
      style: FilledButton.styleFrom(
        backgroundColor: colors.background,
        foregroundColor: colors.foreground,
        minimumSize: const Size.fromHeight(48),
      ),
      onPressed: onPressed,
      icon: const Icon(Icons.apple, size: 22),
      label: Text(label),
    );
  }
}
