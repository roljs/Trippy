import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/trip_providers.dart';
import '../ui/ui.dart';
import 'assistant_flow.dart';
import 'guided_tour.dart';
import 'hero_page.dart';

/// The first thing a new user sees: two ways to learn Trippy, or neither.
class StartScreen extends ConsumerWidget {
  const StartScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const StartScreen()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void remember() =>
        ref.read(welcomeTourCompletedProvider.notifier).setCompleted(true);
    return PopScope(
      onPopInvokedWithResult: (popped, _) {
        if (popped) remember();
      },
      child: HeroPage(
        key: const ValueKey('start_screen'),
        scene: TripScene.coast,
        lowPicture: true,
        title: 'Trippy works best with your AI assistant',
        footer: [
          TextButton(
            key: const ValueKey('start_skip'),
            onPressed: () => Navigator.pop(context),
            child: const Text('Skip, I\'ll explore myself'),
          ),
        ],
        children: [
          const HeroText('Tell Claude, ChatGPT, Gemini or another assistant '
              'what you like. Your trip appears here, day by day.'),
          _Choice(
            key: const ValueKey('start_with_assistant'),
            icon: Icons.smart_toy_outlined,
            title: 'Plan a trip with my AI',
            text: 'Connect it and watch a test trip appear',
            badges: const [
              StatusBadge('Recommended', tone: BadgeTone.ok),
              StatusBadge('About 3 minutes', icon: Icons.schedule_rounded),
            ],
            first: true,
            onTap: () {
              remember();
              Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
                  builder: (_) => const AssistantFlow()));
            },
          ),
          _Choice(
            key: const ValueKey('start_by_hand'),
            icon: Icons.explore_outlined,
            title: 'Show me around first',
            text: 'Try Trippy by hand with a sample trip',
            badges: const [
              StatusBadge('About 2 minutes', icon: Icons.schedule_rounded),
            ],
            onTap: () {
              Navigator.pop(context);
              GuidedTour.start(context, ref);
            },
          ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final List<Widget> badges;
  final bool first;
  final VoidCallback onTap;

  const _Choice(
      {super.key,
      required this.icon,
      required this.title,
      required this.text,
      required this.badges,
      this.first = false,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    return SurfaceBlock(
      onTap: onTap,
      outline: first ? c.primary : null,
      outlineWidth: first ? 2 : 1,
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
              color: c.primaryTint,
              borderRadius: BorderRadius.circular(TideRadius.control)),
          child: Icon(icon, color: c.onPrimaryTint),
        ),
        const SizedBox(width: TideSpace.s3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TideText.subhead),
              Text(text,
                  style: TideText.detail.copyWith(color: c.inkMuted)),
              const SizedBox(height: TideSpace.s2),
              Wrap(spacing: 6, runSpacing: 6, children: badges),
            ],
          ),
        ),
        Icon(Icons.chevron_right_rounded, size: 20, color: c.inkMuted),
      ]),
    );
  }
}
