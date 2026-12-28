import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/code_generator.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/coordination.dart';
import '../../state/dissolved_group_cleanup.dart';
import '../../state/group_trip_providers.dart';
import '../../services/auth/auth_service.dart';
import '../../state/trip_providers.dart';
import '../auth/sign_in_screen.dart';
import '../common/share_invite.dart';
import '../common/user_account_button.dart';
import '../coordination/people_sheet.dart';
import '../coordination/travelers_step.dart';
import '../ui/ui.dart';

/// User-facing text for a failed group action. The repositories' own checks
/// carry a readable reason; anything else is a backend error.
String groupErrorMessage(String action, Object error) {
  final reason = switch (error) {
    StateError(:final message) => message,
    ArgumentError(:final message) => '$message',
    _ => null,
  };
  debugPrint('$action: $error');
  return reason == null
      ? '$action. Check your connection and try again.'
      : '$action: $reason';
}

String _noGroupMessage(String code) =>
    'No group found with code "$code". It may have been deleted.';

/// A trip with the name, place and dates of a group
Trip _tripLikeGroup(WidgetRef ref, String title, String destination,
    DateTime start, DateTime end, {String? id}) {
  final userId = ref.read(currentUserIdProvider);
  final home = ref.read(userHomeLocationProvider) != null ? 'Home' : null;
  final now = DateTime.now();
  return Trip(
    id: id ?? const Uuid().v4(),
    title: title,
    destination: destination,
    startDate: start,
    endDate: end,
    ownerId: userId,
    inviteCode: CodeGenerator.generateInviteCode(prefix: 'TRP'),
    members: {userId: MemberRole.owner},
    startLocation: home,
    endLocation: home,
    createdAt: now,
    updatedAt: now,
  );
}

/// Runs what a sheet is for: shows that it is busy, and what went wrong.
mixin _Action<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool busy = false;
  String? error;

  Future<void> run(String failed, Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
    });
    String? message;
    try {
      await action();
    } catch (e) {
      message = groupErrorMessage(failed, e);
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      error = message;
    });
  }

  List<Widget> get errorNote => [
        if (error != null)
          NoteBanner(
            icon: Icons.warning_amber_rounded,
            tone: NoteTone.bad,
            title: error!,
          ),
      ];
}

/// Whether whoever coordinates a new group travels too, and on which trip
enum _Traveling { newTrip, existingTrip, no }

/// A new group, with or without a trip in it
class CreateGroupTripDialog extends ConsumerStatefulWidget {
  const CreateGroupTripDialog({super.key});

  static Future<TripGroup?> show(BuildContext context) =>
      showEditor<TripGroup>(context, (_) => const CreateGroupTripDialog());

  @override
  ConsumerState<CreateGroupTripDialog> createState() =>
      _CreateGroupTripDialogState();
}

