import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/traveler_list.dart';
import '../../models/models.dart';
import '../../state/coordination.dart';
import '../../state/group_trip_providers.dart';
import '../../state/travel_documents.dart';
import '../../state/trip_providers.dart';
import '../dashboard/group_trip_dialogs.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'invite_travelers.dart';

/// Who has access to a coordinated trip, and why
class TripPeopleSheet extends ConsumerWidget {
  final Trip trip;
  const TripPeopleSheet({super.key, required this.trip});

  static Future<void> show(BuildContext context, Trip trip) =>
      showEditor(context, (_) => TripPeopleSheet(trip: trip));

  Future<void> _remove(BuildContext context, WidgetRef ref, Trip trip,
      String userId, String name) async {
    if (!await confirm(
          context,
          title: 'Remove $name from this trip?',
          text: 'Whoever joined as $name can no longer see or change it. The '
              'trip and its plans stay, and you can send a new invitation.',
          action: 'Remove',
          destructive: true,
        ) ||
        !context.mounted) {
      return;
    }
    final documents = ref.read(travelDocumentServerProvider);
    if (await attempt(
        context,
        () => ref.read(tripRepositoryProvider).removeFromTrip(trip.id, userId),
        failed: '$name couldn\'t be removed')) {
      unawaited(documents.tidy(trip.id));
    }
  }

  Future<void> _leave(BuildContext context, WidgetRef ref, Trip trip,
      String coordinator) async {
    if (!await confirm(
          context,
          title: 'Leave ${trip.title}?',
          text: 'You can no longer see it. The trip and its plans stay with '
              '$coordinator, who can invite you again.',
          action: 'Leave',
          destructive: true,
        ) ||
        !context.mounted) {
      return;
    }
    final navigator = Navigator.of(context);
    final repo = ref.read(tripRepositoryProvider);
    final active = ref.read(activeTripIdProvider.notifier);
    final me = ref.read(currentUserIdProvider);
    final documents = ref.read(travelDocumentServerProvider);
    if (await attempt(context, () => repo.leaveTrip(trip.id, me),
        failed: 'You couldn\'t leave the trip')) {
      unawaited(documents.tidy(trip.id));
      active.selectTrip(null);
      if (navigator.mounted) navigator.popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserIdProvider);
    final trip = ref
            .watch(userTripsProvider)
            .value
            ?.where((t) => t.id == this.trip.id)
            .firstOrNull ??
        this.trip;
    final group = ref
        .watch(userGroupTripsProvider)
        .value
        ?.where((g) => g.id == trip.groupId)
        .firstOrNull;
    String coordinator(String id) => group?.coordinatorName(id) ?? 'Coordinator';
    final owner = trip.ownerId == me ? 'you' : coordinator(trip.ownerId);
    final manages = trip.can(me, TripAction.removeTraveler);
    final waiting = [
      for (final t in trip.travelers)
        if (!trip.hasJoined(t.id)) t,
    ];
    final others = [
      for (final id in trip.members.keys)
        if (!trip.coordinatorIds.contains(id)) id,
    ]..sort((a, b) => a == me
        ? -1
        : b == me
            ? 1
            : 0);
    var unnamed = 0;
    return SheetFrame(
      title: 'On this trip',
      children: [
        RowBlock(children: [
          for (final id in others)
            Builder(builder: (context) {
              final traveler = trip.travelers
                  .where((t) => t.id == trip.travelerUserIds[id])
                  .firstOrNull;
              final name = traveler?.name ??
                  (trip.ownerId == id && trip.groupPartyName != null
                      ? trip.groupPartyName!
                      : 'Traveler ${++unnamed}');
              return RowEntry(
                key: ValueKey('person_$id'),
                leading: PersonMark(name,
                    color: parsePartyColor(trip.groupPartyColor)),
                title: id == me ? 'You' : name,
                subtitle: trip.members[id]!.displayName,
                end: manages && id != me && id != trip.ownerId
                    ? ActionsButton(
                        key: ValueKey('person_menu_$id'),
                        tooltip: 'More for $name',
                        title: name,
                        actions: [
                          MenuAction(Icons.person_remove_outlined,
                              'Remove from this trip',
                              () => _remove(context, ref, trip, id, name),
                              destructive: true),
                        ],
                      )
                    : null,
              );
            }),
          for (final id in trip.coordinatorIds)
            RowEntry(
              key: ValueKey('person_$id'),
              leading: PersonMark(coordinator(id)),
              title: id == me ? 'You' : coordinator(id),
              subtitle: [
                group?.isOwnedBy(id) ?? false
                    ? 'Trip Coordinator'
                    : 'Co-manager',
                if (trip.ownerId == id) 'owns this trip',
              ].join(', '),
            ),
        ]),
        if (waiting.isNotEmpty && trip.can(me, TripAction.invite)) ...[
          const GroupTitle('Not joined yet'),
          RowBlock(children: [
            for (final t in waiting)
              RowEntry(
                key: ValueKey('invite_person_${t.id}'),
                leading: PersonMark(t.name),
                title: t.name,
                subtitle: 'Invite',
                onTap: () => InviteTravelerSheet.show(context, trip, t),
              ),
          ]),
        ],
        if (!manages) ...[
          Text(
              'You can leave this trip, or ask $owner to make you its owner.',
              style: TideText.detail.copyWith(color: context.tide.inkMuted)),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('leave_trip'),
              style: dangerTextButton(context),
              onPressed: () => _leave(context, ref, trip, owner),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Leave this trip'),
            ),
          ),
        ],
      ],
    );
  }
}

