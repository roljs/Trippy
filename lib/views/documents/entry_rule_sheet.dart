import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/logistics/trip_countries.dart';
import '../../core/utils/countries.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/travel_documents.dart';
import '../common/country_picker.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';

/// Somebody a country's rule applies to, with the passport used there
typedef RulePerson = ({
  String tripId,
  String travelerId,
  String name,
  String? nationality,
});

/// Sets what a country asks for: who needs a visa, how long passports must be
/// valid, and other documents. With [groupId], for all coordinated trips of
/// the group; what is set for one person is always kept in their trip.
class EntryRuleSheet extends ConsumerStatefulWidget {
  final CountryVisit visit;
  final List<RulePerson> people;

  /// The rules of the trips of [people] for this country
  final Map<String, EntryRule> ofTrips;
  final EntryRule? ofGroup;
  final String? groupId;

  const EntryRuleSheet(
      {super.key,
      required this.visit,
      required this.people,
      required this.ofTrips,
      this.ofGroup,
      this.groupId});

  /// For the open trip, or for its group if the user coordinates both
  static Future<void> ofTrip(BuildContext context, WidgetRef ref,
      TripDocuments docs, CountryVisit visit) {
    final trip = docs.trip;
    final forGroup =
        trip.isCoordinated && ref.read(coordinatesActiveGroupProvider);
    final own = docs.ownRules[visit.code];
    return showEditor(
      context,
      (_) => EntryRuleSheet(
        visit: visit,
        people: peopleOf(docs, visit.code),
        ofTrips: {trip.id: ?own},
        ofGroup: docs.groupRules[visit.code],
        groupId: forGroup ? trip.groupId : null,
      ),
    );
  }

  static List<RulePerson> peopleOf(TripDocuments docs, String country) => [
        for (final t in docs.travelers)
          (
            tripId: docs.trip.id,
            travelerId: t.id,
            name: t.name,
            nationality:
                passportFor(country, t.id, docs.documents)?.nationality,
          ),
      ];

  @override
  ConsumerState<EntryRuleSheet> createState() => _EntryRuleSheetState();
}

class _EntryRuleSheetState extends ConsumerState<EntryRuleSheet> {
  /// What applies now: that of the group, and of a single trip over it
  late final EntryRule _before = () {
    final group =
        widget.ofGroup ?? EntryRule(country: widget.visit.code);
    final own = _isOneTrip ? widget.ofTrips.values.firstOrNull : null;
    return own?.over(group) ?? group;
  }();
  late final Map<String, bool> _visa = {..._before.visa};
  late final Map<String, bool> _person = {
    for (final rule in widget.ofTrips.values) ...rule.visaOfTraveler,
  };
  late int? _months = _before.validMonths;
  late List<String>? _others = _before.otherDocuments;
  final _added = <String>{};
  bool _busy = false;
  late final String _start = _signature;

  @override
  void initState() {
    super.initState();
    _start;
  }

  String get _signature => [
        ..._visa.entries.map((e) => '${e.key}${e.value}'), '|', //
        ..._person.entries.map((e) => '${e.key}${e.value}'), '|',
        _months, _others,
      ].join('\u0000');

  /// What the user changed here
  bool _isChanged(String nationality) =>
      _visa[nationality] != _before.visa[nationality];
  bool get _monthsChanged => _months != _before.validMonths;
  bool get _othersChanged =>
      _others?.join('\u0000') != _before.otherDocuments?.join('\u0000');

  /// The rule of the group with the changes. What only one trip has set
  /// differently stays there.
  EntryRule _ofGroup() {
    final group = widget.ofGroup;
    return EntryRule(
      country: widget.visit.code,
      visa: {
        ...?group?.visa,
        for (final MapEntry(:key, :value) in _visa.entries)
          if (_isChanged(key)) key: value,
      },
      validMonths: _monthsChanged ? _months : group?.validMonths,
      otherDocuments: _othersChanged ? _others : group?.otherDocuments,
    );
  }

  EntryRule _ofTrip(String tripId) {
    final group = widget.ofGroup;
    final own = widget.ofTrips[tripId];
    final forGroup = widget.groupId != null;
    // What an assistant set for the group is confirmed for this trip by having
    // it here too
    bool isToCheck(String key) => group?.toCheck.containsKey(key) ?? false;
    return EntryRule(
      country: widget.visit.code,
      visa: forGroup
          // What was just set for the group must not be hidden by the trip
          ? {
              for (final MapEntry(:key, :value)
                  in (own?.visa ?? const <String, bool>{}).entries)
                if (!_isChanged(key)) key: value,
            }
          : {
              for (final MapEntry(:key, :value) in _visa.entries)
                if (group?.visa[key] != value || isToCheck(key)) key: value,
            },
      visaOfTraveler: {
        // Of travelers who are not shown here
        for (final MapEntry(:key, :value)
            in (own?.visaOfTraveler ?? const <String, bool>{}).entries)
          if (widget.people.every((p) => p.travelerId != key)) key: value,
        for (final p in widget.people)
          if (p.tripId == tripId) p.travelerId: ?_person[p.travelerId],
      },
      validMonths: forGroup
          ? (_monthsChanged ? null : own?.validMonths)
          : _months == group?.validMonths &&
                  !isToCheck(EntryRule.validMonthsKey)
              ? null
              : _months,
      otherDocuments: forGroup
          ? (_othersChanged ? null : own?.otherDocuments)
          : _others?.join('\u0000') == group?.otherDocuments?.join('\u0000') &&
                  !isToCheck(EntryRule.otherDocumentsKey)
              ? null
              : _others,
      // Not shown here, so not confirmed
      toCheck: _isOneTrip ? const {} : own?.toCheck ?? const {},
    );
  }

