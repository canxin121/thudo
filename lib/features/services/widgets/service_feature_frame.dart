import 'package:forui/forui.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/core/utils/relative_time.dart';
import 'package:thudo/data/campus_clock.dart';

/// Structured freshness/source metadata published by service pages to their
/// top-right header pill (matching dashboard cards, e.g. `在线 刚刚`, `缓存 12m 前`,
/// `过期 1.5h 前`, `过期 2d 前`, `刷新失败`).
@immutable
class ServiceReadFreshness {
  const ServiceReadFreshness({
    this.source,
    this.status,
    this.generatedAt,
    this.error,
    this.updating = false,
    this.fallbackLabel,
  });

  final String? source;
  final String? status;
  final DateTime? generatedAt;
  final String? error;
  final bool updating;
  final String? fallbackLabel;

  bool get hasStructuredFields =>
      (source?.trim().isNotEmpty ?? false) ||
      (status?.trim().isNotEmpty ?? false) ||
      generatedAt != null ||
      updating;

  bool get isEmpty =>
      !hasStructuredFields &&
      (error?.trim().isEmpty ?? true) &&
      (fallbackLabel?.trim().isEmpty ?? true);

  @override
  bool operator ==(Object other) =>
      other is ServiceReadFreshness &&
      other.source == source &&
      other.status == status &&
      other.generatedAt == generatedAt &&
      other.error == error &&
      other.updating == updating &&
      other.fallbackLabel == fallbackLabel;

  @override
  int get hashCode =>
      Object.hash(source, status, generatedAt, error, updating, fallbackLabel);
}

/// Merges freshness entries from sibling readers within the same page host into
/// a single conservative pill so multi-reader pages (e.g. balance + history)
/// never chain verbose per-reader strings in the top-right header.
ServiceReadFreshness? mergeServiceReadFreshness(
  Iterable<ServiceReadFreshness> entries,
) {
  final active = entries
      .where((entry) => !entry.isEmpty)
      .toList(growable: false);
  if (active.isEmpty) return null;
  if (active.length == 1) return active.first;

  final updating = active.any((entry) => entry.updating);
  final errors = <String>[];
  for (final entry in active) {
    final trimmed = entry.error?.trim();
    if (trimmed != null && trimmed.isNotEmpty && !errors.contains(trimmed)) {
      errors.add(trimmed);
    }
  }

  String? status;
  if (active.any((entry) => entry.status?.trim() == 'stale')) {
    status = 'stale';
  } else {
    for (final entry in active) {
      final trimmed = entry.status?.trim();
      if (trimmed != null && trimmed.isNotEmpty) {
        status = trimmed;
        break;
      }
    }
  }

  String? source;
  if (active.any((entry) => entry.source?.trim() == 'cache')) {
    source = 'cache';
  } else if (active.any((entry) => entry.source?.trim() == 'live')) {
    source = 'live';
  } else {
    for (final entry in active) {
      final trimmed = entry.source?.trim();
      if (trimmed != null && trimmed.isNotEmpty) {
        source = trimmed;
        break;
      }
    }
  }

  DateTime? oldest(Iterable<DateTime> stamps) {
    DateTime? result;
    for (final stamp in stamps) {
      if (result == null || stamp.isBefore(result)) {
        result = stamp;
      }
    }
    return result;
  }

  final staleOrCacheStamps = active
      .where(
        (entry) =>
            entry.generatedAt != null &&
            (entry.status?.trim() == 'stale' ||
                entry.source?.trim() == 'cache'),
      )
      .map((entry) => entry.generatedAt!);
  final allStamps = active
      .where((entry) => entry.generatedAt != null)
      .map((entry) => entry.generatedAt!);
  final generatedAt = oldest(staleOrCacheStamps) ?? oldest(allStamps);

  String? fallbackLabel;
  if (source == null && status == null && generatedAt == null && !updating) {
    for (final entry in active) {
      final trimmed = entry.fallbackLabel?.trim();
      if (trimmed != null && trimmed.isNotEmpty) {
        fallbackLabel = trimmed;
        break;
      }
    }
  }

  return ServiceReadFreshness(
    source: source,
    status: status,
    generatedAt: generatedAt,
    error: errors.isEmpty ? null : errors.join('\n'),
    updating: updating,
    fallbackLabel: fallbackLabel,
  );
}

String _compactFallbackFreshnessLabel(String raw) {
  final firstLine = raw.split('\n').first.trim();
  if (firstLine.isEmpty) return '';
  final colonIndex = firstLine.indexOf('：');
  final stripped = colonIndex >= 0
      ? firstLine.substring(colonIndex + 1).trim()
      : firstLine;
  return stripped.isEmpty ? firstLine : stripped;
}

bool _isAgedCampusDay(DateTime timestamp, DateTime referenceNow) {
  final generated = campusWallTime(timestamp);
  final reference = campusWallTime(referenceNow);
  final day = DateTime.utc(generated.year, generated.month, generated.day);
  final today = DateTime.utc(reference.year, reference.month, reference.day);
  return today.difference(day).inDays >= 1;
}

/// Compact card-style freshness pill for page headers (e.g. `● 在线 刚刚`,
/// `● 缓存 12m 前`, `● 过期 1.5h 前`, `● 过期 2d 前`, `● 刷新失败`).
class ServiceFreshnessPill extends StatelessWidget {
  const ServiceFreshnessPill({
    super.key,
    required this.freshness,
    this.now,
  });

  final ServiceReadFreshness freshness;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = Theme.of(context).extension<ThudoThemeExtension>();
    final danger = tokens?.danger ?? scheme.error;
    final success = tokens?.success ?? scheme.primary;
    final referenceNow = now ?? DateTime.now();

