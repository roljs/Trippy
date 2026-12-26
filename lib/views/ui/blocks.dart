import 'package:flutter/material.dart';

import '../../core/theme/tide.dart';
import 'plan_kind.dart';

/// A white block with an outline, as cards and groups of rows have
class SurfaceBlock extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? outline;
  final double outlineWidth;

  const SurfaceBlock(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(TideSpace.s4),
      this.onTap,
      this.outline,
      this.outlineWidth = 1});

  @override
  Widget build(BuildContext context) => Material(
        color: context.tide.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TideRadius.card),
          side: BorderSide(
              color: outline ?? context.tide.line, width: outlineWidth),
        ),
        child: InkWell(
            onTap: onTap, child: Padding(padding: padding, child: child)),
      );
}

/// A flight, stay, activity or document: what it is, when, and its actions.
class PlanCard extends StatelessWidget {
  final PlanKind kind;
  final IconData? icon;
  final String title;
  final String subtitle;
  final List<Widget> badges;
  final Widget? body;
  final List<Widget> chips;

  /// What belongs to it, such as a transfer
  final List<Widget> linked;
  final Widget? menu;
  final VoidCallback? onTap;

  const PlanCard(
      {super.key,
      required this.kind,
      this.icon,
      required this.title,
      required this.subtitle,
      this.badges = const [],
      this.body,
      this.chips = const [],
      this.linked = const [],
      this.menu,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    return SurfaceBlock(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KindIcon(kind, icon: icon),
              const SizedBox(width: TideSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TideText.subhead),
                    if (subtitle.isNotEmpty)
                      Text(subtitle,
                          style: TideText.detail.copyWith(color: c.inkMuted)),
                  ],
                ),
              ),
              if (menu != null)
                Transform.translate(
                    offset: const Offset(12, -4),
                    child: IconTheme.merge(
                        data: IconThemeData(color: c.inkMuted), child: menu!)),
            ],
          ),
          if (badges.isNotEmpty) ...[
            const SizedBox(height: TideSpace.s3),
            Wrap(spacing: 6, runSpacing: 6, children: badges),
          ],
          if (body != null) ...[
            const SizedBox(height: TideSpace.s3),
            body!,
          ],
          if (chips.isNotEmpty) ...[
            const SizedBox(height: TideSpace.s2),
            Wrap(spacing: TideSpace.s2, children: chips),
          ],
          if (linked.isNotEmpty) const SizedBox(height: TideSpace.s2),
          for (final item in linked) ...[const Divider(), item],
        ],
      ),
    );
  }
}

/// Where and when something starts and ends, with what lies between
class RouteRow extends StatelessWidget {
  final String from, fromDetail, to, toDetail, between;

  const RouteRow(
      {super.key,
      required this.from,
      required this.fromDetail,
      required this.to,
      required this.toDetail,
      required this.between});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    Widget end(String big, String small, TextAlign align) => Column(
          crossAxisAlignment: align == TextAlign.end
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Text(big, style: TideText.title, textAlign: align),
            Text(small,
                textAlign: align,
                style: TideText.detail.copyWith(color: c.inkMuted)),
          ],
        );
    return LayoutBuilder(builder: (context, box) {
      final least = MediaQuery.textScalerOf(context).scale(92);
      final roomy = box.maxWidth - 2 * least > 56;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 5, child: end(from, fromDetail, TextAlign.start)),
          if (roomy)
            Expanded(
              flex: 4,
              child: Container(
                padding: const EdgeInsets.only(top: 2, bottom: 4),
                decoration: BoxDecoration(
                    border: Border(
                        bottom: BorderSide(color: c.onFlight, width: 2))),
                child: Text(between,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TideText.label.copyWith(color: c.onFlight)),
              ),
            )
          else
            const SizedBox(width: TideSpace.s3),
          Expanded(flex: 5, child: end(to, toDetail, TextAlign.end)),
        ],
      );
    });
  }
}

/// A heading above cards and rows
class GroupTitle extends StatelessWidget {
  final String text;
  final Widget? action;

  const GroupTitle(this.text, {super.key, this.action});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: TideSpace.s2),
        child: Row(children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(text,
                  style: TideText.bodyStrong
                      .copyWith(color: context.tide.inkMuted)),
            ),
          ),
          ?action,
        ]),
      );
}

/// Rows in one white block with lines between them
class RowBlock extends StatelessWidget {
  final List<Widget> children;
  const RowBlock({super.key, required this.children});

  @override
  Widget build(BuildContext context) => SurfaceBlock(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const Divider(indent: 16, endIndent: 16),
            child,
          ],
        ]),
      );
}

