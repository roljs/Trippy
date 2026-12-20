import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/onboarding_providers.dart';
import '../auth/sign_in_screen.dart';

/// What somebody sees who followed an invite link and is not signed in yet.
class GroupInviteLandingScreen extends ConsumerStatefulWidget {
  final String inviteCode;

  /// The phone's system when this runs in its browser, where the app could be
  /// installed; null otherwise.
  final TargetPlatform? mobileBrowser;
  final String storeUrl;

  GroupInviteLandingScreen({
    super.key,
    required this.inviteCode,
    TargetPlatform? mobileBrowser,
    this.storeUrl = androidStoreUrl,
  }) : mobileBrowser = mobileBrowser ?? _detectMobileBrowser();

  static TargetPlatform? _detectMobileBrowser() => kIsWeb &&
          const {TargetPlatform.android, TargetPlatform.iOS}
              .contains(defaultTargetPlatform)
      ? defaultTargetPlatform
      : null;

  @override
  ConsumerState<GroupInviteLandingScreen> createState() =>
      _GroupInviteLandingScreenState();
}

class _GroupInviteLandingScreenState
    extends ConsumerState<GroupInviteLandingScreen> {
  bool _continued = false;

  @override
  Widget build(BuildContext context) {
    if (_continued) return const SignInScreen();

    final invite = ref.watch(groupInvitePreviewProvider(widget.inviteCode));
    return Scaffold(
      key: const ValueKey('group_invite_landing'),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                children: [
                  const Icon(Icons.flight_takeoff_rounded,
                      size: 40, color: AppColors.primary),
                  const SizedBox(height: 6),
                  const Text(
                    'Trippy',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 24),
                  ...invite.when(
                    skipLoadingOnRefresh: false,
                    loading: () => const [
                      Padding(
                        padding: EdgeInsets.all(40),
                        child: CircularProgressIndicator(),
                      ),
                    ],
                    error: (_, _) => [
                      const Text(
                        'This invite could not be loaded. Check your '
                        'connection and try again.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => ref.invalidate(
                            groupInvitePreviewProvider(widget.inviteCode)),
                        child: const Text('Try again'),
                      ),
                    ],
                    data: (preview) =>
                        preview == null ? _notFound() : _invitation(preview),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _notFound() => [
        const Text(
          'This invite is no longer valid',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        const Text(
          'The group trip may have been deleted. Ask the person who invited '
          'you for a new link.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 20),
        FilledButton(
          key: const ValueKey('invite_go_to_app'),
          onPressed: () =>
              ref.read(pendingGroupInviteCodeProvider.notifier).clear(),
          child: const Text('Go to Trippy'),
        ),
      ];

  List<Widget> _invitation(GroupInvitePreview preview) {
    final parties = preview.partyCount;
    final browser = widget.mobileBrowser;
    final hasStore =
        browser == TargetPlatform.android && widget.storeUrl.isNotEmpty;
    return [
      Text(
        '${preview.hostPartyName} invited you to a group trip',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 15, color: AppColors.textSecondary),
      ),
      const SizedBox(height: 14),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.primaryContainer.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              preview.title,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            _fact(Icons.place_outlined, preview.destination),
            _fact(
              Icons.calendar_today_rounded,
              DateFormatters.formatTripDateRange(
                  preview.startDate, preview.endDate),
            ),
            _fact(
              Icons.groups_rounded,
              parties == 1 ? '1 party so far' : '$parties parties so far',
            ),
          ],
        ),
      ),
      const SizedBox(height: 22),
      if (hasStore) ...[
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const ValueKey('invite_install_app'),
            onPressed: _install,
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('Install the Trippy app'),
          ),
        ),
        const SizedBox(height: 10),
      ],
      SizedBox(
        width: double.infinity,
        child: hasStore
            ? OutlinedButton(
                key: const ValueKey('invite_continue'),
                onPressed: _continue,
                child: const Text('Continue in the browser'),
              )
            : FilledButton(
                key: const ValueKey('invite_continue'),
                onPressed: _continue,
                child: const Text('Join this trip'),
              ),
      ),
      const SizedBox(height: 18),
      Text(
        hasStore
            ? 'Installing also copies your invite code, in case the app asks '
                'for it.'
            : switch (browser) {
                TargetPlatform.iOS =>
                  'To keep Trippy on your home screen, tap Share, then Add to '
                      'Home Screen.',
                TargetPlatform.android =>
                  'To keep Trippy on your home screen, open the browser menu '
                      'and tap Add to Home screen.',
                _ => 'You will sign in first, then choose how to join.',
              },
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
      TextButton.icon(
        key: const ValueKey('invite_copy_code'),
        onPressed: () => _copyCode('Invite code copied'),
        icon: const Icon(Icons.copy_rounded, size: 16),
        label: Text('Copy invite code ${widget.inviteCode}'),
      ),
    ];
  }

  Widget _fact(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ],
        ),
      );

  void _continue() => setState(() => _continued = true);

  void _copyCode(String confirmation) {
    Clipboard.setData(ClipboardData(text: widget.inviteCode));
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(confirmation)));
  }

  Future<void> _install() async {
    _copyCode('Invite code copied. Open the link again after installing.');
    await launchUrl(
      Uri.parse(widget.storeUrl),
      mode: LaunchMode.externalApplication,
    );
  }
}
