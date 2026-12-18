import 'dart:async';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';

import 'package:thukit/campus_card.dart';

import '../../data/thukit_failure.dart';
import '../../state/campus_auth_controller.dart' show runtimeErrorMessage;

/// Minimal password-challenge surface for campus-card verification.
///
/// Backed by [ThuKitClient.campusCard] in production and directly implementable
/// by offline widget tests.
abstract interface class CampusCardVerificationGateway {
  Future<bool> campusCardPasswordPending();
  Future<void> submitCampusCardPassword(String password);
  Future<void> cancelCampusCardPassword();
}

class _ThuKitCampusCardVerificationAdapter
    implements CampusCardVerificationGateway {
  const _ThuKitCampusCardVerificationAdapter(this._client);

  final CampusCardClient _client;

  @override
  Future<bool> campusCardPasswordPending() async =>
      await ThuKitFailure.guard(_client.pendingInteraction) ==
      CampusCardInteraction.passwordRequired;

  @override
  Future<void> submitCampusCardPassword(String password) =>
      ThuKitFailure.guard(() => _client.submitPassword(password));

  @override
  Future<void> cancelCampusCardPassword() async {
    await ThuKitFailure.guard(_client.cancelPasswordChallenge);
  }
}

CampusCardVerificationGateway? _resolveVerificationGateway(Object gateway) {
  if (gateway is CampusCardVerificationGateway) return gateway;
  if (gateway is ThuKitClient) {
    return _ThuKitCampusCardVerificationAdapter(gateway.campusCard);
  }
  if (gateway is CampusCardClient) {
    return _ThuKitCampusCardVerificationAdapter(gateway);
  }
  return null;
}

Future<void>? _activeCardPasswordVerification;

/// Used only by visible campus-card readers. Background reads never open an
/// authentication prompt. Rust decides whether an actual challenge exists.
Future<T> readCampusCardWithVerification<T>(
  BuildContext context,
  Object gateway,
  Future<T> Function() read,
) async {
  try {
    return await read();
  } on Object {
    final adapter = _resolveVerificationGateway(gateway);
    if (adapter == null || !context.mounted) {
      rethrow;
    }
    final pending = _activeCardPasswordVerification;
    if (pending != null) {
      await pending;
    } else {
      if (!await adapter.campusCardPasswordPending() || !context.mounted) {
        rethrow;
      }
      // Recheck after the async status call; concurrent visible readers across
      // any gateway wrapper must share one prompt and one submission.
      final existing = _activeCardPasswordVerification;
      if (existing != null) {
        await existing;
      } else {
        final verification = _verify(context, adapter);
        _activeCardPasswordVerification = verification;
        try {
          await verification;
        } finally {
          if (identical(_activeCardPasswordVerification, verification)) {
            _activeCardPasswordVerification = null;
          }
        }
      }
    }
    if (!context.mounted) throw StateError('校园卡页面已关闭');
    // One read after the user's explicit verification; failures are returned
    // to the page without reopening the password prompt or resubmitting.
    return read();
  }
}

Future<void> _verify(
  BuildContext context,
  CampusCardVerificationGateway gateway,
) async {
  final verified = await showThudoDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CardPasswordDialog(
      onVerify: gateway.submitCampusCardPassword,
    ),
  );
  if (verified != true) {
    await gateway.cancelCampusCardPassword();
    throw StateError('已取消校园卡验证');
  }
}

class _CardPasswordDialog extends StatefulWidget {
  const _CardPasswordDialog({required this.onVerify});

  final Future<void> Function(String password) onVerify;

  @override
  State<_CardPasswordDialog> createState() => _CardPasswordDialogState();
}

class _CardPasswordDialogState extends State<_CardPasswordDialog> {
  final _password = TextEditingController();
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _password.clear();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final password = _password.text;
    if (password.isEmpty) {
      setState(() => _error = '请输入统一认证密码');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.onVerify(password);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = _friendlyCardVerificationError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_submitting,
    child: ThudoDialog(
      title: const Text('验证校园卡访问'),
      constraints: const BoxConstraints(minWidth: 300, maxWidth: 400),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('校园卡需要再次验证当前校园账号。请输入统一认证密码，本次输入不会保存。'),
          const SizedBox(height: 18),
          ThudoTextField(
            controller: _password,
            autofocus: true,
            enabled: !_submitting,
            obscureText: _obscurePassword,
            label: const Text('统一认证密码'),
            hint: '请输入统一认证密码',
            onChanged: (_) {
              if (_error != null) {
                setState(() => _error = null);
              }
            },
            onSubmitted: (_) => unawaited(_submit()),
            suffixIcon: ThudoIconButton(
              key: const ValueKey('campus-card-password-visibility-toggle'),
              tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
              onPressed: _submitting
                  ? null
                  : () => setState(() => _obscurePassword = !_obscurePassword),
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 18,
              ),
            ),
          ),
          if (_error case final message?) ...[
            const SizedBox(height: 12),
            ThudoAlertBanner(
              key: const ValueKey('campus-card-verification-error'),
              title: Text(message),
              destructive: true,
            ),
          ],
        ],
      ),
      actions: [
        FButton(
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FButton(
          variant: FButtonVariant.primary,
          size: FButtonSizeVariant.sm,
          onPress: _submitting ? null : () => unawaited(_submit()),
          child: _submitting
              ? const ThudoActivityIndicator(size: 16, label: '正在验证')
              : const Text('验证'),
        ),
      ],
    ),
  );
}

String _friendlyCardVerificationError(Object error) {
  final message = runtimeErrorMessage(error).trim();
  if (message.isEmpty) {
    return '校园卡身份验证失败，请检查密码后重试';
  }
  final lower = message.toLowerCase();
  if (lower.contains('timeout') || lower.contains('timed out')) {
    return '验证请求超时，请检查网络后重试';
  }
  if (!RegExp(r'[\u4e00-\u9fff]').hasMatch(message)) {
    return '校园卡身份验证失败，请检查密码后重试';
  }
  return message;
}
