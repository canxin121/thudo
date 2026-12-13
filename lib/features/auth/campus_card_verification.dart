import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';

import '../../data/campus_runtime.dart';

final _pendingVerifications = Expando<Future<void>>();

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
    if (gateway is! CampusCardPasswordRuntimeGateway || !context.mounted) {
      rethrow;
    }
    final pending = _pendingVerifications[gateway];
    if (pending != null) {
      await pending;
    } else {
      if (!await gateway.campusCardPasswordPending() || !context.mounted) {
        rethrow;
      }
      // Recheck after the async status call; concurrent visible readers must
      // share one prompt and one submission to the same Rust challenge.
      final existing = _pendingVerifications[gateway];
      final verification = existing ?? _verify(context, gateway);
      _pendingVerifications[gateway] = verification;
      try {
        await verification;
      } finally {
        if (identical(_pendingVerifications[gateway], verification)) {
          _pendingVerifications[gateway] = null;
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
  CampusCardPasswordRuntimeGateway gateway,
) async {
  final password = await showThudoDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _CardPasswordDialog(),
  );
  if (password == null) {
    await gateway.cancelCampusCardPassword();
    throw StateError('已取消校园卡验证');
  }
  final status = await gateway.completeCampusCardPassword(password);
  if (status.state != 'authenticated') {
    throw StateError('请完成校园卡身份验证后重试');
  }
}

class _CardPasswordDialog extends StatefulWidget {
  const _CardPasswordDialog();

  @override
  State<_CardPasswordDialog> createState() => _CardPasswordDialogState();
}

class _CardPasswordDialogState extends State<_CardPasswordDialog> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.clear();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (_password.text.isEmpty) return;
    Navigator.of(context).pop(_password.text);
  }

  @override
  Widget build(BuildContext context) => ThudoDialog(
    title: const Text('验证校园卡访问'),
    constraints: const BoxConstraints(minWidth: 300, maxWidth: 400),
    body: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('校园卡需要再次验证当前校园账号。请输入统一认证密码，本次输入不会保存。'),
        const SizedBox(height: 18),
        ThudoTextField(
          controller: _password,
          autofocus: true,
          obscureText: true,
          label: const Text('统一认证密码'),
          onSubmitted: (_) => _submit(),
        ),
      ],
    ),
    actions: [
      FButton(
        variant: FButtonVariant.ghost,
        size: FButtonSizeVariant.sm,
        onPress: () => Navigator.of(context).pop(),
        child: const Text('取消'),
      ),
      FButton(
        variant: FButtonVariant.primary,
        size: FButtonSizeVariant.sm,
        onPress: _submit,
        child: const Text('验证'),
      ),
    ],
  );
}
