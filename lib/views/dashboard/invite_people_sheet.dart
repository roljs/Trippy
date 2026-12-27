import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/code_generator.dart';
import '../../models/models.dart';
import '../../state/trip_providers.dart';
import '../../state/guided_tour_providers.dart';
import '../common/share_invite.dart';
import '../coordination/people_sheet.dart';
import '../ui/ui.dart';
import 'group_trip_dialogs.dart';

/// The one code of a trip, what people who use it may do, and who is on it.
class InvitePeopleSheet extends ConsumerStatefulWidget {
  final Trip trip;
  const InvitePeopleSheet({super.key, required this.trip});

  /// A coordinated trip has no code for everyone, only personal invitations.
  static Future<void> show(BuildContext context, Trip trip) =>
      trip.isCoordinated
          ? TripPeopleSheet.show(context, trip)
          : showEditor(context, (_) => InvitePeopleSheet(trip: trip));

  @override
  ConsumerState<InvitePeopleSheet> createState() => _InvitePeopleSheetState();
}

class _InvitePeopleSheetState extends ConsumerState<InvitePeopleSheet> {
  @override
  void initState() {
    super.initState();
    reachedInTour(ref, TourPlace.invite);
  }

  bool _busy = false;

  Trip get _trip =>
      ref
          .read(userTripsProvider)
          .value
          ?.where((t) => t.id == widget.trip.id)
          .firstOrNull ??
      widget.trip;

  Future<void> _run(Future<void> Function() change, String done,
      String failed) async {
    setState(() => _busy = true);
    var message = done;
    try {
      await change().timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('Could not change the invite: $e');
      message = failed;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    showMessage(context, message);
  }

  Future<void> _replaceCode() async {
    if (!await confirmNewInviteCode(context) || !mounted) return;
    await _run(
        () => ref
            .read(tripRepositoryProvider)
            .resetTripInviteCode(_trip, CodeGenerator.generateInviteCode()),
        'New invite code ready to share',
        'The code could not be replaced. Check your connection.');
  }

  Future<void> _setRole(MemberRole role) => _run(
      () => ref.read(tripRepositoryProvider).updateTrip(_trip.copyWith(
          defaultInviteRole: role, updatedAt: DateTime.now())),
      role == MemberRole.editor
          ? 'New people can change plans'
          : 'New people can only look',
      'This could not be changed. Check your connection.');

  @override
  Widget build(BuildContext context) {
    ref.watch(userTripsProvider);
    final c = context.tide;
    final trip = _trip;
    final me = ref.watch(currentUserIdProvider);
    final role = trip.getRole(me) ?? MemberRole.viewer;
    final members = trip.members.entries.toList()
      ..sort((a, b) => a.value.index.compareTo(b.value.index));
    var others = 0;
    return SheetFrame(
      title: 'Invite people',
      children: [
        Text.rich(TextSpan(children: [
          const TextSpan(text: 'Anyone with the link can join '),
          TextSpan(
              text: trip.title,
              style: const TextStyle(fontWeight: FontWeight.w600)),
          const TextSpan(text: '.'),
        ])),
        FilledButton.icon(
          key: const ValueKey('share_invitation'),
          onPressed: () =>
              shareInvite(context, title: trip.title, code: trip.inviteCode),
          icon: const Icon(Icons.ios_share_rounded),
          label: const Text('Share invitation'),
        ),
        RowBlock(children: [
          RowEntry(
            key: const ValueKey('copy_trip_code'),
            icon: Icons.lock_outline_rounded,
            title: 'Invite code ${trip.inviteCode}',
            subtitle: 'For people who type it in Trippy',
            end: Icon(Icons.copy_rounded, size: 20, color: c.inkMuted),
            onTap: () => copyText(context, trip.inviteCode),
          ),
        ]),
        const GroupTitle('They join as'),
        RowBlock(children: [
          for (final (choice, icon, text) in [
            (
              MemberRole.editor,
              Icons.edit_outlined,
              'Can add and change plans'
            ),
            (
              MemberRole.viewer,
              Icons.visibility_outlined,
              'Can see everything'
            ),
          ])
            RowEntry(
              icon: icon,
              title: choice.displayName,
              subtitle: text,
              selected: trip.defaultInviteRole == choice,
              onTap: _busy ||
                      !role.canEdit ||
                      trip.defaultInviteRole == choice
                  ? null
                  : () => _setRole(choice),
            ),
        ]),
        const GroupTitle('On this trip'),
        RowBlock(children: [
          for (final MapEntry(key: id, value: role) in members)
            RowEntry(
              leading: PersonMark(id == me ? 'You' : '${++others}'),
              // Accounts of others have no name here
              title: id == me ? 'You' : 'Traveler $others',
              subtitle: role.displayName,
            ),
        ]),
        if (trip.ownerId == me)
          TextButton(
            key: const ValueKey('replace_trip_code'),
            onPressed: _busy ? null : _replaceCode,
            child: const Text('Replace the code'),
          ),
      ],
    );
  }
}
