import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/thudo_radius.dart';
import '../../core/design_system/thudo_spacing.dart';
import '../../core/design_system/thudo_theme_extension.dart';
import '../../core/widgets/thudo_activity_indicator.dart';
import '../../core/widgets/thudo_forui_primitives.dart';
import 'update_controller.dart';
import 'update_models.dart';

/// Opens the centered Forui application update dialog.
Future<void> showAppUpdateDialog(BuildContext context) {
  return showThudoDialog<void>(
    context: context,
    builder: (_) => const AppUpdateDialog(),
  );
}

class AppUpdateDialog extends ConsumerStatefulWidget {
  const AppUpdateDialog({super.key});

  @override
  ConsumerState<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends ConsumerState<AppUpdateDialog> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_bootstrap());
    });
  }

  Future<void> _bootstrap() async {
    final controller = ref.read(appUpdateControllerProvider.notifier);
    await controller.initialize();
    if (!mounted) return;
    final phase = ref.read(appUpdateControllerProvider).phase;
    if (phase == UpdatePhase.downloading || phase == UpdatePhase.installing) {
      return;
    }
    await controller.checkForUpdates(manual: true);
  }

  Future<void> _handleTogglePrerelease(bool value) async {
    final controller = ref.read(appUpdateControllerProvider.notifier);
    await controller.setIncludePrerelease(value);
    if (!mounted) return;
    await controller.checkForUpdates(manual: true);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appUpdateControllerProvider);
    final controller = ref.read(appUpdateControllerProvider.notifier);

    Widget buildDialog(BuildContext innerContext) {
      final theme = Theme.of(innerContext);
      final tokens = ThudoThemeExtension.of(innerContext);
      final isTransferring =
          state.phase == UpdatePhase.downloading ||
          state.phase == UpdatePhase.installing;
      final versionBadge = _formatVersionBadge(state.currentVersion);

      return ThudoDialog(
        constraints: const BoxConstraints(
          minWidth: 320,
          maxWidth: 520,
          maxHeight: 680,
        ),
        title: Row(
          children: [
            Icon(
              Icons.system_update_alt_rounded,
              size: 20,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: ThudoSpacing.xs),
            const Expanded(child: Text('应用更新')),
            if (versionBadge != null)
              _UpdatePill(
                label: '当前版本 $versionBadge',
                backgroundColor: tokens.surfaceSunken,
                foregroundColor: theme.colorScheme.onSurfaceVariant,
              ),
          ],
        ),
        body: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildChannelCard(
                context: innerContext,
                state: state,
                enabled: !isTransferring,
              ),
              const SizedBox(height: ThudoSpacing.sm),
              _buildDataSafetyNote(innerContext),
              const SizedBox(height: ThudoSpacing.md),
              const ThudoDivider(),
              const SizedBox(height: ThudoSpacing.md),
              _buildStatusArea(
                context: innerContext,
                state: state,
                controller: controller,
              ),
            ],
          ),
        ),
        actions: _buildActions(
          context: innerContext,
          state: state,
          controller: controller,
        ),
      );
    }

    if (hasForuiTheme(context)) {
      return buildDialog(context);
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return FTheme(
      data: isDark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
      child: Builder(builder: buildDialog),
    );
  }

  Widget _buildChannelCard({
    required BuildContext context,
    required UpdateState state,
    required bool enabled,
  }) {
    final theme = Theme.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final colors = FTheme.of(context).colors;
    final isPrerelease = state.includePrerelease;
    final channelTitle = isPrerelease
        ? '更新通道：测试版 (Alpha / Pre-release)'
        : '更新通道：正式版 (Stable)';

    return Container(
      padding: const EdgeInsets.all(ThudoSpacing.sm),
      decoration: BoxDecoration(
        color: tokens.surfaceSubtle,
        borderRadius: ThudoRadius.medium,
        border: Border.all(color: colors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: ThudoSpacing.xs,
                  runSpacing: ThudoSpacing.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      channelTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    _UpdatePill(
                      label: isPrerelease ? '测试版' : '正式版',
                      backgroundColor: isPrerelease
                          ? tokens.warning.withValues(alpha: 0.16)
                          : tokens.success.withValues(alpha: 0.16),
                      foregroundColor: isPrerelease
                          ? tokens.warning
                          : tokens.success,
                    ),
                  ],
                ),
                const SizedBox(height: ThudoSpacing.xxs),
                Text(
                  '接收测试版更新 (Pre-release) · 开启切换至测试版，关闭仅接收正式版 (Stable)',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: ThudoSpacing.sm),
          FSwitch(
            key: const ValueKey<String>('update-prerelease-switch'),
            semanticsLabel: '接收测试版更新 (Pre-release)',
            value: isPrerelease,
            enabled: enabled,
            onChange: enabled
                ? (value) => unawaited(_handleTogglePrerelease(value))
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildDataSafetyNote(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = ThudoThemeExtension.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(
            Icons.verified_user_outlined,
            size: 15,
            color: tokens.info,
          ),
        ),
        const SizedBox(width: ThudoSpacing.xs),
        Expanded(
          child: Text(
            '切换通道或覆盖更新不会清除本地账号、课表与缓存数据',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusArea({
    required BuildContext context,
    required UpdateState state,
    required UpdateController controller,
  }) {
    final theme = Theme.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final colors = FTheme.of(context).colors;

    return switch (state.phase) {
      UpdatePhase.idle || UpdatePhase.checking => _buildCenteredStatus(
        icon: const ThudoActivityIndicator(size: 20, label: '正在检查更新'),
        title: '正在从 GitHub 检查更新...',
        subtitle: state.includePrerelease
            ? '当前通道：测试版 (Alpha / Pre-release)'
            : '当前通道：正式版 (Stable)',
        theme: theme,
      ),
      UpdatePhase.upToDate => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildCenteredStatus(
            icon: Icon(
              Icons.check_circle_outline_rounded,
              size: 24,
              color: tokens.success,
            ),
            title: '当前已是最新版本',
            subtitle: state.includePrerelease
                ? '测试版 (Alpha / Pre-release) 通道暂无更新版本'
                : '正式版 (Stable) 通道暂无更新版本',
            theme: theme,
          ),
          if (_nonEmpty(state.result?.fallbackReason) case final reason?) ...[
            const SizedBox(height: ThudoSpacing.sm),
            ThudoAlertBanner(
              icon: const Icon(Icons.info_outline_rounded, size: 16),
              title: Text(reason),
            ),
          ],
        ],
      ),
      UpdatePhase.available => _buildAvailableStatus(
        context: context,
        state: state,
        theme: theme,
        tokens: tokens,
        colors: colors,
      ),
      UpdatePhase.downloading => _buildDownloadingStatus(
        state: state,
        theme: theme,
        tokens: tokens,
        colors: colors,
      ),
      UpdatePhase.installing => _buildCenteredStatus(
        icon: const ThudoActivityIndicator(size: 20, label: '正在安装更新'),
        title: '正在校验并启动安装程序...',
        subtitle: '请勿关闭应用，安装程序启动后将自动完成更新',
        theme: theme,
      ),
      UpdatePhase.error => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ThudoAlertBanner(
            destructive: true,
            icon: const Icon(Icons.error_outline_rounded, size: 18),
            title: const Text('更新检查或下载失败'),
            subtitle: Text(
              _nonEmpty(state.errorMessage) ?? '无法连接到更新服务，请稍后重试或前往 GitHub 下载。',
            ),
          ),
          if (_nonEmpty(state.result?.fallbackReason) case final reason?) ...[
            const SizedBox(height: ThudoSpacing.sm),
            Text(
              reason,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    };
  }

  Widget _buildCenteredStatus({
    required Widget icon,
    required String title,
    required String subtitle,
    required ThemeData theme,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ThudoSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: icon),
          const SizedBox(width: ThudoSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: ThudoSpacing.xxs),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvailableStatus({
    required BuildContext context,
    required UpdateState state,
    required ThemeData theme,
    required ThudoThemeExtension tokens,
    required FColors colors,
  }) {
    final result = state.result;
    final release = result?.release;
    final asset = result?.matchedAsset;
    final fallbackReason = _nonEmpty(result?.fallbackReason);
    final installMode =
        result?.installMode ?? UpdateInstallMode.openReleasePage;

    final versionLabel = release == null
        ? '发现新版本'
        : _normalizeTagDisplay(release.tagName);
    final releaseTitle = release?.name.trim();
    final showSubtitleTitle =
        releaseTitle != null &&
        releaseTitle.isNotEmpty &&
        releaseTitle != release?.tagName &&
        releaseTitle != versionLabel;
    final releaseNotes = release?.body.trim() ?? '';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: ThudoSpacing.xs,
          runSpacing: ThudoSpacing.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              versionLabel,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (release?.prerelease == true)
              _UpdatePill(
                label: '测试版',
                backgroundColor: tokens.warning.withValues(alpha: 0.16),
                foregroundColor: tokens.warning,
              )
            else if (release != null)
              _UpdatePill(
                label: '正式版',
                backgroundColor: tokens.success.withValues(alpha: 0.16),
                foregroundColor: tokens.success,
              ),
          ],
        ),
        if (showSubtitleTitle) ...[
          const SizedBox(height: ThudoSpacing.xxs),
          Text(
            releaseTitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: ThudoSpacing.sm),
        if (asset != null)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: ThudoSpacing.sm,
              vertical: ThudoSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: tokens.surfaceSubtle,
              borderRadius: ThudoRadius.small,
              border: Border.all(color: colors.border),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.inventory_2_outlined,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: ThudoSpacing.xs),
                Expanded(
                  child: Text(
                    asset.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: ThudoSpacing.xs),
                Text(
                  _formatMegabytes(asset.size),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        if (fallbackReason != null) ...[
          if (asset != null) const SizedBox(height: ThudoSpacing.xs),
          ThudoAlertBanner(
            icon: const Icon(Icons.info_outline_rounded, size: 16),
            title: Text(fallbackReason),
          ),
        ] else if (asset == null &&
            installMode == UpdateInstallMode.openReleasePage) ...[
          const ThudoAlertBanner(
            icon: Icon(Icons.info_outline_rounded, size: 16),
            title: Text('iOS 不支持应用内侧载，将跳转至 GitHub Release 页面下载'),
          ),
        ],
        const SizedBox(height: ThudoSpacing.sm),
        Text(
          '更新内容',
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: ThudoSpacing.xxs),
        Container(
          constraints: const BoxConstraints(minHeight: 72, maxHeight: 190),
          padding: const EdgeInsets.all(ThudoSpacing.sm),
          decoration: BoxDecoration(
            color: tokens.surfaceSunken,
            borderRadius: ThudoRadius.small,
            border: Border.all(color: colors.border),
          ),
          child: SingleChildScrollView(
            child: SelectableText(
              releaseNotes.isEmpty ? '暂无更新说明。' : releaseNotes,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDownloadingStatus({
    required UpdateState state,
    required ThemeData theme,
    required ThudoThemeExtension tokens,
    required FColors colors,
  }) {
    final progress = state.downloadProgress;
    final percentText = progress == null
        ? '下载中...'
        : '${(progress * 100).round()}%';
    final sizeText = state.totalBytes > 0
        ? '${_formatMegabytes(state.downloadedBytes)} / ${_formatMegabytes(state.totalBytes)}'
        : _formatMegabytes(state.downloadedBytes);
    final assetName = state.result?.matchedAsset?.name;

    return Container(
      padding: const EdgeInsets.all(ThudoSpacing.sm),
      decoration: BoxDecoration(
        color: tokens.surfaceSubtle,
        borderRadius: ThudoRadius.medium,
        border: Border.all(color: colors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const ThudoActivityIndicator(size: 16, label: '正在下载更新包'),
              const SizedBox(width: ThudoSpacing.xs),
              Expanded(
                child: Text(
                  assetName != null ? '正在下载 $assetName' : '正在下载更新包...',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: ThudoSpacing.xs),
              Text(
                percentText,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: ThudoSpacing.sm),
          ClipRRect(
            borderRadius: ThudoRadius.pillRadius,
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: tokens.surfaceSunken,
            ),
          ),
          const SizedBox(height: ThudoSpacing.xs),
          Text(
            sizeText,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildActions({
    required BuildContext context,
    required UpdateState state,
    required UpdateController controller,
  }) {
    final closeButton = ThudoButton(
      variant: FButtonVariant.outline,
      size: FButtonSizeVariant.sm,
      onPress: () => Navigator.of(context).maybePop(),
      child: const Text('关闭'),
    );

    return switch (state.phase) {
      UpdatePhase.idle || UpdatePhase.checking => [closeButton],
      UpdatePhase.upToDate => [
        closeButton,
        ThudoButton(
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          prefix: const Icon(Icons.refresh_rounded, size: 16),
          onPress: () => unawaited(controller.checkForUpdates(manual: true)),
          child: const Text('重新检查'),
        ),
      ],
      UpdatePhase.available => _buildAvailableActions(
        context: context,
        state: state,
        controller: controller,
        closeButton: closeButton,
      ),
      UpdatePhase.downloading => [
        ThudoButton(
          variant: FButtonVariant.destructive,
          size: FButtonSizeVariant.sm,
          prefix: const Icon(Icons.cancel_outlined, size: 16),
          onPress: () => controller.cancelDownload(),
          child: const Text('取消下载'),
        ),
      ],
      UpdatePhase.installing => const [],
      UpdatePhase.error => [
        closeButton,
        ThudoButton(
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          prefix: const Icon(Icons.open_in_new_rounded, size: 16),
          onPress: () => unawaited(controller.openReleasePage()),
          child: const Text('前往 GitHub 下载'),
        ),
        ThudoButton(
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          prefix: const Icon(Icons.refresh_rounded, size: 16),
          onPress: () => unawaited(controller.checkForUpdates(manual: true)),
          child: const Text('重试'),
        ),
      ],
    };
  }

  List<Widget> _buildAvailableActions({
    required BuildContext context,
    required UpdateState state,
    required UpdateController controller,
    required Widget closeButton,
  }) {
    final mode =
        state.result?.installMode ?? UpdateInstallMode.openReleasePage;
    final (primaryLabel, primaryIcon, primaryAction) = switch (mode) {
      UpdateInstallMode.autoRelaunch => (
        '下载并重启更新',
        Icons.download_rounded,
        () => unawaited(controller.downloadAndInstall()),
      ),
      UpdateInstallMode.androidApkInstaller => (
        '下载并安装 APK',
        Icons.android_rounded,
        () => unawaited(controller.downloadAndInstall()),
      ),
      UpdateInstallMode.openReleasePage => (
        '前往 GitHub 下载',
        Icons.open_in_new_rounded,
        () => unawaited(controller.openReleasePage()),
      ),
    };

    return [
      closeButton,
      ThudoButton(
        variant: FButtonVariant.outline,
        size: FButtonSizeVariant.sm,
        prefix: const Icon(Icons.open_in_new_rounded, size: 16),
        onPress: () => unawaited(controller.openReleasePage()),
        child: const Text('查看 Release 页面'),
      ),
      ThudoButton(
        variant: FButtonVariant.primary,
        size: FButtonSizeVariant.sm,
        prefix: Icon(primaryIcon, size: 16),
        onPress: primaryAction,
        child: Text(primaryLabel),
      ),
    ];
  }
}

class _UpdatePill extends StatelessWidget {
  const _UpdatePill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: ThudoRadius.pillRadius,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foregroundColor,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

String? _formatVersionBadge(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
    return 'v${trimmed.substring(1)}';
  }
  return 'v$trimmed';
}

String _normalizeTagDisplay(String tag) {
  final trimmed = tag.trim();
  if (trimmed.isEmpty) return '新版本';
  if (trimmed.startsWith('v') || trimmed.startsWith('V')) {
    return 'v${trimmed.substring(1)}';
  }
  return 'v$trimmed';
}

String _formatMegabytes(int bytes) {
  if (bytes <= 0) return '0.0 MB';
  final mb = bytes / (1024 * 1024);
  return '${mb.toStringAsFixed(1)} MB';
}

String? _nonEmpty(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}
