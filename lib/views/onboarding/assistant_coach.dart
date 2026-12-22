import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/assistant_flow_providers.dart';
import '../../state/guided_tour_providers.dart';
import '../../state/trip_providers.dart';
import '../ui/ui.dart';
import 'assistant_flow.dart';
import 'assistants.dart';
import 'flow_parts.dart';

String _name(WidgetRef ref, AssistantProgress progress) =>
    (ref.watch(assistantsProvider).value ?? const <AssistantInfo>[])
        .where((one) => one.id == progress.assistant)
        .firstOrNull
        ?.called ??
    'your assistant';

/// Whether the test trip is on the screen, with the next step below it
final assistantCoachShownProvider = Provider<bool>((ref) {
  final progress = ref.watch(assistantProgressProvider);
  return progress != null &&
      !ref.watch(isSampleProvider) &&
      (progress.stage == AssistantStage.planned ||
          progress.stage == AssistantStage.changed) &&
      ref.watch(navigationProvider) == Destination.day &&
      ref.watch(effectiveActiveTripIdProvider) == progress.tripId;
});

/// The next step, over the test trip in Day
class AssistantCoach extends ConsumerWidget {
  const AssistantCoach({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(assistantProgressProvider);
    if (progress == null || !ref.watch(assistantCoachShownProvider)) {
      return const SizedBox.shrink();
    }
    final name = _name(ref, progress);
    final changed = progress.stage == AssistantStage.changed;
    return Padding(
      padding: const EdgeInsets.all(TideSpace.s3),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: changed
            ? CoachCard(
                key: const ValueKey('assistant_changed'),
                step: 'Changed by $name just now',
                title: ref.watch(assistantChangesProvider)?.toString() ?? '',
                action: FilledButton(
                  onPressed: () {
                    ref
                        .read(assistantProgressProvider.notifier)
                        .go(AssistantStage.finish);
                    AssistantFlow.open(context);
                  },
                  child: const Text('Finish'),
                ),
              )
            : CoachCard(
                key: const ValueKey('assistant_next_change'),
                step: 'Step 3 of 3',
                title: 'Now ask for a change',
                text: 'You ask in $name, then see it here.',
                action: FilledButton(
                  onPressed: () => AssistantFlow.open(context),
                  child: const Text('Show me'),
                ),
              ),
      ),
    );
  }
}

/// Offers the next step to those who left before the end, until they close it.
class AssistantResumeCard extends ConsumerWidget {
  const AssistantResumeCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(assistantProgressProvider);
    if (progress == null ||
        ref.watch(isSampleProvider) ||
        ref.watch(assistantCoachShownProvider)) {
      return const SizedBox.shrink();
    }
    final name = _name(ref, progress);
    final (title, next) = switch (progress.stage) {
      AssistantStage.install => ('Got $name?', 'Next: connect it to Trippy'),
      AssistantStage.connect => ('Connect $name', 'Go on where you were'),
      AssistantStage.connected ||
      AssistantStage.trip =>
        ('$name is connected', 'Next: watch it plan a test trip'),
      AssistantStage.watch => ('Your test trip', 'See what $name planned'),
      AssistantStage.finish => ('You and $name are ready', 'See what to try'),
      _ => ('Your test trip', 'Next: ask $name for a change'),
    };
    return SurfaceBlock(
      key: const ValueKey('assistant_resume'),
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      onTap: () => AssistantFlow.open(context),
      child: Row(children: [
        Icon(Icons.smart_toy_outlined, color: context.tide.primary),
        const SizedBox(width: TideSpace.s3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TideText.bodyStrong),
              Text(next,
                  style:
                      TideText.detail.copyWith(color: context.tide.inkMuted)),
            ],
          ),
        ),
        IconButton(
          key: const ValueKey('assistant_resume_close'),
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: ref.read(assistantProgressProvider.notifier).end,
        ),
      ]),
    );
  }
}
