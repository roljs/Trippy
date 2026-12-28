import 'package:flutter/material.dart';

import '../../core/logistics/trip_countries.dart';
import '../../core/utils/countries.dart';
import '../ui/ui.dart';

/// Lets the user choose a country from the list, those of the trip first.
/// Null if they close it.
Future<String?> pickCountry(
  BuildContext context, {
  required String title,
  List<CountryVisit> inTrip = const [],
  String? selected,
}) =>
    showEditor<String>(
      context,
      (_) => _CountryPicker(title: title, inTrip: inTrip, selected: selected),
    );

class _CountryPicker extends StatefulWidget {
  final String title;
  final List<CountryVisit> inTrip;
  final String? selected;

  const _CountryPicker(
      {required this.title, required this.inTrip, this.selected});

  @override
  State<_CountryPicker> createState() => _CountryPickerState();
}

class _CountryPickerState extends State<_CountryPicker> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final found = Country.search(_query.text);
    final visits = [
      for (final visit in widget.inTrip)
        if (found.any((c) => c.code == visit.code)) visit,
    ];
    Widget row(String code, {String? subtitle, required String key}) =>
        RowEntry(
          key: ValueKey('${key}_$code'),
          title: Country.nameOf(code),
          subtitle: subtitle,
          selected: code == widget.selected,
          onTap: () => Navigator.pop(context, code),
        );
    return SheetFrame(
      title: widget.title,
      // Hundreds of rows, so only those in view are built
      body: CustomScrollView(slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(TideSpace.s4),
          sliver: SliverList.list(children: [
            SearchBox(
              controller: _query,
              hint: 'Search countries',
              onChanged: (_) => setState(() {}),
            ),
            if (visits.isNotEmpty) ...[
              const SizedBox(height: TideSpace.s2),
              const GroupTitle('In this trip'),
              const SizedBox(height: TideSpace.s2),
              RowBlock(children: [
                for (final visit in visits)
                  row(visit.code, subtitle: visit.datesText(), key: 'visited'),
              ]),
              const SizedBox(height: TideSpace.s2),
            ],
            const GroupTitle('All countries'),
            if (found.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: TideSpace.s2),
                child: Text('No country with this name',
                    style: TideText.body
                        .copyWith(color: context.tide.inkMuted)),
              ),
          ]),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(TideSpace.s1, 0, TideSpace.s1,
              TideSpace.s6 + MediaQuery.paddingOf(context).bottom),
          sliver: SliverList.builder(
            itemCount: found.length,
            itemBuilder: (_, i) => row(found[i].code, key: 'country'),
          ),
        ),
      ]),
    );
  }
}