class _CreateGroupTripDialogState extends ConsumerState<CreateGroupTripDialog>
    with _Action {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _destination = TextEditingController();
  // Not when it is first used, which may be while closing
  late final _PartyChoice _party;
  late final _ownName = TextEditingController(text: ownName(ref));
  DateTime? _start;
  DateTime? _end;
  Trip? _trip;
  bool _coordinates = false;
  bool _choosingTravelers = false;

  /// Null until the coordinator answers
  _Traveling? _traveling;
  bool _checked = false;

  /// These stay the same when creating is tried again.
  final _groupId = 'grp_${const Uuid().v4().substring(0, 8)}';
  final _ownTripId = const Uuid().v4();
  bool _triedToCreate = false;

  @override
  void initState() {
    super.initState();
    _party = _PartyChoice(ref, 0);
  }

  bool get _guest {
    try {
      return ref.read(authServiceProvider).currentUser?.isAnonymous ?? false;
    } catch (_) {
      // No sign-in service, such as in tests
      return false;
    }
  }

  Future<void> _continue({bool withApple = false}) async {
    final guest = _guest;
    setState(() => _checked = !guest);
    if (!_form.currentState!.validate()) return;
    if (!_coordinates) return _create();
    if (guest) {
      if (!await (withApple ? signInWithApple : signInWithGoogle)(
          context, ref)) {
        return;
      }
      if (!mounted) return;
      if (_ownName.text.trim().isEmpty) _ownName.text = ownName(ref);
      // Their account may have other trips
      setState(() => _trip = null);
      return;
    }
    if (_traveling == null ||
        _traveling == _Traveling.existingTrip && _trip == null) {
      return;
    }
    setState(() => _choosingTravelers = true);
  }

  Future<TripGroup> _createCoordinated() async {
    final repo = ref.read(tripRepositoryProvider);
    final userId = ref.read(currentUserIdProvider);
    final now = DateTime.now();
    // The answer may have been lost, not the group
    if (_triedToCreate) {
      final saved = await repo.getTripGroup(_groupId).catchError((_) => null);
      if (saved != null) return saved;
    }
    _triedToCreate = true;
    final group = TripGroup(
      id: _groupId,
      title: _title.text.trim(),
      destination: _destination.text.trim(),
      startDate: _start!,
      endDate: _end!,
      inviteCode: CodeGenerator.generateInviteCode(prefix: 'GRP'),
      createdByUserId: userId,
      ownerUserId: userId,
      memberUserIds: [userId],
      partyTrips: const {},
      mode: GroupMode.coordinated,
      coordinators: {
        userId: GroupCoordinator(name: _ownName.text.trim(), joinedAt: now),
      },
      createdAt: now,
      updatedAt: now,
    );
    return repo
        .createTripGroup(
          group: group,
          initialPartyTrip: switch (_traveling) {
            _Traveling.newTrip => _tripLikeGroup(ref, group.title,
                group.destination, group.startDate, group.endDate,
                id: _ownTripId),
            _Traveling.existingTrip => _trip,
            _ => null,
          },
          partyDisplayName: _ownName.text.trim(),
          partyColorHex: _party.color,
          defaultVisibility: _party.visibility,
        )
        .timeout(const Duration(seconds: 20));
  }

  @override
  void dispose() {
    _ownName.dispose();
    _title.dispose();
    _destination.dispose();
    _party.dispose();
    super.dispose();
  }

  void _choose(Trip? trip) => setState(() {
        _trip = trip;
        if (trip == null) return;
        // The coordinator's own trip may be shorter than that of the others
        if (!_coordinates || _start == null || _end == null) {
          _start = trip.startDate;
          _end = trip.endDate;
        }
        if (_title.text.trim().isEmpty) _title.text = '${trip.title} (Group)';
        if (_destination.text.trim().isEmpty) {
          _destination.text = trip.destination;
        }
      });

  Future<void> _create() => run('The group couldn\'t be created', () async {
        final repo = ref.read(tripRepositoryProvider);
        final active = ref.read(activeTripIdProvider.notifier);
        final userId = ref.read(currentUserIdProvider);
        final now = DateTime.now();
        final trip = _trip;
        final group = await repo.createTripGroup(
          group: TripGroup(
            id: 'grp_${const Uuid().v4().substring(0, 8)}',
            title: _title.text.trim(),
            destination: _destination.text.trim(),
            startDate: _start!,
            endDate: _end!,
            inviteCode: CodeGenerator.generateInviteCode(prefix: 'GRP'),
            createdByUserId: userId,
            ownerUserId: userId,
            memberUserIds: [userId],
            partyTrips: const {},
            createdAt: now,
            updatedAt: now,
          ),
          initialPartyTrip: trip,
          partyDisplayName: _party.name.text.trim(),
          partyColorHex: _party.color,
          defaultVisibility: _party.visibility,
        );
        if (trip != null) active.selectTrip(trip.id);
        if (mounted) Navigator.pop(context, group);
      });

  /// Asks the coordinator whether they are one of the travelers.
  List<Widget> _ownTripFields() {
    final hasTrips =
        ref.watch(linkableTripsProvider).isNotEmpty || _trip != null;
    RowEntry answer(_Traveling value, IconData icon, String title,
            String subtitle) =>
        RowEntry(
          key: ValueKey('traveling_${value.name}'),
          icon: icon,
          title: title,
          subtitle: subtitle,
          subtitleLines: 3,
          selected: _traveling == value,
          onTap: () => setState(() => _traveling = value),
        );
    return [
      const GroupTitle('Are you traveling too?'),
      RowBlock(children: [
        answer(_Traveling.newTrip, Icons.add_rounded, 'Yes, with a new trip',
            'Trippy makes one for you, with the group\'s destination and dates.'),
        if (hasTrips)
          answer(
              _Traveling.existingTrip,
              Icons.luggage_outlined,
              'Yes, with one of my trips',
              'It joins the group as it is, with its own dates and plans.'),
        answer(_Traveling.no, Icons.edit_calendar_outlined,
            'No, I only plan', 'You can add a trip of your own later.'),
      ]),
      if (_checked && _traveling == null)
        Text('Choose whether you are traveling',
            key: const ValueKey('traveling_error'),
            style: TideText.detail.copyWith(color: context.tide.danger)),
      if (_traveling == _Traveling.existingTrip)
        _TripField(
          key: const ValueKey('own_trip_field'),
          label: 'Your trip',
          trip: _trip,
          error: _checked && _trip == null ? 'Choose a trip' : null,
          onChanged: _choose,
        ),
      if (_traveling != null && _traveling != _Traveling.no) ...[
        const GroupTitle('Your plans start as'),
        PlansPrivacy(
          value: _party.visibility,
          text: 'The others see them. You can make any plan private later.',
          onChanged: (v) => setState(() => _party.visibility = v),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (_choosingTravelers) {
      return TravelersStep(
        title: _title.text.trim(),
        destination: _destination.text.trim(),
        start: _start!,
        end: _end!,
        own: switch (_traveling) {
          _Traveling.newTrip => (name: _ownName.text.trim(), trip: null),
          _Traveling.existingTrip => (name: _ownName.text.trim(), trip: _trip),
          _ => null,
        },
        group: _createCoordinated,
        onBack: () => setState(() => _choosingTravelers = false),
      );
    }
    final guest = _coordinates && _guest;
    return Form(
        key: _form,
        child: SheetFrame(
          title: 'New group trip',
          hasChanges: () =>
              !busy &&
              (_title.text.trim().isNotEmpty ||
                  _destination.text.trim().isNotEmpty),
          footer: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: TideSpace.s2,
            children: [
              BusyButton(
                key: const ValueKey('create_group_submit_button'),
                label: guest
                    ? 'Sign in with Google to continue'
                    : _coordinates
                        ? 'Continue'
                        : 'Create group',
                busyLabel: 'Creating',
                busy: busy,
                onPressed: _continue,
              ),
              if (guest && AuthService.offersApple)
                AppleSignInButton(
                  label: 'Sign in with Apple to continue',
                  onPressed: () => _continue(withApple: true),
                ),
            ],
          ),
          children: [
            ..._detailFields(
              keys: 'create_group',
              title: _title,
              destination: _destination,
              start: _start,
              end: _end,
              onDates: (start, end) => setState(() {
                _start = start;
                _end = end;
              }),
            ),
            const GroupTitle('Who plans the individual trips?'),
            RowBlock(children: [
              RowEntry(
                key: const ValueKey('mode_self'),
                icon: Icons.person_outline_rounded,
                title: 'Each traveler',
                subtitle: 'Everyone links or makes their own trip, and shares '
                    'what they like.',
                subtitleLines: 3,
                selected: !_coordinates,
                onTap: () => setState(() => _coordinates = false),
              ),
              RowEntry(
                key: const ValueKey('mode_coordinated'),
                icon: Icons.groups_outlined,
                title: 'I do, as Trip Coordinator',
                subtitle: 'Trippy makes a trip for each traveler. You fill '
                    'them in, even before anyone joins.',
                subtitleLines: 3,
                selected: _coordinates,
                onTap: () => setState(() => _coordinates = true),
              ),
            ]),
            if (_coordinates && !guest)
              TextFormField(
                key: const ValueKey('coordinator_name_field'),
                controller: _ownName,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                    labelText: 'Your name',
                    helperText: 'Travelers see who plans their trip'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Enter your name' : null,
              ),
            if (_coordinates && !guest) ..._ownTripFields(),
            if (guest)
              const NoteBanner(
                key: ValueKey('coordinator_sign_in_note'),
                icon: Icons.person_outline_rounded,
                title: 'Sign in to be Trip Coordinator',
                text: 'Travelers can then always find you and their trips. '
                    'What you entered here stays.',
              ),
            if (!_coordinates &&
                (ref.watch(linkableTripsProvider).isNotEmpty || _trip != null))
              _TripField(
                key: const ValueKey('create_group_trip_dropdown'),
                label: 'Link a trip',
                trip: _trip,
                optional: true,
                onChanged: _choose,
              ),
            if (!_coordinates && _trip != null)
              ..._party.fields(setState, nameKey: 'create_group_party_name_field'),
            ...errorNote,
          ],
        ),
      );
  }
}

List<Widget> _detailFields({
  required String keys,
  required TextEditingController title,
  required TextEditingController destination,
  required DateTime? start,
  required DateTime? end,
  required void Function(DateTime? start, DateTime? end) onDates,
}) =>
    [
      TextFormField(
        key: ValueKey('${keys}_title_field'),
        controller: title,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Name'),
        validator: (v) =>
            v == null || v.trim().isEmpty ? 'Enter a group name' : null,
      ),
      TextFormField(
        key: ValueKey('${keys}_dest_field'),
        controller: destination,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
            labelText: 'Destination', suffixIcon: Icon(Icons.place_outlined)),
        validator: (v) =>
            v == null || v.trim().isEmpty ? 'Enter a destination' : null,
      ),
      _GroupDates(start: start, end: end, onChanged: onDates),
    ];

class _GroupDates extends StatelessWidget {
  final DateTime? start;
  final DateTime? end;
  final void Function(DateTime? start, DateTime? end) onChanged;

  const _GroupDates(
      {required this.start, required this.end, required this.onChanged});

  Widget _date(BuildContext context, String label, String key, DateTime? value,
          ValueChanged<DateTime> onPicked) =>
      ChoiceField(
        key: ValueKey(key),
        label: label,
        value: value == null ? null : DateFormat.yMMMd().format(value),
        icon: Icons.calendar_today_outlined,
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: value ?? start ?? DateTime.now(),
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
          );
          if (picked != null) onPicked(picked);
        },
      );

  @override
  Widget build(BuildContext context) => FormField<void>(
        validator: (_) {
          if (start == null || end == null) return 'Choose start and end dates';
          if (DateUtils.dateOnly(end!).isBefore(DateUtils.dateOnly(start!))) {
            return 'The end date must be on or after the start date';
          }
          return null;
        },
        builder: (field) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FieldPair(
              _date(context, 'From', 'group_start_date_field', start,
                  (date) => onChanged(date, end)),
              _date(context, 'To', 'group_end_date_field', end,
                  (date) => onChanged(start, date)),
            ),
            if (field.hasError)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Text(field.errorText!,
                    style:
                        TideText.detail.copyWith(color: context.tide.danger)),
              ),
          ],
        ),
      );
}

