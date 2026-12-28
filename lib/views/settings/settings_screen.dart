import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/auth/auth_service.dart';
import '../../services/offline/attachment_cache_service.dart';
import '../../state/account_deletion.dart';
import '../../state/display_providers.dart';
import '../../state/onboarding_providers.dart';
import '../../state/travel_documents.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../auth/sign_in_screen.dart';
import '../common/user_account_button.dart';
import '../documents/passports_screen.dart';
import '../onboarding/assistant_flow.dart';
import '../onboarding/assistants.dart';
import '../onboarding/guided_tour.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'assistants_screen.dart';

final _appVersionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return info.buildNumber.isEmpty
      ? info.version
      : '${info.version} (${info.buildNumber})';
});

final _offlineSizeProvider = FutureProvider.autoDispose<int>(
    (ref) => AttachmentCacheService().getCacheSizeBytes());

String _sizeText(int bytes) {
  if (bytes < 1024) return 'Nothing';
  final mb = bytes / (1024 * 1024);
  if (mb < 1) return '${(bytes / 1024).round()} KB';
  return '${mb < 10 ? mb.toStringAsFixed(1) : mb.round()} MB';
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _openPrivacyPolicy(BuildContext context) => attempt(
        context,
        () async {
          final opened = await launchUrl(Uri.parse('$appWebOrigin/privacy'),
              mode: LaunchMode.externalApplication);
          if (!opened) throw StateError('No app opened the page');
        },
        failed: 'The page could not be opened',
      );

  Future<void> _clearFiles(
      BuildContext context, WidgetRef ref, int bytes) async {
    final agreed = await confirm(
      context,
      title: 'Clear offline files?',
      text: '${_sizeText(bytes)} of documents are removed from this device. '
          'They stay in your trips and can be saved again. Plans and settings '
          'are kept.',
      action: 'Clear files',
      destructive: true,
    );
    if (!agreed || !context.mounted) return;
    await attempt(context, () async {
      await AttachmentCacheService().clearAll();
      await ref.read(documentVaultProvider).clear();
      ref.invalidate(_offlineSizeProvider);
      ref.invalidate(attachmentCachedProvider);
      ref.invalidate(attachmentThumbnailProvider);
    }, failed: 'The files could not be cleared', done: 'Offline files cleared');
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final agreed = await confirm(
      context,
      title: 'Delete your account?',
      text: 'Trips only you are in are deleted, with their documents. Trips '
          'you share stay with the others, and someone else owns the ones '
          'you own. Groups you started are deleted, and your assistants are '
          'disconnected. Your passports are removed, also from trips. This '
          'can\'t be undone.\n\n'
          'You\'ll sign in once more to confirm it\'s you.',
      action: 'Delete account',
      destructive: true,
      prefersCancel: true,
    );
    if (!agreed || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final auth = ref.read(authServiceProvider);
    final deletion = ref.read(accountDeletionProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      await auth.deleteAccount(deletion.removeData);
      await clearDevice(container);
      messenger.showSnackBar(
          const SnackBar(content: Text('Your account was deleted')));
    } catch (e) {
      debugPrint('Could not delete the account: $e');
      if (AuthService.isCanceled(e)) return;
      messenger.showSnackBar(const SnackBar(
          content: Text('Your account couldn\'t be deleted. Check your '
              'connection and try again.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(authStateChangesProvider);
    final auth = ref.watch(authServiceProvider);
    final user = auth.currentUser;
    final signedIn = user != null && !user.isAnonymous;
    final canConnect = ref.watch(canConnectAssistantProvider);
    final home = ref.watch(userHomeLocationProvider);
    final bytes = ref.watch(_offlineSizeProvider).value;
    final version = ref.watch(_appVersionProvider).value;
    final assistants = canConnect
        ? knownAs(
            ref.watch(connectedAssistantsProvider).value ??
                const <ConnectedAssistant>[],
            ref.watch(assistantsProvider).value)
        : const <ConnectedAssistant>[];
    final now = ref.watch(currentTimeProvider);

    return PageFrame(
      key: const ValueKey('settings_screen'),
      title: 'Settings',
      body: PageList(maxWidth: 620, children: [
        if (signedIn)
          RowBlock(children: [
            RowEntry(
              leading: PersonMark(accountName(auth),
                  photoUrl: user.photoURL, size: 44),
              title: accountName(auth),
              subtitle: user.email,
            ),
            RowEntry(
              key: const ValueKey('settings_passports'),
              icon: Icons.badge_outlined,
              title: 'Passports',
              subtitle: 'For you and people you look after',
              onTap: () => PassportsScreen.open(context),
            ),
          ])
        else
          TintPanel(
            icon: Icons.person_outline_rounded,
            title: user == null ? 'You\'re not signed in' : 'You\'re a guest',
            children: [
              Text('Your trips aren\'t tied to an account yet. Sign in so you '
                  'don\'t lose them.'),
              FilledButton(
                key: const ValueKey('settings_sign_in'),
                onPressed: () => signInWithGoogle(context, ref),
                child: const Text('Continue with Google'),
              ),
              if (AuthService.offersApple)
                AppleSignInButton(
                    onPressed: () => signInWithApple(context, ref)),
            ],
          ),
        const GroupTitle('Appearance'),
        Segments<ThemeMode>(
          key: const ValueKey('theme_mode'),
          items: const {
            ThemeMode.system: 'System',
            ThemeMode.light: 'Light',
            ThemeMode.dark: 'Dark',
          },
          selected: ref.watch(themeModeProvider),
          onChanged: ref.read(themeModeProvider.notifier).choose,
        ),
        const GroupTitle('Travel'),
        RowBlock(children: [
          RowEntry(
            key: const ValueKey('settings_home_location_card'),
            icon: Icons.home_outlined,
            title: 'Home',
            subtitle: home ?? 'Where your trips start and end',
            onTap: () =>
                showEditor<void>(context, (_) => const HomeLocationSheet()),
          ),
          RowEntry(
            key: const ValueKey('settings_offline_files'),
            icon: Icons.cloud_outlined,
            title: 'Offline files',
            subtitle: bytes == null
                ? null
                : bytes < 1024
                    ? 'None on this device'
                    : '${_sizeText(bytes)} on this device',
            onTap: bytes == null || bytes < 1024
                ? null
                : () => _clearFiles(context, ref, bytes),
          ),
        ]),
        const GroupTitle('Assistants'),
        RowBlock(children: [
          if (!canConnect)
            RowEntry(
              icon: Icons.smart_toy_outlined,
              title: 'Plan with your AI',
              subtitle: 'Sign in to connect an assistant',
              onTap: () => chooseSignIn(context, ref),
            )
          else ...[
            for (final one in assistants)
              RowEntry(
                icon: Icons.smart_toy_outlined,
                title: one.name,
                subtitle: [
                  assistantUse(one, now),
                  ?sharedUse(one.name, ref.watch(assistantsProvider).value),
                  if (one.signsInAs case final other?) 'signs in as $other',
                ].join(' · '),
                subtitleLines: 3,
                onTap: () => AssistantsScreen.open(context),
              ),
            RowEntry(
              key: const ValueKey('settings_mcp_wizard'),
              icon: Icons.add_rounded,
              title: assistants.isEmpty
                  ? 'Connect your assistant'
                  : 'Connect another',
              onTap: () => AssistantFlow.open(context, fresh: true),
            ),
            RowEntry(
              key: const ValueKey('settings_assistants'),
              icon: Icons.tune_rounded,
              title: 'Manage assistants and keys',
              onTap: () => AssistantsScreen.open(context),
            ),
          ],
        ]),
        const GroupTitle('Help'),
        RowBlock(children: [
          RowEntry(
            key: const ValueKey('settings_welcome_tour_card'),
            icon: Icons.explore_outlined,
            title: 'Show me around',
            onTap: () => GuidedTour.start(context, ref),
          ),
          RowEntry(
            key: const ValueKey('settings_privacy_policy'),
            icon: Icons.privacy_tip_outlined,
            title: 'Privacy policy',
            onTap: () => _openPrivacyPolicy(context),
          ),
          RowEntry(
            key: const ValueKey('settings_app_info_card'),
            icon: Icons.info_outline_rounded,
            title: 'About Trippy',
            subtitle: version == null ? null : 'Version $version',
            onTap: () => showEditor<void>(
                context, (_) => AboutTrippySheet(version: version)),
          ),
        ]),
        if (user != null)
          TextButton(
            key: const ValueKey('settings_sign_out'),
            onPressed: () => signOut(context, ref),
            child: Text(signedIn ? 'Sign out' : 'Leave as a guest'),
          ),
        if (signedIn)
          TextButton(
            key: const ValueKey('settings_delete_account'),
            style: dangerTextButton(context),
            onPressed: () => _deleteAccount(context, ref),
            child: const Text('Delete account'),
          ),
      ]),
    );
  }
}

/// The place where trips start and end, unless a trip says otherwise
class HomeLocationSheet extends ConsumerStatefulWidget {
  const HomeLocationSheet({super.key});

  @override
  ConsumerState<HomeLocationSheet> createState() => _HomeLocationSheetState();
}

class _HomeLocationSheetState extends ConsumerState<HomeLocationSheet> {
  late final String _saved = ref.read(userHomeLocationProvider) ?? '';
  late final _home = TextEditingController(text: _saved);
  bool _done = false;

  @override
  void dispose() {
    _home.dispose();
    super.dispose();
  }

  Future<void> _store(String text, String message) async {
    _done = true;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    await ref
        .read(userHomeLocationProvider.notifier)
        .setHomeLocation(text.isEmpty ? null : text);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _save() => _store(_home.text.trim(), 'Home saved');

  @override
  Widget build(BuildContext context) => SheetFrame(
        title: 'Home',
        hasChanges: () => !_done && _home.text.trim() != _saved,
        footer: Row(spacing: TideSpace.s2, children: [
          if (_saved.isNotEmpty)
            TextButton(
              key: const Key('clear_home_location_button'),
              style: dangerTextButton(context),
              onPressed: () => _store('', 'Home cleared'),
              child: const Text('Clear'),
            ),
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: _home,
              builder: (_, value, _) => FilledButton(
                key: const Key('save_home_location_button'),
                onPressed: value.text.trim().isEmpty ||
                        value.text.trim() == _saved
                    ? null
                    : _save,
                child: const Text('Save'),
              ),
            ),
          ),
        ]),
        children: [
          Text(
              'New trips start and end here, and directions use it on the '
              'first and last day.',
              style: TideText.body.copyWith(color: context.tide.inkMuted)),
          TextField(
            key: const Key('home_location_text_field'),
            controller: _home,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.fullStreetAddress],
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Address or city',
              hintText: 'Seattle, WA',
            ),
          ),
        ],
      );
}

class AboutTrippySheet extends ConsumerWidget {
  final String? version;
  const AboutTrippySheet({super.key, this.version});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(authServiceProvider).currentUser?.uid;
    return SheetFrame(title: 'About Trippy', children: [
      Text(
          'Plans, flights, stays and documents of your trips in one place, '
          'shared with the people you travel with.',
          style: TideText.body.copyWith(color: context.tide.inkMuted)),
      RowBlock(children: [
        RowEntry(title: 'Version', subtitle: version ?? 'Unknown'),
        if (id != null)
          RowEntry(
            title: 'Account ID',
            subtitle: 'Only needed if you ask for help',
            end: Icon(Icons.copy_rounded,
                size: 20, color: context.tide.inkMuted),
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: id));
              if (context.mounted) showMessage(context, 'Account ID copied');
            },
          ),
        RowEntry(
          title: 'Licenses',
          subtitle: 'Of the open source software in Trippy',
          onTap: () => showLicensePage(
              context: context,
              applicationName: 'Trippy',
              applicationVersion: version),
        ),
      ]),
    ]);
  }
}
