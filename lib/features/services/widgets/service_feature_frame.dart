import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';

/// Presentation only: a feature keeps the same Rust gateway and request
/// state whether it is displayed as a full page or an older dialog.
class ServicePageScope extends InheritedWidget {
  const ServicePageScope({
    super.key,
    required super.child,
    this.showTitle = true,
    this.readRefreshRevision = 0,
    this.toolbar,
    this.onLogin,
  });
  final bool showTitle;
  final int readRefreshRevision;
  final ServicePageToolbar? toolbar;
  final VoidCallback? onLogin;

  static VoidCallback? loginOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ServicePageScope>()?.onLogin;

  static ServicePageToolbar? toolbarOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ServicePageScope>()?.toolbar;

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
      oldWidget.onLogin != onLogin ||
      oldWidget.toolbar != toolbar ||
      oldWidget.readRefreshRevision != readRefreshRevision;
}

Future<T?> showServicePage<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) => Navigator.of(context).push<T>(
  MaterialPageRoute<T>(
    builder: (context) => ServicePageHost(child: Builder(builder: builder)),
  ),
);

/// One title/navigation/action area for a service route. Child readers publish
/// their existing actions here; the callbacks still belong to the reader, so
/// moving a button never creates another request or destroys its loaded state.
class ServicePageToolbar extends ChangeNotifier {
  Object? _owner;
  Widget? title;
  List<Widget> actions = const [];
  final Map<Object, String> metadata = {};
  final Set<Object> metadataWarnings = {};
  bool _disposed = false;

  void setActions(Object owner, Widget value, List<Widget> buttons) {
    if (_disposed) return;
    _owner = owner;
    title = value;
    actions = buttons;
    notifyListeners();
  }

  void removeActions(Object owner) {
    if (_disposed || _owner != owner) return;
    _owner = null;
    title = null;
    actions = const [];
    notifyListeners();
  }

