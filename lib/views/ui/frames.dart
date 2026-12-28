import 'package:flutter/material.dart';

import '../../core/theme/tide.dart';
import 'controls.dart';

/// Below this the app is laid out for a phone.
const double kWideWindow = 600;

bool isWideWindow(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= kWideWindow;

Duration calmMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : TideMotion.calm;

/// Opens [builder] as a sheet on a phone and as a panel at the side of wider
/// windows, where what it belongs to stays visible.
///
/// It cannot be dragged away, because that would skip the question about
/// changes that are not saved.
Future<T?> showEditor<T>(BuildContext context, WidgetBuilder builder) {
  if (!isWideWindow(context)) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: builder,
    );
  }
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: context.tide.scrim.withValues(alpha: .16),
    transitionDuration: calmMotion(context),
    transitionBuilder: (_, animation, _, child) => SlideTransition(
      position: Tween(
        begin: const Offset(.1, 0),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: animation, curve: TideMotion.ease)),
      child: FadeTransition(opacity: animation, child: child),
    ),
    pageBuilder: (context, _, _) => SafeArea(
      child: Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.all(TideSpace.s4),
          child: SizedBox(
            width: 460,
            height: double.infinity,
            child: Material(
              color: context.tide.background,
              elevation: 12,
              borderRadius: BorderRadius.circular(TideRadius.card),
              clipBehavior: Clip.antiAlias,
              child: Builder(builder: builder),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The frame of all sheets: title and close at the top, the main action at the
/// bottom, and the content scrolling between them.
class SheetFrame extends StatelessWidget {
  final String title;

  /// Below the title
  final Widget? note;

  /// Before the close button
  final List<Widget> actions;
  final Widget? tabs;
  final List<Widget> children;

  /// Instead of [children], for content that scrolls by itself
  final Widget? body;
  final Widget? footer;

  /// Asks before closing if this is true then.
  final bool Function()? hasChanges;

  const SheetFrame({
    super.key,
    required this.title,
    this.note,
    this.actions = const [],
    this.tabs,
    this.children = const [],
    this.body,
    this.footer,
    this.hasChanges,
  });

  static Future<bool> confirmDiscard(BuildContext context) => confirm(
    context,
    title: 'Discard your changes?',
    text:
        'What you changed here is not saved yet. Documents and notes '
        'you saved stay.',
    action: 'Discard',
    cancel: 'Keep editing',
    destructive: true,
    prefersCancel: true,
  );

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final grows = tabs == null && body == null;
    final sheet = Material(
      color: c.background,
      borderRadius: isWideWindow(context)
          ? null
          : const BorderRadius.vertical(top: Radius.circular(TideRadius.sheet)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          // Stays as high as it is when the tab changes
          mainAxisSize: grows ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TideText.heading,
                          ),
                        ),
                        ?note,
                      ],
                    ),
                  ),
                  ...actions,
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                ],
              ),
            ),
            ?tabs,
            Flexible(
              fit: grows ? FlexFit.loose : FlexFit.tight,
              // Without a footer, the content itself keeps clear of the bar
              // with the system's buttons
              child: body != null
                  ? SafeArea(
                      top: false,
                      left: false,
                      right: false,
                      bottom: footer == null,
                      child: body!,
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(TideSpace.s4).copyWith(
                        bottom:
                            TideSpace.s4 +
                            (footer == null
                                ? MediaQuery.paddingOf(context).bottom
                                : 0),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (i, child) in children.indexed) ...[
                            if (i > 0) const SizedBox(height: TideSpace.s3),
                            child,
                          ],
                        ],
                      ),
                    ),
            ),
            if (footer != null)
              Container(
                decoration: BoxDecoration(
                  color: c.surfaceRaised,
                  border: Border(top: BorderSide(color: c.line)),
                ),
                child: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.symmetric(
                    horizontal: TideSpace.s4,
                    vertical: TideSpace.s3,
                  ),
                  child: footer!,
                ),
              ),
          ],
        ),
      ),
    );
    final changed = hasChanges;
    if (changed == null) return sheet;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, result) async {
        if (popped) return;
        if (changed() && !await confirmDiscard(context)) return;
        if (context.mounted) Navigator.pop(context, result);
      },
      child: sheet,
    );
  }
}

