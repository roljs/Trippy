import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/coordination.dart';
import '../../state/trip_providers.dart';
import '../dashboard/group_trip_detail_screen.dart';
import '../onboarding/hero_page.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';

/// An invitation to a trip that was planned for somebody, or to help
/// coordinate a group. Says who sees what before they join.
class PersonalInviteScreen extends ConsumerStatefulWidget {
  final PersonalInvite invite;
  const PersonalInviteScreen({super.key, required this.invite});

  static Future<void> open(BuildContext context, PersonalInvite invite) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => PersonalInviteScreen(invite: invite)));

  @override
  ConsumerState<PersonalInviteScreen> createState() =>
      _PersonalInviteScreenState();
}

class _PersonalInviteScreenState extends ConsumerState<PersonalInviteScreen> {
  late final _name = TextEditingController(text: ownName(ref));
  String? _nameError;
  bool _busy = false;
  late bool _usable = widget.invite.isUsable(DateTime.now()) ||
      // Their own, opened again: joining takes them to the trip
      widget.invite.usedBy == ref.read(currentUserIdProvider);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _planner =>
      widget.invite.coordinatorNames.firstOrNull ?? 'The coordinator';

  Future<void> _join() async {
    final invite = widget.invite;
    if (invite.isForCoordinator && _name.text.trim().isEmpty) {
      setState(() => _nameError = 'Enter your name');
      return;
    }
    final repo = ref.read(tripRepositoryProvider);
    final me = ref.read(currentUserIdProvider);
    final active = ref.read(activeTripIdProvider.notifier);
    final navigation = ref.read(navigationProvider.notifier);
    final known = ref.read(knownCoordinatorsProvider.notifier);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    var joined = false;
    final asked = await attempt(context, () async {
      joined = await (invite.isForCoordinator
              ? repo.acceptCoordinatorInvite(invite.code, me,
                  name: _name.text.trim())
              : repo.acceptTravelerInvite(invite.code, me))
          .timeout(const Duration(seconds: 30));
    }, failed: 'You couldn\'t join');
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (asked && !joined) _usable = false;
    });
    if (!joined) return;
    // They came for this trip or group, so the introduction does not cover it.
    ref.read(welcomeTourCompletedProvider.notifier).setCompleted(true);
    if (invite.isForCoordinator) {
      showMessage(context, 'You now coordinate ${invite.title}');
      await navigator.pushReplacement(MaterialPageRoute<void>(
          builder: (_) => GroupTripDetailScreen(groupId: invite.groupId!)));
      return;
    }
    final tripId = invite.tripId!;
    final trip = await repo.getTripById(tripId).catchError((_) => null);
    if (trip != null) known.know(tripId, trip.coordinatorIds);
    active.selectTrip(tripId);
    navigation.openDay();
    if (!mounted) return;
    showMessage(context, 'You joined ${invite.title}');
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final invite = widget.invite;
    if (!_usable) {
      return HeroPage(
        key: const ValueKey('invite_used'),
        scene: TripScene.road,
        title: 'This invitation no longer works',
        footer: [
          FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Go to Trippy')),
        ],
        children: [
          HeroText('It was used already, canceled, or ran out. Each invitation '
              'is for one person and works once. Ask '
              '${invite.coordinatorNames.isEmpty ? 'the coordinator' : _planner}'
              ' for a new one.'),
        ],
      );
    }
    final names = invite.coordinatorNames;
    final many = names.length > 1;
    return HeroPage(
      key: const ValueKey('personal_invite'),
      scene: TripScene.forDestination(invite.title),
      lowPicture: true,
      title: invite.isForCoordinator
          ? 'Coordinate ${invite.title}'
          : '${invite.travelerName}, join your trip',
      footer: [
        BusyButton(
          key: const ValueKey('accept_invite'),
          label: invite.isForCoordinator ? 'Join as co-manager' : 'Join my trip',
          busyLabel: 'Joining',
          busy: _busy,
          onPressed: _join,
        ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Not now'),
        ),
      ],
      children: invite.isForCoordinator
          ? [
              HeroText('$_planner asks you to help plan the trips of this '
                  'group. You can see and change every coordinated trip, and '
                  'add and invite travelers.'),
              TextField(
                key: const ValueKey('coordinator_name'),
                controller: _name,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => setState(() => _nameError = null),
                decoration: InputDecoration(
                  labelText: 'Your name',
                  helperText: 'Travelers see who plans their trip',
                  errorText: _nameError,
                ),
              ),
            ]
          : [
              HeroText('$_planner planned this trip for you. Once you join, you '
                  'can see and change all of it.'),
              RowBlock(children: [
                RowEntry(
                  icon: Icons.luggage_outlined,
                  title: invite.title,
                  subtitle: invite.startDate == null || invite.endDate == null
                      ? null
                      : DateFormatters.formatTripDateRange(
                          invite.startDate!, invite.endDate!),
                ),
              ]),
              NoteBanner(
                icon: Icons.visibility_outlined,
                title: '$_planner can see everything in this trip',
                text: '${many ? '${joinNames(names)} coordinate it.' : '$_planner coordinates it.'}'
                    ' That includes documents and notes you add, private ones '
                    'too.',
              ),
            ],
    );
  }
}