/// A row that opens, does or says something
class RowEntry extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final String title;

  /// Next to the title, such as a badge that should stand out
  final Widget? titleTag;
  final String? subtitle;
  final int subtitleLines;

  /// At the end. An arrow for rows that can be tapped if null.
  final Widget? end;
  final VoidCallback? onTap;
  final bool destructive;

  /// For rows of which one is chosen
  final bool? selected;
  final EdgeInsetsGeometry padding;

  const RowEntry(
      {super.key,
      this.icon,
      this.leading,
      required this.title,
      this.titleTag,
      this.subtitle,
      this.subtitleLines = 2,
      this.end,
      this.onTap,
      this.destructive = false,
      this.selected,
      this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10)});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final color = destructive ? c.danger : c.ink;
    return Semantics(
      button: onTap != null,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: padding,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 36),
            child: Row(
              children: [
                if (leading != null)
                  leading!
                else if (icon != null)
                  Icon(icon, size: 22, color: color),
                if (leading != null || icon != null)
                  const SizedBox(width: TideSpace.s3),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (titleTag == null)
                        Text(title,
                            style: TideText.subhead.copyWith(color: color))
                      else
                        Wrap(
                          spacing: TideSpace.s2,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(title,
                                style:
                                    TideText.subhead.copyWith(color: color)),
                            titleTag!,
                          ],
                        ),
                      if (subtitle != null && subtitle!.isNotEmpty)
                        Text(subtitle!,
                            maxLines: subtitleLines,
                            overflow: TextOverflow.ellipsis,
                            style:
                                TideText.detail.copyWith(color: c.inkMuted)),
                    ],
                  ),
                ),
                if (end != null) ...[
                  const SizedBox(width: TideSpace.s2),
                  end!,
                ] else if (selected ?? false)
                  Icon(Icons.check_rounded, size: 22, color: c.primary)
                else if (selected == null && onTap != null)
                  Icon(Icons.chevron_right_rounded,
                      size: 20, color: c.inkMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A row with a switch
class SwitchEntry extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final EdgeInsetsGeometry padding;
  final Key? switchKey;

  const SwitchEntry(
      {super.key,
      this.switchKey,
      required this.title,
      this.subtitle,
      required this.value,
      required this.onChanged,
      this.padding = const EdgeInsets.fromLTRB(16, 4, 12, 4)});

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: InkWell(
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: Padding(
            padding: padding,
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TideText.bodyStrong),
                    if (subtitle != null)
                      Text(subtitle!,
                          style: TideText.detail
                              .copyWith(color: context.tide.inkMuted)),
                  ],
                ),
              ),
              const SizedBox(width: TideSpace.s3),
              Switch(key: switchKey, value: value, onChanged: onChanged),
            ]),
          ),
        ),
      );
}

/// A tinted group inside a form or page, with its parts on white
class TintPanel extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? end;
  final List<Widget> children;

  const TintPanel(
      {super.key,
      this.icon,
      required this.title,
      this.end,
      required this.children});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    return Container(
      padding: const EdgeInsets.all(TideSpace.s3),
      decoration: BoxDecoration(
          color: c.primaryTint,
          borderRadius: BorderRadius.circular(TideRadius.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Row(children: [
              if (icon != null) ...[
                Icon(icon, size: 22, color: c.ink),
                const SizedBox(width: TideSpace.s2),
              ],
              Expanded(child: Text(title, style: TideText.heading)),
              if (end != null)
                Text(end!, style: TideText.label.copyWith(color: c.inkMuted)),
            ]),
          ),
          for (final child in children) ...[
            const SizedBox(height: TideSpace.s3),
            child,
          ],
        ],
      ),
    );
  }
}

/// A white part of a [TintPanel]
class PanelPart extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const PanelPart(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(TideSpace.s3)});

  @override
  Widget build(BuildContext context) => Material(
        color: context.tide.surface,
        borderRadius: BorderRadius.circular(TideRadius.control),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      );
}

enum NoteTone { info, warn, bad }

/// Something to know about the screen
class NoteBanner extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final String title;
  final String? text;
  final NoteTone tone;
  final Widget? action;

  const NoteBanner(
      {super.key,
      this.icon,
      this.leading,
      required this.title,
      this.text,
      this.tone = NoteTone.info,
      this.action});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final (background, color) = switch (tone) {
      NoteTone.info => (c.primaryTint, c.onPrimaryTint),
      NoteTone.warn => (c.warningTint, c.onWarningTint),
      NoteTone.bad => (c.dangerTint, c.onDangerTint),
    };
    // With large text on a small phone, the action would leave no room
    final roomy = MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) >=
        300;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(TideRadius.control)),
      child: Row(children: [
        if (leading != null)
          leading!
        else if (icon != null)
          Icon(icon, size: 22, color: color),
        if (leading != null || icon != null)
          const SizedBox(width: TideSpace.s3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TideText.bodyStrong.copyWith(color: color)),
              if (text != null)
                Text(text!, style: TideText.body.copyWith(color: color)),
              if (!roomy) ?action,
            ],
          ),
        ),
        if (roomy) ?action,
      ]),
    );
  }
}

