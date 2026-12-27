import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/code_generator.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/utils/traveler_list.dart';
import '../../models/models.dart';
import '../../services/sharing/share_text.dart';
import '../../state/coordination.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';

final _invitesProvider = StreamProvider.autoDispose
    .family<List<PersonalInvite>, String>((ref, groupId) => ref
        .watch(tripRepositoryProvider)
        .watchCoordinatorInvites(groupId, ref.watch(currentUserIdProvider)));

/// Who coordinates a group. Its owner invites and removes them.
class CoManagersScreen extends ConsumerWidget {
  final String groupId;
  const CoManagersScreen({super.key, required this.groupId});

  static Future<void> open(BuildContext context, String groupId) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => CoManagersScreen(groupId: groupId)));

  Future<void> _remove(BuildContext context, WidgetRef ref, TripGroup group,
      String userId) async {
    final name = group.coordinatorName(userId);
    if (!await confirm(
          context,
          title: 'Remove $name?',
          text: '$name can no longer see or change the trips you coordinate. '
              'Invitations that nobody used yet, and the group\'s code, stop '
              'working, as $name may know them.',
          action: 'Remove',
          destructive: true,
        ) ||
        !context.mounted) {
      return;
    }
    await attempt(
        context,
        () => ref.read(tripRepositoryProvider).removeCoordinator(
            group.id, userId,
            newGroupCode: CodeGenerator.generateInviteCode(prefix: 'GRP')),
        failed: '$name couldn\'t be removed');
  }

  Future<void> _stepDown(
      BuildContext context, WidgetRef ref, TripGroup group) async {
    if (!await confirm(
          context,
          title: 'Stop coordinating?',
          text: 'You can no longer see or change the trips of this group, '
              'except one you travel on yourself.',
          action: 'Stop coordinating',
          destructive: true,
        ) ||
        !context.mounted) {
      return;
    }
    final navigator = Navigator.of(context);
    if (await attempt(
        context,
        () => ref.read(tripRepositoryProvider).removeCoordinator(
            group.id, ref.read(currentUserIdProvider)),
        failed: 'This couldn\'t be changed')) {
      if (navigator.mounted) navigator.popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserIdProvider);
    final group = ref
        .watch(userGroupTripsProvider)
        .value
        ?.where((g) => g.id == groupId)
        .firstOrNull;
    if (group == null || !group.isCoordinator(me)) {
      return const PageFrame(
        title: 'Co-managers',
        body: EmptyState(
          icon: Icons.groups_outlined,
          title: 'You don\'t coordinate this group.',
        ),
      );
    }
    final isOwner = group.can(me, GroupAction.appointCoordinators);
    final now = DateTime.now();
    final invites = isOwner
        ? [
            for (final i
                in ref.watch(_invitesProvider(groupId)).value ??
                    const <PersonalInvite>[])
              if (i.isUsable(now)) i,
          ]
        : const <PersonalInvite>[];
    final people = group.coordinatorUserIds;
    return PageFrame(
      title: 'Co-managers',
      subtitle: group.title,
      body: PageList(children: [
        Text(isOwner
            ? 'Co-managers plan the trips of this group with you.'
            : 'You plan the trips of this group together.'),
        RowBlock(children: [
          for (final id in people)
            RowEntry(
              key: ValueKey('coordinator_$id'),
              leading: PersonMark(group.coordinatorName(id)),
              title: id == me ? 'You' : group.coordinatorName(id),
              subtitle: group.isOwnedBy(id)
                  ? 'Trip Coordinator, owns the group'
                  : 'Joined ${DateFormatters.shortDate.format(group.coordinators[id]!.joinedAt)}',
              end: isOwner && id != me
                  ? ActionsButton(
                      key: ValueKey('coordinator_menu_$id'),
                      tooltip: 'More for ${group.coordinatorName(id)}',
                      title: group.coordinatorName(id),
                      actions: [
                        MenuAction(Icons.person_remove_outlined, 'Remove',
                            () => _remove(context, ref, group, id),
                            destructive: true),
                      ],
                    )
                  : null,
            ),
          for (final invite in invites)
            RowEntry(
              key: ValueKey('co_invite_${invite.code}'),
              icon: Icons.schedule_rounded,
              title: invite.code,
              subtitle:
                  'Invited ${DateFormatters.shortDate.format(invite.createdAt)}, nobody joined yet',
              end: ActionsButton(
                tooltip: 'More for ${invite.code}',
                title: invite.code,
                actions: [
                  MenuAction(Icons.copy_rounded, 'Copy the code',
                      () => copyText(context, invite.code)),
                  MenuAction(
                      Icons.block_rounded,
                      'Cancel the invitation',
                      () => attempt(
                          context,
                          () => ref
                              .read(tripRepositoryProvider)
                              .cancelCoordinatorInvite(invite.code),
                          failed: 'It couldn\'t be canceled'),
                      destructive: true),
                ],
              ),
            ),
        ]),
        if (isOwner)
          if (people.length + invites.length < maxCoordinators)
            OutlinedButton.icon(
              key: const ValueKey('add_co_manager'),
              onPressed: () => InviteCoManagerSheet.show(context, group),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add a co-manager'),
            )
          else
            const Text('A group can have up to 10 coordinators.'),
        const GroupTitle('What co-managers can do'),
        RowBlock(children: [
          const RowEntry(
            icon: Icons.check_rounded,
            title: 'See and change every coordinated trip',
            subtitle: 'Private plans and documents too',
          ),
          const RowEntry(
            icon: Icons.check_rounded,
            title: 'See Logistics, add and invite travelers',
          ),
          RowEntry(
            icon: Icons.close_rounded,
            title: 'Delete or hand over the group or a trip',
            subtitle: isOwner ? 'Only you' : 'Only the owner',
          ),
          RowEntry(
            icon: Icons.close_rounded,
            title: 'Add other co-managers',
            subtitle: isOwner ? 'Only you' : 'Only the owner',
          ),
        ]),
        if (!isOwner)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('stop_coordinating'),
              style: dangerTextButton(context),
              onPressed: () => _stepDown(context, ref, group),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Stop coordinating'),
            ),
          ),
      ]),
    );
  }
}

