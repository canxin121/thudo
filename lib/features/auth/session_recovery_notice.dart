import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/core.dart'
    show
        ThudoActivityIndicator,
        ThudoAnimatedSwitcher,
        ThudoButton,
        ThudoIconButton,
        ThudoMotion;

/// Replaces the offline-only login prompt while Rust can still recover the
/// saved session. Does not promise recovery when native policy has stopped.
class SessionRecoveryNotice extends StatelessWidget {
  const SessionRecoveryNotice({
    super.key,
    required this.recovering,
    required this.scheduled,
    required this.onRetry,
    required this.onLogin,
    this.error,
  });
  final bool recovering;
  final bool scheduled;
  final String? error;
  final VoidCallback onRetry;
  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: ThudoAnimatedSwitcher(
      duration: ThudoMotion.fast,
      alignment: Alignment.centerLeft,
      child: recovering
          ? const Row(
              key: ValueKey('session-recovery-loading'),
              children: [ThudoActivityIndicator(label: '正在恢复登录连接')],
            )
          : LayoutBuilder(
              key: ValueKey('session-recovery-idle-$scheduled'),
              builder: (context, constraints) {
                final statusRow = Row(
                  children: [
                    const Icon(Icons.cloud_off_outlined, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Tooltip(
                        message:
                            error ?? (scheduled ? '稍后自动恢复连接' : '连接恢复尚未完成'),
                        triggerMode: TooltipTriggerMode.tap,
                        child: Text(
                          scheduled ? '稍后自动恢复连接' : '连接恢复尚未完成',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                    ThudoIconButton(
                      tooltip: '重试连接',
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh, size: 18),
                    ),
                  ],
                );
                if (scheduled) {
                  return statusRow;
                }
                if (constraints.maxWidth < 420) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      statusRow,
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerRight,
                        child: ThudoButton(
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
                          onPress: onLogin,
                          child: const Text('重新登录'),
                        ),
                      ),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: statusRow),
                    const SizedBox(width: 8),
                    ThudoButton(
                      variant: FButtonVariant.ghost,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize: MainAxisSize.min,
                      onPress: onLogin,
                      child: const Text('重新登录'),
                    ),
                  ],
                );
              },
            ),
    ),
  );
}
