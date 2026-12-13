import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:thudo/core/core.dart';

import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/data/runtime_lifecycle.dart';
import 'package:thudo/features/services/widgets/service_action_views.dart';
import 'package:thudo/features/services/widgets/service_feature_frame.dart';
import 'package:thudo/state/service_action_state.dart';

/// Presents only the JPEG returned by Rust's fixed-origin school-calendar
/// reader. Year, semester and language are user choices, never network URLs.
class SchoolCalendarPage extends StatefulWidget {
  const SchoolCalendarPage({
    super.key,
    required this.gateway,
    this.onSessionExpired,
    this.onRequestError,
  });

  final SchoolCalendarRuntimeGateway gateway;
  final VoidCallback? onSessionExpired;
  final void Function(Object error)? onRequestError;

  @override
  State<SchoolCalendarPage> createState() => _SchoolCalendarPageState();
}

class _SchoolCalendarPageState extends State<SchoolCalendarPage> {
  final _scope = RuntimeReadScope(
    priority: RuntimeOperationPriority.foreground,
  );
  int? _year;
  int? _latestYear;
  String _semester = 'autumn';
  String _language = 'zh';
  SchoolCalendar? _image;
  Object? _error;
  bool _loading = true;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
  }

  @override
  void dispose() {
    _generation++;
    _scope.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted || (_loading && _generation != 0)) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _image = null;
    });
    try {
      final image = validateSchoolCalendar(
        await _scope.run(
          () => widget.gateway.loadSchoolCalendar(
            year: _year,
            semester: _semester,
            language: _language,
          ),
        ),
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _image = image;
        _latestYear = image.latestYear;
        _year = image.year;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted || generation != _generation) return;
      widget.onRequestError?.call(error);
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _choose({int? year, String? semester, String? language}) {
    if (_loading) return;
    setState(() {
      if (year != null) _year = year;
      if (semester != null) _semester = semester;
      if (language != null) _language = language;
    });
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    final sessionProblem =
        error != null && isServiceSessionProblem(error.toString());
    return ServiceFeatureFrame(
      title: const Text('学校校历'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新校历',
          onPressed: _loading ? null : () => unawaited(_load()),
          icon: const Icon(Icons.refresh),
        ),
        if (sessionProblem && widget.onSessionExpired != null)
          _foruiButton(
        context,
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: () =>
                recoverServiceSession(context, widget.onSessionExpired!),
            child: const Text('继续登录'),
          ),
        ServiceCloseButton(enabled: !_loading),
      ],
      content: SizedBox(
        width: 900,
        height: 620,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('年份：${_year ?? '最新发布'}'),
                _foruiButton(
        context,
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  onPress: !_loading && _year != null && _year! > 2000
                      ? () => _choose(year: _year! - 1)
                      : null,
                  child: const Text('上一年'),
                ),
                _foruiButton(
        context,
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  onPress:
                      !_loading &&
                          _year != null &&
                          _latestYear != null &&
                          _year! < _latestYear!
                      ? () => _choose(year: _year! + 1)
                      : null,
                  child: const Text('下一年'),
                ),
                DropdownButton<String>(
                  value: _semester,
                  items: const [
                    DropdownMenuItem(value: 'autumn', child: Text('秋季')),
                    DropdownMenuItem(value: 'spring', child: Text('春季')),
                  ],
                  onChanged: _loading
                      ? null
                      : (value) {
                          if (value != null && value != _semester) {
                            _choose(semester: value);
                          }
                        },
                ),
                DropdownButton<String>(
                  value: _language,
                  items: const [
                    DropdownMenuItem(value: 'zh', child: Text('中文')),
                    DropdownMenuItem(value: 'en', child: Text('English')),
                  ],
                  onChanged: _loading
                      ? null
                      : (value) {
                          if (value != null && value != _language) {
                            _choose(language: value);
                          }
                        },
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text('图片由 Rust 实时读取并验证，放大后可查看日期细节。'),
            const SizedBox(height: 12),
            Expanded(
              child: _loading
                  ? const ServiceActionLoadingView(message: '正在读取学校校历…')
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: LayoutBuilder(
                        builder: (context, constraints) =>
                            SingleChildScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              child: SizedBox(
                                height: constraints.maxHeight,
                                child: error != null
                                    ? ServiceActionErrorView(
                                        message: error.toString(),
                                        sessionExpired: sessionProblem,
                                        onRetry: _load,
                                      )
                                    : InteractiveViewer(
                                        minScale: 0.5,
                                        maxScale: 5,
                                        child: Center(
                                          child: Image.memory(
                                            _image!.imageBytes,
                                            fit: BoxFit.contain,
                                            errorBuilder: (_, _, _) =>
                                                ServiceActionErrorView(
                                                  message: '学校校历图片无法解码，请重试',
                                                  onRetry: _load,
                                                ),
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _foruiButton(
  BuildContext context, {
  Key? key,
  required FButtonVariant variant,
  FButtonSizeVariant size = FButtonSizeVariant.sm,
  required VoidCallback? onPress,
  Widget? prefix,
  required Widget child,
}) {
  final button = FButton(
    key: key,
    variant: variant,
    size: size,
    mainAxisSize: MainAxisSize.min,
    onPress: onPress,
    prefix: prefix,
    child: child,
  );
  if (hasForuiTheme(context)) return button;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return FTheme(
    data: isDark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
    child: button,
  );
}
