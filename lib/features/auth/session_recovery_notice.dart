import 'package:material_ui/material_ui.dart';
import '../../core/core.dart'
    show
        ThudoActivityIndicator,
        ThudoAnimatedSwitcher,
        ThudoIconButton,
        ThudoMotion;

/// Non-blocking offline/reconnection notice shown while a trusted-device
/// session is waiting for network connectivity to resume.
///
/// Unified authentication never renders a local login button inside the app
/// shell: when interactive login is genuinely required, the root router
/// navigates directly to LoginPage.
class SessionRecoveryNotice extends StatelessWidget {
  const SessionRecoveryNotice({
    super.key,
    required this.recovering,
    required this.scheduled,
    required this.onRetry,
    this.error,
  });
  final bool recovering;
  final bool scheduled;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: ThudoAnimatedSwitcher(
      duration: ThudoMotion.fast,
      alignment: Alignment.centerLeft,
      child: recovering
          ? const Row(
              key: ValueKey('session-recovery-loading'),
              children: [ThudoActivityIndicator(label: '正在同步连接')],
            )
          : Row(
              key: ValueKey('session-recovery-idle-$scheduled'),
              children: [
                const Icon(Icons.cloud_off_outlined, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Tooltip(
                    message:
                        error ??
                        (scheduled ? '网络暂时不可用，稍后自动重连' : '网络暂时不可用，当前显示缓存内容'),
                    triggerMode: TooltipTriggerMode.tap,
                    child: Text(
                      scheduled ? '网络暂时不可用，稍后自动重连' : '网络暂时不可用，当前显示缓存内容',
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
            ),
    ),
  );
}
