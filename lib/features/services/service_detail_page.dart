import 'package:flutter/material.dart';
import 'package:forui/forui.dart';

import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/state/service_action_state.dart';

import 'service_detail_mapping.dart';
import 'service_models.dart';
import 'widgets/service_state_views.dart';
import 'widgets/service_status_badge.dart';
import 'widgets/service_card.dart';

class ServiceDetailPage extends StatelessWidget {
  const ServiceDetailPage({
    super.key,
    required this.state,
    this.title = '服务详情',
    this.onBack,
    this.onRetry,
    this.onAction,
  });

  /// Creates a ready detail page from safe catalog metadata.
  ///
  /// The mapper only prepares local sections and callback actions. The
  /// callback owner decides whether an action should navigate or load data.
  factory ServiceDetailPage.fromService({
    Key? key,
    required ServiceItem service,
    ServiceDetailMapper mapper = const ServiceDetailMapper(),
    String title = '服务详情',
    VoidCallback? onBack,
    VoidCallback? onRetry,
    ValueChanged<ServiceAction>? onAction,
  }) {
    return ServiceDetailPage(
      key: key,
      state: ServiceDetailState.ready(mapper.map(service)),
      title: title,
      onBack: onBack,
      onRetry: onRetry,
      onAction: onAction,
    );
  }

  final ServiceDetailState state;
  final String title;
  final VoidCallback? onBack;
  final VoidCallback? onRetry;
  final ValueChanged<ServiceAction>? onAction;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: ShuimuliContent(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DetailHeader(title: title, onBack: onBack),
                const SizedBox(height: ShuimuliSpacing.xl),
                _DetailStateContent(
                  state: state,
                  onRetry: onRetry,
                  onAction: onAction,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DetailHeader extends StatelessWidget {
  const _DetailHeader({required this.title, required this.onBack});

  final String title;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (onBack != null) ...[
          FButton.icon(
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            semanticsLabel: '返回',
            onPress: onBack,
            child: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: ShuimuliSpacing.md),
        ],
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.headlineMedium),
        ),
      ],
    );
  }
}

class _DetailStateContent extends StatelessWidget {
  const _DetailStateContent({
    required this.state,
    required this.onRetry,
    required this.onAction,
  });

  final ServiceDetailState state;
  final VoidCallback? onRetry;
  final ValueChanged<ServiceAction>? onAction;

  @override
  Widget build(BuildContext context) {
    if (state is ServiceDetailLoadingState) {
      return const ServiceDetailLoadingView();
    }
    if (state case ServiceDetailErrorState(:final message)) {
      return _StateSurface(
        child: ServiceErrorState(
          message: message.trim().isEmpty ? '请稍后再试' : message,
          onRetry: onRetry,
        ),
      );
    }

    final ready = state as ServiceDetailReadyState;
    return _ServiceDetailContent(data: ready.data, onAction: onAction);
  }
}

class _ServiceDetailContent extends StatelessWidget {
  const _ServiceDetailContent({required this.data, required this.onAction});

  final ServiceDetailData data;
  final ValueChanged<ServiceAction>? onAction;