class InviteCoManagerSheet extends ConsumerStatefulWidget {
  final TripGroup group;
  const InviteCoManagerSheet({super.key, required this.group});

  static Future<void> show(BuildContext context, TripGroup group) =>
      showEditor(context, (_) => InviteCoManagerSheet(group: group));

  @override
  ConsumerState<InviteCoManagerSheet> createState() =>
      _InviteCoManagerSheetState();
}

class _InviteCoManagerSheetState extends ConsumerState<InviteCoManagerSheet> {
  final _email = TextEditingController();
  String? _error;
  bool _busy = false;

  /// Made once, however it is sent
  String? _code;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  String get _name {
    final group = widget.group;
    final me = ref.read(currentUserIdProvider);
    final own = ownName(ref);
    return group.coordinators.containsKey(me) || own.isEmpty
        ? group.coordinatorName(me)
        : own;
  }

  Future<void> _with(Future<void> Function(String text, String code) send) async {
    setState(() => _busy = true);
    final group = widget.group;
    await attempt(context, () async {
      var code = _code;
      if (code == null) {
        code = CodeGenerator.generateInviteCode(prefix: 'CMG');
        await ref
            .read(tripRepositoryProvider)
            .inviteCoordinator(PersonalInvite(
              code: code,
              groupId: group.id,
              title: group.title,
              createdBy: ref.read(currentUserIdProvider),
              coordinatorNames: [_name],
              createdAt: DateTime.now(),
            ))
            .timeout(const Duration(seconds: 20));
        _code = code;
      }
      await send(
          coManagerInviteText(
              coordinator: _name, groupTitle: group.title, code: code),
          code);
    }, failed: 'The invitation couldn\'t be made');
    if (mounted) setState(() => _busy = false);
  }

  void _write() {
    final email = _email.text.trim();
    if (!isEmail(email)) {
      setState(() =>
          _error = email.isEmpty ? 'Enter their email' : 'Check the email');
      return;
    }
    final open = ref.read(emailOpenerProvider);
    _with((text, _) async {
      var opened = false;
      try {
        opened = await open(
            to: email,
            subject: 'Help coordinate ${widget.group.title}',
            body: text);
      } catch (_) {
        // Copied instead
      }
      if (!opened && mounted) {
        await copyText(context, text,
            message: 'No mail app was found. The invitation was copied.');
      }
    });
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
        title: 'Add a co-manager',
        children: [
          const Text('They get to see and change every trip you coordinate in '
              'this group, private plans and documents too. Send this only to '
              'the person you mean.'),
          TextField(
            key: const ValueKey('co_manager_email'),
            controller: _email,
            autocorrect: false,
            keyboardType: TextInputType.emailAddress,
            onChanged: (_) => setState(() => _error = null),
            decoration:
                InputDecoration(labelText: 'Email', errorText: _error),
          ),
          BusyButton(
            key: const ValueKey('co_manager_write'),
            label: 'Write the invitation',
            busyLabel: 'Preparing it',
            icon: Icons.mail_outline_rounded,
            busy: _busy,
            onPressed: _write,
          ),
          const GroupTitle('Or'),
          RowBlock(children: [
            RowEntry(
              key: const ValueKey('co_manager_share'),
              icon: Icons.link_rounded,
              title: 'Share a link',
              subtitle: 'By message, or any other app',
              onTap: _busy
                  ? null
                  : () => _with((text, _) async {
                        if (!await shareText(text,
                                subject: widget.group.title) &&
                            context.mounted) {
                          await copyText(context, text,
                              message:
                                  'Invitation copied. Paste it into a message.');
                        }
                      }),
            ),
            RowEntry(
              key: const ValueKey('co_manager_code'),
              icon: Icons.password_rounded,
              title: _code == null ? 'Copy a code' : 'Code $_code',
              subtitle: 'For typing it in Trippy',
              end: const Icon(Icons.copy_rounded, size: 20),
              onTap: _busy
                  ? null
                  : () => _with((_, code) => copyText(context, code)),
            ),
          ]),
          Text('Works once, for 14 days. They need a Trippy account.',
              style: TideText.detail.copyWith(color: context.tide.inkMuted)),
        ],
      );
}