/// One of the user's trips that can be linked
class _TripField extends ConsumerWidget {
  final String label;
  final Trip? trip;
  final bool optional;
  final String? error;
  final ValueChanged<Trip?> onChanged;

  const _TripField(
      {super.key,
      required this.label,
      required this.trip,
      this.optional = false,
      this.error,
      required this.onChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ChoiceField(
        label: label,
        value: trip?.title,
        hint: optional ? 'Optional' : 'Choose a trip',
        error: error,
        onTap: () => showActions(context, title: label, [
          if (optional)
            MenuAction(Icons.link_off_rounded, 'None', () => onChanged(null),
                checked: trip == null),
          for (final t in ref.read(linkableTripsProvider))
            MenuAction(Icons.luggage_outlined, t.title, () => onChanged(t),
                detail: DateFormatters.tripDates(t.startDate, t.endDate),
                checked: t.id == trip?.id),
        ]),
      );
}

/// How a party appears to the others, and what they see of new plans
class _PartyChoice {
  final TextEditingController name;
  String color;
  GroupVisibilityDefault visibility;

  /// [position] is how many parties are there already.
  _PartyChoice(WidgetRef ref, int position)
      : name = TextEditingController(text: _ownName(ref)),
        color = kGroupPartyColorPalette[
            position % kGroupPartyColorPalette.length],
        visibility = GroupVisibilityDefault.shared;

  _PartyChoice.of(Trip trip)
      : name = TextEditingController(text: trip.groupPartyName ?? ''),
        color = trip.groupPartyColor ?? kGroupPartyColorPalette.first,
        visibility = trip.groupDefaultVisibility;

  static String _ownName(WidgetRef ref) {
    final name =
        ref.read(authServiceProvider).currentUser?.displayName?.trim() ?? '';
    return name.isEmpty ? 'Me' : name.split(' ').first;
  }

  void dispose() => name.dispose();

  List<Widget> fields(void Function(VoidCallback) update,
          {required String nameKey, bool withPrivacy = true}) =>
      [
        TextFormField(
          key: ValueKey(nameKey),
          controller: name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
              labelText: 'Party name', hintText: 'Such as Alex & Sam'),
          validator: (v) =>
              v == null || v.trim().isEmpty ? 'Enter a party name' : null,
        ),
        const _Hint('How the group sees you and whoever travels with you, '
            'such as Kim & Jo or The Garcias.'),
        const GroupTitle('Your color'),
        PartyColors(
            selected: color, onSelected: (hex) => update(() => color = hex)),
        const _Hint('Your plans show in this color on the group\'s days and '
            'maps. A color that stands out from the others makes them easy '
            'to tell apart.'),
        if (withPrivacy) ...[
          const GroupTitle('Your plans start as'),
          PlansPrivacy(
              value: visibility,
              text: 'The others see them. You can make any plan private later.',
              onChanged: (v) => update(() => visibility = v)),
        ],
      ];
}

/// Says what a field is for
class _Hint extends StatelessWidget {
  final String text;
  const _Hint(this.text);

  @override
  Widget build(BuildContext context) => Text(text,
      style: TideText.detail.copyWith(color: context.tide.inkMuted));
}

class PartyColors extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelected;
  const PartyColors({super.key, required this.selected, required this.onSelected});

  static const _names = [
    'Teal',
    'Blue',
    'Amber',
    'Pink',
    'Violet',
    'Emerald',
    'Red',
    'Indigo',
  ];

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (i, hex) in kGroupPartyColorPalette.indexed)
          Builder(builder: (context) {
            final on = hex.toUpperCase() == selected.toUpperCase();
            final color = parsePartyColor(hex);
            return Semantics(
              button: true,
              selected: on,
              child: Tooltip(
                message: _names[i],
                child: Material(
                  color: color,
                  shape: CircleBorder(
                      side: on
                          ? BorderSide(color: context.tide.ink, width: 3)
                          : BorderSide.none),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onSelected(hex),
                    child: SizedBox.square(
                      dimension: TideSpace.touch,
                      child: on
                          ? Icon(Icons.check_rounded, color: readableOn(color))
                          : null,
                    ),
                  ),
                ),
              ),
            );
          }),
      ]);
}

/// What the other parties see of plans that are added from now on
class PlansPrivacy extends StatelessWidget {
  final GroupVisibilityDefault value;
  final String text;

