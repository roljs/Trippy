import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/models.dart';
import '../../../state/trip_providers.dart';
import '../../common/activity_directions_dialog.dart';
import '../../common/documents_badge.dart';
import '../../plans/plan_parts.dart';
import '../../ui/ui.dart';

/// A plan on the board, in the color of what it is
class BoardCard extends StatelessWidget {
  final PlanKind kind;
  final String title;
  final String detail;
  final int documents;
  final Widget? end;
  final VoidCallback? onTap;

  const BoardCard(
      {super.key,
      required this.kind,
      required this.title,
      required this.detail,
      this.documents = 0,
      this.end,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = kind.on(context.tide);
    return Material(
      color: kind.tint(context.tide),
      borderRadius: BorderRadius.circular(TideRadius.small),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: TideSpace.touch),
          child: Row(children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(kind.icon, size: 18, color: color),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TideText.bodyStrong
                                      .copyWith(color: color, height: 1.3)),
                              if (detail.isNotEmpty || documents > 0)
                                Text.rich(
                                    TextSpan(children: [
                                      if (documents > 0)
                                        WidgetSpan(
                                            alignment:
                                                PlaceholderAlignment.middle,
                                            child: DocumentsBadge(documents,
                                                inText: color)),
                                      TextSpan(text: detail),
                                    ]),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TideText.label.copyWith(
                                        color: color,
                                        fontWeight: FontWeight.w500)),
                            ]),
                      ),
                    ]),
              ),
            ),
            ?end,
          ]),
        ),
      ),
    );
  }
}

class ActivityCardWidget extends ConsumerWidget {
  final Activity activity;
  final VoidCallback? onTap;
  final List<Activity>? dayActivities;

  const ActivityCardWidget(
      {super.key, required this.activity, this.onTap, this.dayActivities});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kind = PlanKind.of(activity.category);
    final places = {
      for (final place in activity.locations)
        if (place.trim().isNotEmpty) place.trim(),
    };
    final hasPlace = places.isNotEmpty ||
        [activity.location, activity.fromLocation, activity.toLocation]
            .any((place) => place?.trim().isNotEmpty ?? false);
    return BoardCard(
      kind: kind,
      title: activity.title,
      detail: [
        activityTime(activity),
        if (places.length > 1) '${places.length} places',
      ].where((text) => text.isNotEmpty).join(', '),
      documents: activity.documentCount,
      onTap: onTap,
      end: hasPlace
          ? IconButton(
              key: ValueKey('activity_directions_${activity.id}'),
              icon: const Icon(Icons.directions_outlined, size: 20),
              color: kind.on(context.tide),
              tooltip: 'Directions',
              onPressed: () =>
                  ActivityDirectionsDialog.openDirectionsForActivity(
                context: context,
                activity: activity,
                dayActivities: dayActivities ??
                    ref.read(activitiesByDayProvider)[DateTime(
                        activity.date.year,
                        activity.date.month,
                        activity.date.day)] ??
                    [activity],
                configuredHomeAddress: ref.read(userHomeLocationProvider),
              ),
            )
          : null,
    );
  }
}
