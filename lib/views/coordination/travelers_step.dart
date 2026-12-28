import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../core/utils/traveler_list.dart';
import '../../models/models.dart';
import '../../state/coordination.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';
import '../dashboard/group_trip_dialogs.dart';
import '../ui/ui.dart';
import 'invite_travelers.dart';

String _trips(int count) => count == 1 ? '1 trip' : '$count trips';
String _people(int count) => count == 1 ? '1 person' : '$count people';

/// Who a coordinator plans for: each name gets a trip. Goes on to say that
/// the trips are ready.
class TravelersStep extends ConsumerStatefulWidget {
  final String title;
  final String destination;
  final DateTime start;
  final DateTime end;

  /// How many trips the group has already
  final int existing;

  /// The coordinator of a new group, if they travel too. Without a trip, they
  /// get a new one together with the group.
  final ({String name, Trip? trip})? own;

  /// The group the trips go to. Called again when creating is tried again.
  final Future<TripGroup> Function() group;

  /// Back to the details of a new group
  final VoidCallback? onBack;

  const TravelersStep(
      {super.key,
      required this.title,
      required this.destination,
      required this.start,
      required this.end,
      this.existing = 0,
      this.own,
      required this.group,
      this.onBack});

  /// Adds travelers to a group that exists.
  static Future<void> show(BuildContext context, TripGroup group) =>
      showEditor(
          context,
          (_) => TravelersStep(
                title: group.title,
                destination: group.destination,
                start: group.startDate,
                end: group.endDate,
                existing: group.partyTrips.length,
                group: () async => group,
              ));

  @override
  ConsumerState<TravelersStep> createState() => _TravelersStepState();
}

