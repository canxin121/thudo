import 'package:flutter/material.dart';

/// Presentation only: a feature keeps the same Rust gateway and request
/// state whether it is displayed as a full page or an older dialog.
class ServicePageScope extends InheritedWidget {
  const ServicePageScope({
    super.key,
    required super.child,
    this.showTitle = true,
    this.readRefreshRevision = 0,
  });
  final bool showTitle;
  final int readRefreshRevision;

  static int readRefreshOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ServicePageScope>()
          ?.readRefreshRevision ??
      0;

  static bool showsTitle(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ServicePageScope>()
          ?.showTitle ??
      true;

  static bool contains(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ServicePageScope>() != null;

  @override
  bool updateShouldNotify(ServicePageScope oldWidget) =>
      oldWidget.showTitle != showTitle ||
      oldWidget.readRefreshRevision != readRefreshRevision;
}

Future<T?> showServicePage<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) => Navigator.of(context).push<T>(
  MaterialPageRoute<T>(
    builder: (context) => Scaffold(
      appBar: AppBar(toolbarHeight: 40),
      body: SafeArea(
        top: false,
        child: ServicePageScope(child: Builder(builder: builder)),
      ),
    ),
  ),
);

void recoverServiceSession(BuildContext context, VoidCallback action) {
  if (!ServicePageScope.contains(context)) Navigator.of(context).pop();
  Future<void>.microtask(action);
}

/// A routed page has its own back navigation; do not show a dialog's Close
/// button or accidentally pop the page while recovering a service session.
class ServiceCloseButton extends StatelessWidget {
  const ServiceCloseButton({super.key, this.enabled = true});
  final bool enabled;

  @override
  Widget build(BuildContext context) => ServicePageScope.contains(context)
      ? const SizedBox.shrink()
      : FilledButton(
          onPressed: enabled ? () => Navigator.of(context).pop() : null,
          child: const Text('关闭'),
        );
}

class ServiceFeatureFrame extends StatelessWidget {
  const ServiceFeatureFrame({
    super.key,
    required this.title,
    required this.content,
    this.actions,
    this.scrollable = false,
  });

  final Widget title;
  final Widget content;
  final List<Widget>? actions;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    if (!ServicePageScope.contains(context)) {
      return AlertDialog(
        title: title,
        content: content,
        actions: actions,
        scrollable: scrollable,
      );
    }
    // Legacy feature widgets constrain their content to a dialog size. In
    // page mode consume the available width/height instead of nesting a tiny
    // 500px dialog in the page. Keep inner lists independently scrollable.
    final body = content is SizedBox
        ? (content as SizedBox).child ?? const SizedBox.shrink()
        : content;
    final footer = (actions ?? const <Widget>[])
        .where((action) => action is! ServiceCloseButton)
        .toList(growable: false);
    return LayoutBuilder(
      builder: (context, constraints) {
        final inset = constraints.maxWidth < 600 ? 12.0 : 20.0;
        Widget panel(double height) => SizedBox(
          height: height,
          child: Padding(
            padding: EdgeInsets.all(inset),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (ServicePageScope.showsTitle(context) ||
                    footer.isNotEmpty) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (ServicePageScope.showsTitle(context))
                        Expanded(
                          child: DefaultTextStyle.merge(
                            style: Theme.of(context).textTheme.titleLarge,
                            child: title,
                          ),
                        )
                      else
                        const Spacer(),
                      Flexible(
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 6,
                          runSpacing: 4,
                          children: footer,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                Expanded(
                  child: scrollable ? SingleChildScrollView(child: body) : body,
                ),
              ],
            ),
          ),
        );
        // Short screens (including a visible keyboard) can scroll the whole
        // feature instead of overflowing a form's fixed control rows.
        if (constraints.maxHeight < 540) {
          return SingleChildScrollView(child: panel(600));
        }
        return panel(constraints.maxHeight);
      },
    );
  }
}