/// A short question. True if the user agrees.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
  String cancel = 'Cancel',
  bool destructive = false,

  /// When going back is the better choice
  bool prefersCancel = false,
}) async {
  final agreed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(text),
      actions: prefersCancel
          ? [
              TextButton(
                style: destructive ? dangerTextButton(context) : null,
                onPressed: () => Navigator.pop(context, true),
                child: Text(action),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(cancel),
              ),
            ]
          : [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(cancel),
              ),
              FilledButton(
                style: destructive ? dangerButton(context) : null,
                onPressed: () => Navigator.pop(context, true),
                child: Text(action),
              ),
            ],
    ),
  );
  return agreed ?? false;
}

/// Asks before deleting. [text] names what goes with it.
Future<bool> confirmDelete(
  BuildContext context,
  String name, {
  String? text,
  String action = 'Delete',
}) => confirm(
  context,
  title: 'Delete $name?',
  text: text ?? 'This can\'t be undone.',
  action: action,
  destructive: true,
);

void showMessage(
  BuildContext context,
  String text, {
  String? action,
  VoidCallback? onAction,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        action: action == null
            ? null
            : SnackBarAction(label: action, onPressed: onAction!),
        // Messages with an action would stay until they are closed otherwise
        persist: false,
      ),
    );
}

/// Says that something did not work, where the user looks: a message at the
/// bottom would be behind an open sheet or dialog. [messenger] is for when
/// [context] has closed meanwhile.
void showFailure(
  BuildContext context,
  ScaffoldMessengerState messenger,
  String text,
) {
  if (context.mounted) {
    final route = ModalRoute.of(context);
    if (route is PopupRoute && route.isCurrent) {
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(text),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// One entry of a menu
class MenuAction {
  final Key? key;
  final IconData icon;
  final String label;
  final String? detail;
  final VoidCallback onTap;
  final bool destructive;

  /// Marks the current choice
  final bool checked;

  /// A dot on the icon, for something that waits for the user, such as an
  /// update. Not for things that are merely there.
  final bool dot;

  const MenuAction(
    this.icon,
    this.label,
    this.onTap, {
    this.key,
    this.detail,
    this.destructive = false,
    this.checked = false,
    this.dot = false,
  });
}

/// The 3 dots of a card or screen. Opens a sheet on a phone and a menu beside
/// the button on wider windows.
class ActionsButton extends StatelessWidget {
  final String tooltip;

  /// Shown above the actions on a phone
  final String? title;
  final List<MenuAction> actions;
  final IconData icon;

  /// Opens beside the button on a phone as well, as menus of a header do
  final bool dropsDown;

  const ActionsButton({
    super.key,
    required this.tooltip,
    this.title,
    required this.actions,
    this.icon = Icons.more_vert,
    this.dropsDown = false,
  });

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    icon: Icon(icon),
    onPressed: () =>
        showActions(context, actions, title: title, dropsDown: dropsDown),
  );
}

/// Where a menu opens: right below what [context] belongs to
RelativeRect menuPosition(BuildContext context) {
  final button = context.findRenderObject()! as RenderBox;
  final overlay =
      Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
  final at = button.localToGlobal(Offset.zero, ancestor: overlay);
  return RelativeRect.fromRect(
    Rect.fromLTWH(at.dx, at.dy + button.size.height, button.size.width, 0),
    Offset.zero & overlay.size,
  );
}

/// [head] stands above the actions, like [title], in menus of any size.
Future<void> showActions(
  BuildContext context,
  List<MenuAction> actions, {
  String? title,
  Widget? head,
  bool dropsDown = false,
}) async {
  final MenuAction? chosen;
  if (dropsDown || isWideWindow(context)) {
    chosen = await showMenu<MenuAction>(
      context: context,
      position: menuPosition(context),
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 340),
      items: [
        if (head != null) ...[
          PopupMenuItem(enabled: false, child: head),
          const PopupMenuDivider(),
        ],
        for (final (i, action) in actions.indexed) ...[
          if (action.destructive && i > 0) const PopupMenuDivider(),
          PopupMenuItem(
            key: action.key,
            value: action,
            child: _ActionRow(action),
          ),
        ],
      ],
    );
  } else {
    chosen = await showModalBottomSheet<MenuAction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => ColoredBox(
        color: context.tide.surfaceRaised,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (title != null || head != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                    child: head ?? Text(title!, style: TideText.subhead),
                  ),
                for (final (i, action) in actions.indexed) ...[
                  if (action.destructive && i > 0) const Divider(height: 16),
                  InkWell(
                    key: action.key,
                    borderRadius: BorderRadius.circular(TideRadius.small),
                    onTap: () => Navigator.pop(context, action),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: _ActionRow(action),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
  chosen?.onTap();
}

class _ActionRow extends StatelessWidget {
  final MenuAction action;
  const _ActionRow(this.action);

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final color = action.destructive ? c.danger : c.ink;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: TideSpace.touch),
      child: Row(
        children: [
          Badge(
            key: action.dot ? const ValueKey('menu_dot') : null,
            isLabelVisible: action.dot,
            smallSize: 9,
            child: Icon(action.icon, size: 22, color: color),
          ),
          const SizedBox(width: TideSpace.s3),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(action.label, style: TideText.body.copyWith(color: color)),
                if (action.detail != null)
                  Text(
                    action.detail!,
                    style: TideText.detail.copyWith(color: c.inkMuted),
                  ),
              ],
            ),
          ),
          if (action.checked)
            Icon(Icons.check_rounded, size: 22, color: c.primary),
        ],
      ),
    );
  }
}

