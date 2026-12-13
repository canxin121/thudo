import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Tracks back/forward history across top-level shell destinations (tabs).
class AppTabHistoryController {
  final List<int> _backStack = <int>[];
  final List<int> _forwardStack = <int>[];

  bool get canGoBack => _backStack.isNotEmpty;
  bool get canGoForward => _forwardStack.isNotEmpty;

  void recordNavigation({required int from, required int to}) {
    if (from == to) return;
    _backStack.add(from);
    if (_backStack.length > 32) {
      _backStack.removeAt(0);
    }
    _forwardStack.clear();
  }

  int? popBack(int current) {
    if (_backStack.isEmpty) return null;
    final previous = _backStack.removeLast();
    _forwardStack.add(current);
    return previous;
  }

  int? popForward(int current) {
    if (_forwardStack.isEmpty) return null;
    final next = _forwardStack.removeLast();
    _backStack.add(current);
    return next;
  }

  void clear() {
    _backStack.clear();
    _forwardStack.clear();
  }
}

/// Optional page-scoped keyboard handler (e.g., Semester Schedule left/right
/// week switching or vertical scrolling).
typedef PageKeyHandler = bool Function(KeyEvent event);

/// Coordinates global mouse back/forward buttons and keyboard navigation
/// between the root Navigator, OverviewPage tabs, and active feature pages.
class AppNavigationBus {
  AppNavigationBus._();

  static final AppNavigationBus instance = AppNavigationBus._();

  ValueChanged<int>? _selectTab;
  bool Function()? _goBackTab;
  bool Function()? _goForwardTab;
  VoidCallback? _onRefresh;
  final List<PageKeyHandler> _pageKeyHandlers = <PageKeyHandler>[];

  void registerShell({
    required ValueChanged<int> selectTab,
    required bool Function() goBackTab,
    required bool Function() goForwardTab,
    VoidCallback? onRefresh,
  }) {
    _selectTab = selectTab;
    _goBackTab = goBackTab;
    _goForwardTab = goForwardTab;
    _onRefresh = onRefresh;
  }

  void unregisterShell({required ValueChanged<int> selectTab}) {
    if (_selectTab == selectTab) {
      _selectTab = null;
      _goBackTab = null;
      _goForwardTab = null;
      _onRefresh = null;
    }
  }

  void pushPageKeyHandler(PageKeyHandler handler) {
    _pageKeyHandlers.remove(handler);
    _pageKeyHandlers.add(handler);
  }

  void removePageKeyHandler(PageKeyHandler handler) {
    _pageKeyHandlers.remove(handler);
  }

  bool handleBack(NavigatorState? navigator) {
    if (navigator != null && navigator.canPop()) {
      navigator.maybePop();
      return true;
    }
    return _goBackTab?.call() ?? false;
  }

  bool handleForward(NavigatorState? navigator) {
    if (navigator != null && navigator.canPop()) {
      return false;
    }
    return _goForwardTab?.call() ?? false;
  }

  bool handleSelectTab(NavigatorState? navigator, int index) {
    final selectTab = _selectTab;
    if (selectTab == null) return false;
    if (navigator != null && navigator.canPop()) {
      navigator.popUntil((route) => route.isFirst);
    }
    selectTab(index);
    return true;
  }

  bool handleRefresh() {
    final refresh = _onRefresh;
    if (refresh == null) return false;
    refresh();
    return true;
  }

  bool dispatchPageKey(KeyEvent event) {
    for (var i = _pageKeyHandlers.length - 1; i >= 0; i--) {
      if (_pageKeyHandlers[i](event)) {
        return true;
      }
    }
    return false;
  }
}

/// Returns true when the currently focused widget is a text editor so global
/// shortcuts never hijack typing or caret movement.
bool isEditableTextFocused() {
  final focusContext = FocusManager.instance.primaryFocus?.context;
  if (focusContext == null) return false;
  if (focusContext.widget is EditableText) return true;
  return focusContext.findAncestorWidgetOfExactType<EditableText>() != null;
}

