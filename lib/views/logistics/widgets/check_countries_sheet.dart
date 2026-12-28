import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/countries.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../models/models.dart';
import '../../../state/trip_countries.dart';
import '../../../state/trip_providers.dart';
import '../../common/country_picker.dart';
import '../../plans/plan_parts.dart';
import '../../ui/ui.dart';

/// Asks once whether the countries that were worked out for a trip are right.
class CheckCountriesNote extends ConsumerWidget {
  const CheckCountriesNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => NoteBanner(
        key: const ValueKey('check_countries'),
        icon: Icons.public_rounded,
        title: 'Check your countries',
        text: 'Trippy worked them out from your plans.',
        action: TextButton(
          onPressed: () =>
              showEditor(context, (_) => const CheckCountriesSheet()),
          child: const Text('Check'),
        ),
      );
}

/// The countries of the open trip with their dates, to correct and confirm
class CheckCountriesSheet extends ConsumerStatefulWidget {
  const CheckCountriesSheet({super.key});

  @override
  ConsumerState<CheckCountriesSheet> createState() =>
      _CheckCountriesSheetState();
}

class _CheckCountriesSheetState extends ConsumerState<CheckCountriesSheet> {
  /// Main countries the user corrected here, by day
  final _changed = <DateTime, String>{};
  bool _saving = false;

  List<DayCountries> _days() => [
        for (final day in ref.watch(tripCountriesProvider))
          if (_changed[day.date] case final main?)
            DayCountries(day.date, {main, ...day.others}.toList(), day.places,
                isChosen: true)
          else
            day,
      ];

  Future<void> _save(List<DayCountries> days) async {
    final trip = ref.read(activeTripProvider);
    if (trip == null) return;
    setState(() => _saving = true);
    final saved = await attempt(
      context,
      () => ref.read(tripRepositoryProvider).updateDayCountries(
        trip.id,
        {
          for (final day in days)
            if (day.main != null) day.date: day.codes,
        },
        places: {
          for (final day in days)
            if (day.main != null &&
                trip.getCustomLocationsForDate(day.date) != null)
              day.date: day.places,
        },
      ),
      failed: 'The countries could not be saved',
      done: 'Countries saved',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final days = _days();
    final visits = visitsOf(days);
    return SheetFrame(
      title: 'Check your countries',
      footer: BusyButton(
        label: 'Looks right',
        busy: _saving,
        onPressed: days.every((d) => d.main == null) ? null : () => _save(days),
      ),
      children: [
        const Text('Every day has a main country. Trippy worked them out from '
            'your flights, stays and places. Tap one to change it.'),
        RowBlock(children: [
          for (final run in mainCountryRuns(days))
            RowEntry(
              key: ValueKey('country_run_${Trip.dateToKey(run.days.first.date)}'),
              icon: run.code == null
                  ? Icons.warning_amber_rounded
                  : Icons.check_rounded,
              title: run.code == null
                  ? 'Choose a country'
                  : Country.nameOf(run.code!),
              subtitle: [
                '${DateFormatters.tripDates(run.days.first.date, run.days.last.date)}'
                    ', ${run.days.length == 1 ? '1 day' : '${run.days.length} days'}',
                if (run.code == null)
                  ...{for (final day in run.days) ...day.places}.take(3),
              ].join(' · '),
              onTap: _saving
                  ? null
                  : () async {
                      final code = await pickCountry(context,
                          title: 'Main country',
                          inTrip: visits,
                          selected: run.code);
                      if (code == null || !mounted) return;
                      setState(() {
                        for (final day in run.days) {
                          _changed[day.date] = code;
                        }
                      });
                    },
            ),
        ]),
        Text('Your own places, such as towns, stay as they are.',
            style: TideText.detail.copyWith(color: context.tide.inkMuted)),
      ],
    );
  }
}