/// A screen that is opened from another one, with a way back
class PageFrame extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget body;
  final Widget? footer;
  final Widget? floatingActionButton;

  const PageFrame({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    required this.body,
    this.footer,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      titleSpacing: Navigator.canPop(context) ? 0 : 16,
      title: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (subtitle != null && subtitle!.isNotEmpty)
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TideText.detail.copyWith(
                color: context.tide.onHeaderMuted,
              ),
            ),
        ],
      ),
      actions: [...actions, const SizedBox(width: 4)],
    ),
    // Without a footer, nothing may end up under the system's buttons
    body: SafeArea(top: false, bottom: footer == null, child: body),
    bottomNavigationBar: footer == null
        ? null
        : Container(
            decoration: BoxDecoration(
              color: context.tide.surfaceRaised,
              border: Border(top: BorderSide(color: context.tide.line)),
            ),
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.symmetric(
                horizontal: TideSpace.s4,
                vertical: TideSpace.s3,
              ),
              child: footer!,
            ),
          ),
    floatingActionButton: floatingActionButton,
  );
}

/// A value that is chosen from somewhere else, in the look of a text field
class ChoiceField extends StatelessWidget {
  final String label;
  final String? value;
  final String hint;
  final IconData icon;
  final String? error;
  final VoidCallback? onTap;

  const ChoiceField({
    super.key,
    required this.label,
    required this.value,
    this.hint = 'Choose',
    this.icon = Icons.expand_more_rounded,
    this.error,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final empty = value == null || value!.isEmpty;
    return Semantics(
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(TideRadius.control),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            errorText: error,
            enabled: onTap != null,
            suffixIcon: Icon(icon, size: 20),
          ),
          child: Text(
            empty ? hint : value!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: empty
                ? TideText.body.copyWith(color: c.inkMuted)
                : TideText.subhead.copyWith(color: c.ink),
          ),
        ),
      ),
    );
  }
}