  /// Whether coordinators see private plans too
  final bool coordinated;
  final ValueChanged<GroupVisibilityDefault> onChanged;

  const PlansPrivacy(
      {super.key,
      required this.value,
      required this.text,
      this.coordinated = false,
      required this.onChanged});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Segments<GroupVisibilityDefault>(
            key: const ValueKey('group_default_visibility_toggle'),
            items: const {
              GroupVisibilityDefault.shared: 'Shared',
              GroupVisibilityDefault.private: 'Private',
            },
            selected: value,
            onChanged: onChanged,
          ),
          Text(
            value == GroupVisibilityDefault.private
                ? '${coordinated ? 'Only you and the coordinators see' : 'Only you see'}'
                    ' your plans. You can share any of them.'
                : text,
            style: TideText.detail.copyWith(color: context.tide.inkMuted),
          ),
        ],
      );
}

/// Joining with a code: first what it is, then the trip and the party.
class JoinGroupTripDialog extends ConsumerStatefulWidget {
  final String? initialInviteCode;

  /// Goes straight to choosing a trip once the code is found
  final bool choosing;

  const JoinGroupTripDialog(
      {super.key, this.initialInviteCode, this.choosing = false});

  static Future<TripGroup?> show(BuildContext context,
          {String? initialInviteCode, bool choosing = false}) =>
      showEditor<TripGroup>(
          context,
          (_) => JoinGroupTripDialog(
              initialInviteCode: initialInviteCode, choosing: choosing));

  @override
  ConsumerState<JoinGroupTripDialog> createState() =>
      _JoinGroupTripDialogState();
}

class _JoinGroupTripDialogState extends ConsumerState<JoinGroupTripDialog>
    with _Action {
  final _form = GlobalKey<FormState>();
  late final _code = TextEditingController(
      text: widget.initialInviteCode?.trim().toUpperCase() ?? '');
  // Not when it is first used, which may be while closing
  late final _PartyChoice _party;
  GroupInvitePreview? _preview;
  bool _choosing = false;

  /// Null for a new trip. Until the user picks, a trip whose dates overlap
  /// with the group's, or else a new one.
  Trip? _trip;
  bool _picked = false;

  /// Lets the coordinators manage the trip
  bool _managed = false;

  Trip? _chosen(GroupInvitePreview preview, List<Trip> trips) =>
      _picked ? _trip : overlappingTrip(trips, preview.startDate, preview.endDate);

  @override
  void initState() {
    super.initState();
    _party = _PartyChoice(ref, 1);
    if (_code.text.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _find());
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _party.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final code = _code.text.trim().toUpperCase();
    if (code.isEmpty) {
      setState(() => error = 'Enter the code you got.');
      return;
    }
    await run('The code couldn\'t be checked', () async {
      final found =
          await ref.read(tripRepositoryProvider).getGroupInviteByCode(code);
      if (found == null || found.isDissolved) {
        throw _NoGroup(_noGroupMessage(code));
      }
      if (mounted) {
        setState(() {
          _preview = found;
          _choosing = widget.choosing;
        });
      }
    });
  }

  @override
  Future<void> run(String failed, Future<void> Function() action) =>
      super.run(failed, () async {
        try {
          await action();
        } on _NoGroup catch (e) {
          _notFound = e.message;
        }
      }).then((_) {
        if (mounted && _notFound != null) {
          setState(() {
            error = _notFound;
            _notFound = null;
          });
        }
      });

  String? _notFound;

  Future<void> _join() => run('You couldn\'t join the group', () async {
        final preview = _preview!;
        final active = ref.read(activeTripIdProvider.notifier);
        final navigation = ref.read(navigationProvider.notifier);
        final trip = _chosen(preview, ref.read(linkableTripsProvider)) ??
            _tripLikeGroup(ref, preview.title, preview.destination,
                preview.startDate, preview.endDate);
        final code = _code.text.trim().toUpperCase();
        final repo = ref.read(tripRepositoryProvider);
        final joined = await repo.joinTripGroup(
              inviteCode: code,
              partyTrip: trip,
              partyDisplayName: _party.name.text.trim(),
              partyColorHex: _party.color,
              defaultVisibility: _party.visibility,
            );
        if (joined == null) throw _NoGroup(_noGroupMessage(code));
        var allowed = true;
        if (_managed) {
          try {
            await repo.allowCoordination(trip.id);
          } catch (e) {
            debugPrint('Could not allow coordination: $e');
            allowed = false;
          }
        }
        active.selectTrip(trip.id);
        navigation.openDay();
        if (!mounted) return;
        showMessage(
            context,
            allowed
                ? 'You joined ${joined.title}'
                : 'You joined ${joined.title}, but nobody else can manage '
                    'your trip yet. You can turn it on in the group.');
        Navigator.pop(context, joined);
      });

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    if (preview != null && _choosing) return _chooseParty(preview);
    return SheetFrame(
      title: 'Join a group trip',
      footer: BusyButton(
        key: ValueKey(preview == null
            ? 'join_group_lookup_button'
            : 'join_group_continue_button'),
        label: preview == null ? 'Find group' : 'Continue',
        busyLabel: 'Looking for it',
        busy: busy,
        onPressed:
            preview == null ? _find : () => setState(() => _choosing = true),
      ),
      children: [
        TextField(
          key: const ValueKey('join_group_code_field'),
          controller: _code,
          autofocus: _code.text.isEmpty,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          decoration: const InputDecoration(
              labelText: 'Invite code', hintText: 'GRP-XXXX'),
          onSubmitted: (_) => _find(),
          onChanged: (_) {
            if (_preview != null || error != null) {
              setState(() => _preview = error = null);
            }
          },
        ),
        ...errorNote,
        if (preview != null)
          RowBlock(children: [
            RowEntry(
              icon: Icons.groups_outlined,
              title: preview.title,
              subtitle: '${preview.destination}, '
                  '${DateFormatters.tripDates(preview.startDate, preview.endDate)}\n'
                  'With ${preview.hostPartyName} · '
                  '${_parties(preview.partyCount)}',
              subtitleLines: 4,
            ),
          ]),
      ],
    );
  }

  Widget _chooseParty(GroupInvitePreview preview) {
    final trips = ref.watch(linkableTripsProvider);
    final chosen = _chosen(preview, trips);
    final overlapping = !_picked && chosen != null;
    final newTrip = RowEntry(
      key: const ValueKey('join_with_new'),
      icon: Icons.add_rounded,
      title: 'New trip',
      subtitle: '${preview.title}, '
          '${DateFormatters.tripDates(preview.startDate, preview.endDate)}',
      selected: chosen == null,
      onTap: () => setState(() {
        _picked = true;
        _trip = null;
      }),
    );
    // What is picked comes first
    final ordered = [
      ?chosen,
      ...trips.where((t) => t.id != chosen?.id),
    ];
    return Form(
      key: _form,
      child: SheetFrame(
        title: 'Join ${preview.title}',
        footer: BusyButton(
          key: const ValueKey('join_group_submit_button'),
          label: 'Join group',
          busyLabel: 'Joining',
          busy: busy,
          onPressed: () {
            if (_form.currentState!.validate()) _join();
          },
        ),
        children: [
          const Text('To join a group, you take part with a trip of your own: '
              'a new one, or one you already have. That trip is shared with '
              'the group, and you stay in control: you choose which plans the '
              'others see and which stay private.'),
          const GroupTitle('Which of your trips will you share?'),
          RowBlock(children: [
            if (chosen == null) newTrip,
            for (final trip in ordered)
              RowEntry(
                key: ValueKey('join_with_${trip.id}'),
                icon: Icons.luggage_outlined,
                title: trip.title,
                subtitle:
                    DateFormatters.tripDates(trip.startDate, trip.endDate),
                selected: trip.id == chosen?.id,
                onTap: () => setState(() {
                  _picked = true;
                  _trip = trip;
                }),
              ),
            if (chosen != null) newTrip,
          ]),
          if (overlapping)
            NoteBanner(
              key: const ValueKey('join_overlap_note'),
              icon: Icons.event_available_outlined,
              title: 'Picked because the dates overlap',
              text: '${chosen.title} overlaps with the group\'s dates, so it\'s '
                  'selected. If that\'s not the trip you mean, choose New trip '
                  'instead.',
            ),
          ..._party.fields(setState, nameKey: 'join_group_party_name_field'),
          if (chosen == null ||
              chosen.ownerId == ref.watch(currentUserIdProvider)) ...[
            const GroupTitle('Coordination'),
            CoordinationSwitch(
              coordinators: [preview.hostPartyName],
              value: _managed,
              onChanged: (value) => setState(() => _managed = value),
            ),
          ],
          ...errorNote,
        ],
      ),
    );
  }
}

