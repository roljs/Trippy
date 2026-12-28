import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/group_logistics.dart';
import '../../state/plan_actions.dart';
import '../../state/trip_providers.dart';
import '../common/add_activity_sheet.dart';
import '../common/add_flight_sheet.dart';
import '../common/add_stay_sheet.dart';
import '../common/plan_editor.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'open_in_trip.dart';

/// Lets a coordinator enter a flight, stay or activity, then choose whose trips
/// it goes to. [dates] are those of [from], a trip they can change.
Future<void> addForSeveral(BuildContext context, String groupId,
    PartyPlans from, GroupItemType type) =>
    inTrip(
      context,
      from.tripId,
      () => showEditor(
        context,
        (_) => PlanReceiver(
          onItem: (item) =>
              AddToTripsSheet.show(context, groupId: groupId, item: item),
          child: switch (type) {
            GroupItemType.flight => const AddFlightSheet(),
            GroupItemType.stay => const AddStaySheet(),
            GroupItemType.activity => const AddActivitySheet(),
          },
        ),
      ),
    );

/// Adds one plan to several trips of a group: once for all of them, or as a
/// copy for each.
class AddToTripsSheet extends ConsumerStatefulWidget {
  final String groupId;
  final Object item;

  /// The trip that has it already. Null for a plan that is not saved yet.
  final String? sourceTripId;

  const AddToTripsSheet(
      {super.key,
      required this.groupId,
      required this.item,
      this.sourceTripId});

  /// True if it was added.
  static Future<bool> show(BuildContext context,
          {required String groupId,
          required Object item,
          String? sourceTripId}) async =>
      await showEditor<bool>(
          context,
          (_) => AddToTripsSheet(
              groupId: groupId, item: item, sourceTripId: sourceTripId)) ??
      false;

  @override
  ConsumerState<AddToTripsSheet> createState() => _AddToTripsSheetState();
}

class _AddToTripsSheetState extends ConsumerState<AddToTripsSheet> {
  bool _shared = true;
  bool _byCoordinators = true;

  /// What the user chose, over what is suggested
  final _picked = <String, bool>{};

  /// Trying again must not add a second copy
  final _ids = <String, String>{};
  final _done = <String>{};
  bool _busy = false;
  bool _failed = false;

  String? get _source => widget.sourceTripId;

  (PlanKind, String, String) get _about => switch (widget.item) {
        final Flight f => (
            PlanKind.flight,
            flightName(f),
            '${f.departureAirport} → ${f.arrivalAirport}, '
                '${DateFormatters.dayHeader.format(f.departureTime)}, '
                '${DateFormatters.time12.format(f.departureTime)}'
          ),
        final Stay s => (
            PlanKind.stay,
            s.name,
            '${DateFormatters.tripDates(s.checkInDate, s.checkOutDate)}, '
                '${nightsText(s.nights)}'
          ),
        final Activity a => (
            PlanKind.of(a.category),
            a.title,
            '${DateFormatters.dayHeader.format(a.date)}, ${activityTime(a)}'
          ),
        _ => throw ArgumentError.value(widget.item),
      };

