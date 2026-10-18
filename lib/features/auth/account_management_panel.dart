import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/campus_runtime.dart';
import '../../state/campus_account_sessions.dart';
import '../../state/campus_auth_controller.dart';
import '../overview/widgets/overview_components.dart';

class AccountManagementPanel extends ConsumerStatefulWidget {
  const AccountManagementPanel({
    super.key,
    required this.onIdentityLogin,
    required this.onSelfServiceLogin,
    this.onSessionsChanged,
    this.showHeader = true,
  });
  final VoidCallback onIdentityLogin;
  final VoidCallback? onSessionsChanged;
  final bool showHeader;
  final Future<void> Function() onSelfServiceLogin;

  @override
  ConsumerState<AccountManagementPanel> createState() =>
      _AccountManagementPanelState();
}

class _AccountManagementPanelState
    extends ConsumerState<AccountManagementPanel> {
  bool _busy = false;
  String? _error;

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
    if (!mounted) return;
    final error = ref.read(campusAuthProvider).value?.error;
    if (error != null) setState(() => _error = error);
  }

  Future<void> _logoutSelfService() async {
    final runtime = await ref.read(campusRuntimeProvider.future);
    if (runtime is! CampusAccountManagementRuntimeGateway) {
      throw UnsupportedError('当前组件不支持分别退出');
    }
    await (runtime as CampusAccountManagementRuntimeGateway).logoutUsereg();
  }

  @override
  Widget build(BuildContext context) {
    final sessions = ref.watch(campusAccountSessionsProvider);
    final busy = _busy || ref.watch(campusAuthProvider).value?.isBusy == true;
    final scheme = Theme.of(context).colorScheme;
    return ShuimuliSurface(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showHeader)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '账号管理',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: '更新登录状态',
                  onPressed: busy || sessions.isLoading
                      ? null
                      : () => ref.invalidate(campusAccountSessionsProvider),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
          if (sessions.isLoading) const LinearProgressIndicator(minHeight: 2),
          if (sessions.hasError) ...[
            Text('登录状态暂时无法读取，请重试。', style: TextStyle(color: scheme.error)),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: busy
                    ? null
                    : () => ref.invalidate(campusAccountSessionsProvider),
                child: const Text('重试读取状态'),
              ),
            ),
          ],
          if (sessions.value case final value?) ...[
            _AccountRow(
              id: 'identity',
              title: '校园账号 · 一站式',
              username: value.identity.username,
              phase: value.identity.state,
              description: '用于统一认证及关联校园服务',
              busy: busy,
              onLogin: widget.onIdentityLogin,
              onLogout: () => _action(_logoutIdentity),
            ),
            const Divider(height: 28),
            _AccountRow(
              id: 'self-service',
              title: '网络自助账号',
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
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: scheme.error)),
          ],
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.id,
    required this.title,
    required this.username,
    required this.phase,
    required this.description,
    required this.busy,
    required this.onLogin,
    required this.onLogout,
    this.loginLabel,
  });
  final String id, title, phase, description;
  final String? username, loginLabel;
  final bool busy;
  final VoidCallback onLogin, onLogout;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = switch (phase) {
      'authenticated' => '已登录',
      'expired' => '登录已失效',
      'authenticating' => '正在登录',
      'requires_second_factor' || 'needs_interaction' => '等待验证',
      'restored_unverified' => '等待确认',
      'signed_out' => '未登录',
      _ => '状态待确认',
    };
    final selected = username != null || phase != 'signed_out';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            Text(
              label,
              key: ValueKey('$id-status'),
              style: TextStyle(
                color: phase == 'authenticated'
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        if (username?.isNotEmpty == true) ...[
          const SizedBox(height: 6),
          SelectableText(username!, key: ValueKey('$id-username')),
        ],
        const SizedBox(height: 6),
        Text(
          description,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: ValueKey('$id-login'),
              onPressed: busy ? null : onLogin,
              icon: const Icon(Icons.login, size: 18),
              label: Text(loginLabel ?? (selected ? '重新登录' : '登录')),
            ),
            if (selected)
              TextButton(
                key: ValueKey('$id-logout'),
                onPressed: busy ? null : onLogout,
                child: const Text('退出此账号'),
              ),
          ],
        ),
      ],
    );
  }
}