/// Names, emails and color of the travelers of one trip
class EditTravelersSheet extends ConsumerStatefulWidget {
  final TripGroup group;
  final Trip trip;
  const EditTravelersSheet(
      {super.key, required this.group, required this.trip});

  static Future<void> show(BuildContext context, TripGroup group, Trip trip) =>
      showEditor(
          context, (_) => EditTravelersSheet(group: group, trip: trip));

  @override
  ConsumerState<EditTravelersSheet> createState() => _EditTravelersSheetState();
}

class _Line {
  final String id;
  final TextEditingController name;
  final TextEditingController email;
  _Line(this.id, String name, String email)
      : name = TextEditingController(text: name),
        email = TextEditingController(text: email);

  void dispose() {
    name.dispose();
    email.dispose();
  }
}

class _EditTravelersSheetState extends ConsumerState<EditTravelersSheet> {
  final _form = GlobalKey<FormState>();
  final _lines = <_Line>[];
  late String _color =
      widget.trip.groupPartyColor ?? kGroupPartyColorPalette.first;
  bool _loaded = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  void _load(Map<String, String> emails) {
    _loaded = true;
    _lines.addAll([
      for (final t in widget.trip.travelers)
        _Line(t.id, t.name, emails[t.id] ?? ''),
    ]);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final travelers = [
      for (final l in _lines) Traveler(id: l.id, name: l.name.text.trim()),
    ];
    final kept = {for (final t in travelers) t.id};
    final leaving = [
      for (final t in widget.trip.travelers)
        if (!kept.contains(t.id) && widget.trip.hasJoined(t.id)) t.name,
    ];
    if (leaving.isNotEmpty &&
        !await confirm(
          context,
          title: 'Remove ${joinNames(leaving)}?',
          text: 'They can no longer see or change this trip.',
          action: 'Remove',
          destructive: true,
        )) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    final repo = ref.read(tripRepositoryProvider);
    final trip = widget.trip;
    final saved = await attempt(context, () async {
      await repo.updateTravelers(trip, travelers, emails: {
        for (final l in _lines) l.id: l.email.text.trim(),
      });
      await repo.updatePartyGroupSettings(
        groupId: widget.group.id,
        tripId: trip.id,
        displayName: joinNames([for (final t in travelers) t.name]),
        colorHex: _color,
        defaultVisibility: trip.groupDefaultVisibility,
      );
    }, failed: 'This couldn\'t be saved');
    if (!mounted) return;
    setState(() => _busy = false);
    if (saved) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final emails = ref.watch(travelerEmailsProvider(widget.group.id));
    if (!_loaded) {
      // Saving without having them would delete them.
      if (!emails.hasValue) {
        return SheetFrame(title: 'Travelers of this trip', children: [
          if (emails.hasError)
            const NoteBanner(
                icon: Icons.warning_amber_rounded,
                tone: NoteTone.bad,
                title: 'The emails couldn\'t be loaded',
                text: 'Check your connection and try again.')
          else
            const LinearProgressIndicator(),
        ]);
      }
      _load(emails.value![widget.trip.id] ?? const {});
    }
    return Form(
      key: _form,
      child: SheetFrame(
        title: 'Name, color and email',
        footer: BusyButton(
          key: const ValueKey('save_travelers'),
          label: 'Save',
          busyLabel: 'Saving',
          busy: _busy,
          onPressed: _save,
        ),
        children: [
          for (final (i, line) in _lines.indexed)
            SurfaceBlock(
              key: ValueKey(line.id),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: TideSpace.s3,
                children: [
                  TextFormField(
                    key: ValueKey('edit_traveler_name_$i'),
                    controller: line.name,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Name',
                      suffixIcon: _lines.length == 1
                          ? null
                          : IconButton(
                              tooltip: 'Remove ${line.name.text}',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () =>
                                  setState(() => _lines.remove(line)),
                            ),
                    ),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'Enter a name' : null,
                  ),
                  TextFormField(
                    key: ValueKey('edit_traveler_email_$i'),
                    controller: line.email,
                    autocorrect: false,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                        labelText: 'Email',
                        hintText: 'Optional',
                        helperText: 'Only coordinators see it'),
                    validator: (v) =>
                        v == null || v.trim().isEmpty || isEmail(v.trim())
                            ? null
                            : 'Check the email',
                  ),
                ],
              ),
            ),
          if (_lines.length < maxTravelersPerTrip)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('add_person_to_trip'),
                onPressed: () => setState(() =>
                    _lines.add(_Line(newTravelerId(), '', ''))),
                icon: const Icon(Icons.person_add_alt_rounded),
                label: const Text('Someone who shares this trip'),
              ),
            ),
          const GroupTitle('Color'),
          PartyColors(
              selected: _color,
              onSelected: (hex) => setState(() => _color = hex)),
        ],
      ),
    );
  }
}