/// Wraps the application root to enable mouse back/forward buttons and desktop
/// keyboard navigation (Alt+Left/Right, Esc, Ctrl/Cmd+1..4, Ctrl/Cmd+R,
/// Arrow/Page scrolling, and page-specific arrow handlers).
class AppInputNavigationScope extends StatefulWidget {
  const AppInputNavigationScope({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<AppInputNavigationScope> createState() =>
      _AppInputNavigationScopeState();
}

class _AppInputNavigationScopeState extends State<AppInputNavigationScope> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    super.dispose();
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return false;
    }
    final navigator = widget.navigatorKey.currentState;
    final key = event.logicalKey;

    // Escape closes active modal/sheet/pushed page even from non-multiline inputs.
    if (event is KeyDownEvent &&
        key == LogicalKeyboardKey.escape &&
        navigator != null &&
        navigator.canPop()) {
      navigator.maybePop();
      return true;
    }

    if (isEditableTextFocused()) {
      return false;
    }

    final keyboard = HardwareKeyboard.instance;
    final altPressed = keyboard.isAltPressed;
    final ctrlOrMeta = keyboard.isControlPressed || keyboard.isMetaPressed;

    // Browser / Mouse-mapped Back & Forward keys, or Alt+Left / Alt+Right.
    if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.browserBack ||
            (altPressed && key == LogicalKeyboardKey.arrowLeft))) {
      return AppNavigationBus.instance.handleBack(navigator);
    }
    if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.browserForward ||
            (altPressed && key == LogicalKeyboardKey.arrowRight))) {
      return AppNavigationBus.instance.handleForward(navigator);
    }

    // Ctrl/Cmd + 1..4 switches top-level destinations.
    if (event is KeyDownEvent && ctrlOrMeta && !altPressed) {
      final tabIndex = switch (key) {
        LogicalKeyboardKey.digit1 => 0,
        LogicalKeyboardKey.digit2 => 1,
        LogicalKeyboardKey.digit3 => 2,
        LogicalKeyboardKey.digit4 => 3,
        _ => null,
      };
      if (tabIndex != null) {
        return AppNavigationBus.instance.handleSelectTab(navigator, tabIndex);
      }
      if (key == LogicalKeyboardKey.keyR) {
        return AppNavigationBus.instance.handleRefresh();
      }
    }

    if (event is KeyDownEvent && key == LogicalKeyboardKey.f5) {
      return AppNavigationBus.instance.handleRefresh();
    }

    // Give the active page (e.g. SemesterSchedulePage) first chance at arrows.
    if (AppNavigationBus.instance.dispatchPageKey(event)) {
      return true;
    }

    // Fallback smooth vertical scrolling for ArrowUp/Down/PageUp/PageDown on
    // desktop when no page-specific handler consumed the key.
    if (!ctrlOrMeta && !altPressed) {
      final delta = switch (key) {
        LogicalKeyboardKey.arrowDown => 120.0,
        LogicalKeyboardKey.arrowUp => -120.0,
        LogicalKeyboardKey.pageDown => 420.0,
        LogicalKeyboardKey.pageUp => -420.0,
        _ => null,
      };
      if (delta != null) {
        return _scrollPrimaryController(delta);
      }
    }

    return false;
  }

  bool _scrollPrimaryController(double delta) {
    final navContext = widget.navigatorKey.currentContext;
    if (navContext == null) return false;
    final controller = PrimaryScrollController.maybeOf(navContext);
    if (controller == null || !controller.hasClients) {
      return false;
    }
    final position = controller.positions.last;
    if (position.maxScrollExtent <= position.minScrollExtent) {
      return false;
    }
    final target = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < 0.5) {
      return false;
    }
    position.animateTo(
      target,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
    );
    return true;
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.mouse) return;
    final navigator = widget.navigatorKey.currentState;
    if ((event.buttons & kBackMouseButton) != 0) {
      AppNavigationBus.instance.handleBack(navigator);
    } else if ((event.buttons & kForwardMouseButton) != 0) {
      AppNavigationBus.instance.handleForward(navigator);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handlePointerDown,
      child: widget.child,
    );
  }
}
