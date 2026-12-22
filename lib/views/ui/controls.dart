import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/tide.dart';

/// For the button that deletes, in its confirmation
ButtonStyle dangerButton(BuildContext context) => FilledButton.styleFrom(
    backgroundColor: context.tide.danger,
    foregroundColor: context.tide.onDanger);

/// For the button that leads to deleting
ButtonStyle dangerTextButton(BuildContext context) =>
    TextButton.styleFrom(foregroundColor: context.tide.danger);

/// A primary button that shows progress and cannot be pressed twice
class BusyButton extends StatelessWidget {
  final String label;
  final String? busyLabel;
  final IconData? icon;
  final bool busy;
  final bool wide;
  final VoidCallback? onPressed;

  const BusyButton(
      {super.key,
      required this.label,
      this.busyLabel,
      this.icon,
      this.busy = false,
      this.wide = true,
      required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final button = FilledButton(
      // Keeps its color while it is busy
      style: busy
          ? FilledButton.styleFrom(
              disabledBackgroundColor: context.tide.primary,
              disabledForegroundColor: context.tide.onPrimary)
          : null,
      onPressed: busy ? null : onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy)
            SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                  strokeWidth: 2.5, color: context.tide.onPrimary),
            )
          else if (icon != null)
            Icon(icon, size: 20),
          if (busy || icon != null) const SizedBox(width: TideSpace.s2),
          Flexible(child: Text(busy ? busyLabel ?? label : label)),
        ],
      ),
    );
    return wide ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// A small action, a filter or a code that is copied.
class TideChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Widget? leading;
  final bool outlined;

  /// Null for a chip that is not a choice
  final bool? selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? tooltip;

  const TideChip(this.label,
      {super.key,
      this.icon,
      this.leading,
      this.outlined = false,
      this.selected,
      this.onTap,
      this.onLongPress,
      this.tooltip});

  /// Copies [value] and says so
  factory TideChip.copy(BuildContext context, String value,
          {Key? key, String? label}) =>
      TideChip(
        label ?? value,
        key: key,
        icon: Icons.copy_rounded,
        tooltip: 'Copy $value',
        onTap: () => copyText(context, value),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final on = selected ?? false;
    final color = on
        ? c.onPrimary
        : outlined
            ? c.ink
            : c.onPrimaryTint;
    final chip = Material(
      color: on
          ? c.primary
          : outlined
              ? c.surface
              : c.primaryTint,
      shape: StadiumBorder(
          side: outlined && !on
              ? BorderSide(color: c.lineStrong)
              : BorderSide.none),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: EdgeInsets.fromLTRB(leading == null ? 14 : 8, 6, 14, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leading != null)
                  leading!
                else if (icon != null)
                  Icon(icon, size: 16, color: color),
                if (leading != null || icon != null) const SizedBox(width: 6),
                Flexible(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TideText.label.copyWith(color: color)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: onTap != null,
      selected: selected,
      container: true,
      // The row stays as high as a finger needs
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: TideSpace.touch),
        child: Align(
            widthFactor: 1,
            heightFactor: 1,
            child: tooltip == null
                ? chip
                : Tooltip(message: tooltip, child: chip)),
      ),
    );
  }
}

Future<void> copyText(BuildContext context, String value,
    {String? message}) async {
  final messenger = ScaffoldMessenger.of(context);
  await Clipboard.setData(ClipboardData(text: value));
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message ?? '$value copied')));
}

enum BadgeTone { plain, brand, ok, warn, bad, solid }

/// A short state of something. Not a control.
class StatusBadge extends StatelessWidget {
  final String label;
  final IconData? icon;
  final BadgeTone tone;

