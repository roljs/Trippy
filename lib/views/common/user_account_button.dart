import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/app_update/app_updater.dart';
import '../../services/auth/auth_service.dart';
import '../../state/guided_tour_providers.dart';
import '../../state/travel_documents.dart';
import '../../state/trip_providers.dart';
import '../documents/passports_screen.dart';
import '../settings/assistants_screen.dart';
import '../onboarding/guided_tour.dart';
import '../settings/settings_screen.dart';
import '../ui/ui.dart';

/// Signs in, and says so if it does not work. A guest keeps their trips.
/// True once signed in with Google.
Future<bool> signInWithGoogle(BuildContext context, WidgetRef ref) {
  final auth = ref.read(authServiceProvider);
  return _signIn(context, () async {
    await auth.signInWithGoogle();
    return _keptGuest(auth.lastGuest, 'Google');
  });
}

/// Signs in with Apple, where it is offered, as [signInWithGoogle] does with Google.
Future<bool> signInWithApple(BuildContext context, WidgetRef ref) {
  final auth = ref.read(authServiceProvider);
  return _signIn(context, () async {
    await auth.signInWithApple();
    return _keptGuest(auth.lastGuest, 'Apple');
  });
}

/// Signs in with Google, or asks which account where Apple is offered too.
/// For places with room for one button only.
Future<void> chooseSignIn(BuildContext context, WidgetRef ref) async {
  if (!AuthService.offersApple) {
    await signInWithGoogle(context, ref);
    return;
  }
  await showActions(context, title: 'Sign in', [
    MenuAction(
      Icons.login_rounded,
      'Continue with Google',
      () => signInWithGoogle(context, ref),
    ),
    MenuAction(
      Icons.apple,
      'Continue with Apple',
      () => signInWithApple(context, ref),
    ),
  ]);
}

String? _keptGuest(GuestOutcome outcome, String account) => switch (outcome) {
  GuestOutcome.none => null,
  GuestOutcome.became => 'Your trips are saved to your $account account',
  GuestOutcome.moved => 'Your trips are now in your $account account',
};

Future<bool> _signIn(
  BuildContext context,
  Future<String?> Function() signIn,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    final done = await signIn();
    if (done != null) messenger?.showSnackBar(SnackBar(content: Text(done)));
    return true;
  } on GuestNotKept {
    messenger?.showSnackBar(
      const SnackBar(
        content: Text(
          'Your trips couldn\'t be moved to that account, so you are '
          'still a guest. Check your connection and try again.',
        ),
      ),
    );
    return false;
  } catch (e) {
    debugPrint('Could not sign in: $e');
    if (AuthService.isCanceled(e)) return false;
    messenger?.showSnackBar(
      const SnackBar(
        content: Text(
          'Signing in didn\'t work. Check your connection and '
          'try again.',
        ),
      ),
    );
    return false;
  }
}

/// Asks guests first, because they would lose their trips, and everybody whose
/// last changes would be lost. Nothing of the user stays on the device.
Future<void> signOut(BuildContext context, WidgetRef ref) async {
  final auth = ref.read(authServiceProvider);
  if ((auth.currentUser?.isAnonymous ?? false) &&
      !await confirm(
        context,
        title: 'Leave as a guest?',
        text:
            'Your trips aren\'t tied to an account. You can\'t get them '
            'back after leaving. Sign in to keep them.',
        action: 'Leave without them',
        destructive: true,
        prefersCancel: true,
      )) {
    return;
  }
  if (!context.mounted) return;
  final container = ProviderScope.containerOf(context, listen: false);
  if (!await ref.read(changesSentProvider)()) {
    if (!context.mounted ||
        !await confirm(
          context,
          title: 'Some changes aren\'t saved yet',
          text:
              'Trippy couldn\'t reach the internet since you made them. If '
              'you leave now, they are lost.',
          action: 'Leave anyway',
          destructive: true,
          prefersCancel: true,
        )) {
      return;
    }
  }
  await auth.signOut();
  await clearDevice(container);
}

void openSettings(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));

