import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/thudo_motion.dart';
import '../../core/design_system/thudo_radius.dart';
import '../../core/design_system/thudo_spacing.dart';
import '../../core/design_system/thudo_theme_extension.dart';
import '../../core/widgets/thudo_activity_indicator.dart';
import '../../core/widgets/thudo_forui_primitives.dart';
import '../../core/widgets/thudo_visual_primitives.dart';
import '../overview/widgets/overview_components.dart'
    show ThudoSurface, ThudoSurfaceTone;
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
    final current = ref.read(appUpdateControllerProvider);
    final isLockedInstalling =
        current.phase == UpdatePhase.installing &&
        current.result?.installMode != UpdateInstallMode.androidApkInstaller;
    if (current.phase == UpdatePhase.downloading || isLockedInstalling) {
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
      final isAndroidApkInstalling =
          state.phase == UpdatePhase.installing &&
          state.result?.installMode == UpdateInstallMode.androidApkInstaller;
      final isTransferring =
          state.phase == UpdatePhase.downloading ||
          (state.phase == UpdatePhase.installing && !isAndroidApkInstalling);
      final versionBadge = _formatVersionBadge(state.currentVersion);
      final screenSize = MediaQuery.sizeOf(innerContext);
      final isCompact = screenSize.width < 540;
      final dialogMaxWidth = (screenSize.width - (isCompact ? 24 : 48)).clamp(
        300.0,
        560.0,
      );
      final dialogMaxHeight = (screenSize.height - (isCompact ? 40 : 64)).clamp(
        400.0,
        720.0,
      );

      return ThudoDialog(
        constraints: BoxConstraints(
          minWidth: isCompact ? 280 : 340,
          maxWidth: dialogMaxWidth,
          maxHeight: dialogMaxHeight,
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
              ThudoStatusPill(
                icon: Icons.tag_rounded,
                label: '当前版本 $versionBadge',
                tone: ThudoStatusTone.neutral,
                compact: true,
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
              AnimatedSize(
                duration: ThudoMotion.durationOf(
                  innerContext,
                  ThudoMotion.normal,
                ),
                curve: ThudoMotion.standard,
                alignment: Alignment.topCenter,
                child: ThudoAnimatedSwitcher(
                  duration: ThudoMotion.normal,
                  alignment: Alignment.topCenter,
                  child: KeyedSubtree(
                    key: ValueKey<UpdatePhase>(state.phase),
                    child: _buildStatusArea(
                      context: innerContext,
                      state: state,
                      controller: controller,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          AnimatedSize(
            duration: ThudoMotion.durationOf(innerContext, ThudoMotion.normal),
            curve: ThudoMotion.standard,
            alignment: Alignment.topCenter,
            child: ThudoAnimatedSwitcher(
              duration: ThudoMotion.fast,
              alignment: Alignment.center,
              child: KeyedSubtree(
                key: ValueKey<UpdatePhase>(state.phase),
                child: _buildActionsRow(
                  context: innerContext,
                  state: state,
                  controller: controller,
                ),
              ),
            ),
          ),
        ],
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
    final isPrerelease = state.includePrerelease;
    final channelTitle = isPrerelease
        ? '更新通道：测试版 (Alpha / Pre-release)'
        : '更新通道：正式版 (Stable)';

    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      radius: 14,
      leadingAccentColor: isPrerelease ? tokens.warning : tokens.success,
      padding: const EdgeInsets.all(ThudoSpacing.sm),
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
                    ThudoStatusPill(
                      label: isPrerelease ? '测试版' : '正式版',
                      tone: isPrerelease
                          ? ThudoStatusTone.warning
                          : ThudoStatusTone.success,
                      compact: true,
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
        accentColor: theme.colorScheme.primary,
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
            accentColor: tokens.success,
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
      ),
      UpdatePhase.installing => _buildCenteredStatus(
        icon: const ThudoActivityIndicator(size: 20, label: '正在安装更新'),
        title: '正在校验并启动安装程序...',
        subtitle: '请勿关闭应用，安装程序启动后将自动完成更新',
        theme: theme,
        accentColor: tokens.info,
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
    Color? accentColor,
  }) {
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      radius: 14,
      leadingAccentColor: accentColor,
      padding: const EdgeInsets.all(ThudoSpacing.sm),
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

    final currentBadge = _formatVersionBadge(state.currentVersion);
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
    final releaseAccent = release?.prerelease == true
        ? tokens.warning
        : theme.colorScheme.primary;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoSurface(
          tone: ThudoSurfaceTone.subtle,
          radius: 14,
          leadingAccentColor: releaseAccent,
          padding: const EdgeInsets.all(ThudoSpacing.sm),
          child: Column(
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
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (currentBadge != null && release != null)
                    _VersionTransitionPill(
                      currentVersion: currentBadge,
                      targetVersion: versionLabel,
                      accentColor: releaseAccent,
                    ),
                  if (release?.prerelease == true)
                    const ThudoStatusPill(
                      label: '测试版',
                      tone: ThudoStatusTone.warning,
                      compact: true,
                    )
                  else if (release != null)
                    const ThudoStatusPill(
                      label: '正式版',
                      tone: ThudoStatusTone.success,
                      compact: true,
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
              if (asset != null) ...[
                const SizedBox(height: ThudoSpacing.sm),
                ThudoSurface(
                  tone: ThudoSurfaceTone.raised,
                  radius: 10,
                  leadingAccentColor: tokens.info,
                  padding: const EdgeInsets.symmetric(
                    horizontal: ThudoSpacing.sm,
                    vertical: ThudoSpacing.xs,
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
                      ThudoStatusPill(
                        label: _formatPlatformAssetBadge(asset.name),
                        tone: ThudoStatusTone.info,
                        compact: true,
                      ),
                      const SizedBox(width: ThudoSpacing.xs),
                      Text(
                        _formatMegabytes(asset.size),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (fallbackReason != null) ...[
          const SizedBox(height: ThudoSpacing.xs),
          ThudoAlertBanner(
            icon: const Icon(Icons.info_outline_rounded, size: 16),
            title: Text(fallbackReason),
          ),
        ] else if (asset == null &&
            installMode == UpdateInstallMode.openReleasePage) ...[
          const SizedBox(height: ThudoSpacing.xs),
          const ThudoAlertBanner(
            icon: Icon(Icons.info_outline_rounded, size: 16),
            title: Text('当前设备暂无可自动安装的更新包，将跳转至 GitHub Release 页面下载'),
          ),
        ],
        const SizedBox(height: ThudoSpacing.md),
        Row(
          children: [
            Icon(
              Icons.article_outlined,
              size: 14,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              '更新内容',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Builder(
          builder: (innerCtx) {
            final viewportHeight = MediaQuery.sizeOf(innerCtx).height;
            final notesMaxHeight = (viewportHeight * 0.30).clamp(150.0, 260.0);
            return Container(
              constraints: BoxConstraints(
                minHeight: 88,
                maxHeight: notesMaxHeight,
              ),
              decoration: BoxDecoration(
                color: tokens.surfaceSunken,
                borderRadius: ThudoRadius.medium,
                border: Border.all(
                  color: colors.border.withValues(alpha: 0.40),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Scrollbar(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: _ReleaseNotesMarkdownView(
                    markdown: releaseNotes.isEmpty ? '暂无更新说明。' : releaseNotes,
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildDownloadingStatus({
    required UpdateState state,
    required ThemeData theme,
    required ThudoThemeExtension tokens,
  }) {
    final progress = state.downloadProgress;
    final percentText = progress == null
        ? '下载中...'
        : '${(progress * 100).round()}%';
    final sizeText = state.totalBytes > 0
        ? '${_formatMegabytes(state.downloadedBytes)} / ${_formatMegabytes(state.totalBytes)}'
        : _formatMegabytes(state.downloadedBytes);
    final assetName = state.result?.matchedAsset?.name;

    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      radius: 14,
      leadingAccentColor: theme.colorScheme.primary,
      padding: const EdgeInsets.all(ThudoSpacing.sm),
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
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: ThudoSpacing.sm),
          ClipRRect(
            borderRadius: ThudoRadius.pillRadius,
            child: progress == null
                ? LinearProgressIndicator(
                    value: ThudoMotion.shouldAnimateLoop(context) ? null : 0.65,
                    minHeight: 8,
                    backgroundColor: tokens.surfaceSunken,
                  )
                : TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: progress.clamp(0.0, 1.0)),
                    duration: ThudoMotion.durationOf(
                      context,
                      const Duration(milliseconds: 180),
                    ),
                    curve: ThudoMotion.standard,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 8,
                      backgroundColor: tokens.surfaceSunken,
                    ),
                  ),
          ),
          const SizedBox(height: ThudoSpacing.xs),
          Text(
            sizeText,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionsRow({
    required BuildContext context,
    required UpdateState state,
    required UpdateController controller,
  }) {
    final buttons = _buildActions(
      context: context,
      state: state,
      controller: controller,
    );
    if (buttons.isEmpty) {
      return const SizedBox.shrink();
    }
    return ThudoEqualRow(
      spacing: 8,
      runSpacing: 8,
      minItemWidth: 110,
      children: buttons,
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
      mainAxisSize: MainAxisSize.max,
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
          mainAxisSize: MainAxisSize.max,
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
          mainAxisSize: MainAxisSize.max,
          prefix: const Icon(Icons.cancel_outlined, size: 16),
          onPress: () => controller.cancelDownload(),
          child: const Text('取消下载'),
        ),
      ],
      UpdatePhase.installing =>
        state.result?.installMode == UpdateInstallMode.androidApkInstaller
            ? [
                closeButton,
                ThudoButton(
                  key: const ValueKey<String>('update-reinstall-apk-button'),
                  variant: FButtonVariant.primary,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.max,
                  prefix: const Icon(Icons.android_rounded, size: 16),
                  onPress: () => unawaited(controller.downloadAndInstall()),
                  child: const Text('重新拉起安装'),
                ),
              ]
            : const [],
      UpdatePhase.error => [
        closeButton,
        ThudoButton(
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          mainAxisSize: MainAxisSize.max,
          prefix: const Icon(Icons.open_in_new_rounded, size: 16),
          onPress: () => unawaited(controller.openReleasePage()),
          child: const Text('前往 GitHub 下载'),
        ),
        ThudoButton(
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          mainAxisSize: MainAxisSize.max,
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
    final hasRelease = state.result?.release != null;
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
      if (hasRelease)
        ThudoButton(
          key: const ValueKey<String>('update-ignore-release-button'),
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          mainAxisSize: MainAxisSize.max,
          onPress: () => unawaited(_ignoreAndClose(context, controller)),
          child: const Text('忽略此版本'),
        ),
      closeButton,
      if (mode != UpdateInstallMode.openReleasePage)
        ThudoButton(
          key: const ValueKey<String>('update-view-release-button'),
          variant: FButtonVariant.outline,
          size: FButtonSizeVariant.sm,
          mainAxisSize: MainAxisSize.max,
          prefix: const Icon(Icons.open_in_new_rounded, size: 16),
          onPress: () => unawaited(controller.openReleasePage()),
          child: const Text('查看 Release 页面'),
        ),
      ThudoButton(
        key: const ValueKey<String>('update-primary-action-button'),
        variant: FButtonVariant.primary,
        size: FButtonSizeVariant.sm,
        mainAxisSize: MainAxisSize.max,
        prefix: Icon(primaryIcon, size: 16),
        onPress: primaryAction,
        child: Text(primaryLabel),
      ),
    ];
  }

  Future<void> _ignoreAndClose(
    BuildContext context,
    UpdateController controller,
  ) async {
    await controller.ignoreCurrentRelease();
    if (context.mounted) {
      await Navigator.of(context).maybePop();
    }
  }
}

class _VersionTransitionPill extends StatelessWidget {
  const _VersionTransitionPill({
    required this.currentVersion,
    required this.targetVersion,
    required this.accentColor,
  });

  final String currentVersion;
  final String targetVersion;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tabular = const [FontFeature.tabularFigures()];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.1),
        borderRadius: ThudoRadius.pillRadius,
        border: Border.all(color: accentColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            currentVersion,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
              fontFeatures: tabular,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 12,
              color: accentColor,
            ),
          ),
          Text(
            targetVersion,
            style: theme.textTheme.labelSmall?.copyWith(
              color: accentColor,
              fontWeight: FontWeight.w700,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReleaseNotesMarkdownView extends StatelessWidget {
  const _ReleaseNotesMarkdownView({required this.markdown});

  final String markdown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final baseStyle =
        theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurface,
          height: 1.58,
        ) ??
        TextStyle(fontSize: 13, color: scheme.onSurface, height: 1.58);

    final cleaned = markdown
        .replaceAll(RegExp(r'<!--[\s\S]*?-->'), '')
        .replaceAll('\r\n', '\n')
        .trim();
    if (cleaned.isEmpty) {
      return Text('暂无更新说明。', style: baseStyle);
    }

    final lines = cleaned.split('\n');
    final blocks = <Widget>[];
    var inCodeFence = false;
    final codeLines = <String>[];

    void flushCodeBlock() {
      if (codeLines.isEmpty) return;
      blocks.add(
        Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.65),
            borderRadius: ThudoRadius.small,
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Text(
            codeLines.join('\n'),
            style: baseStyle.copyWith(
              fontFamily: 'monospace',
              fontSize: 11.5,
              height: 1.45,
            ),
          ),
        ),
      );
      codeLines.clear();
    }

    for (final rawLine in lines) {
      final trimmed = rawLine.trim();
      if (trimmed.startsWith('```')) {
        if (inCodeFence) {
          flushCodeBlock();
          inCodeFence = false;
        } else {
          inCodeFence = true;
        }
        continue;
      }
      if (inCodeFence) {
        codeLines.add(rawLine);
        continue;
      }
      if (trimmed.isEmpty) {
        if (blocks.isNotEmpty) {
          blocks.add(const SizedBox(height: 6));
        }
        continue;
      }
      if (RegExp(r'^(-{3,}|\*{3,}|_{3,})$').hasMatch(trimmed)) {
        blocks.add(
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: ThudoDivider(),
          ),
        );
        continue;
      }

      final headingMatch = RegExp(r'^(#{1,4})\s+(.+)$').firstMatch(trimmed);
      if (headingMatch != null) {
        final level = headingMatch.group(1)!.length;
        final headingText = headingMatch.group(2)!.trim();
        final headingStyle = baseStyle.copyWith(
          fontSize: level <= 2 ? 14.0 : 13.0,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
          height: 1.35,
        );
        blocks.add(
          Padding(
            padding: EdgeInsets.only(top: blocks.isEmpty ? 0 : 12, bottom: 5),
            child: Text.rich(
              _parseInlineMarkdown(headingText, headingStyle, scheme),
            ),
          ),
        );
        continue;
      }

      final bulletMatch = RegExp(r'^(\s*)[-*+]\s+(.+)$').firstMatch(rawLine);
      if (bulletMatch != null) {
        final indentLevel = (bulletMatch.group(1)!.length ~/ 2).clamp(0, 2);
        final itemText = bulletMatch.group(2)!.trim();
        blocks.add(
          Padding(
            padding: EdgeInsets.only(left: indentLevel * 14.0, bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '• ',
                  style: baseStyle.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    _parseInlineMarkdown(itemText, baseStyle, scheme),
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      final orderedMatch = RegExp(
        r'^(\s*)(\d+)\.\s+(.+)$',
      ).firstMatch(rawLine);
      if (orderedMatch != null) {
        final indentLevel = (orderedMatch.group(1)!.length ~/ 2).clamp(0, 2);
        final number = orderedMatch.group(2)!;
        final itemText = orderedMatch.group(3)!.trim();
        blocks.add(
          Padding(
            padding: EdgeInsets.only(left: indentLevel * 14.0, bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$number. ',
                  style: baseStyle.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    _parseInlineMarkdown(itemText, baseStyle, scheme),
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      if (trimmed.startsWith('>')) {
        final quoteText = trimmed.replaceFirst(RegExp(r'^>\s*'), '');
        blocks.add(
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 5),
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.05),
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(6),
                bottomRight: Radius.circular(6),
              ),
              border: Border(
                left: BorderSide(
                  color: scheme.primary.withValues(alpha: 0.55),
                  width: 2.5,
                ),
              ),
            ),
            child: Text.rich(
              _parseInlineMarkdown(
                quoteText,
                baseStyle.copyWith(color: scheme.onSurfaceVariant),
                scheme,
              ),
            ),
          ),
        );
        continue;
      }

      blocks.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Text.rich(_parseInlineMarkdown(trimmed, baseStyle, scheme)),
        ),
      );
    }

    if (inCodeFence) {
      flushCodeBlock();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: blocks,
    );
  }
}

TextSpan _parseInlineMarkdown(
  String text,
  TextStyle baseStyle,
  ColorScheme scheme,
) {
  final pattern = RegExp(
    r'(\*\*[^*]+\*\*|__[^_]+__|`[^`]+`|\[[^\]]+\]\([^)]+\)|~~[^~]+~~|\*[^*]+\*)',
  );
  final spans = <InlineSpan>[];
  var cursor = 0;

  for (final match in pattern.allMatches(text)) {
    if (match.start > cursor) {
      spans.add(
        TextSpan(text: text.substring(cursor, match.start), style: baseStyle),
      );
    }
    final token = match.group(0)!;
    if ((token.startsWith('**') && token.endsWith('**')) ||
        (token.startsWith('__') && token.endsWith('__'))) {
      spans.add(
        TextSpan(
          text: token.substring(2, token.length - 2),
          style: baseStyle.copyWith(fontWeight: FontWeight.w700),
        ),
      );
    } else if (token.startsWith('`') && token.endsWith('`')) {
      spans.add(
        TextSpan(
          text: token.substring(1, token.length - 1),
          style: baseStyle.copyWith(
            fontFamily: 'monospace',
            backgroundColor: scheme.surfaceContainerHighest.withValues(
              alpha: 0.7,
            ),
          ),
        ),
      );
    } else if (token.startsWith('[')) {
      final splitIdx = token.indexOf('](');
      final label = splitIdx > 1 ? token.substring(1, splitIdx) : token;
      spans.add(
        TextSpan(
          text: label,
          style: baseStyle.copyWith(
            color: scheme.primary,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    } else if (token.startsWith('~~') && token.endsWith('~~')) {
      spans.add(
        TextSpan(
          text: token.substring(2, token.length - 2),
          style: baseStyle.copyWith(decoration: TextDecoration.lineThrough),
        ),
      );
    } else if (token.startsWith('*') && token.endsWith('*')) {
      spans.add(
        TextSpan(
          text: token.substring(1, token.length - 1),
          style: baseStyle.copyWith(fontStyle: FontStyle.italic),
        ),
      );
    } else {
      spans.add(TextSpan(text: token, style: baseStyle));
    }
    cursor = match.end;
  }

  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
  }

  return TextSpan(style: baseStyle, children: spans);
}

String _formatPlatformAssetBadge(String assetName) {
  final lower = assetName.trim().toLowerCase();
  if (lower.endsWith('.apk')) return 'Android APK';
  if (lower.endsWith('.dmg') || lower.endsWith('.pkg')) return 'macOS';
  if (lower.endsWith('.msi') || lower.endsWith('.exe')) return 'Windows';
  if (lower.endsWith('.appimage') ||
      lower.endsWith('.deb') ||
      lower.endsWith('.rpm')) {
    return 'Linux';
  }
  if (lower.endsWith('.tar.gz') || lower.endsWith('.tgz')) return 'TAR.GZ';
  if (lower.endsWith('.zip')) return 'ZIP';
  return '安装包';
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