/// The trip among [trips] that shares the most days with [start] to [end],
/// or null when none shares any.
Trip? overlappingTrip(List<Trip> trips, DateTime start, DateTime end) {
  DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
  Trip? best;
  var most = 0;
  for (final trip in trips) {
    final from = day(trip.startDate).isAfter(day(start))
        ? day(trip.startDate)
        : day(start);
    final to =
        day(trip.endDate).isBefore(day(end)) ? day(trip.endDate) : day(end);
    final days = to.difference(from).inDays + 1;
    if (days > most) {
      most = days;
      best = trip;
    }
  }
  return best;
}

class _NoGroup implements Exception {
  final String message;
  const _NoGroup(this.message);
}

String _parties(int count) => count == 1 ? '1 party' : '$count parties';

/// Name, place and dates of a group
class EditGroupDetailsDialog extends ConsumerStatefulWidget {
  final TripGroup group;
  const EditGroupDetailsDialog({super.key, required this.group});

  static Future<void> show(BuildContext context, TripGroup group) =>
      showEditor(context, (_) => EditGroupDetailsDialog(group: group));

  @override
  ConsumerState<EditGroupDetailsDialog> createState() =>
      _EditGroupDetailsDialogState();
}

class _EditGroupDetailsDialogState extends ConsumerState<EditGroupDetailsDialog>
    with _Action {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.group.title);
  late final _destination =
      TextEditingController(text: widget.group.destination);
  late DateTime? _start = widget.group.startDate;
  late DateTime? _end = widget.group.endDate;

  @override
  void dispose() {
    _title.dispose();
    _destination.dispose();
    super.dispose();
  }

  Future<void> _save() => run('The group couldn\'t be saved', () async {
        await ref.read(tripRepositoryProvider).updateTripGroupDetails(
              widget.group.id,
              title: _title.text,
              destination: _destination.text,
              startDate: _start!,
              endDate: _end!,
            );
        if (mounted) Navigator.pop(context);
      });

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: SheetFrame(
          title: 'Edit details',
          hasChanges: () =>
              !busy &&
              (_title.text != widget.group.title ||
                  _destination.text != widget.group.destination ||
                  _start != widget.group.startDate ||
                  _end != widget.group.endDate),
          footer: BusyButton(
            key: const ValueKey('edit_group_save_button'),
            label: 'Save',
            busyLabel: 'Saving',
            busy: busy,
            onPressed: () {
              if (_form.currentState!.validate()) _save();
            },
          ),
          children: [
            ..._detailFields(
              keys: 'edit_group',
              title: _title,
              destination: _destination,
              start: _start,
              end: _end,
              onDates: (start, end) => setState(() {
                _start = start;
                _end = end;
              }),
            ),
            Text('Linked trips keep their own dates.',
                style:
                    TideText.detail.copyWith(color: context.tide.inkMuted)),
            ...errorNote,
          ],
        ),
      );
}

/// Name and color of the user's own party
class PartyDialog extends ConsumerStatefulWidget {
  final TripGroup group;
  final Trip trip;
  const PartyDialog({super.key, required this.group, required this.trip});

  static Future<void> show(BuildContext context, TripGroup group, Trip trip) =>
      showEditor(context, (_) => PartyDialog(group: group, trip: trip));

  @override
  ConsumerState<PartyDialog> createState() => _PartyDialogState();
}

class _PartyDialogState extends ConsumerState<PartyDialog> with _Action {
  final _form = GlobalKey<FormState>();
  late final _party = _PartyChoice.of(widget.trip);

  @override
  void dispose() {
    _party.dispose();
    super.dispose();
  }

  Future<void> _save() => run('Your party couldn\'t be saved', () async {
        await ref.read(tripRepositoryProvider).updatePartyGroupSettings(
              groupId: widget.group.id,
              tripId: widget.trip.id,
              displayName: _party.name.text.trim(),
              colorHex: _party.color,
              defaultVisibility: _party.visibility,
            );
        if (mounted) Navigator.pop(context);
      });

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: SheetFrame(
          title: 'Your party',
          footer: BusyButton(
            key: const ValueKey('save_group_settings_button'),
            label: 'Save',
            busyLabel: 'Saving',
            busy: busy,
            onPressed: () {
              if (_form.currentState!.validate()) _save();
            },
          ),
          children: [
            ..._party.fields(setState,
                nameKey: 'party_name_field', withPrivacy: false),
            ...errorNote,
          ],
        ),
      );
}