  @override
  Widget build(BuildContext context) {
    // A detail page can be reused in a read-only preview or fixture. Do not
    // render action buttons when no runtime callback is wired; a disabled
    // button would look like an available service operation without a real
    // execution path.
    final actions = onAction == null
        ? const <ServiceAction>[]
        : _effectiveActions(data);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ServiceHero(data: data, actions: actions, onAction: onAction),
        if (data.facts.isNotEmpty) ...[
          const SizedBox(height: ShuimuliSpacing.lg),
          _DetailEntriesCard(title: '信息', entries: data.facts),
        ],
        for (final section in data.sections)
          if (section.entries.isNotEmpty) ...[
            const SizedBox(height: ShuimuliSpacing.lg),
            _DetailEntriesCard(title: section.title, entries: section.entries),
          ],
      ],
    );
  }

  /// The Rust catalog's [ServiceItem.availability] is the authoritative
  /// lifecycle signal.  The normal mapper already turns it into an action,
  /// but this last boundary also handles old or partially localized catalog
  /// entries that only arrive with a status such as “未登录”.
  ///
  /// Every fallback uses an ID consumed by the existing application action
  /// router.  Pressing the button therefore invokes the real runtime flow;
  /// this page never marks a session successful by itself.
  List<ServiceAction> _effectiveActions(ServiceDetailData data) {
    final actions = List<ServiceAction>.of(data.actions);
    final fallback = _authenticationFallback(data.service);
    if (fallback != null &&
        actions.every((action) => action.id != fallback.id)) {
      actions.insert(0, fallback);
    }
    return List<ServiceAction>.unmodifiable(actions);
  }

  ServiceAction? _authenticationFallback(ServiceItem service) {
    final serviceId = service.id.trim().toLowerCase();
    final availability = _wireKey(service.availability);

    switch (availability) {
      case 'requires_authentication':
        return _supportsSharedIdentity(serviceId)
            ? const ServiceAction(
                id: ServiceActionId.authenticate,
                label: '登录',
                icon: Icons.login,
                style: ServiceActionStyle.primary,
              )
            : null;
      case 'requires_second_factor':
        return _supportsSharedIdentity(serviceId)
            ? const ServiceAction(
                id: ServiceActionId.secondFactor,
                label: '继续认证',
                icon: Icons.verified_user_outlined,
                style: ServiceActionStyle.primary,
              )
            : null;
      case 'requires_service_session':
        return _supportsSharedIdentity(serviceId)
            ? const ServiceAction(
                id: ServiceActionId.establishIdentitySession,
                label: '使用统一认证建立会话',
                icon: Icons.verified_user_outlined,
                style: ServiceActionStyle.primary,
              )
            : null;
      case 'requires_independent_login':
        return _independentLoginAction(serviceId);
    }

    // Older catalog payloads may have lost the wire availability while
    // retaining the explicit user-facing status. Limit this compatibility
    // path to the known service IDs so an arbitrary future entry cannot gain
    // a button whose backend route has not been audited.
    final statusLabel = service.statusLabel?.trim();
    if (availability == 'unknown' &&
        (statusLabel == '未登录' || statusLabel == '未认证')) {
      if (_supportsSharedIdentity(serviceId)) {
        return const ServiceAction(
          id: ServiceActionId.authenticate,
          label: '登录',
          icon: Icons.login,
          style: ServiceActionStyle.primary,
        );
      }
      return _independentLoginAction(serviceId);
    }
    return null;
  }

  ServiceAction? _independentLoginAction(String serviceId) {
    return switch (serviceId) {
      'usereg' => const ServiceAction(
        id: ServiceActionId.loginService,
        label: '登录网络自助',
        icon: Icons.login,
        style: ServiceActionStyle.primary,
      ),
      'tunet' => const ServiceAction(
        id: ServiceActionId.loginService,
        label: '登录 TUNet 门户',
        icon: Icons.login,
        style: ServiceActionStyle.primary,
      ),
      _ => null,
    };
  }

  bool _supportsSharedIdentity(String serviceId) {
    return switch (serviceId) {
      'identity' ||
      'learn' ||
      'registrar' ||
      'info' ||
      'classroom' ||
      'electricity' ||
      'library' ||
      'campus_card' => true,
      _ => false,
    };
  }

  String _wireKey(String value) {
    final text = value.trim();
    if (text.isEmpty) {
      return 'unknown';
    }
    final separator = text.lastIndexOf('.');
    return (separator == -1 ? text : text.substring(separator + 1))
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (match) => '${match.group(1)}_${match.group(2)}',
        )
        .replaceAll('-', '_')
        .toLowerCase();
  }
}

