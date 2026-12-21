import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart' hide ThudoSurface, ThudoSurfaceTone;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:thukit/info_portal.dart';

import '../../data/app_data_reset.dart';
import '../../data/thukit_failure.dart';
import '../../state/thukit_client_provider.dart';
import '../../state/app_settings_controller.dart';
import '../../state/campus_account_sessions.dart';
import '../../state/campus_auth_controller.dart';
import '../../state/thukit_info_portal_controller.dart';
import '../diagnostics/log_viewer_page.dart';
import '../diagnostics/cache_ttl_settings_page.dart';
import '../overview/widgets/overview_components.dart'
    show ThudoSurface, ThudoSurfaceTone;
import '../services/cloud_sync_dialog.dart';
import '../update/app_update_dialog.dart';
import '../widgets/widget_center_dialog.dart';
import 'reset_local_data_dialog.dart';

class AccountManagementPanel extends ConsumerStatefulWidget {
  const AccountManagementPanel({
    super.key,
    required this.onIdentityLogin,
    required this.onSelfServiceLogin,
    this.onSessionsChanged,
    this.onResetLocalData,
    this.showHeader = true,
  });
  final VoidCallback onIdentityLogin;
  final VoidCallback? onSessionsChanged;
  final Future<AppDataResetReport> Function()? onResetLocalData;
  final bool showHeader;
  final Future<void> Function() onSelfServiceLogin;

  @override
  ConsumerState<AccountManagementPanel> createState() =>
      _AccountManagementPanelState();
}