/// Gives the group to the owner of another party
class TransferGroupOwnershipDialog extends ConsumerStatefulWidget {
  final TripGroup group;
  const TransferGroupOwnershipDialog({super.key, required this.group});

  static Future<void> show(BuildContext context, TripGroup group) =>
      showEditor(context, (_) => TransferGroupOwnershipDialog(group: group));

  @override
  ConsumerState<TransferGroupOwnershipDialog> createState() =>
      _TransferGroupOwnershipDialogState();
}

class _TransferGroupOwnershipDialogState
    extends ConsumerState<TransferGroupOwnershipDialog> with _Action {
  String? _chosen;
  bool _stays = true;

  Future<void> _transfer(String ownerId) =>
      run('The group couldn\'t be handed over', () async {
        final navigator = Navigator.of(context);
        await ref.read(tripRepositoryProvider).transferGroupOwnership(
            widget.group.id, ownerId,
            staysCoordinator: _stays);
        if (mounted) navigator.pop();
      });

  /// Coordinated trips come along, so only someone who has access to them can
  /// take over.
  Widget _toCoManager(BuildContext context, TripGroup group) {
    final people = [
      for (final id in group.coordinatorUserIds)
        if (!group.isOwnedBy(id)) id,
    ];
    final chosen = _chosen;
    return SheetFrame(
      title: 'Hand over the group',
      footer: people.isEmpty
          ? null
          : BusyButton(
              key: const ValueKey('transfer_group_confirm_button'),
              label: 'Hand over',
              busyLabel: 'Handing over',
              busy: busy,
              onPressed: chosen == null ? null : () => _transfer(chosen),
            ),
      children: [
        if (people.isEmpty)
          const Text(
            'You can hand this group to a co-manager. Add the person under '
            'Co-managers first.',
            key: ValueKey('transfer_group_no_targets'),
          )
        else ...[
          const Text('The new owner gets the group and the trips you made for '
              'travelers. Trips that travelers own stay theirs.'),
          RowBlock(children: [
            for (final id in people)
              RowEntry(
                key: ValueKey('transfer_target_$id'),
                leading: PersonMark(group.coordinatorName(id)),
                title: group.coordinatorName(id),
                selected: id == chosen,
                onTap: () => setState(() => _chosen = id),
              ),
          ]),
          RowBlock(children: [
            SwitchEntry(
              switchKey: const ValueKey('transfer_stay'),
              title: 'Stay as co-manager',
              subtitle: _stays
                  ? 'You keep planning the trips with them.'
                  : 'You lose access to the trips you coordinate.',
              value: _stays,
              onChanged: (value) => setState(() => _stays = value),
            ),
          ]),
        ],
        ...errorNote,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    if (group.mode == GroupMode.coordinated || group.hasCoordinatedTrips) {
      return _toCoManager(context, group);
    }
    // The new owner is whoever owns the party's trip.
    final owners = {
      for (final party in group.sortedParties)
        if (party.tripOwnerId case final owner? when !group.isOwnedBy(owner))
          party.tripId: owner,
    };
    final parties = [
      for (final party in group.sortedParties)
        if (owners.containsKey(party.tripId)) party,
    ];
    final owner = owners[_chosen];
    return SheetFrame(
      title: 'Hand over the group',
      footer: parties.isEmpty
          ? null
          : BusyButton(
              key: const ValueKey('transfer_group_confirm_button'),
              label: 'Hand over',
              busyLabel: 'Handing over',
              busy: busy,
              onPressed: owner == null ? null : () => _transfer(owner),
            ),
      children: [
        if (parties.isEmpty)
          const Text(
            'You can hand the group to a party that has a trip in it. Invite '
            'someone to link their trip first.',
            key: ValueKey('transfer_group_no_targets'),
          )
        else ...[
          const Text('The new owner can edit, hand over and delete this group. '
              'You can\'t do that any more then.'),
          RowBlock(children: [
            for (final party in parties)
              RowEntry(
                key: ValueKey('transfer_target_${party.tripId}'),
                leading: PersonMark(party.displayName,
                    color: parsePartyColor(party.colorHex)),
                title: party.displayName,
                selected: party.tripId == _chosen,
                onTap: () => setState(() => _chosen = party.tripId),
              ),
          ]),
        ],
        ...errorNote,
      ],
    );
  }
}

/// What deleting [group] does to the trips in it
String deleteGroupText(TripGroup group, String me) {
  final others = [
    for (final party in group.sortedParties)
      if (!party.memberIds.contains(me)) party.displayName,
  ];
  final names = others.length < 2
      ? others.join()
      : '${others.take(others.length - 1).join(', ')} and ${others.last}';
  return '${others.isEmpty ? 'Its invite code stops working. ' : '$names '
                '${others.length == 1 ? 'is' : 'are'} still in it. '}'
            '${group.hasCoordinatedTrips ? 'Trips that travelers own stay '
                    'theirs, and coordinators lose access to them. The other '
                    'trips stay with you and whoever joined them. ' : 'Every '
                    'party keeps its own trip and gets back the plans it '
                    'shared. '}This can\'t be undone.';
}

/// Asks, then deletes the group for everyone. True if it is gone.
Future<bool> deleteGroup(
    BuildContext context, WidgetRef ref, TripGroup group) async {
  final me = ref.read(currentUserIdProvider);
  final cleanup = ref.read(dissolvedGroupCleanupProvider.notifier);
  if (!await confirmDelete(
        context,
        group.title,
        action: 'Delete group',
        text: deleteGroupText(group, me),
      ) ||
      !context.mounted) {
    return false;
  }
  try {
    await cleanup.deleteOwnedGroup(group.id);
    return true;
  } catch (e) {
    if (context.mounted) {
      showMessage(
          context, groupErrorMessage('The group couldn\'t be deleted', e));
    }
    return false;
  }
}

/// Links one of the user's trips to a group, or a new one
class LinkTripDialog extends ConsumerStatefulWidget {
  final TripGroup group;

  /// Starts with a new trip
  final bool createNew;
  const LinkTripDialog(
      {super.key, required this.group, this.createNew = false});

  static Future<void> show(BuildContext context, TripGroup group,
          {bool createNew = false}) =>
      showEditor(context,
          (_) => LinkTripDialog(group: group, createNew: createNew));

