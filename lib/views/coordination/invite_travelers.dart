import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../core/utils/traveler_list.dart';
import '../../models/models.dart';
import '../../services/sharing/share_text.dart';
import '../../state/coordination.dart';
import '../../state/group_trip_providers.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';

/// A traveler of a trip, and what the coordinators know about them
class _Guest {
  final Trip trip;
  final Traveler traveler;
  final OpenInvite? invite;
  final String email;
  const _Guest(this.trip, this.traveler, this.invite, this.email);

  String get id => traveler.id;
  String get name => traveler.name;
  bool isInvited(DateTime now) =>
      trip.statusOf(id, invite, now) == TravelerStatus.invited;
}

/// Travelers of [trips] who did not join yet
List<_Guest> _waiting(WidgetRef ref, TripGroup group, Iterable<Trip> trips) {
  final emails = ref.watch(travelerEmailsProvider(group.id)).value ?? const {};
  return [
    for (final trip in trips)
      if (trip.travelers.any((t) => !trip.hasJoined(t.id)))
        for (final traveler in trip.travelers)
          if (!trip.hasJoined(traveler.id))
            _Guest(
              trip,
              traveler,
              ref.watch(openInvitesProvider(trip.id)).value?[traveler.id],
              emails[trip.id]?[traveler.id] ?? '',
            ),
  ];
}

TripGroup? _group(WidgetRef ref, String id) => ref
    .watch(userGroupTripsProvider)
    .value
    ?.where((g) => g.id == id)
    .firstOrNull;

Future<String> _codeFor(WidgetRef ref, TripGroup group, _Guest guest) =>
    codeForTraveler(ref.read(tripRepositoryProvider), group, guest.trip,
        guest.traveler, guest.invite,
        userId: ref.read(currentUserIdProvider));

String _me(WidgetRef ref, TripGroup group) =>
    group.coordinatorName(ref.read(currentUserIdProvider));

/// Opens an email to [guest] in the user's mail app; copies it without one.
Future<void> _write(BuildContext context, WidgetRef ref, TripGroup group,
    _Guest guest, String to, String message) async {
  final open = ref.read(emailOpenerProvider);
  final code = await _codeFor(ref, group, guest);
  final text = travelerInviteText(
    traveler: guest.name,
    coordinator: _me(ref, group),
    trip: guest.trip,
    code: code,
    message: message,
  );
  var opened = false;
  try {
    opened = await open(
        to: to, subject: 'Your trip: ${guest.trip.title}', body: text);
  } catch (e) {
    debugPrint('No mail app: $e');
  }
  if (!opened && context.mounted) {
    await copyText(context, text,
        message: 'No mail app was found. The invitation was copied.');
  }
}

Future<void> _saveEmail(
    WidgetRef ref, Trip trip, String travelerId, String email) async {
  final all = ref.read(travelerEmailsProvider(trip.groupId!)).value ?? const {};
  final emails = {...?all[trip.id]};
  if ((emails[travelerId] ?? '') == email) return;
  await ref.read(tripRepositoryProvider).updateTravelers(
      trip, trip.travelers,
      emails: {...emails, travelerId: email});
}

/// Inviting one traveler: by email, a link or a code of their own
class InviteTravelerSheet extends ConsumerStatefulWidget {
  final String groupId;
  final String tripId;
  final String travelerId;
  const InviteTravelerSheet(
      {super.key,
      required this.groupId,
      required this.tripId,
      required this.travelerId});

  static Future<void> show(
          BuildContext context, Trip trip, Traveler traveler) =>
      showEditor(
          context,
          (_) => InviteTravelerSheet(
              groupId: trip.groupId!,
              tripId: trip.id,
              travelerId: traveler.id));

  @override
  ConsumerState<InviteTravelerSheet> createState() =>
      _InviteTravelerSheetState();
}