  void setMetadata(Object owner, String? value, {bool warning = false}) {
    if (_disposed) return;
    if (value == null) {
      metadataWarnings.remove(owner);
      if (metadata.remove(owner) == null) return;
    } else {
      if (metadata[owner] == value &&
          metadataWarnings.contains(owner) == warning) {
        return;
      }
      metadata[owner] = value;
      if (warning) {
        metadataWarnings.add(owner);
      } else {
        metadataWarnings.remove(owner);
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class ServicePageHost extends StatefulWidget {
  const ServicePageHost({
    super.key,
    required this.child,
    this.title,
    this.showBack = true,
    this.readRefreshRevision = 0,
    this.onLogin,
    this.actions = const [],
    this.maxWidth = ThudoBreakpoints.maxContentWidth,
  });
  final Widget child;
  final Widget? title;
  final bool showBack;
  final int readRefreshRevision;
  final VoidCallback? onLogin;
  final List<Widget> actions;
  final double? maxWidth;

  @override
  State<ServicePageHost> createState() => _ServicePageHostState();
}

class _ServicePageHostState extends State<ServicePageHost> {
  final _toolbar = ServicePageToolbar();

  @override
  void dispose() {
    _toolbar.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => thudoEnsureForuiTheme(
    context,
    ServicePageScope(
    showTitle: false,
    readRefreshRevision: widget.readRefreshRevision,
    toolbar: _toolbar,
    onLogin: widget.onLogin,
    child: LayoutBuilder(
      builder: (context, constraints) => ListenableBuilder(
        listenable: _toolbar,
        builder: (context, _) {
          final metadata = _toolbar.metadata.values.join(' · ');
          final showInlineMetadata =
              metadata.isNotEmpty && constraints.maxWidth >= 640;
          return ThudoPageScaffold(
            showBackButton: widget.showBack,
            maxWidth: widget.maxWidth,
            title: DefaultTextStyle.merge(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              child: widget.title ?? _toolbar.title ?? const Text('校园服务'),
            ),
            actions: [
              if (showInlineMetadata)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Text(
                        metadata.split('\n').first,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: _toolbar.metadataWarnings.isEmpty
                              ? Theme.of(context).colorScheme.onSurfaceVariant
                              : Theme.of(context).colorScheme.tertiary,
                        ),
                      ),
                    ),
                  ),
                ),
              if (metadata.isNotEmpty)
                ThudoIconButton(
                  tooltip: '数据状态',
                  icon: Icon(
                    _toolbar.metadataWarnings.isEmpty
                        ? Icons.info_outline
                        : Icons.error_outline,
                    size: 20,
                    color: _toolbar.metadataWarnings.isEmpty
                        ? null
                        : Theme.of(context).colorScheme.tertiary,
                  ),
                  onPressed: () => showThudoDialog<void>(
                    context: context,
                    builder: (context) => ThudoDialog(
                      title: const Text('数据状态'),
                      body: SingleChildScrollView(child: Text(metadata)),
                      actions: [
                        ThudoButton(
                          variant: FButtonVariant.ghost,
                          size: FButtonSizeVariant.sm,
                          onPress: () => Navigator.of(context).pop(),
                          child: const Text('关闭'),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_toolbar.actions.isNotEmpty)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.55,
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: _toolbar.actions,
                    ),
                  ),
                ),
              ...widget.actions,
            ],
            child: SafeArea(top: false, child: widget.child),
          );
        },
      ),
    ),
    ),
  );
}

class ServicePageActions extends StatefulWidget {
  const ServicePageActions({
    super.key,
    required this.title,
    required this.actions,
    required this.child,
  });
  final Widget title;
  final List<Widget> actions;
  final Widget child;
  @override
  State<ServicePageActions> createState() => ServicePageActionsState();
}

class ServicePageActionsState extends State<ServicePageActions> {
  ServicePageToolbar? _toolbar;
  void _publish() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _toolbar?.setActions(this, widget.title, widget.actions);
  });
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final toolbar = ServicePageScope.toolbarOf(context);
    if (_toolbar != toolbar) {
      final old = _toolbar;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => old?.removeActions(this),
      );
      _toolbar = toolbar;
    }
    _publish();
  }

  @override
  void didUpdateWidget(covariant ServicePageActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    _publish();
  }

  @override
  void dispose() {
    final toolbar = _toolbar;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => toolbar?.removeActions(this),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Keep source/staleness visible alongside the page title, and leave errors
/// next to the affected content. Without a host this works in an old dialog.
class ServiceReadMetadata extends StatefulWidget {
  const ServiceReadMetadata({super.key, required this.label, this.error});
  final String label;
  final String? error;
  @override
  State<ServiceReadMetadata> createState() => _ServiceReadMetadataState();
}

class _ServiceReadMetadataState extends State<ServiceReadMetadata> {
  ServicePageToolbar? _toolbar;
  void _publish() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) {
      final error = widget.error?.trim();
      _toolbar?.setMetadata(
        this,
        [widget.label, if (error != null && error.isNotEmpty) error].join('\n'),
        warning: error != null && error.isNotEmpty,
      );
    }
  });
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final toolbar = ServicePageScope.toolbarOf(context);
    if (_toolbar != toolbar) {
      final old = _toolbar;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => old?.setMetadata(this, null),
      );
      _toolbar = toolbar;
    }
    _publish();
  }

  @override
  void didUpdateWidget(covariant ServiceReadMetadata oldWidget) {
    super.didUpdateWidget(oldWidget);
    _publish();
  }

  @override
  void dispose() {
    final toolbar = _toolbar;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => toolbar?.setMetadata(this, null),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final error = widget.error?.trim();
    if (_toolbar != null) {
      return const SizedBox.shrink();
    }
    return Tooltip(
      message: [
        widget.label,
        if (error != null && error.isNotEmpty) error,
      ].join('\n'),
      triggerMode: TooltipTriggerMode.tap,
      child: Icon(
        error == null || error.isEmpty
            ? Icons.info_outline
            : Icons.error_outline,
        size: 18,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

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
      : ThudoButton(
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          onPress: enabled ? () => Navigator.of(context).pop() : null,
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
      return ThudoDialog(
        title: title,
        body: scrollable ? SingleChildScrollView(child: content) : content,
        actions: actions ?? const [],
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
    final toolbar = ServicePageScope.toolbarOf(context);
    return ServicePageActions(
      title: title,
      actions: footer,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalInset = constraints.maxWidth < 600 ? 12.0 : 16.0;
          final verticalInset = constraints.maxWidth < 600 ? 12.0 : 16.0;
          // Lists and forms own their scrolling, either in body or through
          // scrollable below. A taller panel inside another scroll view would
          // let an inner list reach its end below the visible page boundary.
          return SizedBox(
            height: constraints.maxHeight,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalInset,
                vertical: verticalInset,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (toolbar == null &&
                      (ServicePageScope.showsTitle(context) ||
                          footer.isNotEmpty)) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (ServicePageScope.showsTitle(context)) ...[
                          Expanded(
                            child: DefaultTextStyle.merge(
                              style: Theme.of(context).textTheme.titleLarge,
                              child: title,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: ThudoEqualRow(
                              spacing: 6,
                              runSpacing: 6,
                              minItemWidth: 110,
                              children: footer,
                            ),
                          ),
                        ] else
                          Expanded(
                            child: ThudoEqualRow(
                              spacing: 8,
                              runSpacing: 6,
                              minItemWidth: 120,
                              children: footer,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  Expanded(
                    child: scrollable
                        ? SingleChildScrollView(child: body)
                        : body,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