  @override
  ConsumerState<LinkTripDialog> createState() => _LinkTripDialogState();
}

class _LinkTripDialogState extends ConsumerState<LinkTripDialog> with _Action {
  final _form = GlobalKey<FormState>();
  // Not when it is first used, which may be while closing
  late final _PartyChoice _party;
  late bool _createNew =
      widget.createNew || ref.read(linkableTripsProvider).isEmpty;
  Trip? _trip;
  bool _checked = false;

  /// Kept across retries so a failed link does not create a second trip.
  Trip? _newTrip;

  @override
  void initState() {
    super.initState();
    _party = _PartyChoice(ref, widget.group.partyTrips.length);
  }

  @override
  void dispose() {
    _party.dispose();
    super.dispose();
  }

  Future<void> _link() => run('The trip couldn\'t be linked', () async {
        final repo = ref.read(tripRepositoryProvider);
        final group = widget.group;
        final trip = _createNew
            ? _newTrip ??= await repo.createTrip(_tripLikeGroup(
                ref,
                group.title,
                group.destination,
                group.startDate,
                group.endDate))
            : _trip!;
        await repo.linkTripToGroup(
          groupId: group.id,
          trip: trip,
          partyDisplayName: _party.name.text,
          partyColorHex: _party.color,
          defaultVisibility: _party.visibility,
        );
        if (mounted) Navigator.pop(context);
      });

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    return Form(
      key: _form,
      child: SheetFrame(
        title: 'Link a trip',
        footer: BusyButton(
          key: const ValueKey('link_trip_confirm_button'),
          label: 'Link trip',
          busyLabel: 'Linking',
          busy: busy,
          onPressed: () {
            setState(() => _checked = true);
            final complete = _form.currentState!.validate();
            if (complete && (_createNew || _trip != null)) _link();
          },
        ),
        children: [
          if (ref.watch(linkableTripsProvider).isNotEmpty || _trip != null)
            Segments<bool>(
              key: const ValueKey('link_trip_mode_toggle'),
              items: const {false: 'One of my trips', true: 'New trip'},
              selected: _createNew,
              onChanged: (value) => setState(() => _createNew = value),
            ),
          if (_createNew)
            Text('Adds "${group.title}" to your trips, '
                '${DateFormatters.tripDates(group.startDate, group.endDate)} '
                'in ${group.destination}.')
          else
            _TripField(
              key: const ValueKey('link_trip_dropdown'),
              label: 'Your trip',
              trip: _trip,
              error: _checked && _trip == null ? 'Choose a trip' : null,
              onChanged: (trip) => setState(() => _trip = trip),
            ),
          ..._party.fields(setState, nameKey: 'link_trip_party_name_field'),
          ...errorNote,
        ],
      ),
    );
  }
}

/// Takes one of the user's trips out of a group. What the party shares as a
/// plan of the group needs a new home first.
class UnlinkTripDialog extends ConsumerStatefulWidget {
  final TripGroup group;
  final Trip trip;
  const UnlinkTripDialog({super.key, required this.group, required this.trip});

  static Future<void> show(BuildContext context, TripGroup group, Trip trip) =>
      showEditor(context, (_) => UnlinkTripDialog(group: group, trip: trip));

  @override
  ConsumerState<UnlinkTripDialog> createState() => _UnlinkTripDialogState();
}

class _UnlinkTripDialogState extends ConsumerState<UnlinkTripDialog>
    with _Action {
  List<OwnedGroupItemRef>? _items;

  /// The party that gets an item, or null to keep it
  final _takers = <String, String?>{};

  List<GroupPartySummary> get _others => [
        for (final party in widget.group.sortedParties)
          if (party.tripId != widget.trip.id) party,
      ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) =>
        run('Your shared plans couldn\'t be loaded', _load));
  }

  Future<void> _load() async {
    final items = await ref
        .read(tripRepositoryProvider)
        .getOwnedGroupItems(widget.group.id, widget.trip.id);
    if (!mounted) return;
    setState(() {
      _items = items;
      for (final item in items) {
        _takers.putIfAbsent(item.itemId, () => _others.firstOrNull?.tripId);
      }
    });
  }

  Future<void> _move(OwnedGroupItemRef item) async {
    final repo = ref.read(tripRepositoryProvider);
    final groupId = widget.group.id;
    final tripId = widget.trip.id;
    final taker =
        _others.where((p) => p.tripId == _takers[item.itemId]).firstOrNull;
    if (taker != null) {
      return repo.transferGroupItemOwnership(
        groupId: groupId,
        itemType: item.itemType,
        itemId: item.itemId,
        newOwnerTripId: taker.tripId,
        newOwnerPartyName: taker.displayName,
      );
    }
    switch (item.itemType) {
      case GroupItemType.activity:
        await repo.downgradeGroupActivity(
          groupId: groupId,
          groupActivity: (await repo.getGroupActivities(groupId))
              .firstWhere((a) => a.id == item.itemId),
          targetTripId: tripId,
        );
      case GroupItemType.stay:
        await repo.downgradeGroupStay(
          groupId: groupId,
          groupStay: (await repo.getGroupStays(groupId))
              .firstWhere((s) => s.id == item.itemId),
          targetTripId: tripId,
        );
      case GroupItemType.flight:
        await repo.downgradeGroupFlight(
          groupId: groupId,
          groupFlight: (await repo.getGroupFlights(groupId))
              .firstWhere((f) => f.id == item.itemId),
          targetTripId: tripId,
        );
    }
  }

  Future<void> _unlink() => run('The trip couldn\'t be unlinked', () async {
        try {
          for (final item in _items!) {
            await _move(item);
          }
          await ref.read(tripRepositoryProvider).leaveTripGroup(
              groupId: widget.group.id, tripId: widget.trip.id);
        } catch (_) {
          // Some of the plans may have moved already
          await _load();
          rethrow;
        }
        if (mounted) Navigator.pop(context);
      });

  @override
  Widget build(BuildContext context) {
    final items = _items ?? const <OwnedGroupItemRef>[];
    final trip = widget.trip;
    final me = ref.watch(currentUserIdProvider);
    final coordinates = trip.isCoordinatedBy(me);
    final who = trip.travelerNames;
    final keeper = trip.ownerId == me
        ? 'you'
        : widget.group.isCoordinator(trip.ownerId)
            ? widget.group.coordinatorName(trip.ownerId)
            : who;
    return SheetFrame(
      title: coordinates ? 'Take $who out of the group' : 'Unlink your trip',
      footer: BusyButton(
        key: const ValueKey('unlink_trip_confirm_button'),
        label: coordinates ? 'Take out of the group' : 'Unlink trip',
        busyLabel: _items == null
            ? 'Checking the plans'
            : coordinates
                ? 'Taking it out'
                : 'Unlinking',
        busy: busy,
        onPressed: _items == null
            ? () => run('Your shared plans couldn\'t be loaded', _load)
            : _unlink,
      ),
      children: [
        Text(coordinates
            ? 'The trip is no longer part of ${widget.group.title}, and its '
                'coordination ends. It stays with $keeper'
                '${keeper == who || trip.travelerUserIds.isEmpty ? '' : ' and whoever joined it'}.'
                '${keeper == 'you' ? ' You can delete it under My Trips.' : ''}'
            : '${widget.trip.title} stays yours, and only you see it. It is no '
                'longer part of ${widget.group.title}.'),
        if (items.isNotEmpty)
          Column(
            key: const ValueKey('leave_group_blocking_panel'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: TideSpace.s3,
            children: [
              Text(
                'You own ${items.length == 1 ? '1 shared plan' : '${items.length} shared plans'}. '
                'Choose what happens to ${items.length == 1 ? 'it' : 'them'}.',
                style: TideText.bodyStrong,
              ),
              for (final item in items) _item(context, item),
            ],
          ),
        ...errorNote,
      ],
    );
  }

  Widget _item(BuildContext context, OwnedGroupItemRef item) {
    final others = _others;
    final kind = switch (item.itemType) {
      GroupItemType.activity => PlanKind.attraction,
      GroupItemType.stay => PlanKind.stay,
      GroupItemType.flight => PlanKind.flight,
    };
    void choose(String? tripId) =>
        setState(() => _takers[item.itemId] = tripId);
    final taker = _takers[item.itemId];
    return SurfaceBlock(
      padding: const EdgeInsets.all(TideSpace.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: TideSpace.s3,
        children: [
          Row(children: [
            KindIcon(kind),
            const SizedBox(width: TideSpace.s3),
            Expanded(child: Text(item.title, style: TideText.subhead)),
          ]),
          if (others.isEmpty)
            const Text('It goes back to your own trip.')
          else if (others.length == 1)
            Segments<String?>(
              items: {
                others.single.tripId: 'Hand to ${others.single.displayName}',
                null: 'Keep it mine',
              },
              selected: taker,
              onChanged: choose,
            )
          else
            ChoiceField(
              label: 'What happens to it',
              value: taker == null
                  ? 'Keep it mine'
                  : 'Hand to ${others.firstWhere((p) => p.tripId == taker).displayName}',
              onTap: () => showActions(context, title: item.title, [
                for (final party in others)
                  MenuAction(Icons.person_outline_rounded,
                      'Hand to ${party.displayName}',
                      () => choose(party.tripId),
                      checked: taker == party.tripId),
                MenuAction(
                    Icons.lock_outline_rounded, 'Keep it mine', () => choose(null),
                    checked: taker == null),
              ]),
            ),
        ],
      ),
    );
  }
}