class _ServiceHero extends StatelessWidget {
  const _ServiceHero({
    required this.data,
    required this.actions,
    required this.onAction,
  });

  final ServiceDetailData data;
  final List<ServiceAction> actions;
  final ValueChanged<ServiceAction>? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final service = data.service;
    final accent = serviceCategoryAccent(context, service.category);

    return ShuimuliSurface(
      padding: ShuimuliSpacing.card,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 560;
          final identity = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: ShuimuliRadius.large,
                ),
                child: SizedBox.square(
                  dimension: compact ? 56 : 64,
                  child: Icon(
                    service.icon.data,
                    color: accent,
                    size: compact ? 27 : 30,
                  ),
                ),
              ),
              const SizedBox(width: ShuimuliSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(service.title, style: theme.textTheme.headlineSmall),
                    const SizedBox(height: ShuimuliSpacing.xs),
                    Text(
                      service.category.label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (data.updatedLabel case final label?
                        when label.trim().isNotEmpty) ...[
                      const SizedBox(height: ShuimuliSpacing.xs),
                      Text(
                        label,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
          final status = ServiceStatusBadge(
            status: service.status,
            label: service.resolvedStatusLabel,
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (compact) ...[
                identity,
                const SizedBox(height: ShuimuliSpacing.md),
                status,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: identity),
                    const SizedBox(width: ShuimuliSpacing.md),
                    status,
                  ],
                ),
              if (data.description case final description?
                  when description.trim().isNotEmpty) ...[
                const SizedBox(height: ShuimuliSpacing.lg),
                Divider(color: theme.colorScheme.outlineVariant),
                const SizedBox(height: ShuimuliSpacing.lg),
                Text(
                  description,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: ShuimuliSpacing.lg),
                Wrap(
                  spacing: ShuimuliSpacing.sm,
                  runSpacing: ShuimuliSpacing.sm,
                  children: [
                    for (final action in actions)
                      FButton(
                        key: ValueKey<String>('service-action-${action.id}'),
                        variant: _buttonVariant(action.style),
                        size: FButtonSizeVariant.md,
                        mainAxisSize: MainAxisSize.min,
                        semanticsLabel: action.label,
                        onPress: onAction == null || !action.enabled
                            ? null
                            : () => onAction!(action),
                        prefix: action.icon == null
                            ? null
                            : Icon(action.icon, size: 18),
                        child: Text(action.label),
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  FButtonVariant _buttonVariant(ServiceActionStyle style) {
    return switch (style) {
      ServiceActionStyle.primary => FButtonVariant.primary,
      ServiceActionStyle.secondary => FButtonVariant.outline,
      ServiceActionStyle.destructive => FButtonVariant.destructive,
    };
  }
}

class _DetailEntriesCard extends StatelessWidget {
  const _DetailEntriesCard({required this.title, required this.entries});

  final String title;
  final List<ServiceDetailEntry> entries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ShuimuliSurface(
      padding: ShuimuliSpacing.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: ShuimuliSpacing.md),
          for (var index = 0; index < entries.length; index++) ...[
            if (index > 0) const Divider(height: ShuimuliSpacing.lg),
            _DetailEntryRow(entry: entries[index]),
          ],
        ],
      ),
    );
  }
}

class _DetailEntryRow extends StatelessWidget {
  const _DetailEntryRow({required this.entry});

  final ServiceDetailEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 500;
        final label = Text(
          entry.label,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        );
        final value = Text(
          entry.value,
          textAlign: compact ? TextAlign.start : TextAlign.end,
          style: theme.textTheme.bodyMedium,
        );

        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [label, const SizedBox(height: 4), value],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: label),
            const SizedBox(width: ShuimuliSpacing.lg),
            Flexible(child: value),
          ],
        );
      },
    );
  }
}

class _StateSurface extends StatelessWidget {
  const _StateSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ShuimuliSurface(padding: EdgeInsets.zero, child: child);
  }
}