    final normalizedSource = freshness.source?.trim() ?? '';
    final normalizedStatus = freshness.status?.trim() ?? '';
    final error = freshness.error?.trim();
    final hasError = error != null && error.isNotEmpty;
    final generatedAt = freshness.generatedAt;
    final relativeAge = generatedAt == null
        ? ''
        : formatRelativeCacheAge(generatedAt, now: referenceNow);
    final cacheExpired =
        normalizedSource == 'cache' &&
        generatedAt != null &&
        referenceNow.difference(generatedAt).inMinutes >= 15;
    final agedDay =
        generatedAt != null && _isAgedCampusDay(generatedAt, referenceNow);
    final isStale = normalizedStatus == 'stale' || agedDay || cacheExpired;
    final alert = hasError || isStale;

    final String label;
    if (freshness.updating) {
      label = isStale ? '过期同步' : '同步中';
    } else if (hasError) {
      label = '刷新失败';
    } else if (isStale) {
      label = relativeAge.isNotEmpty ? '过期 $relativeAge' : '已过期';
    } else if (normalizedSource == 'live') {
      label = relativeAge.isNotEmpty ? '在线 $relativeAge' : '在线';
    } else if (normalizedSource == 'cache') {
      label = relativeAge.isNotEmpty ? '缓存 $relativeAge' : '缓存';
    } else if (relativeAge.isNotEmpty) {
      label = relativeAge;
    } else if (freshness.fallbackLabel != null &&
        freshness.fallbackLabel!.trim().isNotEmpty) {
      label = _compactFallbackFreshnessLabel(freshness.fallbackLabel!);
    } else {
      return const SizedBox.shrink();
    }

    if (label.isEmpty) return const SizedBox.shrink();

    final dotColor = alert
        ? danger
        : freshness.updating
        ? scheme.primary
        : normalizedSource == 'live'
        ? success
        : scheme.onSurfaceVariant.withValues(alpha: 0.6);
    final textColor = alert
        ? danger
        : freshness.updating
        ? scheme.primary
        : scheme.onSurfaceVariant;

    final pill = ThudoCardHeaderStatusPill(
      label: label,
      dotColor: dotColor,
      textColor: textColor,
      isStale: alert,
      pulsing: freshness.updating,
    );

    if (hasError) {
      return Tooltip(
        message: error,
        triggerMode: TooltipTriggerMode.tap,
        child: pill,
      );
    }
    if (generatedAt != null) {
      final exactTime = DateFormat(
        'M/d HH:mm',
      ).format(campusWallTime(generatedAt));
      return Tooltip(message: exactTime, child: pill);
    }
    return pill;
  }
}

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
  final Map<Object, ServiceReadFreshness> freshnessEntries = {};
  bool _disposed = false;

  ServiceReadFreshness? get freshness =>
      mergeServiceReadFreshness(freshnessEntries.values);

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

  void setFreshness(Object owner, ServiceReadFreshness? value) {
    if (_disposed) return;
    if (value == null || value.isEmpty) {
      if (freshnessEntries.remove(owner) == null) return;
    } else {
      if (freshnessEntries[owner] == value) return;
      freshnessEntries[owner] = value;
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
            final freshness = _toolbar.freshness;
            final actionsMaxWidth = constraints.maxWidth < 400
                ? constraints.maxWidth * 0.42
                : MediaQuery.sizeOf(context).width * 0.55;
            return ThudoPageScaffold(
              showBackButton: widget.showBack,
              maxWidth: widget.maxWidth,
              title: DefaultTextStyle.merge(
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                child: widget.title ?? _toolbar.title ?? const Text('校园服务'),
              ),
              actions: [
                if (freshness != null)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: ServiceFreshnessPill(freshness: freshness),
                    ),
                  ),
                if (_toolbar.actions.isNotEmpty)
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: actionsMaxWidth),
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

/// Publishes compact source/freshness metadata to the enclosing
/// [ServicePageHost] header (or renders the compact pill directly when used
/// outside a page host, e.g. in a dialog).
class ServiceReadMetadata extends StatefulWidget {
  const ServiceReadMetadata({
    super.key,
    this.source,
    this.status,
    this.generatedAt,
    this.error,
    this.updating = false,
    this.label,
  });

  final String? source;
  final String? status;
  final DateTime? generatedAt;
  final String? error;
  final bool updating;
  final String? label;

  ServiceReadFreshness toFreshness() => ServiceReadFreshness(
    source: source,
    status: status,
    generatedAt: generatedAt,
    error: error,
    updating: updating,
    fallbackLabel: label,
  );

  @override
  State<ServiceReadMetadata> createState() => _ServiceReadMetadataState();
}

class _ServiceReadMetadataState extends State<ServiceReadMetadata> {
  ServicePageToolbar? _toolbar;

  void _publish() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) {
      _toolbar?.setFreshness(this, widget.toFreshness());
    }
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final toolbar = ServicePageScope.toolbarOf(context);
    if (_toolbar != toolbar) {
      final old = _toolbar;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => old?.setFreshness(this, null),
      );
      _toolbar = toolbar;
    }
    _publish();
  }

  @override
  void didUpdateWidget(covariant ServiceReadMetadata oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.toFreshness() != widget.toFreshness()) {
      _publish();
    }
  }

  @override
  void dispose() {
    final toolbar = _toolbar;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => toolbar?.setFreshness(this, null),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_toolbar != null) {
      return const SizedBox.shrink();
    }
    return ServiceFreshnessPill(freshness: widget.toFreshness());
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