/// What a screen shows instead of content
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? text;
  final List<Widget> actions;

  const EmptyState(
      {super.key,
      required this.icon,
      required this.title,
      this.text,
      this.actions = const []});

  /// Something could not be loaded
  EmptyState.failed(
      {super.key, required String what, required VoidCallback onRetry})
      : icon = Icons.warning_amber_rounded,
        title = '$what couldn\'t be loaded',
        text = 'Check your connection and try again. Nothing is lost.',
        actions = [
          FilledButton(onPressed: onRetry, child: const Text('Try again'))
        ];

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 32, 16, 96),
          child: Column(children: [
            Icon(icon, size: 40, color: context.tide.primary),
            const SizedBox(height: TideSpace.s2),
            Text(title, textAlign: TextAlign.center, style: TideText.heading),
            if (text != null) ...[
              const SizedBox(height: TideSpace.s2),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(text!,
                    textAlign: TextAlign.center,
                    style:
                        TideText.body.copyWith(color: context.tide.inkMuted)),
              ),
            ],
            if (actions.isNotEmpty) const SizedBox(height: TideSpace.s4),
            for (final (i, action) in actions.indexed) ...[
              if (i > 0) const SizedBox(height: TideSpace.s1),
              action,
            ],
          ]),
        ),
      );
}

/// The shape of the cards that are being loaded
class LoadingCards extends StatelessWidget {
  final int count;
  const LoadingCards({super.key, this.count = 2});

  @override
  Widget build(BuildContext context) {
    Widget bar(double width, [double height = 14]) => FractionallySizedBox(
          widthFactor: width,
          alignment: Alignment.centerLeft,
          child: Container(
            height: height,
            margin: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(
                color: context.tide.line,
                borderRadius: BorderRadius.circular(TideRadius.small)),
          ),
        );
    return Semantics(
      label: 'Loading',
      child: ListView(
        padding: const EdgeInsets.all(TideSpace.s4),
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (var i = 0; i < count; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: TideSpace.s3),
              child: SurfaceBlock(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [bar(.6), bar(.38), bar(1, 52), bar(.8)]),
              ),
            ),
        ],
      ),
    );
  }
}

/// Buttons beside each other, or below each other when there is no room
class ButtonRow extends StatelessWidget {
  final List<Widget> children;
  const ButtonRow({super.key, required this.children});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (children.isEmpty) return const SizedBox.shrink();
        final least = MediaQuery.textScalerOf(context).scale(130);
        final perRow = ((box.maxWidth + 8) / (least + 8))
            .floor()
            .clamp(1, children.length);
        final width = (box.maxWidth - 8 * (perRow - 1)) / perRow;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final child in children)
            SizedBox(width: width.floorToDouble(), child: child)
        ]);
      });
}

/// Fields beside each other, or below each other when there is no room
class FieldPair extends StatelessWidget {
  final Widget first, second;
  const FieldPair(this.first, this.second, {super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (box.maxWidth < MediaQuery.textScalerOf(context).scale(260) + 12) {
          return Column(children: [first, const SizedBox(height: 12), second]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: first),
          const SizedBox(width: 12),
          Expanded(child: second)
        ]);
      });
}

/// A list on the page, not wider than can be read well. On wide windows the
/// cards go in two columns if [columns] is set.
class PageList extends StatelessWidget {
  final List<Widget> children;
  final double maxWidth;
  final ScrollController? controller;

  /// Leaves room for the add button
  final bool clearOfButton;

  /// Two columns of cards where there is room
  final bool columns;

  const PageList(
      {super.key,
      required this.children,
      this.maxWidth = 720,
      this.controller,
      this.clearOfButton = false,
      this.columns = false});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (columns && children.length > 1 && box.maxWidth >= 860) {
          return _twoColumns(context, box.maxWidth);
        }
        final side = box.maxWidth > maxWidth + 32
            ? (box.maxWidth - maxWidth) / 2
            : TideSpace.s4;
        return ListView.separated(
          controller: controller,
          padding: EdgeInsets.fromLTRB(
              side,
              TideSpace.s4,
              side,
              (clearOfButton ? 92 : TideSpace.s6) +
                  MediaQuery.paddingOf(context).bottom),
          itemCount: children.length,
          separatorBuilder: (_, _) => const SizedBox(height: TideSpace.s3),
          itemBuilder: (_, i) => children[i],
        );
      });

  Widget _twoColumns(BuildContext context, double width) {
    final side = width > 1232 ? (width - 1200) / 2 : TideSpace.s4;
    Widget column(int first) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: TideSpace.s3,
            children: [
              for (var i = first; i < children.length; i += 2) children[i],
            ],
          ),
        );
    return SingleChildScrollView(
      controller: controller,
      padding: EdgeInsets.fromLTRB(side, TideSpace.s4, side,
          TideSpace.s6 + MediaQuery.paddingOf(context).bottom),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: TideSpace.s3,
        children: [column(0), column(1)],
      ),
    );
  }
}