/// Asks before an invite code is replaced, as the old one stops working.
Future<bool> confirmNewInviteCode(BuildContext context) => confirm(
      context,
      title: 'Replace the invite code?',
      text: 'The old code and links with it stop working. People who already '
          'joined stay.',
      action: 'Replace',
    );

Future<void> replaceGroupCode(
    BuildContext context, WidgetRef ref, TripGroup group) async {
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(tripRepositoryProvider);
  if (!await confirmNewInviteCode(context)) return;
  var message = 'New invite code ready to share';
  try {
    await repo
        .resetGroupInviteCode(
            group, CodeGenerator.generateInviteCode(prefix: 'GRP'))
        .timeout(const Duration(seconds: 20));
  } catch (e) {
    debugPrint('Could not replace the invite code: $e');
    message = 'The code could not be replaced. Check your connection.';
  }
  messenger.showSnackBar(SnackBar(content: Text(message)));
}

/// The ways to send the code of a group
Future<void> shareGroupInvite(BuildContext context, TripGroup group) {
  final link = groupInviteLink(group.inviteCode);
  final message = inviteMessage(
      title: group.title, code: group.inviteCode, from: sharerName(context));
  return showEditor<void>(context, (sheet) {
    void copy(String text, String done) {
      Clipboard.setData(ClipboardData(text: text));
      Navigator.pop(sheet);
      showMessage(context, done);
    }

    return SheetFrame(
      title: 'Invite to ${group.title}',
      children: [
        SurfaceBlock(child: SelectableText(message)),
        FilledButton.icon(
          key: const ValueKey('share_group_share'),
          onPressed: () {
            Navigator.pop(sheet);
            shareInvite(context, title: group.title, code: group.inviteCode);
          },
          icon: const Icon(Icons.ios_share_rounded),
          label: const Text('Share invitation'),
        ),
        OutlinedButton.icon(
          key: const ValueKey('share_group_copy_message'),
          onPressed: () =>
              copy(message, 'Invitation copied. Paste it into a message.'),
          icon: const Icon(Icons.copy_rounded),
          label: const Text('Copy invitation'),
        ),
        ButtonRow(children: [
          OutlinedButton.icon(
            key: const ValueKey('share_group_copy_link'),
            onPressed: () => copy(link, 'Invite link copied'),
            icon: const Icon(Icons.link_rounded),
            label: const Text('Copy link'),
          ),
          OutlinedButton.icon(
            key: const ValueKey('share_group_email'),
            onPressed: () {
              Navigator.pop(sheet);
              final subject = Uri.encodeComponent('Join "${group.title}"');
              final body = Uri.encodeComponent(message);
              launchUrl(Uri.parse('mailto:?subject=$subject&body=$body'));
            },
            icon: const Icon(Icons.mail_outline_rounded),
            label: const Text('Email'),
          ),
        ]),
      ],
    );
  });
}

/// The code of a group, to copy and share
class GroupInviteCodeRow extends StatelessWidget {
  final TripGroup group;
  const GroupInviteCodeRow({super.key, required this.group});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(group.inviteCode, style: TideText.heading),
                Text('Invite code',
                    style: TideText.detail
                        .copyWith(color: context.tide.inkMuted)),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('copy_group_code_${group.id}'),
            tooltip: 'Copy code',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () => copyText(context, group.inviteCode),
          ),
          IconButton(
            key: ValueKey('share_group_code_${group.id}'),
            tooltip: 'Share invite',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () => shareGroupInvite(context, group),
          ),
        ]),
      );
}
