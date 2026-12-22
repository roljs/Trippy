import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

import '../ui/ui.dart';

/// Whether apps are switched by hand on a phone, not beside each other
bool get isPhone =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

/// Text with `**bold**` parts
class RichLine extends StatelessWidget {
  final String text;
  final TextStyle style;
  const RichLine(this.text, {super.key, this.style = TideText.body});

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          for (final (i, part) in text.split('**').indexed)
            TextSpan(
                text: part,
                style: i.isOdd
                    ? const TextStyle(fontWeight: FontWeight.w700)
                    : null),
        ]),
        style: style,
      );
}

/// How many of a few steps are done
class StepsBar extends StatelessWidget {
  final int done;
  final int of;
  const StepsBar(this.done, this.of, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$done of $of steps',
        child: Row(spacing: 6, children: [
          for (var i = 0; i < of; i++)
            Expanded(
              child: Container(
                height: 5,
                decoration: BoxDecoration(
                  color: i < done ? context.tide.primary : context.tide.line,
                  borderRadius: BorderRadius.circular(TideRadius.full),
                ),
              ),
            ),
        ]),
      );
}

/// What to do, in order. With [now], the steps before it are done and the ones
/// after it are still to come.
class NumberedSteps extends StatelessWidget {
  final List<String> steps;
  final int? now;
  const NumberedSteps(this.steps, {super.key, this.now});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: TideSpace.s3,
      children: [
        for (final (i, step) in steps.indexed)
          Semantics(
            selected: now == i,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: now == null || i == now
                        ? c.primary
                        : i < now!
                            ? c.primaryTint
                            : c.surface,
                    border: now != null && i > now!
                        ? Border.all(color: c.lineStrong)
                        : null,
                    shape: BoxShape.circle,
                  ),
                  child: now != null && i < now!
                      ? Icon(Icons.check_rounded,
                          size: 18,
                          color: c.onPrimaryTint,
                          semanticLabel: 'Done')
                      : Text('${i + 1}',
                          textScaler: MediaQuery.textScalerOf(context)
                              .clamp(maxScaleFactor: 1.3),
                          style: TideText.label.copyWith(
                              color: now == null || i == now
                                  ? c.onPrimary
                                  : c.inkMuted)),
                ),
                const SizedBox(width: TideSpace.s3),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: RichLine(step,
                        style: TideText.body.copyWith(
                            color: now == null || i == now
                                ? c.ink
                                : c.inkMuted)),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The text that is carried over to an assistant
class RequestText extends StatelessWidget {
  final String text;
  const RequestText(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.tide.primaryTint,
          borderRadius: BorderRadius.circular(TideRadius.control),
        ),
        child: SelectableText(text,
            style: TideText.body.copyWith(color: context.tide.onPrimaryTint)),
      );
}

class WaitingLine extends StatelessWidget {
  final String text;
  const WaitingLine(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Row(children: [
          SizedBox.square(
            dimension: 18,
            child: MediaQuery.disableAnimationsOf(context)
                ? Icon(Icons.hourglass_top_rounded,
                    size: 18, color: context.tide.primary)
                : const CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(width: TideSpace.s3),
          Expanded(
            child: Text(text,
                style:
                    TideText.detail.copyWith(color: context.tide.inkMuted)),
          ),
        ]),
      );
}

/// Something worked
class DoneMark extends StatelessWidget {
  final String title;
  final String text;
  const DoneMark(this.title, this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 4),
        child: Semantics(
          liveRegion: true,
          child: Column(spacing: TideSpace.s2, children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                  color: context.tide.primary, shape: BoxShape.circle),
              child: Icon(Icons.check_rounded,
                  size: 32, color: context.tide.onPrimary),
            ),
            Text(title, textAlign: TextAlign.center, style: TideText.title),
            Text(text,
                textAlign: TextAlign.center,
                style:
                    TideText.body.copyWith(color: context.tide.inkMuted)),
          ]),
        ),
      );
}

/// A hint about the next step, shown over or below the real app
class CoachCard extends StatelessWidget {
  final String step;
  final String title;
  final String? text;
  final Widget? action;

  const CoachCard(
      {super.key,
      required this.step,
      required this.title,
      this.text,
      this.action});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: c.surfaceRaised,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TideRadius.card),
          side: BorderSide(color: c.primary, width: 2),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(step,
                      style: TideText.label.copyWith(color: c.inkMuted)),
                  Text(title, style: TideText.subhead.copyWith(color: c.ink)),
                  if (text != null)
                    Text(text!, style: TideText.body.copyWith(color: c.ink)),
                ],
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: TideSpace.s2),
              action!,
            ],
          ]),
        ),
      ),
    );
  }
}

/// A code for the camera of a phone
class QrPicture extends StatelessWidget {
  final String data;
  final double size;
  const QrPicture(this.data, {super.key, this.size = 168});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Code to scan with a phone',
        image: true,
        child: Container(
          width: size,
          height: size,
          // Cameras need dark on light, in the dark theme as well
          decoration: BoxDecoration(
              color: TideColors.light.surface,
              borderRadius: BorderRadius.circular(TideRadius.small)),
          padding: const EdgeInsets.all(12),
          child: CustomPaint(painter: _QrPainter(data)),
        ),
      );
}

class _QrPainter extends CustomPainter {
  final String data;
  _QrPainter(this.data);

  late final _code =
      QrImage(QrCode(payload: QrPayload.fromString(data)));

  @override
  void paint(Canvas canvas, Size size) {
    final count = _code.moduleCount;
    final cell = size.shortestSide / count;
    final path = Path();
    for (var row = 0; row < count; row++) {
      for (var column = 0; column < count; column++) {
        if (_code.isDark(row, column)) {
          // Slightly larger, so that no lines show between them
          path.addRect(Rect.fromLTWH(
              column * cell, row * cell, cell + .3, cell + .3));
        }
      }
    }
    canvas.drawPath(path, Paint()..color = TideColors.light.ink);
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}