  bool get _isOneTrip =>
      {for (final p in widget.people) p.tripId}.length == 1;

  Future<void> _save() async {
    setState(() => _busy = true);
    final data = ref.read(travelDocumentDataProvider);
    final groupId = widget.groupId;
    final tripIds = {
      ...widget.ofTrips.keys,
      for (final p in widget.people) p.tripId,
    };
    final done = await attempt(context, () async {
      if (groupId != null) {
        await data.saveRule(_ofGroup(), groupId: groupId);
      }
      for (final id in tripIds) {
        final rule = _ofTrip(id);
        // Most trips have nothing of their own
        if (rule.isEmpty && !widget.ofTrips.containsKey(id)) continue;
        await data.saveRule(rule, tripId: id);
      }
    }, failed: 'This could not be saved');
    if (!mounted) return;
    setState(() => _busy = false);
    if (done) Navigator.pop(context);
  }

  static String _monthsText(int months) => switch (months) {
        0 => 'Until they leave',
        1 => '1 month after leaving',
        _ => '$months months after leaving',
      };

  Future<void> _pickMonths() async {
    final months = await showEditor<int>(
      context,
      (context) => SheetFrame(title: 'Valid for at least', children: [
        RowBlock(children: [
          for (final m in const [0, 1, 2, 3, 6])
            RowEntry(
              key: ValueKey('months_$m'),
              title: _monthsText(m),
              selected: m == _months,
              onTap: () => Navigator.pop(context, m),
            ),
        ]),
      ]),
    );
    if (months != null && mounted) setState(() => _months = months);
  }

  Future<void> _addNationality() async {
    final code = await pickCountry(context, title: 'Nationality');
    if (code != null && mounted) setState(() => _added.add(code));
  }

  Future<void> _addPerson() async {
    final person = await showEditor<RulePerson>(
      context,
      (context) => SheetFrame(title: 'For one person', children: [
        const Text('Such as somebody with a residence permit there. It goes '
            'before what is set for their nationality.'),
        RowBlock(children: [
          for (final p in widget.people)
            if (!_person.containsKey(p.travelerId))
              RowEntry(
                key: ValueKey('rule_person_${p.travelerId}'),
                leading: PersonMark(p.name),
                title: p.name,
                onTap: () => Navigator.pop(context, p),
              ),
        ]),
      ]),
    );
    if (person != null && mounted) {
      setState(() => _person[person.travelerId] = false);
    }
  }

  Future<void> _addOther() async {
    final name = await showEditor<String>(context, (_) => const _NameSheet());
    if (name == null || !mounted) return;
    setState(() => _others = [
          for (final o in _others ?? const <String>[])
            if (!sameTitle(o, name)) o,
          name,
        ]);
  }

