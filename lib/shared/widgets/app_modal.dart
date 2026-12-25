import 'package:flutter/material.dart';

/// Short decisions use [AppDialog]. Use [AppSheet] for instructions, updates
/// and long content, or [showAppMenu] for choices that return a value.
const appModalBarrier = Color(0x73101418);
const _green = Color(0xff04804a);
const _red = Color(0xffc53240);

Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) => showDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  barrierColor: appModalBarrier,
  builder: builder,
);

Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool useRootNavigator = false,
  Color? surface,
}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: useRootNavigator,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: false,
  backgroundColor: surface ?? Theme.of(context).colorScheme.surface,
  barrierColor: appModalBarrier,
  constraints: const BoxConstraints(maxWidth: 600),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  clipBehavior: Clip.antiAlias,
  builder: (context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, bounds) {
            final compact = bounds.maxHeight < 360;
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: bounds.maxHeight * (compact ? 1 : .92),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (bounds.maxHeight >= 140)
                    Container(
                      width: 36,
                      height: 4,
                      margin: EdgeInsets.symmetric(vertical: compact ? 6 : 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: surface == null
                            ? Theme.of(
                                context,
                              ).colorScheme.onSurface.withValues(alpha: .14)
                            : Colors.white30,
                      ),
                    ),
                  Flexible(
                    child: SizedBox(
                      width: double.infinity,
                      child: Builder(builder: builder),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  },
);

/// Put the primary action last. A null callback disables the action.
class AppModalAction {
  const AppModalAction({
    this.key,
    required this.onPressed,
    required this.child,
    this.destructive = false,
    this.secondary = false,
    this.color,
  });
  final Key? key;
  final VoidCallback? onPressed;
  final Widget child;
  final bool destructive;
  final bool secondary;
  final Color? color;
}

class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.title,
    this.content,
    required this.actions,
  });
  final Widget title;
  final Widget? content;
  final List<AppModalAction> actions;

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    backgroundColor: Theme.of(context).colorScheme.surface,
    surfaceTintColor: Colors.transparent,
    elevation: 8,
    shadowColor: Colors.black38,
    constraints: const BoxConstraints(maxWidth: 352),
    child: _ModalBody(
      title: title,
      content: content,
      actions: actions,
      sheet: false,
    ),
  );
}

class AppSheet extends StatelessWidget {
  const AppSheet({
    super.key,
    required this.title,
    this.content,
    this.list,
    this.actions = const [],
  });

  /// Optional lazy rows below the introduction, sharing the same scroll view.
  final SliverList? list;
  final Widget title;
  final Widget? content;
  final List<AppModalAction> actions;

  @override
  Widget build(BuildContext context) => _ModalBody(
    title: title,
    content: content,
    list: list,
    actions: actions,
    sheet: true,
  );
}