  const StatusBadge(this.label,
      {super.key, this.icon, this.tone = BadgeTone.plain});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final (background, color) = switch (tone) {
      BadgeTone.plain => (c.other, c.onOther),
      BadgeTone.brand => (null, c.ink),
      BadgeTone.ok => (c.successTint, c.onSuccessTint),
      BadgeTone.warn => (c.warningTint, c.onWarningTint),
      BadgeTone.bad => (c.dangerTint, c.onDangerTint),
      BadgeTone.solid => (c.surface, c.ink),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(TideRadius.small),
        border:
            tone == BadgeTone.brand ? Border.all(color: c.lineStrong) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TideText.caption
                    .copyWith(color: color, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

/// One of a few choices, all of them readable
class Segments<T> extends StatelessWidget {
  final Map<T, String> items;
  final T selected;
  final ValueChanged<T> onChanged;

  /// On the header, which has its own colors
  final bool onHeader;
  final bool compact;

  const Segments(
      {super.key,
      required this.items,
      required this.selected,
      required this.onChanged,
      this.onHeader = false,
      this.compact = false});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (well, text, on, onText) = onHeader
        ? (c.headerWell, c.onHeader, c.headerSelected, c.onHeaderSelected)
        : dark
            ? (c.primaryTint, c.inkMuted, c.primary, c.onPrimary)
            : (c.primaryTint, c.inkMuted, c.surfaceRaised, c.ink);
    return LayoutBuilder(builder: (context, box) {
      // With large text the choices go below each other instead of being cut
      final least =
          MediaQuery.textScalerOf(context).scale(items.length > 3 ? 72 : 84);
      final perRow = box.maxWidth.isFinite
          ? (box.maxWidth / least).floor().clamp(1, items.length)
          : items.length;
      final entries = items.entries.toList();
      Widget choice(T value, String label) {
        final chosen = value == selected;
        return Semantics(
          button: true,
          selected: chosen,
          child: Material(
            type: MaterialType.transparency,
            // The edge around a choice can be tapped too
            child: InkWell(
              onTap: () => onChanged(value),
              borderRadius: BorderRadius.circular(TideRadius.control),
              child: Container(
                constraints: const BoxConstraints(minHeight: 42),
                margin: const EdgeInsets.all(3),
                alignment: Alignment.center,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                    color: chosen ? on : on.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(TideRadius.small)),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: (compact ? TideText.label : TideText.bodyStrong)
                      .copyWith(color: chosen ? onText : text),
                ),
              ),
            ),
          ),
        );
      }

      return Container(
        decoration: BoxDecoration(
            color: well,
            borderRadius: BorderRadius.circular(TideRadius.control)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < entries.length; i += perRow)
              Row(
                children: [
                  for (final entry in entries.skip(i).take(perRow))
                    Expanded(child: choice(entry.key, entry.value)),
                ],
              ),
          ],
        ),
      );
    });
  }
}

/// Searches a list while typing
class SearchBox extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  const SearchBox(
      {super.key,
      required this.controller,
      required this.hint,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    OutlineInputBorder edge(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(TideRadius.full),
        borderSide: BorderSide(color: color, width: width));
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: TideText.body.copyWith(color: c.ink),
        decoration: InputDecoration(
          hintText: hint,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          prefixIcon: Icon(Icons.search_rounded, size: 22, color: c.inkMuted),
          suffixIcon: value.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  }),
          border: edge(c.lineStrong, 1),
          enabledBorder: edge(c.lineStrong, 1),
          focusedBorder: edge(c.primary, 2),
        ),
      ),
    );
  }
}

/// Somebody, or a party, by the first letter
class PersonMark extends StatelessWidget {
  final String name;
  final Color? color;
  final Color? textColor;
  final String? photoUrl;
  final double size;

  const PersonMark(this.name,
      {super.key,
      this.color,
      this.textColor,
      this.photoUrl,
      this.size = 32});

  @override
  Widget build(BuildContext context) {
    final background = color ?? context.tide.primaryTint;
    final text = textColor ??
        (color == null ? context.tide.onPrimaryTint : readableOn(background));
    final letter = name.trim().isEmpty ? '?' : name.trim().characters.first;
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: background,
        foregroundImage: photoUrl == null ? null : NetworkImage(photoUrl!),
        // The letter stays when there is no connection
        onForegroundImageError: photoUrl == null ? null : (_, _) {},
        child: Text(letter.toUpperCase(),
            textScaler: TextScaler.noScaling,
            style: (size < 28 ? TideText.caption : TideText.bodyStrong)
                .copyWith(color: text, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

/// Black or white, whichever can be read on [background]
Color readableOn(Color background) =>
    background.computeLuminance() > 0.18 ? TideFixed.viewer : TideFixed.onViewer;

/// An icon button with a count at its corner
class CountedIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final int count;
  final VoidCallback? onPressed;

  const CountedIconButton(
      {super.key,
      required this.icon,
      required this.tooltip,
      this.count = 0,
      required this.onPressed});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Badge(
          isLabelVisible: count > 0,
          label: Text('$count'),
          child: Icon(icon),
        ),
      );
}