  Widget _needed(String key, bool? value, ValueChanged<bool> onChanged) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Segments<bool?>(
          key: ValueKey(key),
          compact: true,
          items: const {true: 'Visa needed', false: 'Not needed'},
          selected: value,
          onChanged: (on) => setState(() => onChanged(on!)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final code = widget.visit.code;
    final byNationality = <String, List<String>>{
      for (final n in {..._visa.keys, ..._added}) n: [],
    };
    for (final p in widget.people) {
      final n = p.nationality;
      if (n != null && n != code) (byNationality[n] ??= []).add(p.name);
    }
    final without = [
      for (final p in widget.people)
        if (p.nationality == null) p.name,
    ];
    final others = _others ?? const <String>[];
    const entryForm = 'Entry form';
    final toCheck = _before.toCheck;
    return SheetFrame(
      title: widget.visit.name,
      hasChanges: () => !_busy && _signature != _start,
      footer: BusyButton(
        key: const ValueKey('rule_save'),
        label: 'Save',
        busyLabel: 'Saving',
        busy: _busy,
        onPressed: _save,
      ),
      children: [
        const NoteBanner(
          icon: Icons.lightbulb_outline_rounded,
          title: 'Check the official rules',
          text: 'Trippy doesn\'t know who needs a visa. Set what you found, '
              'and it checks the rest.',
        ),
        if (toCheck.isNotEmpty)
          NoteBanner(
            key: const ValueKey('rule_to_check'),
            icon: Icons.smart_toy_outlined,
            tone: NoteTone.warn,
            title: 'Set by an assistant. Please check',
            text: [
              for (final MapEntry(:key, :value) in toCheck.entries)
                '${_checkName(key)}: ${value.isEmpty ? 'no source given' : value}',
              'Saving confirms it.',
            ].join('\n'),
          ),
        if (widget.groupId != null)
          Text('For all coordinated trips of the group.',
              style: TideText.detail.copyWith(color: context.tide.inkMuted)),
        const GroupTitle('Visa'),
        if (byNationality.isEmpty)
          Text(without.isEmpty
              ? 'Nobody needs one in the country of their passport.'
              : 'Choose the passports first, or add a nationality here.'),
        if (byNationality.isNotEmpty)
          RowBlock(children: [
            for (final MapEntry(key: n, value: names) in byNationality.entries)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RowEntry(
                    title: Country.nameOf(n),
                    titleTag: _visa.containsKey(n)
                        ? null
                        : const StatusBadge('Not set', tone: BadgeTone.warn),
                    subtitle: names.isEmpty ? null : names.join(', '),
                    subtitleLines: 2,
                  ),
                  _needed('visa_$n', _visa[n], (on) => _visa[n] = on),
                ],
              ),
          ]),
        if (without.isNotEmpty && byNationality.isNotEmpty)
          Text('No passport chosen yet: ${without.join(', ')}',
              style: TideText.detail.copyWith(color: context.tide.inkMuted)),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('rule_add_nationality'),
            onPressed: _addNationality,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add a nationality'),
          ),
        ),
        if (widget.people.any((p) => _person.containsKey(p.travelerId)))
          RowBlock(children: [
            for (final p in widget.people)
              if (_person.containsKey(p.travelerId))
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RowEntry(
                      leading: PersonMark(p.name),
                      title: 'Only ${p.name}',
                      end: IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () =>
                            setState(() => _person.remove(p.travelerId)),
                      ),
                    ),
                    _needed('visa_of_${p.travelerId}', _person[p.travelerId],
                        (on) => _person[p.travelerId] = on),
                  ],
                ),
          ]),
        if (widget.people.any((p) => !_person.containsKey(p.travelerId)))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('rule_one_person'),
              onPressed: _addPerson,
              icon: const Icon(Icons.person_outline_rounded),
              label: const Text('Set for one person instead'),
            ),
          ),
        const GroupTitle('Passport'),
        ChoiceField(
          key: const ValueKey('rule_months'),
          label: 'Valid for at least',
          value: _months == null ? null : _monthsText(_months!),
          hint: 'Until they leave, not set yet',
          onTap: _pickMonths,
        ),
        const GroupTitle('Other documents'),
        RowBlock(children: [
          SwitchEntry(
            switchKey: const ValueKey('rule_entry_form'),
            title: 'Entry form, letter or ETA',
            subtitle: 'For everybody',
            value: others.any((o) => sameTitle(o, entryForm)),
            onChanged: (on) => setState(() => _others = [
                  if (on) entryForm,
                  for (final o in others)
                    if (!sameTitle(o, entryForm)) o,
                ]),
          ),
          for (final o in others)
            if (!sameTitle(o, entryForm))
              RowEntry(
                title: o,
                end: IconButton(
                  tooltip: 'Remove $o',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => setState(() => _others = [
                        for (final one in others)
                          if (one != o) one,
                      ]),
                ),
              ),
        ]),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('rule_add_document'),
            onPressed: _addOther,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add another document'),
          ),
        ),
      ],
    );
  }

  String _checkName(String key) => switch (key) {
        EntryRule.validMonthsKey => 'Passport validity',
        EntryRule.otherDocumentsKey => 'Other documents',
        _ => widget.people
                .where((p) => p.travelerId == key)
                .firstOrNull
                ?.name ??
            'Visa, ${Country.nameOf(key)}',
      };
}

class _NameSheet extends StatefulWidget {
  const _NameSheet();

  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _add(String name) {
    if (name.trim().isNotEmpty) Navigator.pop(context, name.trim());
  }

  @override
  Widget build(BuildContext context) => SheetFrame(
        title: 'Another document',
        footer: FilledButton(
            key: const ValueKey('rule_document_add'),
            onPressed: () => _add(_name.text),
            child: const Text('Add')),
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final name in const ['Insurance', 'Vaccination card'])
              TideChip(name, outlined: true, onTap: () => _add(name)),
          ]),
          TextField(
            key: const ValueKey('rule_document_name'),
            controller: _name,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: _add,
            decoration: const InputDecoration(
                labelText: 'Or any other name',
                hintText: 'Such as Travel permit'),
          ),
        ],
      );
}