class _InviteTravelerSheetState extends ConsumerState<InviteTravelerSheet> {
  final _email = TextEditingController();
  bool _filled = false;
  bool _busy = false;
  String? _emailError;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    await attempt(context, action, failed: 'The invitation couldn\'t be made');
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _send(TripGroup group, _Guest guest) async {
    final email = _email.text.trim();
    if (!isEmail(email)) {
      setState(() => _emailError =
          email.isEmpty ? 'Enter their email' : 'Check the email');
      return;
    }
    await _run(() async {
      await _saveEmail(ref, guest.trip, guest.id, email);
      if (mounted) await _write(context, ref, group, guest, email, '');
    });
  }

  Future<void> _share(TripGroup group, _Guest guest) => _run(() async {
        final text = travelerInviteText(
          traveler: guest.name,
          coordinator: _me(ref, group),
          trip: guest.trip,
          code: await _codeFor(ref, group, guest),
        );
        if (await shareText(text, subject: 'Your trip: ${guest.trip.title}')) {
          return;
        }
        if (mounted) {
          await copyText(context, text,
              message: 'Invitation copied. Paste it into a message.');
        }
      });

  Future<void> _copy(TripGroup group, _Guest guest) => _run(() async {
        final code = await _codeFor(ref, group, guest);
        if (mounted) await copyText(context, code);
      });

  @override
  Widget build(BuildContext context) {
    final group = _group(ref, widget.groupId);
    final trip = ref
        .watch(userTripsProvider)
        .value
        ?.where((t) => t.id == widget.tripId)
        .firstOrNull;
    final guest = group == null || trip == null
        ? null
        : _waiting(ref, group, [trip])
            .where((g) => g.id == widget.travelerId)
            .firstOrNull;
    if (group == null || guest == null) {
      return const SheetFrame(title: 'Invite', children: [
        Text('They have joined, or are not on this trip any more.'),
      ]);
    }
    if (!_filled && ref.watch(travelerEmailsProvider(group.id)).hasValue) {
      _filled = true;
      _email.text = guest.email;
    }
    final invited = guest.isInvited(ref.watch(currentTimeProvider));
    return SheetFrame(
      title: 'Invite ${guest.name}',
      children: [
        Text('${guest.name} can see and change the trip you made for them, and '
            'see what the group shares.'),
        TextField(
          key: const ValueKey('invite_email_field'),
          controller: _email,
          autocorrect: false,
          keyboardType: TextInputType.emailAddress,
          onChanged: (_) => setState(() => _emailError = null),
          decoration:
              InputDecoration(labelText: 'Email', errorText: _emailError),
        ),
        BusyButton(
          key: const ValueKey('invite_by_email'),
          label: 'Write the invitation',
          busyLabel: 'Preparing it',
          icon: Icons.mail_outline_rounded,
          busy: _busy,
          onPressed: () => _send(group, guest),
        ),
        Text('Your mail app opens with everything filled in.',
            style: TideText.detail.copyWith(color: context.tide.inkMuted)),
        const GroupTitle('Or'),
        RowBlock(children: [
          RowEntry(
            key: const ValueKey('invite_by_link'),
            icon: Icons.link_rounded,
            title: 'Share a link',
            subtitle: 'By message, or any other app',
            onTap: _busy ? null : () => _share(group, guest),
          ),
          RowEntry(
            key: const ValueKey('invite_by_code'),
            icon: Icons.password_rounded,
            title: invited ? 'Code ${guest.invite!.code}' : 'Copy a code',
            subtitle: 'For typing it in Trippy',
            end: const Icon(Icons.copy_rounded, size: 20),
            onTap: _busy ? null : () => _copy(group, guest),
          ),
        ]),
        Text(
            'Works once, for 30 days, and only for ${guest.name}\'s trip. You '
            'can cancel it.',
            style: TideText.detail.copyWith(color: context.tide.inkMuted)),
        if (invited)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('cancel_invite'),
              style: dangerTextButton(context),
              onPressed: _busy
                  ? null
                  : () => _run(() => ref
                      .read(tripRepositoryProvider)
                      .cancelTravelerInvite(guest.trip.id, guest.id)),
              icon: const Icon(Icons.block_rounded),
              label: const Text('Cancel the invitation'),
            ),
          ),
      ],
    );
  }
}