class _TravelersStepState extends ConsumerState<TravelersStep> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _nameFocus = FocusNode();
  final _drafts = <TravelerDraft>[];
  final _created = <TravelerDraft>[];
  TripGroup? _group;
  bool _busy = false;
  String? _nameError;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  /// Trips in the group that are not of the travelers added here
  int get _others => widget.existing + (widget.own == null ? 0 : 1);

  int get _room =>
      maxTripsPerGroup - _others - _drafts.length - _created.length;

  /// Adds what is typed. False if there is something wrong with it.
  bool _add() {
    final name = _name.text.trim();
    final email = _email.text.trim();
    if (name.isEmpty && email.isEmpty) return true;
    final people = peopleIn('$name, $email');
    final String? error;
    if (name.isEmpty) {
      error = 'Enter a name';
    } else if (people == null || (email.isNotEmpty && !email.contains('@'))) {
      error = 'Check the email';
    } else if (people.length > maxTravelersPerTrip) {
      error = 'Up to $maxTravelersPerTrip people can share a trip';
    } else if (_room < 1) {
      error = 'A group can have up to $maxTripsPerGroup trips';
    } else {
      error = null;
      _drafts.add(TravelerDraft.of(people));
      _name.clear();
      _email.clear();
      _nameFocus.requestFocus();
    }
    setState(() => _nameError = error);
    return error == null;
  }

  Future<void> _paste() async {
    final trips = await showEditor<List<List<Person>>>(
        context, (_) => PasteTravelersSheet(room: _room));
    if (trips == null || !mounted) return;
    setState(() => _drafts.addAll(trips.map(TravelerDraft.of)));
  }

  Future<void> _create() async {
    if (!_add() || _drafts.isEmpty) return;
    final repo = ref.read(tripRepositoryProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      final group = _group ??= await widget.group();
      await createTravelerTrips(repo, group, _drafts, onCreated: (draft) {
        _drafts.remove(draft);
        _created.add(draft);
        if (mounted) setState(() {});
      });
    } catch (e) {
      error = groupErrorMessage(
          _group == null
              ? 'The group couldn\'t be created'
              : '${_trips(_drafts.length)} couldn\'t be created',
          e);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  Future<void> _invite() async {
    await InviteTravelersSheet.show(context, _group!.id,
        tripIds: {for (final d in _created) d.tripId});
    if (mounted) Navigator.pop(context, _group);
  }

  /// Nobody knows about the trips yet; inviting is a separate choice.
  Widget _ready(BuildContext context) {
    final names = [for (final d in _created) d.name];
    final one = names.length == 1;
    final who = one
        ? names.single
        : names.length > 6
            ? 'The travelers'
            : '${names.take(names.length - 1).join(', ')} and ${names.last}';
    return SheetFrame(
      key: const ValueKey('trips_ready'),
      title: '${_trips(names.length)} ${one ? 'is' : 'are'} ready to plan',
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: TideSpace.s2,
        children: [
          FilledButton(
            key: const ValueKey('start_planning'),
            onPressed: () => Navigator.pop(context, _group),
            child: const Text('Start planning'),
          ),
          TextButton(
            key: const ValueKey('invite_now'),
            onPressed: _invite,
            child: Text(one ? 'Invite them now' : 'Invite travelers now'),
          ),
        ],
      ),
      children: [
        Icon(Icons.check_circle_rounded,
            size: 56, color: context.tide.onSuccessTint),
        Text(
            '$who ${one ? 'has' : 'each have'} a trip in ${widget.title}. '
            'They don\'t know about it yet.',
            textAlign: TextAlign.center),
        if (widget.own != null)
          const Text('Your own trip is in the group too.',
              key: ValueKey('own_trip_ready'), textAlign: TextAlign.center),
      ],
    );
  }

  Future<void> _change(TravelerDraft draft) async {
    final changed = await showEditor<List<Person>>(
        context, (_) => _DraftEditor(draft: draft));
    if (changed == null || !mounted) return;
    setState(() =>
        _drafts[_drafts.indexOf(draft)] = TravelerDraft.of(changed));
  }

  @override
  Widget build(BuildContext context) {
    if (_created.isNotEmpty && _drafts.isEmpty && !_busy) {
      return _ready(context);
    }
    final muted = TideText.detail.copyWith(color: context.tide.inkMuted);
    final typed = _name.text.trim().isEmpty ? 0 : 1;
    final count = _drafts.length + typed;
    final done = _created.length;
    return SheetFrame(
      title: 'Travelers',
      actions: [
        if (widget.onBack != null && _group == null)
          IconButton(
            key: const ValueKey('travelers_back'),
            tooltip: 'Back to the details',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _busy ? null : widget.onBack,
          ),
      ],
      hasChanges: () =>
          !_busy && (_drafts.isNotEmpty || _name.text.trim().isNotEmpty),
      footer: BusyButton(
        key: const ValueKey('create_traveler_trips'),
        label: _error != null
            ? 'Try again'
            : count == 0
                ? 'Add a traveler first'
                : 'Create ${_trips(count)}',
        busyLabel: 'Creating trip ${done + 1} of ${done + _drafts.length}',
        busy: _busy,
        onPressed: count == 0 ? null : _create,
      ),
      children: [
        Text('Each traveler gets a trip of their own, '
            '${DateFormatters.tripDates(widget.start, widget.end)} in '
            '${widget.destination}. Nobody is contacted yet.'),
        if (_error != null)
          NoteBanner(
            key: const ValueKey('travelers_error'),
            icon: Icons.warning_amber_rounded,
            tone: NoteTone.bad,
            title: _error!,
            text: done == 0
                ? null
                : '${_trips(done)} of ${done + _drafts.length} exist already. '
                    'Trying again creates only the others.',
          ),
        if (widget.own != null || _drafts.isNotEmpty)
          RowBlock(children: [
            if (widget.own case final own?)
              RowEntry(
                key: const ValueKey('own_trip_row'),
                leading: PersonMark(own.name,
                    color: parsePartyColor(kGroupPartyColorPalette.first)),
                title: own.name,
                subtitle: 'You, with ${own.trip?.title ?? 'a new trip'}',
                end: const SizedBox.shrink(),
              ),
            for (final (i, draft) in _drafts.indexed)
              RowEntry(
                key: ValueKey('traveler_draft_$i'),
                leading: PersonMark(draft.name,
                    color: parsePartyColor(kGroupPartyColorPalette[
                        (_others + done + i) %
                            kGroupPartyColorPalette.length])),
                title: draft.name,
                subtitle: [
                  if (draft.travelers.length > 1)
                    '${_people(draft.travelers.length)}, 1 trip',
                  draft.emails.isEmpty ? 'No email yet' : draft.emailText,
                ].join(' · '),
                end: _busy
                    ? const SizedBox.shrink()
                    : ActionsButton(
                        tooltip: 'More for ${draft.name}',
                        title: draft.name,
                        actions: [
                          MenuAction(Icons.edit_outlined, 'Change',
                              () => _change(draft)),
                          MenuAction(Icons.close_rounded, 'Remove',
                              () => setState(() => _drafts.remove(draft)),
                              destructive: true),
                        ],
                      ),
              ),
          ]),
        TintPanel(title: 'Add a traveler', children: [
          PanelPart(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: TideSpace.s3,
              children: [
                TextField(
                  key: const ValueKey('traveler_name_field'),
                  controller: _name,
                  focusNode: _nameFocus,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() => _nameError = null),
                  decoration: InputDecoration(
                      labelText: 'Name',
                      hintText: 'Such as Leo, or Kim & Jo',
                      errorText: _nameError),
                ),
                TextField(
                  key: const ValueKey('traveler_email_field'),
                  controller: _email,
                  enabled: !_busy,
                  autocorrect: false,
                  keyboardType: TextInputType.emailAddress,
                  onSubmitted: (_) => _add(),
                  decoration: const InputDecoration(
                      labelText: 'Email', hintText: 'Optional'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('add_traveler_button'),
                  onPressed: _busy ? null : _add,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add traveler'),
                ),
              ],
            ),
          ),
        ]),
        Text('People who share a trip go in one name, such as Kim & Jo.',
            style: muted),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('paste_travelers_button'),
            onPressed: _busy ? null : _paste,
            icon: const Icon(Icons.content_paste_rounded),
            label: const Text('Paste a list'),
          ),
        ),
      ],
    );
  }
}