/// Looks for a newer version and starts it right away.
Future<void> checkForUpdates(BuildContext context, WidgetRef ref) async {
  showMessage(context, 'Looking for a newer version…');
  final outcome = await ref.read(appUpdaterProvider).update();
  if (!context.mounted) return;
  if (outcome == UpdateOutcome.upToDate) {
    ref.read(updateWaitingProvider.notifier).upToDate();
  }
  final message = switch (outcome) {
    UpdateOutcome.upToDate => 'You have the newest version of Trippy',
    UpdateOutcome.updating => 'Updating Trippy…',
    UpdateOutcome.declined => 'You can update later from this menu',
    UpdateOutcome.notFromStore =>
      'This copy can\'t update itself. Install '
          'Trippy from Google Play.',
    UpdateOutcome.failed =>
      'Couldn\'t look for updates. Check your '
          'connection and try again.',
  };
  showMessage(context, message);
}

String accountName(AuthService auth) {
  final user = auth.currentUser;
  if (user == null) return 'Not signed in';
  if (user.isAnonymous) return 'Guest';
  final name = user.displayName?.trim() ?? '';
  return name.isEmpty ? user.email ?? 'Signed in' : name;
}

/// The account and everything that is not about one trip
Future<void> showUserAccountMenu(BuildContext context, WidgetRef ref) {
  final auth = ref.read(authServiceProvider);
  final user = auth.currentUser;
  final guest = user?.isAnonymous ?? false;
  final signedIn = user != null && !guest;
  return showActions(
    context,
    dropsDown: true,
    head: Row(
      children: [
        PersonMark(accountName(auth), photoUrl: user?.photoURL, size: 40),
        const SizedBox(width: TideSpace.s3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                accountName(auth),
                style: TideText.bodyStrong.copyWith(color: context.tide.ink),
              ),
              Text(
                signedIn
                    ? user.email ?? ''
                    : guest
                    ? 'Sign in so you don\'t lose your trips'
                    : 'Sign in to keep your trips in the cloud',
                style: TideText.detail.copyWith(color: context.tide.inkMuted),
              ),
            ],
          ),
        ),
      ],
    ),
    [
      if (!signedIn)
        MenuAction(
          Icons.login_rounded,
          'Sign in with Google',
          () => signInWithGoogle(context, ref),
        ),
      if (!signedIn && AuthService.offersApple)
        MenuAction(
          Icons.apple,
          'Sign in with Apple',
          () => signInWithApple(context, ref),
        ),
      if (user == null)
        MenuAction(
          Icons.person_outline_rounded,
          'Continue as guest',
          () => _signIn(context, () async {
            await auth.signInAnonymously();
            return null;
          }),
        ),
      if (user != null)
        MenuAction(Icons.badge_outlined, 'Passports', () {
          if (context.mounted) PassportsScreen.open(context);
        }, key: const ValueKey('menu_passports')),
      MenuAction(Icons.settings_outlined, 'Settings', () {
        if (context.mounted) openSettings(context);
      }),
      if (signedIn)
        MenuAction(Icons.smart_toy_outlined, 'My AI assistants', () {
          if (context.mounted) AssistantsScreen.open(context);
        }),
      if (AppUpdater.canUpdate)
        MenuAction(
          Icons.system_update_rounded,
          ref.read(updateWaitingProvider)
              ? 'Update Trippy'
              : 'Check for updates',
          () {
            if (context.mounted) checkForUpdates(context, ref);
          },
          key: const ValueKey('check_for_updates'),
          detail: ref.read(updateWaitingProvider)
              ? 'A newer version is ready'
              : null,
          dot: ref.read(updateWaitingProvider),
        ),
      MenuAction(Icons.explore_outlined, 'Show me around', () {
        if (context.mounted) GuidedTour.start(context, ref);
      }),
      if (user != null)
        MenuAction(
          Icons.logout_rounded,
          guest ? 'Leave' : 'Sign out',
          () => signOut(context, ref),
        ),
    ],
  );
}

class UserAccountButton extends ConsumerWidget {
  const UserAccountButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(isSampleProvider)) return const SizedBox.shrink();
    ref.watch(authStateChangesProvider);
    final auth = ref.watch(authServiceProvider);
    final update = ref.watch(updateWaitingProvider);
    return IconButton(
      tooltip: update ? 'Account. A newer version is ready' : 'Account',
      onPressed: () => showUserAccountMenu(context, ref),
      icon: Badge(
        key: update ? const ValueKey('account_update_dot') : null,
        isLabelVisible: update,
        smallSize: 10,
        child: PersonMark(
          accountName(auth),
          photoUrl: auth.currentUser?.photoURL,
          color: context.tide.headerSelected,
          textColor: context.tide.onHeaderSelected,
        ),
      ),
    );
  }
}