class _ModalBody extends StatelessWidget {
  const _ModalBody({
    required this.title,
    this.content,
    this.list,
    required this.actions,
    required this.sheet,
  });
  final SliverList? list;
  final Widget title;
  final Widget? content;
  final List<AppModalAction> actions;
  final bool sheet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final typography = theme.textTheme.bodyMedium!;
    final dark = theme.brightness == Brightness.dark;
    final ink = theme.colorScheme.onSurface;
    final body = dark ? const Color(0xffd6dade) : const Color(0xff464d52);
    return LayoutBuilder(
      builder: (context, bounds) {
        final compact = bounds.maxHeight < 320;
        final horizontal = bounds.maxWidth < 300 ? 17.0 : 22.0;
        final scale = MediaQuery.textScalerOf(context).scale(16);
        final vertical =
            sheet ||
            actions.length > 2 ||
            scale * 13 > bounds.maxWidth - horizontal * 2;
        Widget action(int index) {
          final item = actions[index];
          final primary = !item.secondary && index == actions.length - 1;
          final color = item.color ?? (item.destructive ? _red : _green);
          return FilledButton(
            key: item.key,
            onPressed: item.onPressed,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              backgroundColor: primary
                  ? color
                  : sheet
                  ? Colors.transparent
                  : dark
                  ? const Color(0xff33383d)
                  : const Color(0xfff2f4f5),
              foregroundColor: primary
                  ? Colors.white
                  : item.destructive
                  ? (dark ? const Color(0xffff868b) : _red)
                  : ink,
              textStyle: typography.copyWith(
                letterSpacing: 0,
                fontSize: 16,
                height: 1.35,
                fontWeight: primary ? FontWeight.w600 : FontWeight.w500,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
            child: item.child,
          );
        }

        final footer = actions.isEmpty
            ? null
            : Padding(
                padding: EdgeInsets.only(
                  top: compact
                      ? 10
                      : sheet
                      ? 18
                      : 20,
                ),
                child: vertical
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (int i = actions.length - 1; i >= 0; i--) ...[
                            if (i != actions.length - 1)
                              const SizedBox(height: 5),
                            action(i),
                          ],
                        ],
                      )
                    : Row(
                        children: [
                          for (int i = 0; i < actions.length; i++) ...[
                            if (i > 0) const SizedBox(width: 12),
                            Expanded(child: action(i)),
                          ],
                        ],
                      ),
              );
        final copy = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              namesRoute: true,
              child: DefaultTextStyle(
                textAlign: sheet ? TextAlign.start : TextAlign.center,
                style: typography.copyWith(
                  fontSize: sheet ? 20 : 19,
                  height: 1.42,
                  fontWeight: FontWeight.w600,
                  color: ink,
                ),
                child: title,
              ),
            ),
            if (content != null) ...[
              SizedBox(height: compact ? 9 : 14),
              DefaultTextStyle(
                style: typography.copyWith(
                  fontSize: 15,
                  height: 1.62,
                  color: body,
                ),
                child: ListTileTheme(
                  data: ListTileThemeData(
                    contentPadding: EdgeInsets.zero,
                    minLeadingWidth: 24,
                    horizontalTitleGap: 13,
                    iconColor: dark ? const Color(0xff58db9e) : _green,
                    titleTextStyle: typography.copyWith(
                      color: ink,
                      fontSize: 16,
                      height: 1.45,
                      fontWeight: FontWeight.w500,
                    ),
                    subtitleTextStyle: typography.copyWith(
                      color: body,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                  child: content!,
                ),
              ),
            ],
          ],
        );
        // On short landscape screens or with a large IME, scroll the entire
        // panel instead of squeezing the body behind a fixed action area.
        final pin =
            bounds.maxHeight >=
            210 + (vertical ? actions.length : 1) * (scale * 2 + 28);
        final rows = list;
        final scroll = rows == null
            ? SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [copy, if (!pin && footer != null) footer],
                ),
              )
            : CustomScrollView(
                shrinkWrap: true,
                slivers: [
                  SliverToBoxAdapter(child: copy),
                  SliverPadding(
                    padding: const EdgeInsets.only(top: 14),
                    sliver: rows,
                  ),
                  if (!pin && footer != null) SliverToBoxAdapter(child: footer),
                ],
              );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            horizontal,
            sheet
                ? 4
                : compact
                ? 14
                : 24,
            horizontal,
            compact
                ? 10
                : sheet
                ? 12
                : 20,
          ),
          child: pin && footer != null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(child: scroll),
                    footer,
                  ],
                )
              : scroll,
        );
      },
    );
  }
}

Future<T?> showAppMenu<T>({
  required BuildContext context,
  required String title,
  required List<Widget> Function(BuildContext) items,
  String cancelText = '取消',
  Key? menuKey,
}) => showAppSheet<T>(
  context: context,
  builder: (sheet) => AppSheet(
    key: menuKey,
    title: Text(title),
    content: Column(mainAxisSize: MainAxisSize.min, children: items(sheet)),
    actions: [
      AppModalAction(
        secondary: true,
        onPressed: () => Navigator.pop(sheet),
        child: Text(cancelText),
      ),
    ],
  ),
);

/// Uses the same bottom sheet for overflow actions as for in-page choices.
class AppMenuButton<T> extends StatelessWidget {
  const AppMenuButton({
    super.key,
    required this.tooltip,
    required this.child,
    required this.items,
    required this.onSelected,
    this.onOpen,
    this.onClose,
    this.enabled = true,
  });
  final String tooltip;
  final Widget child;
  final List<Widget> Function(BuildContext) items;
  final ValueChanged<T> onSelected;
  final VoidCallback? onOpen, onClose;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: !enabled
            ? null
            : () async {
                onOpen?.call();
                final result = await showAppMenu<T>(
                  context: context,
                  title: tooltip,
                  items: items,
                );
                if (!context.mounted) return;
                onClose?.call();
                if (result != null) onSelected(result);
              },
        child: child,
      ),
    ),
  );
}

/// A short list of consequences or steps, with a readable title for each.
class AppGuide extends StatelessWidget {
  const AppGuide(this.steps, {super.key});
  final List<(IconData, String, String)> steps;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (icon, title, description) in steps)
        ListTile(
          titleAlignment: ListTileTitleAlignment.top,
          leading: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Icon(icon, size: 22),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(description),
          ),
        ),
    ],
  );
}
