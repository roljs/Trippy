import 'package:flutter/material.dart';

import '../../../core/logistics/trip_countries.dart';
import '../../../core/utils/countries.dart';
import '../../../core/utils/date_formatters.dart';
import '../../common/country_picker.dart';
import '../../ui/ui.dart';

typedef DayPlacesResult = ({
  String? main,
  List<String> others,
  List<String> places,
  bool nextDays,
});

/// The places of a day: its main country, then other countries and any names,
/// with suggestions from the plans of that day.
class ManageDayLocationsDialog extends StatefulWidget {
  final DayCountries day;

  /// The countries of the whole trip, which are offered first
  final List<CountryVisit> visits;
  final List<String> suggestions;

  /// Days after this one have the same country
  final bool canUseForNextDays;
  final ValueChanged<DayPlacesResult> onSave;

  const ManageDayLocationsDialog({
    super.key,
    required this.day,
    this.visits = const [],
    this.suggestions = const [],
    this.canUseForNextDays = false,
    required this.onSave,
  });

  @override
  State<ManageDayLocationsDialog> createState() =>
      _ManageDayLocationsDialogState();
}

class _ManageDayLocationsDialogState extends State<ManageDayLocationsDialog> {
  late String? _main = widget.day.main;
  late final List<String> _others = widget.day.others;
  late final List<String> _places = [...widget.day.places];
  bool _nextDays = true;
  final _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  bool _has(String place) =>
      _places.any((p) => p.toLowerCase() == place.toLowerCase()) ||
      switch (Country.byName(place)) {
        final country? => country.code == _main || _others.contains(country.code),
        _ => false,
      };

  void _add(String text) {
    final place = text.trim();
    setState(() {
      if (place.isNotEmpty && !_has(place)) {
        if (Country.byName(place) case final country?) {
          _others.add(country.code);
        } else {
          _places.add(place);
        }
      }
      _field.clear();
    });
  }

  Future<void> _pickMain() async {
    final picked = await pickCountry(context,
        title: 'Main country', inTrip: widget.visits, selected: _main);
    if (picked == null || !mounted) return;
    setState(() {
      _main = picked;
      _others.remove(picked);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final suggestions = [
      for (final place in widget.suggestions)
        if (!_has(place)) place,
    ];
    Widget removable(String key, String name, VoidCallback remove) => TideChip(
          name,
          key: ValueKey(key),
          icon: Icons.close_rounded,
          tooltip: 'Remove $name',
          selected: true,
          onTap: () => setState(remove),
        );
    return AlertDialog(
      title:
          Text('Places on ${DateFormatters.dayHeader.format(widget.day.date)}'),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: TideSpace.s1),
            ChoiceField(
              key: const ValueKey('day_main_country'),
              label: 'Main country',
              value: _main == null ? null : Country.nameOf(_main!),
              hint: 'Choose a country',
              icon: Icons.arrow_drop_down_rounded,
              onTap: _pickMain,
            ),
            if (widget.canUseForNextDays && _main != widget.day.main)
              SwitchEntry(
                switchKey: const ValueKey('day_country_next_days'),
                title: 'Use for the next days too',
                subtitle: widget.day.main == null
                    ? 'Until a day that has one'
                    : 'Until ${Country.nameOf(widget.day.main!)} ended',
                padding: const EdgeInsets.only(top: TideSpace.s2),
                value: _nextDays,
                onChanged: (on) => setState(() => _nextDays = on),
              ),
            const SizedBox(height: TideSpace.s2),
            const GroupTitle('Other places'),
            const SizedBox(height: TideSpace.s1),
            if (_places.isEmpty && _others.isEmpty)
              Text('None yet', style: TideText.body.copyWith(color: c.inkMuted))
            else
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final code in _others)
                  removable('day_country_$code', Country.nameOf(code),
                      () => _others.remove(code)),
                for (final (index, place) in _places.indexed)
                  removable(
                      'day_place_$index', place, () => _places.removeAt(index)),
              ]),
            const SizedBox(height: TideSpace.s4),
            ValueListenableBuilder(
              valueListenable: _field,
              builder: (context, value, _) {
                final typed = value.text.trim();
                final countries = typed.length < 2
                    ? const <Country>[]
                    : [
                        for (final country in Country.search(typed))
                          if (!_has(country.name)) country,
                      ].take(3).toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      key: const ValueKey('day_place_field'),
                      controller: _field,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        labelText: 'Add a place',
                        hintText: 'Country, city or any name',
                        suffixIcon: typed.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.add_rounded),
                                tooltip: 'Add $typed',
                                onPressed: () => _add(_field.text),
                              ),
                      ),
                      onSubmitted: _add,
                    ),
                    if (countries.isNotEmpty) ...[
                      const GroupTitle('Countries'),
                      const SizedBox(height: TideSpace.s1),
                      Wrap(spacing: 8, runSpacing: 4, children: [
                        for (final country in countries)
                          TideChip(country.name,
                              key: ValueKey('add_country_${country.code}'),
                              icon: Icons.public_rounded,
                              onTap: () => _add(country.name)),
                      ]),
                    ],
                  ],
                );
              },
            ),
            if (suggestions.isNotEmpty) ...[
              const GroupTitle('From your plans'),
              const SizedBox(height: TideSpace.s1),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final place in suggestions)
                  TideChip(place,
                      icon: Icons.add_rounded, onTap: () => _add(place)),
              ]),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            // What was typed but not added is meant as well.
            _add(_field.text);
            widget.onSave((
              main: _main,
              others: _others,
              places: _places,
              nextDays: widget.canUseForNextDays &&
                  _nextDays &&
                  _main != widget.day.main,
            ));
            Navigator.pop(context);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
