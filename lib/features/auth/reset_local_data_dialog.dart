import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';

/// Displays a confirmation dialog explaining what a full local data reset
/// clears before wiping Flutter, Rust, and widget local storage.
Future<bool> confirmResetLocalAppDataDialog(BuildContext context) async {
  final confirmed = await showThudoDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      final tokens = ThudoThemeExtension.of(dialogContext);
      return thudoEnsureForuiTheme(
        dialogContext,
        ThudoDialog(
          title: Row(
            children: [
              Icon(
                Icons.restore_rounded,
                size: 20,
                color: tokens.danger,
              ),
              const SizedBox(width: 8),
              const Expanded(child: Text('清除全部本地数据并恢复')),
            ],
          ),
          subtitle: const Text('用于修复因本地缓存或数据结构变更导致的无法登录、界面异常等问题。'),
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '此操作将彻底清除本机保存的以下应用数据，并重新初始化应用：',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: ThudoSpacing.sm),
              Text(
                '• 登录会话、离线缓存与自动恢复凭据\n'
                '• 外观、学段、宿舍位置与自定义待办等本地设置\n'
                '• 桌面小组件共享快照与临时更新文件',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: ThudoSpacing.md),
              Text(
                '不会影响校园服务器或清华云盘中的远程数据，也不会删除你主动导出到「文稿」的文件。清除后需重新登录校园账号。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          actions: [
            FButton(
              key: const ValueKey('cancel-reset-local-data'),
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              onPress: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FButton(
              key: const ValueKey('confirm-reset-local-data'),
              variant: FButtonVariant.destructive,
              size: FButtonSizeVariant.sm,
              onPress: () => Navigator.of(dialogContext).pop(true),
              child: const Text('确认清除并恢复'),
            ),
          ],
        ),
      );
    },
  );
  return confirmed == true;
}