/// Gives the trip to someone who joined it. Coordinators keep managing it.
Future<void> makeOwner(BuildContext context, WidgetRef ref, TripGroup group,
    Trip trip, Traveler traveler, String userId) async {
  final helpers = [
    for (final id in trip.coordinatorIds)
      if (id != ref.read(currentUserIdProvider)) group.coordinatorName(id),
  ];
  if (!await confirm(
        context,
        title: 'Make ${traveler.name} the owner?',
        text: 'The trip then belongs to ${traveler.name}. '
            '${joinNames(['You', ...helpers])} keep coordinating it until '
            '${traveler.name} ends that, and only ${traveler.name} can delete '
            'it.',
        action: 'Make owner',
      ) ||
      !context.mounted) {
    return;
  }
  await attempt(
      context,
      () => ref.read(tripRepositoryProvider).makeTravelerOwner(trip.id, userId),
      failed: 'The owner couldn\'t be changed');
}

/// Lets the owner of a trip allow the coordinators to manage it, or end that
class CoordinationSwitch extends StatelessWidget {
  /// The owner of the group first
  final List<String> coordinators;
  final bool value;
  final ValueChanged<bool>? onChanged;
  const CoordinationSwitch(
      {super.key,
      required this.coordinators,
      required this.value,
      required this.onChanged});

  @override
  Widget build(BuildContext context) => RowBlock(children: [
        SwitchEntry(
          switchKey: const ValueKey('allow_coordination'),
          title: 'Let ${coordinators.first} manage my trip',
          subtitle: value && coordinators.length > 1
              ? '${joinNames(coordinators)} can see and change everything on '
                  'it, private plans and documents too.'
              : '${coordinators.first} and co-managers see and can change '
                  'everything on it, private plans and documents too. You can '
                  'end this at any time.',
          value: value,
          onChanged: onChanged,
        ),
      ]);
}