class _DraftEditor extends StatefulWidget {
  final TravelerDraft draft;
  const _DraftEditor({required this.draft});

  @override
  State<_DraftEditor> createState() => _DraftEditorState();
}

class _DraftEditorState extends State<_DraftEditor> {
  late final _text = TextEditingController(
      text: [
    for (final t in widget.draft.travelers)
      [t.name, ?widget.draft.emails[t.id]].join(', '),
  ].join('; '));
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final people = peopleIn(_text.text);
    if (people == null || people.length > maxTravelersPerTrip) {
      setState(() => _error = 'Write a name, a comma, and the email');
    } else {
      Navigator.pop(context, people);
    }
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
        title: 'Change ${widget.draft.name}',
        footer: FilledButton(onPressed: _save, child: const Text('Save')),
        children: [
          TextField(
            key: const ValueKey('traveler_draft_field'),
            controller: _text,
            autofocus: true,
            maxLines: null,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              labelText: 'Name and email',
              helperText: 'Separate people with a semicolon',
              errorText: _error,
            ),
          ),
        ],
      );
}

/// Travelers from a spreadsheet or an email, one trip per line
class PasteTravelersSheet extends StatefulWidget {
  /// How many more trips fit in the group
  final int room;
  const PasteTravelersSheet({super.key, required this.room});

  @override
  State<PasteTravelersSheet> createState() => _PasteTravelersSheetState();
}

class _PasteTravelersSheetState extends State<PasteTravelersSheet> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (:trips, :unread) = readTravelerList(_text.text);
    final people = trips.fold(0, (sum, t) => sum + t.length);
    final fits = trips.length <= widget.room;
    return SheetFrame(
      title: 'Paste a list',
      hasChanges: () => _text.text.trim().isNotEmpty,
      footer: FilledButton(
        key: const ValueKey('paste_travelers_add'),
        onPressed: trips.isEmpty || !fits
            ? null
            : () {
                final found = trips;
                _text.clear();
                Navigator.pop(context, found);
              },
        child: Text(people == 0 ? 'Add' : 'Add ${_people(people)}'),
      ),
      children: [
        const Text('One traveler per line. Put people who share a trip on the '
            'same line.'),
        TextField(
          key: const ValueKey('paste_travelers_field'),
          controller: _text,
          autofocus: true,
          autocorrect: false,
          minLines: 5,
          maxLines: 10,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
              hintText: 'Kim, kim@example.com; Jo, jo@example.com\n'
                  'Maya, maya@example.com\nLeo'),
        ),
        if (!fits)
          NoteBanner(
            icon: Icons.warning_amber_rounded,
            tone: NoteTone.bad,
            title: 'Only ${widget.room} more '
                '${widget.room == 1 ? 'trip fits' : 'trips fit'} in this group',
          ),
        if (unread.isNotEmpty) ...[
          const GroupTitle('Couldn\'t read'),
          RowBlock(children: [
            for (final line in unread)
              RowEntry(
                icon: Icons.help_outline_rounded,
                title: line,
                subtitle: 'Write a name, a comma, and the email',
              ),
          ]),
        ],
        if (trips.isNotEmpty) ...[
          const GroupTitle('Found'),
          RowBlock(children: [
            for (final trip in trips)
              RowEntry(
                leading: PersonMark(trip.first.name),
                title: joinNames([for (final p in trip) p.name]),
                subtitle: [
                  if (trip.length > 1) '1 trip for ${_people(trip.length)}',
                  if (trip.every((p) => p.email == null))
                    'No email yet'
                  else
                    [for (final p in trip) ?p.email].join(', '),
                ].join(' · '),
              ),
          ]),
        ],
      ],
    );
  }
}
