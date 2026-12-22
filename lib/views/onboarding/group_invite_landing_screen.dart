import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/onboarding_providers.dart';
import '../auth/sign_in_screen.dart';
import '../ui/ui.dart';
import 'hero_page.dart';

/// What somebody sees who followed an invite link and is not signed in yet.
/// Joining needs a Google account, so they can always get back to the trip.
class GroupInviteLandingScreen extends ConsumerStatefulWidget {
  final String inviteCode;

  /// The phone's system when this runs in its browser, where the app could be
  /// installed; null otherwise.
  final TargetPlatform? mobileBrowser;

  /// Whether this runs in a browser, rather than in the app
  final bool inBrowser;
  final String storeUrl;

  GroupInviteLandingScreen({
    super.key,
    required this.inviteCode,
    TargetPlatform? mobileBrowser,
    bool? inBrowser,
    this.storeUrl = androidStoreUrl,
  })  : mobileBrowser = mobileBrowser ?? _detectMobileBrowser(),
        inBrowser = inBrowser ?? kIsWeb;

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
  static const _key = ValueKey('group_invite_landing');
  static const _why =
      'Shared trips need an account, so you can always get back to them.';
  bool _continued = false;

  String get _code => widget.inviteCode;

  @override
  Widget build(BuildContext context) {
    if (!isGroupCode(_code)) return _trip();
    final invite = ref.watch(groupInvitePreviewProvider(_code));
    final group = invite.value;
    if (_continued) {
      return SignInScreen(
        title: 'Sign in to join',
        text: group == null
            ? 'You\'ll go straight to the group afterward. $_why'
            : 'You\'ll go straight to ${group.title} afterward. $_why',
        allowsGuests: false,
      );
    }
    if (invite.isLoading) {
      return const HeroPage(
        key: _key,
        scene: TripScene.oldtown,
        title: 'Opening your invite',
        footer: [],
        children: [LinearProgressIndicator()],
      );
    }
    if (invite.hasError) {
      return HeroPage(
        key: _key,
        scene: TripScene.road,
        title: 'The invite couldn\'t be opened',
        footer: [_retry(filled: true)],
        children: const [HeroText('Check your connection, then try again.')],
      );
    }
    return group == null ? _notFound() : _invitation(group);
  }

  Widget _retry({bool filled = false}) {
    void retry() => ref.invalidate(groupInvitePreviewProvider(_code));
    return filled
        ? FilledButton(onPressed: retry, child: const Text('Try again'))
        : TextButton(onPressed: retry, child: const Text('Try again'));
  }

  void _decline() => ref.read(pendingGroupInviteCodeProvider.notifier).clear();

  Widget _notFound() => HeroPage(
        key: _key,
        scene: TripScene.road,
        title: 'This invite no longer works',
        footer: [
          FilledButton(
            key: const ValueKey('invite_go_to_app'),
            onPressed: _decline,
            child: const Text('Go to Trippy'),
          ),
          _retry(),
        ],
        children: [
          HeroText('The code $_code was replaced, or the group was deleted. '
              'Ask for a new link.'),
        ],
      );

  /// A code for one trip says nothing about the trip to those not on it.
  Widget _trip() => _continued || !widget.inBrowser
      ? SignInScreen(
          key: _key,
          title: 'Join a shared trip',
          text: 'Somebody shared a trip with you in Trippy. Sign in to see it '
              'and plan together. $_why',
          allowsGuests: false,
          onNotNow: widget.inBrowser ? null : _decline,
        )
      : _page(
          scene: TripScene.oldtown,
          title: 'Join a shared trip',
          text: 'Somebody shared a trip with you in Trippy. Everyone sees the '
              'same plans, and can add to them.',
          details: const [],
        );

  Widget _invitation(GroupInvitePreview group) {
    final parties = group.partyCount;
    final details = [
      RowBlock(children: [
        RowEntry(
          icon: Icons.calendar_today_outlined,
          title:
              DateFormatters.formatTripDateRange(group.startDate, group.endDate),
          subtitle: group.destination,
        ),
        RowEntry(
          icon: Icons.groups_outlined,
          title: parties == 1 ? '1 party so far' : '$parties parties so far',
          subtitle: 'With ${group.hostPartyName}',
        ),
      ]),
    ];
    final text = '${group.hostPartyName} invites you to plan together. '
        'Everyone keeps their own trip and chooses what to share.';
    final scene = TripScene.forDestination(group.destination);
    if (!widget.inBrowser) {
      // Opened in the app, such as on its first start after installing
      return SignInScreen(
        key: _key,
        scene: scene,
        title: 'Join ${group.title}',
        text: text,
        details: [
          ...details,
          const HeroText('Group trips need an account, so you can always get '
              'back to them.'),
        ],
        allowsGuests: false,
        onNotNow: _decline,
      );
    }
    return _page(
        scene: scene,
        title: 'Join ${group.title}',
        text: text,
        details: details);
  }

  /// The invite in a browser. On Android, the app comes first, and the invite
  /// travels with it through Google Play.
  Widget _page({
    required TripScene scene,
    required String title,
    required String text,
    required List<Widget> details,
  }) {
    final browser = widget.mobileBrowser;
    final hasStore =
        browser == TargetPlatform.android && widget.storeUrl.isNotEmpty;
    return HeroPage(
      key: _key,
      scene: scene,
      title: title,
      footer: [
        if (hasStore) ...[
          FilledButton.icon(
            key: const ValueKey('invite_install_app'),
            onPressed: () => _open(storeUrlWithInvite(widget.storeUrl, _code)),
            icon: const Icon(Icons.download_rounded),
            label: const Text('Get Trippy on Google Play'),
          ),
          TextButton(
            key: const ValueKey('invite_continue'),
            onPressed: () => setState(() => _continued = true),
            child: const Text('Continue in the browser'),
          ),
          TextButton(
            key: const ValueKey('invite_open_app'),
            onPressed: () => _open(openInAppUrl(widget.storeUrl, _code)),
            child: const Text('Already have Trippy? Open it'),
          ),
        ] else
          FilledButton(
            key: const ValueKey('invite_continue'),
            onPressed: () => setState(() => _continued = true),
            child: const Text('Join this trip'),
          ),
      ],
      children: [
        HeroText(text),
        ...details,
        if (hasStore)
          const NoteBanner(
            key: ValueKey('invite_comes_along'),
            icon: Icons.check_rounded,
            title: 'Your invite comes along',
            text: 'Install Trippy and open it. No code to type.',
          )
        else if (browser != null)
          HeroText(browser == TargetPlatform.iOS
              ? 'To keep Trippy on your home screen, tap Share, then Add to '
                  'Home Screen.'
              : 'To keep Trippy on your home screen, open the browser menu '
                  'and tap Add to Home screen.'),
      ],
    );
  }

  Future<void> _open(String address) => launchUrl(
        Uri.parse(address),
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_self',
      );
}