  Future<void> _add(List<PartyPlans> all, List<PartyPlans> chosen) async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final repo = ref.read(tripRepositoryProvider);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (_shared) {
        final tripId =
            _source ?? all.firstWhere((p) => p.canEdit && p.seesAll).tripId;
        final trip = ref
            .read(userTripsProvider)
            .value!
            .firstWhere((t) => t.id == tripId);
        final item = _source != null
            ? widget.item
            : copyFor(widget.item, tripId, _idFor('shared'));
        await ref
            .read(planActionsProvider)
            .shareWithGroup(trip, item,
                participants: chosen.length == all.length
                    ? null
                    : [for (final p in chosen) p.tripId],
                ownedByCoordinators: _source == null || _byCoordinators)
            .timeout(const Duration(seconds: 20));
      } else {
        for (final party in chosen) {
          final id = party.tripId;
          if (id == _source || _done.contains(id)) continue;
          await switch (copyFor(widget.item, id, _idFor(id),
              personal: _source != null)) {
            final Flight f => repo.addFlight(f),
            final Stay s => repo.addStay(s),
            final Activity a => repo.addActivity(a),
            _ => throw StateError('Not a plan'),
          }
              .timeout(const Duration(seconds: 20));
          _done.add(id);
        }
      }
      if (!mounted) return;
      navigator.pop(true);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            content: Text('${_about.$2} is in the plans of '
                '${chosen.length == 1 ? chosen.single.name : '${chosen.length} trips'}')));
    } catch (e) {
      debugPrint('Could not add to trips: $e');
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
    }
  }

  String _idFor(String key) => _ids[key] ??= const Uuid().v4();

  @override
  Widget build(BuildContext context) {
    final (kind, title, time) = _about;
    final everyone = ref.watch(groupLogisticsProvider(widget.groupId));
    final parties = _shared
        ? everyone
        : everyone.where((p) => p.seesAll && p.canEdit).toList();
    final clashes = {
      for (final p in parties)
        p.tripId: p.tripId == _source ? null : clashOf(p, widget.item),
    };
    bool isChosen(PartyPlans p) =>
        p.tripId == _source ||
        _done.contains(p.tripId) ||
        (_picked[p.tripId] ?? clashes[p.tripId] == null);
    final chosen = parties.where(isChosen).toList();
    final added =
        _shared ? chosen.length : chosen.where((p) => p.tripId != _source).length;
    final source = everyone.where((p) => p.tripId == _source).firstOrNull;
    return SheetFrame(
      title: _source == null ? 'Add to trips' : 'Add to other trips',
      footer: BusyButton(
        key: const ValueKey('add_to_trips'),
        label: added == 0
            ? 'Choose who takes part'
            : _failed
                ? 'Try again'
                : added == 1
                    ? 'Add to 1 trip'
                    : 'Add to $added trips',
        busyLabel: 'Adding',
        busy: _busy,
        onPressed: added == 0 ? null : () => _add(everyone, chosen),
      ),
      children: [
        if (_failed)
          NoteBanner(
            icon: Icons.warning_amber_rounded,
            tone: NoteTone.bad,
            title: _done.isEmpty
                ? 'It could not be added'
                : 'Added to ${_done.length} of $added trips',
            text: 'Check your connection and try again.',
          ),
        RowBlock(children: [
          RowEntry(leading: KindIcon(kind), title: title, subtitle: time),
        ]),
        Segments<bool>(
          key: const ValueKey('shared_or_copies'),
          items: const {true: 'One shared plan', false: 'A copy for each'},
          selected: _shared,
          onChanged: (v) => setState(() => _shared = v),
        ),
        Text(
          _shared
              ? 'You change it once for everybody. Travelers can opt out.'
              : 'Each trip has its own, which can be changed without the '
                  'others.${_source == null ? '' : ' Notes, codes, seats and documents stay where they are.'}',
          style: TideText.detail.copyWith(color: context.tide.inkMuted),
        ),
        const GroupTitle('Who takes part?'),
        RowBlock(children: [
          SwitchEntry(
            key: const ValueKey('takes_part_all'),
            title: 'Everybody',
            value: parties.isNotEmpty && chosen.length == parties.length,
            onChanged: _busy
                ? null
                : (on) => setState(() {
                      for (final p in parties) {
                        _picked[p.tripId] = on;
                      }
                    }),
          ),
          for (final p in parties)
            SwitchEntry(
              key: ValueKey('takes_part_${p.tripId}'),
              title: p.name,
              subtitle: p.tripId == _source ? 'Has it already' : clashes[p.tripId],
              value: isChosen(p),
              onChanged: _busy || p.tripId == _source || _done.contains(p.tripId)
                  ? null
                  : (on) => setState(() => _picked[p.tripId] = on),
            ),
        ]),
        if (_shared && source != null) ...[
          const GroupTitle('Who can change it?'),
          RowBlock(children: [
            for (final (value, name, about) in [
              (true, 'The coordinators', 'You and your co-managers'),
              (false, source.name, 'Whoever can change their trip'),
            ])
              RowEntry(
                key: ValueKey('shared_by_${value ? 'coordinators' : 'party'}'),
                title: name,
                subtitle: about,
                selected: _byCoordinators == value,
                onTap: () => setState(() => _byCoordinators = value),
              ),
          ]),
        ],
      ],
    );
  }
}
