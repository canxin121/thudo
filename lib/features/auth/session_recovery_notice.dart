import 'package:flutter/material.dart';
import '../../core/widgets/thyou_activity_indicator.dart';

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
    child: Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (recovering)
          const ThyouActivityIndicator(label: '正在恢复登录连接')
        else
          const Icon(Icons.cloud_off_outlined, size: 18),
        Text(
          recovering
              ? '正在恢复连接，缓存仍可查看'
              : scheduled
              ? '连接暂不可用，将自动重试'
              : error ?? '正在显示缓存，在线连接尚未恢复',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (!recovering)
          TextButton(onPressed: onRetry, child: const Text('重试连接')),
        if (!recovering && !scheduled)
          TextButton(onPressed: onLogin, child: const Text('重新登录')),
      ],
    ),
  );
}
