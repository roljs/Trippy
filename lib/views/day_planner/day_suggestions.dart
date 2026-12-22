import 'package:flutter/material.dart';

import '../../core/utils/date_formatters.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'day_checks.dart';

/// What to fix on a day, then ideas
class DaySuggestions extends StatelessWidget {
  final List<Overlap> overlaps;
  final List<DaySuggestion> suggestions;
  final bool canEdit;
  final ValueChanged<SuggestionStep> onStep;

  const DaySuggestions(
      {super.key,
      required this.overlaps,
      required this.suggestions,
      required this.canEdit,
      required this.onStep});

  static int fixes(List<Overlap> overlaps, List<DaySuggestion> suggestions) =>
      overlaps.length + suggestions.where((s) => s.isFix).length;

  @override
  Widget build(BuildContext context) {
    final fixes = suggestions.where((s) => s.isFix);
    final ideas = suggestions.where((s) => !s.isFix);
    if (overlaps.isEmpty && suggestions.isEmpty) {
      return Padding(
        key: const ValueKey('suggestions_pane'),
        padding: const EdgeInsets.symmetric(vertical: TideSpace.s2),
        child: Text('Nothing to fix. This day is ready.',
            style: TideText.body.copyWith(color: context.tide.inkMuted)),
      );
    }
    return Column(
      key: const ValueKey('suggestions_pane'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: TideSpace.s2,
      children: [
        if (overlaps.isNotEmpty || fixes.isNotEmpty) const GroupTitle('To fix'),
        for (final (index, overlap) in overlaps.indexed)
          _overlap(context, overlap, index + 1),
        for (final fix in fixes) _suggestion(context, fix),
        if (ideas.isNotEmpty) const GroupTitle('Ideas'),
        for (final idea in ideas) _suggestion(context, idea),
      ],
    );
  }

  Widget _suggestion(BuildContext context, DaySuggestion suggestion) => _Row(
        key: ValueKey('suggestion_${suggestion.id}'),
        icon: suggestion.icon,
        title: suggestion.title,
        text: suggestion.text,
        isFix: suggestion.isFix,
        end: canEdit
            ? OutlinedButton(
                onPressed: () => onStep(suggestion.step),
                child: Text(suggestion.action))
            : null,
      );

  Widget _overlap(BuildContext context, Overlap overlap, int number) => _Row(
        key: ValueKey('overlap_group_$number'),
        icon: Icons.warning_amber_rounded,
        title: overlap.activities.length == 2
            ? '${overlap.activities.first.title} and '
                '${overlap.activities.last.title} overlap'
            : '${overlap.activities.length} activities overlap',
        text: 'Between ${DateFormatters.timeRange(timeOfMinutes(overlap.start), timeOfMinutes(overlap.end))}',
        isFix: true,
        below: [
          for (final activity in overlap.activities)
            RowEntry(
              key: ValueKey('overlap_activity_${activity.id}'),
              padding: const EdgeInsets.symmetric(vertical: 6),
              leading: KindIcon(PlanKind.of(activity.category), size: 32),
              title: activity.title,
              subtitle: activityTime(activity),
              onTap: canEdit ? () => onStep(EditPlan(activity)) : null,
            ),
        ],
      );
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final bool isFix;
  final Widget? end;
  final List<Widget> below;

  const _Row(
      {super.key,
      required this.icon,
      required this.title,
      required this.text,
      required this.isFix,
      this.end,
      this.below = const []});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    return Material(
      color: isFix ? c.warningTint : c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TideRadius.control),
        side: isFix ? BorderSide.none : BorderSide(color: c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(children: [
          Row(children: [
            Icon(icon, size: 22, color: isFix ? c.onWarningTint : c.primary),
            const SizedBox(width: TideSpace.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TideText.bodyStrong
                          .copyWith(color: isFix ? c.onWarningTint : c.ink)),
                  Text(text,
                      style: TideText.detail.copyWith(
                          color: isFix ? c.onWarningTint : c.inkMuted)),
                ],
              ),
            ),
            if (end != null) ...[const SizedBox(width: TideSpace.s2), end!],
          ]),
          if (below.isNotEmpty) ...[
            const SizedBox(height: TideSpace.s2),
            SurfaceBlock(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Column(children: below),
            ),
          ],
        ]),
      ),
    );
  }
}