/// Inviting several travelers. Each gets an email of their own, as each has
/// their own link; the mail app opens for one after the other.
class InviteTravelersSheet extends ConsumerStatefulWidget {
  final String groupId;
  final Set<String>? tripIds;
  const InviteTravelersSheet({super.key, required this.groupId, this.tripIds});

  static Future<void> show(BuildContext context, String groupId,
          {Set<String>? tripIds}) =>
      showEditor(context,
          (_) => InviteTravelersSheet(groupId: groupId, tripIds: tripIds));

  @override
  ConsumerState<InviteTravelersSheet> createState() =>
      _InviteTravelersSheetState();
}

class _InviteTravelersSheetState extends ConsumerState<InviteTravelersSheet> {
  final _message = TextEditingController();

  /// What the user chose. Others are chosen if they were not invited yet.
  final _chosen = <String, bool>{};
  final _written = <String>{};
  bool _busy = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _next(TripGroup group, _Guest guest) async {
    setState(() => _busy = true);
    final done = await attempt(
        context,
        () => _write(
            context, ref, group, guest, guest.email, _message.text),
        failed: 'The invitation couldn\'t be made');
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (done) _written.add(guest.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final group = _group(ref, widget.groupId);
    if (group == null) {
      return const SheetFrame(
          title: 'Invite travelers', children: [LinearProgressIndicator()]);
    }
    final now = ref.watch(currentTimeProvider);
    final trips = coordinatedTrips(
        group,
        ref.watch(userTripsProvider).value ?? const [],
        ref.watch(currentUserIdProvider));
    final guests = _waiting(ref, group, [
      for (final trip in trips)
        if (widget.tripIds?.contains(trip.id) ?? true) trip,
    ]);
    bool chosen(_Guest g) =>
        g.email.isNotEmpty && (_chosen[g.id] ?? !g.isInvited(now));
    final next = [
      for (final g in guests)
        if (chosen(g) && !_written.contains(g.id)) g,
    ];
    return SheetFrame(
      title: 'Invite travelers',
      footer: guests.isEmpty
          ? null
          : BusyButton(
              key: const ValueKey('write_next_invite'),
              label: next.isEmpty
                  ? (_written.isEmpty ? 'Choose who to invite' : 'Done')
                  : 'Write to ${next.first.name}'
                      '${next.length > 1 ? ' (${next.length} to go)' : ''}',
              busyLabel: 'Preparing it',
              busy: _busy,
              onPressed: next.isNotEmpty
                  ? () => _next(group, next.first)
                  : _written.isEmpty
                      ? null
                      : () => Navigator.pop(context),
            ),
      children: [
        if (guests.isEmpty)
          const Text('Everyone has joined.')
        else ...[
          const Text('Your mail app opens once for each person, as everyone '
              'has a link of their own. You send it there.'),
          RowBlock(children: [
            for (final g in guests)
              RowEntry(
                key: ValueKey('invite_${g.id}'),
                leading: PersonMark(g.name,
                    color: parsePartyColor(g.trip.groupPartyColor)),
                title: g.name,
                subtitle: _written.contains(g.id)
                    ? 'Prepared in your mail app'
                    : [
                        g.email.isEmpty ? 'Add an email to invite' : g.email,
                        if (g.isInvited(now))
                          'invited ${DateFormatters.shortDate.format(g.invite!.createdAt)}',
                      ].join(' · '),
                end: g.email.isEmpty
                    ? const Icon(Icons.add_rounded)
                    : _written.contains(g.id)
                        ? Icon(Icons.mark_email_read_outlined,
                            color: context.tide.primary)
                        : IgnorePointer(
                            child: Checkbox(
                                value: chosen(g), onChanged: (_) {}),
                          ),
                onTap: _busy
                    ? null
                    : g.email.isEmpty
                        ? () => InviteTravelerSheet.show(
                            context, g.trip, g.traveler)
                        : _written.contains(g.id)
                            ? null
                            : () => setState(() => _chosen[g.id] = !chosen(g)),
              ),
          ]),
          TextField(
            key: const ValueKey('invite_message_field'),
            controller: _message,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
                labelText: 'Message',
                hintText: 'Optional, for everyone you choose'),
          ),
        ],
      ],
    );
  }
}