class _AccountManagementPanelState
    extends ConsumerState<AccountManagementPanel> {
  bool _busy = false;
  bool _clearingCache = false;
  bool _resettingAllData = false;
  String? _error;
  String? _statusNotice;
  String? _inferredForUsername;
  AcademicStage? _inferredStage;

  void _showFeedback(String message) {
    if (!mounted) return;
    setState(() => _statusNotice = message);
    showThudoToast(context, message);
  }

  void _maybeInferAcademicStage(String? username) {
    final normalized = username?.trim();
    if (normalized == null || normalized.isEmpty) {
      if (_inferredForUsername != null || _inferredStage != null) {
        _inferredForUsername = null;
        _inferredStage = null;
      }
      return;
    }
    if (_inferredForUsername == normalized) return;
    _inferredForUsername = normalized;
    unawaited(_inferAcademicStage(normalized));
  }

  Future<void> _inferAcademicStage(String username) async {
    try {
      final inferred = await ref
          .read(campusAuthProvider.notifier)
          .inferAcademicStage(username);
      if (!mounted || _inferredForUsername != username) return;
      setState(() {
        _inferredStage = inferred == null
            ? null
            : AcademicStage.fromGraduateFlag(inferred);
      });
    } on Object {
      // Advisory only: keep stage unselected if inference is unavailable.
    }
  }

  Future<void> _action(Future<void> Function() action) async {
    if (_busy || ref.read(campusAuthProvider).value?.isBusy == true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on Object catch (error) {
      if (mounted) setState(() => _error = runtimeErrorMessage(error));
    } finally {
      if (mounted) {
        ref.invalidate(campusAccountSessionsProvider);
        widget.onSessionsChanged?.call();
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _logoutIdentity() async {
    await ref.read(campusAuthProvider.notifier).logout();
    ref.invalidate(infoUserProfileProvider);
    if (!mounted) return;
    final error = ref.read(campusAuthProvider).value?.error;
    if (error != null) setState(() => _error = error);
  }

  Future<void> _logoutSelfService() async {
    final client = await ref.read(thuKitClientProvider.future);
    await ThuKitFailure.guard(client.auth.selfService.logout);
  }

  Future<void> _selectAcademicStage(AcademicStage stage) async {
    await syncAcademicStageToRuntime(ref, stage);
    await ref.read(appSettingsProvider.notifier).setAcademicStage(stage);
    if (!mounted) return;
    ref.invalidate(campusAccountSessionsProvider);
    widget.onSessionsChanged?.call();
    _showFeedback('已切换培养阶段为：${stage.label}');
  }

  Future<void> _clearCache() async {
    if (_clearingCache) return;
    setState(() {
      _clearingCache = true;
      _error = null;
    });
    try {
      await clearLocalCampusCaches(ref);
      _showFeedback('已清除本地缓存');
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _clearingCache = false);
      }
    }
  }

  Future<void> _resetAllData() async {
    if (_resettingAllData || _clearingCache || _busy) return;
    final confirmed = await confirmResetLocalAppDataDialog(context);
    if (!confirmed || !mounted) return;
    setState(() {
      _resettingAllData = true;
      _error = null;
    });
    try {
      final report = await (widget.onResetLocalData != null
          ? widget.onResetLocalData!()
          : resetAllLocalAppData(ref));
      if (!mounted) return;
      if (report.isComplete) {
        _showFeedback(report.summaryMessage);
      } else {
        setState(() => _error = report.summaryMessage);
        showThudoToast(context, report.summaryMessage);
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = runtimeErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _resettingAllData = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessions = ref.watch(campusAccountSessionsProvider);
    final authState = ref.watch(campusAuthProvider).value;
    final settings = ref.watch(appSettingsProvider);
    final busy = _busy || authState?.isBusy == true;
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final activeUsername =
        sessions.value?.identity.username ?? authState?.username;
    final isIdentitySignedIn =
        sessions.value?.identity.state == 'authenticated';
    final identityProfile = isIdentitySignedIn
        ? ref.watch(infoUserProfileProvider).value
        : null;
    if (settings.academicStage == null) {
      final inferTarget =
          (activeUsername != null && RegExp(r'^\d{8,}$').hasMatch(activeUsername.trim()))
              ? activeUsername
              : (identityProfile?.userId.trim().isNotEmpty == true
                  ? identityProfile!.userId
                  : activeUsername);
      _maybeInferAcademicStage(inferTarget);
    }
    final profileInferredStage = switch (identityProfile?.academicStage
        ?.trim()
        .toLowerCase()) {
      'graduate' => AcademicStage.graduate,
      'undergraduate' => AcademicStage.undergraduate,
      _ => null,
    };
    final inferredStage = _inferredStage ?? profileInferredStage;
    final effectiveStage = settings.academicStage ?? inferredStage;
    final stageSubtitle = switch ((settings.academicStage, inferredStage)) {
      (final chosen?, _) => '当前培养阶段：${chosen.label}（已保存并立即生效）',
      (null, final inferred?) => '当前培养阶段：${inferred.label}（根据学号自动推断）',
      (null, null) => '用于匹配本科生 / 研究生教务与课表服务',
    };
    final (stageBadgeLabel, stageBadgeTone) = switch ((
      settings.academicStage,
      inferredStage,
    )) {
      (final chosen?, _) => ('${chosen.label} · 已保存', ThudoStatusTone.primary),
      (null, final inferred?) => (
        '${inferred.label} · 自动推断',
        ThudoStatusTone.info,
      ),
      (null, null) => ('未设置', ThudoStatusTone.neutral),
    };

    const compactSegmentStyle = ButtonStyle(
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );

    final panel = ThudoSurface(
      leadingAccentColor: isIdentitySignedIn ? tokens.success : scheme.primary,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showHeader)
            Row(
              children: [
                if (isIdentitySignedIn) ...[
                  ThudoPulseDot(color: tokens.success, size: 7),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    '账号管理',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (sessions.value != null) ...[
                  ThudoStatusPill(
                    label: isIdentitySignedIn ? '会话在线' : '待登录',
                    tone: isIdentitySignedIn
                        ? ThudoStatusTone.success
                        : ThudoStatusTone.neutral,
                    compact: true,
                  ),
                  const SizedBox(width: 6),
                ],
                ThudoCardHeaderIconButton(
                  tooltip: '更新登录状态',
                  loading: sessions.isLoading,
                  loadingLabel: '正在更新登录状态',
                  onPressed: busy || sessions.isLoading
                      ? null
                      : () => ref.invalidate(campusAccountSessionsProvider),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
              ],
            ),
          ThudoAnimatedReveal(
            visible: sessions.hasError,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('登录状态暂时无法读取，请重试。', style: TextStyle(color: scheme.error)),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ThudoButton(
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      mainAxisSize: MainAxisSize.min,
                      onPress: busy
                          ? null
                          : () => ref.invalidate(campusAccountSessionsProvider),
                      child: const Text('重试读取状态'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (sessions.value case final value?) ...[
            if (widget.showHeader) const SizedBox(height: 8),
            _AccountRow(
              id: 'identity',
              title: '校园账号 · 一站式',
              badgeLabel: '统一认证',
              username: value.identity.username,
              phase: value.identity.state,
              description: '用于统一认证及关联校园服务',
              profile: identityProfile,
              busy: busy,
              onLogin: widget.onIdentityLogin,
              onLogout: () => _action(_logoutIdentity),
            ),
            const SizedBox(height: 8),
            _AccountRow(
              id: 'self-service',
              title: '网络自助账号',
              badgeLabel: '校园网自助',
              username: value.selfService.username,
              phase: value.selfService.state,
              description: value.selfService.requiresIdentity
                  ? '访问网络自助需要校园账号通道，请先登录校园账号。'
                  : '单独登录与退出，用于网络账户、余额和在线设备',
              busy: busy,
              onLogin: value.selfService.requiresIdentity
                  ? widget.onIdentityLogin
                  : () => _action(widget.onSelfServiceLogin),
              loginLabel: value.selfService.requiresIdentity ? '先登录校园账号' : null,
              onLogout: () => _action(_logoutSelfService),
            ),
          ],
          ThudoAnimatedReveal(
            visible: _error != null,
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _error != null
                  ? Text(_error!, style: TextStyle(color: scheme.error))
                  : const SizedBox.shrink(),
            ),
          ),
          const ThudoDivider(),
          Text('外观主题', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 3),
          Text(
            '切换浅色、深色或跟随系统外观',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: SegmentedButton<ThemeMode>(
              key: const ValueKey<String>('settings-theme-mode'),
              showSelectedIcon: false,
              style: compactSegmentStyle,
              segments: const [
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.system,
                  label: Text('跟随系统'),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.light,
                  label: Text('浅色'),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.dark,
                  label: Text('深色'),
                ),
              ],
              selected: {settings.themeMode},
              onSelectionChanged: (selected) {
                if (selected.isEmpty) return;
                unawaited(
                  ref
                      .read(appSettingsProvider.notifier)
                      .setThemeMode(selected.first),
                );
              },
            ),
            ),
          ),
          const ThudoDivider(),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('培养阶段', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
              ThudoStatusPill(
                icon: Icons.school_outlined,
                label: stageBadgeLabel,
                tone: stageBadgeTone,
                compact: true,
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            stageSubtitle,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: SegmentedButton<AcademicStage>(
              key: const ValueKey<String>('settings-academic-stage'),
              showSelectedIcon: false,
              emptySelectionAllowed: true,
              style: compactSegmentStyle,
              segments: const [
                ButtonSegment<AcademicStage>(
                  value: AcademicStage.undergraduate,
                  label: Text('本科生'),
                ),
                ButtonSegment<AcademicStage>(
                  value: AcademicStage.graduate,
                  label: Text('研究生'),
                ),
              ],
              selected: effectiveStage == null ? const {} : {effectiveStage},
              onSelectionChanged: busy
                  ? null
                  : (selected) {
                      if (selected.isEmpty) return;
                      unawaited(_selectAcademicStage(selected.first));
                    },
            ),
            ),
          ),
          const ThudoDivider(),
          Text('桌面小组件', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 3),
          Text(
            '预览课表、DDL、校园状态与概览小组件，查看数据新鲜度并一键同步或添加到桌面',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FButton(
              key: const ValueKey<String>('settings-widget-center-button'),
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              onPress: () => unawaited(showThudoWidgetCenterDialog(context)),
              child: const Text('管理桌面小组件'),
            ),
          ),
          const ThudoDivider(),
          Text('应用更新', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 3),
          Text(
            '检查 GitHub 最新版本，或在正式版与测试版通道间自由切换',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FButton(
              key: const ValueKey<String>('account-check-update'),
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              prefix: const Icon(Icons.system_update_alt_rounded, size: 16),
              onPress: () => unawaited(showAppUpdateDialog(context)),
              child: const Text('检查更新'),
            ),
          ),
          const ThudoDivider(),
          Text(
            '诊断与日志',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 3),
          Text(
            '查看应用与底层引擎的脱敏运行日志，支持按级别、来源筛选并导出 .log 文件用于问题排查',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              ThudoButton(
                key: const ValueKey<String>('settings-view-logs-button'),
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                prefix: const Icon(Icons.article_outlined, size: 16),
                onPress: () => unawaited(openLogViewerPage(context)),
                child: const Text('查看运行日志'),
              ),
              ThudoButton(
                key: const ValueKey<String>('settings-cache-ttl-button'),
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                prefix: const Icon(Icons.schedule_outlined, size: 16),
                onPress: () => unawaited(openCacheTtlSettingsPage(context)),
                child: const Text('缓存有效期设置'),
              ),
            ],
          ),
          const ThudoDivider(),
          Text(
            '数据与缓存管理',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 3),
          Text(
            '「清除本地缓存」不影响账号登录、个人设置和自定义待办；如因数据结构变更或本地文件异常无法使用，可通过「清除全部数据并重置」恢复初始状态',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              ThudoButton(
                key: const ValueKey<String>('settings-cloud-sync-button'),
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                onPress: () => unawaited(showCloudSyncDialog(context, ref)),
                prefix: const Icon(Icons.cloud_sync_outlined, size: 16),
                child: const Text('云盘同步', overflow: TextOverflow.ellipsis),
              ),
              ThudoButton(
                key: const ValueKey<String>('settings-clear-cache-button'),
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                loading: _clearingCache,
                loadingLabel: '正在清除缓存',
                onPress: _clearingCache || _resettingAllData
                    ? null
                    : _clearCache,
                prefix: const Icon(Icons.cleaning_services_outlined, size: 16),
                child: Text(
                  _clearingCache ? '正在清除…' : '清除本地缓存',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ThudoButton(
                key: const ValueKey<String>('settings-reset-all-data-button'),
                variant: FButtonVariant.destructive,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                loading: _resettingAllData,
                loadingLabel: '正在重置全部本地数据',
                onPress: _resettingAllData || _clearingCache || busy
                    ? null
                    : _resetAllData,
                prefix: const Icon(Icons.restore_rounded, size: 16),
                child: Text(
                  _resettingAllData ? '正在重置…' : '清除全部数据并重置',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          ThudoAnimatedReveal(
            visible: _statusNotice != null,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _statusNotice != null
                  ? Text(
                      _statusNotice!,
                      key: const ValueKey<String>('settings-status-notice'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w500,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          const ThudoDivider(),
          ThudoSurface(
            tone: ThudoSurfaceTone.subtle,
            radius: 12,
            leadingAccentColor: tokens.info,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '账号安全与信息维护',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const ThudoStatusPill(
                      icon: Icons.verified_user_outlined,
                      label: '免登录直达',
                      tone: ThudoStatusTone.info,
                      compact: true,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '免登录直达清华大学统一身份认证与个人档案维护页面',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final buttons = [
                      FButton(
                        key: const ValueKey<String>(
                          'account-shortcut-password-change',
                        ),
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        mainAxisSize: MainAxisSize.min,
                        onPress: () => openAuthenticatedWebView(
                          context,
                          title: '修改统一身份密码',
                          url: CampusWebViewRegistry.accountPasswordChangeUrl,
                          subtitle: '统一身份认证 · 免登录直达',
                        ),
                        prefix: const Icon(Icons.password_outlined, size: 15),
                        child: const Text(
                          '修改统一身份密码',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      FButton(
                        key: const ValueKey<String>(
                          'account-shortcut-personal-info',
                        ),
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        mainAxisSize: MainAxisSize.min,
                        onPress: () => openAuthenticatedWebView(
                          context,
                          title: '个人信息维护',
                          url: CampusWebViewRegistry.personalInfoMaintenanceUrl,
                          subtitle: '信息门户 · 免登录直达',
                        ),
                        prefix: const Icon(
                          Icons.manage_accounts_outlined,
                          size: 15,
                        ),
                        child: const Text(
                          '个人信息维护',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      FButton(
                        key: const ValueKey<String>(
                          'account-shortcut-campus-card-access',
                        ),
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        mainAxisSize: MainAxisSize.min,
                        onPress: () => openAuthenticatedWebView(
                          context,
                          title: '校园卡门禁授权',
                          url: CampusWebViewRegistry.campusCardAccessAuthUrl,
                          subtitle: '校园卡服务 · 免登录直达',
                        ),
                        prefix: const Icon(Icons.nfc_outlined, size: 15),
                        child: const Text(
                          '校园卡门禁授权',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ];
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: buttons,
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (hasForuiTheme(context)) return panel;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return FTheme(
      data: isDark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
      child: panel,
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.id,
    required this.title,
    required this.badgeLabel,
    required this.username,
    required this.phase,
    required this.description,
    required this.busy,
    required this.onLogin,
    required this.onLogout,
    this.loginLabel,
    this.profile,
  });
  final String id, title, badgeLabel, phase, description;
  final String? username, loginLabel;
  final InfoUserProfile? profile;
  final bool busy;
  final VoidCallback onLogin, onLogout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final label = switch (phase) {
      'authenticated' => '已登录',
      'expired' => '登录已失效',
      'authenticating' => '正在登录',
      'requires_second_factor' || 'needs_interaction' => '等待验证',
      'restored_unverified' => '等待确认',
      'signed_out' => '未登录',
      _ => '状态待确认',
    };
    final isAuthenticated = phase == 'authenticated';
    final statusAccent = switch (phase) {
      'authenticated' => tokens.success,
      'expired' => tokens.danger,
      'authenticating' => scheme.primary,
      'requires_second_factor' ||
      'needs_interaction' ||
      'restored_unverified' => tokens.warning,
      _ => scheme.onSurfaceVariant,
    };
    final isNeutralStatus =
        phase != 'authenticated' &&
        phase != 'expired' &&
        phase != 'authenticating' &&
        phase != 'requires_second_factor' &&
        phase != 'needs_interaction' &&
        phase != 'restored_unverified';
    final selected = username != null || phase != 'signed_out';

    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      radius: 12,
      leadingAccentColor: isNeutralStatus
          ? scheme.outlineVariant
          : statusAccent,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (isAuthenticated)
                ThudoPulseDot(color: tokens.success, size: 7),
              Text(title, style: theme.textTheme.titleMedium),
              ThudoStatusPill(
                label: badgeLabel,
                tone: ThudoStatusTone.neutral,
                variant: ThudoPillVariant.outlined,
                compact: true,
              ),
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: isNeutralStatus
                      ? scheme.surfaceContainerHigh
                      : statusAccent.withValues(alpha: isDark ? 0.20 : 0.12),
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: isNeutralStatus
                          ? scheme.outlineVariant.withValues(
                              alpha: isDark ? 0.50 : 0.65,
                            )
                          : statusAccent.withValues(
                              alpha: isDark ? 0.28 : 0.16,
                            ),
                      width: 0.75,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  child: Text(
                    label,
                    key: ValueKey('$id-status'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: statusAccent,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (profile case final p?) ...[
            const SizedBox(height: 8),
            _AccountIdentityProfileStrip(id: id, profile: p),
          ],
          if (username?.isNotEmpty == true) ...[
            const SizedBox(height: 4),
            SelectableText(
              username!,
              key: ValueKey('$id-username'),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            description,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              FButton(
                key: ValueKey('$id-login'),
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                onPress: busy ? null : onLogin,
                prefix: const Icon(Icons.login, size: 16),
                child: Text(loginLabel ?? (selected ? '重新登录' : '登录')),
              ),
              if (selected)
                FButton(
                  key: ValueKey('$id-logout'),
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.sm,
                  mainAxisSize: MainAxisSize.min,
                  onPress: busy ? null : onLogout,
                  child: const Text('退出此账号'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountIdentityProfileStrip extends StatelessWidget {
  const _AccountIdentityProfileStrip({
    required this.id,
    required this.profile,
  });

  final String id;
  final InfoUserProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final displayName = (profile.name?.trim().isNotEmpty ?? false)
        ? profile.name!.trim()
        : profile.userId.trim();
    final monogram = displayName.isNotEmpty
        ? String.fromCharCode(displayName.runes.first).toUpperCase()
        : '';
    final avatarBytes = profile.avatarBytes;
    final stage = profile.displayAcademicStage?.trim() ?? '';
    final unit = profile.unitName?.trim() ?? '';
    final email = profile.email?.trim() ?? '';
    final loginName = profile.username?.trim() ?? '';
    final phone = profile.displayPhone?.trim() ?? '';
    final meta = <String>[
      if (unit.isNotEmpty) unit,
      if (email.isNotEmpty)
        email
      else if (loginName.isNotEmpty && loginName != profile.userId.trim())
        '@$loginName',
      if (phone.isNotEmpty) phone,
    ];

    Widget buildFallback() {
      return monogram.isNotEmpty
          ? Text(
              monogram,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            )
          : Icon(Icons.person_outline, size: 16, color: scheme.primary);
    }

    return Row(
      key: ValueKey('$id-profile-strip'),
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: isDark ? 0.22 : 0.10),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: scheme.primary.withValues(alpha: isDark ? 0.36 : 0.20),
              width: 0.75,
            ),
          ),
          child: avatarBytes != null
              ? Image.memory(
                  avatarBytes,
                  key: ValueKey('$id-profile-avatar'),
                  width: 34,
                  height: 34,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => buildFallback(),
                )
              : buildFallback(),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (displayName.isNotEmpty)
                    Text(
                      displayName,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (stage.isNotEmpty)
                    ThudoStatusPill(
                      label: stage,
                      tone: ThudoStatusTone.primary,
                      compact: true,
                    ),
                ],
              ),
              if (meta.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  meta.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
