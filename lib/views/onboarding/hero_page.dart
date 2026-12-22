import 'package:flutter/material.dart';

import '../ui/ui.dart';

/// A page with a picture on top, for the first steps in Trippy.
class HeroPage extends StatelessWidget {
  final TripScene scene;
  final String title;
  final List<Widget> children;

  /// Always visible at the bottom
  final List<Widget> footer;

  /// Leaves more room for what is below
  final bool lowPicture;

  const HeroPage(
      {super.key,
      required this.scene,
      required this.title,
      required this.children,
      required this.footer,
      this.lowPicture = false});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    // The picture gives way on low windows, such as a phone on its side
    final room = MediaQuery.sizeOf(context).height;
    final height = (lowPicture ? 150.0 : 210.0).clamp(0.0, room * .28);
    final content = Column(children: [
      SizedBox(
          height: height,
          width: double.infinity,
          child: TripPicture(scene: scene, ground: c.background)),
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                  header: true, child: Text(title, style: TideText.title)),
              for (final child in children) ...[
                const SizedBox(height: TideSpace.s3),
                child,
              ],
            ],
          ),
        ),
      ),
      SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: TideSpace.s2,
            children: footer,
          ),
        ),
      ),
    ]);
    return Scaffold(
      body: isWideWindow(context)
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(TideSpace.s6),
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(maxWidth: 480, maxHeight: 760),
                  child: Material(
                    color: c.background,
                    elevation: 2,
                    borderRadius: BorderRadius.circular(TideRadius.sheet),
                    clipBehavior: Clip.antiAlias,
                    child: content,
                  ),
                ),
              ),
            )
          : content,
    );
  }
}

/// Text below the title of a [HeroPage]
class HeroText extends StatelessWidget {
  final String text;
  const HeroText(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Text(text,
      style: TideText.body.copyWith(color: context.tide.inkMuted));
}
