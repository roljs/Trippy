import 'package:flutter/material.dart';

import '../../../core/utils/date_formatters.dart';
import '../../ui/ui.dart';

/// The places of a day, with suggestions from the plans of that day.
class ManageDayLocationsDialog extends StatefulWidget {
  final DateTime date;
  final List<String> currentLocations;
  final List<String> suggestions;
  final ValueChanged<List<String>> onSave;

  const ManageDayLocationsDialog({
    super.key,
    required this.date,
    required this.currentLocations,
    this.suggestions = const [],
    required this.onSave,
  });

  @override
  State<ManageDayLocationsDialog> createState() =>
      _ManageDayLocationsDialogState();
}

class _ManageDayLocationsDialogState extends State<ManageDayLocationsDialog> {
  late final List<String> _places = [...widget.currentLocations];
  final _field = TextEditingController();

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  bool _has(String place) =>
      _places.any((p) => p.toLowerCase() == place.toLowerCase());

  void _add(String text) {
    final place = text.trim();
    setState(() {
      if (place.isNotEmpty && !_has(place)) _places.add(place);
      _field.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final suggestions = [
      for (final place in widget.suggestions)
        if (!_has(place)) place,
    ];
    return AlertDialog(
      title: Text('Places on ${DateFormatters.dayHeader.format(widget.date)}'),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_places.isEmpty)
              Text('No places yet',
                  style: TideText.body.copyWith(color: c.inkMuted))
            else
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final (index, place) in _places.indexed)
                  TideChip(
                    place,
                    key: ValueKey('day_place_$index'),
                    icon: Icons.close_rounded,
                    tooltip: 'Remove $place',
                    selected: true,
                    onTap: () => setState(() => _places.removeAt(index)),
                  ),
              ]),
            const SizedBox(height: TideSpace.s4),
            ValueListenableBuilder(
              valueListenable: _field,
              builder: (context, value, _) => TextField(
                key: const ValueKey('day_place_field'),
                controller: _field,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'Add a place',
                  hintText: 'City or town',
                  suffixIcon: value.text.trim().isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.add_rounded),
                          tooltip: 'Add ${value.text.trim()}',
                          onPressed: () => _add(_field.text),
                        ),
                ),
                onSubmitted: _add,
              ),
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
            widget.onSave(_places);
            Navigator.pop(context);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
