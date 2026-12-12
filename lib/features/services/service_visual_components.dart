part of '../../app.dart';

/// Small presentation primitives shared by routed service pages and the
/// legacy action entry points. They deliberately accept already-normalized
/// DTO values; loading, parsing, and error decisions remain in Rust/gateways.
class _WorkspaceMetricData {
  const _WorkspaceMetricData({
    required this.label,
    required this.value,
    required this.icon,
    this.accent,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? accent;
}

class _WorkspaceMetricStrip extends StatelessWidget {
  const _WorkspaceMetricStrip({required this.items});

  final List<_WorkspaceMetricData> items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ThudoCardGrid(
      minCardWidth: 210,
      gap: 12,
      children: [
        for (final item in items)
          DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: ThudoRadius.medium,
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: (item.accent ?? scheme.primary).withValues(
                        alpha: 0.12,
                      ),
                      borderRadius: ThudoRadius.small,
                    ),
                    child: SizedBox.square(
                      dimension: 34,
                      child: Icon(
                        item.icon,
                        size: 18,
                        color: item.accent ?? scheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _WorkspaceStatusPill extends StatelessWidget {
  const _WorkspaceStatusPill({
    required this.label,
    this.positive = false,
    this.warning = false,
    this.icon,
  });

  final String label;
  final bool positive;
  final bool warning;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final foreground = positive
        ? tokens.success
        : warning
        ? tokens.warning
        : scheme.onSurfaceVariant;
    final background = positive
        ? tokens.success.withValues(alpha: 0.12)
        : warning
        ? tokens.warning.withValues(alpha: 0.13)
        : scheme.surfaceContainerHigh;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: ThudoRadius.pillRadius,
        border: Border.all(color: foreground.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon ??
                (positive
                    ? Icons.check_circle_outline
                    : warning
                    ? Icons.schedule_outlined
                    : Icons.info_outline),
            size: 14,
            color: foreground,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceProvenanceNotice extends StatelessWidget {
  const _WorkspaceProvenanceNotice({
    required this.source,
    required this.status,
    this.prefix,
    this.generatedAt,
    this.error,
  });

  final String source;
  final String status;
  final String? prefix;
  final String? generatedAt;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final normalizedSource = source.trim();
    final normalizedStatus = status.trim();
    final label = normalizedSource == 'live'
        ? '在线'
        : normalizedStatus == 'stale'
        ? '缓存 · 可能已变化'
        : '缓存';
    // Source, staleness and observation time are compressed into one line.
    // The caller's prefix still names which reader this provenance belongs to;
    // without it a workspace with several readers cannot attribute the line.
    final normalizedPrefix = prefix?.trim() ?? '';
    final described = normalizedPrefix.isEmpty
        ? label
        : '$normalizedPrefix：$label';
    final instant = generatedAt == null
        ? null
        : parseCampusInstant(generatedAt!);
    final observed = instant == null ? null : campusWallTime(instant);
    final stamp = observed == null
        ? ''
        : ' · ${observed.month}/${observed.day} ${observed.hour.toString().padLeft(2, '0')}:${observed.minute.toString().padLeft(2, '0')}';
    return ServiceReadMetadata(label: '$described$stamp', error: error);
  }
}

class _WorkspaceRecordCard extends StatelessWidget {
  const _WorkspaceRecordCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.trailingColor,
    this.badge,
    this.trailingWidget,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String trailing;
  final Color? trailingColor;
  final Widget? badge;
  final Widget? trailingWidget;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ThudoSurface(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: ThudoRadius.medium,
            ),
            child: SizedBox.square(
              dimension: 40,
              child: Icon(icon, size: 20, color: scheme.onPrimaryContainer),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (badge != null) ...[const SizedBox(height: 8), badge!],
              ],
            ),
          ),
          const SizedBox(width: 12),
          trailingWidget ??
              Text(
                trailing,
                textAlign: TextAlign.end,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: trailingColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
        ],
      ),
    );
  }
}

class _WorkspaceTransactionReport extends StatelessWidget {
  const _WorkspaceTransactionReport({
    required this.report,
    this.source,
    this.status,
    this.generatedAt,
    this.error,
  });

  final CampusCardTransactionReport report;
  final String? source;
  final String? status;
  final String? generatedAt;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final transactions = report.transactions;
    final total = transactions.fold<BigInt>(
      BigInt.zero,
      (sum, item) => sum + BigInt.tryParse(item.amountCents.toString())!,
    );
    final latestBalance = transactions.isEmpty
        ? null
        : _formatCents(transactions.first.postBalanceCents);
    final trendPoints = <CampusCardBalanceTrendPoint>[];
    for (final transaction in transactions) {
      final balance = BigInt.tryParse(transaction.postBalanceCents.toString());
      if (balance == null) continue;
      final point = CampusCardBalanceTrendPoint.fromLedger(
        occurredAt: transaction.occurredAt,
        balanceCents: balance,
      );
      if (point != null) trendPoints.add(point);
    }
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (source != null && status != null)
          _WorkspaceProvenanceNotice(
            source: source!,
            status: status!,
            prefix: '校园卡流水',
            generatedAt: generatedAt,
            error: error,
          ),
        _WorkspaceMetricStrip(
          items: [
            _WorkspaceMetricData(
              label: '交易笔数',
              value: '${transactions.length}',
              icon: Icons.receipt_long_outlined,
            ),
            _WorkspaceMetricData(
              label: '金额合计',
              value: _formatCents(total),
              icon: Icons.account_balance_wallet_outlined,
              accent: total.isNegative
                  ? Theme.of(context).colorScheme.error
                  : null,
            ),
            _WorkspaceMetricData(
              label: '最新余额',
              value: latestBalance ?? '—',
              icon: Icons.savings_outlined,
            ),
          ],
        ),
      ],
    );
    final hasTrend = trendPoints.length >= 2;
    final recordOffset = hasTrend ? 2 : 1;
    return ListView.separated(
      itemCount:
          recordOffset + (transactions.isEmpty ? 1 : transactions.length),
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (_, index) {
        if (index == 0) return summary;
        if (hasTrend && index == 1) {
          return CampusCardBalanceTrend(points: trendPoints);
        }
        if (transactions.isEmpty) {
          return const ServiceActionEmptyView(
            title: '该日期范围没有交易',
            message: '所选日期内没有交易',
          );
        }
        final item = transactions[index - recordOffset];
        final merchant = item.merchantName?.trim();
        final title = merchant == null || merchant.isEmpty
            ? item.transactionName
            : merchant;
        final address = item.merchantAddress.trim();
        final details = [
          item.occurredAt,
          if (item.summary.trim().isNotEmpty) item.summary.trim(),
          if (address.isNotEmpty) address,
        ].join(' · ');
        final amount = BigInt.tryParse(item.amountCents.toString());
        final color = amount != null && amount.isNegative
            ? Theme.of(context).colorScheme.error
            : ThudoThemeExtension.of(context).success;
        return _WorkspaceRecordCard(
          icon: Icons.credit_card_outlined,
          title: title,
          subtitle: details,
          trailing: _formatCents(item.amountCents),
          trailingColor: color,
          badge: _WorkspaceStatusPill(
            label: '余额 ${_formatCents(item.postBalanceCents)}',
            icon: Icons.account_balance_wallet_outlined,
          ),
        );
      },
    );
  }
}

class _WorkspaceElectricityHistory extends StatelessWidget {
  const _WorkspaceElectricityHistory({
    required this.history,
    this.source,
    this.status,
    this.generatedAt,
    this.error,
  });

  final ElectricityPaymentHistory history;
  final String? source;
  final String? status;
  final String? generatedAt;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final records = history.records;
    final successfulRecords = records
        .where((record) => _paymentSucceeded(record.status))
        .toList(growable: false);
    final total = successfulRecords.fold<double>(
      0,
      (sum, item) => sum + item.amount,
    );
    DateTime? latestSuccessfulTime;
    String? latestSuccessfulLabel;
    for (final record in successfulRecords) {
      final occurredAt = parseCampusLedgerTime(record.occurredAt);
      if (occurredAt == null ||
          (latestSuccessfulTime != null &&
              !occurredAt.isAfter(latestSuccessfulTime))) {
        continue;
      }
      latestSuccessfulTime = occurredAt;
      latestSuccessfulLabel = record.occurredAt;
    }
    final trendPoints = <ElectricityPaymentTrendPoint>[];
    for (final record in successfulRecords) {
      final point = ElectricityPaymentTrendPoint.fromLedger(
        occurredAt: record.occurredAt,
        amount: record.amount,
      );
      if (point != null) trendPoints.add(point);
    }
    final trend = trendPoints.length < 2
        ? null
        : ElectricityPaymentTrend(points: trendPoints);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (source != null && status != null)
          _WorkspaceProvenanceNotice(
            source: source!,
            status: status!,
            prefix: '电费缴费记录',
            generatedAt: generatedAt,
            error: error,
          ),
        _WorkspaceMetricStrip(
          items: [
            _WorkspaceMetricData(
              label: '缴费笔数',
              value: '${successfulRecords.length}',
              icon: Icons.receipt_long_outlined,
            ),
            _WorkspaceMetricData(
              label: '累计金额',
              value: formatYuanAmount(total),
              icon: Icons.bolt_outlined,
              accent: Theme.of(context).colorScheme.tertiary,
            ),
            _WorkspaceMetricData(
              label: '最近缴费',
              value: latestSuccessfulLabel ?? '—',
              icon: Icons.schedule_outlined,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: records.isEmpty
              ? const ServiceActionEmptyView(title: '暂无缴费记录', message: '暂无缴费记录')
              : ListView.separated(
                  itemCount: records.length + (trend == null ? 0 : 1),
                  separatorBuilder: (_, _) => const SizedBox(height: 9),
                  itemBuilder: (_, index) {
                    if (trend != null && index == 0) {
                      return trend;
                    }
                    final record = records[index - (trend == null ? 0 : 1)];
                    final source = record.sourceColumns
                        .map((value) => value.trim())
                        .where((value) => value.isNotEmpty)
                        .join(' · ');
                    final status = _paymentStatusLabel(record.status);
                    final successful = _paymentSucceeded(record.status);
                    return _WorkspaceRecordCard(
                      icon: Icons.bolt_outlined,
                      title: record.occurredAt,
                      subtitle: source.isEmpty ? '宿舍电费缴费' : source,
                      trailing: formatYuanAmount(record.amount),
                      trailingColor: Theme.of(context).colorScheme.tertiary,
                      badge: _WorkspaceStatusPill(
                        label: status.isEmpty ? '状态未知' : status,
                        positive: successful,
                        warning: !successful,
                        icon: successful
                            ? Icons.check_circle_outline
                            : Icons.info_outline,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _WorkspaceElectricityRemainder extends StatelessWidget {
  const _WorkspaceElectricityRemainder({
    required this.remainder,
    this.source,
    this.status,
    this.generatedAt,
    this.error,
  });

  final ElectricityRemainder remainder;
  final String? source;
  final String? status;
  final String? generatedAt;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final updateTime = remainder.updateTime.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (source != null && status != null)
          _WorkspaceProvenanceNotice(
            source: source!,
            status: status!,
            prefix: '电费余额',
            generatedAt: generatedAt,
            error: error,
          ),
        Expanded(
          child: _WorkspaceFacts(
            headline: formatYuanAmount(remainder.remainder),
            caption: '剩余电费',
            statusLabel: updateTime.isEmpty ? null : '已更新',
            supportingLabel: updateTime.isEmpty ? null : '数据时间 $updateTime',
            facts: {'更新时间': remainder.updateTime},
          ),
        ),
      ],
    );
  }
}

class _WorkspaceNetworkStatusCard extends StatelessWidget {
  const _WorkspaceNetworkStatusCard({
    required this.status,
    this.busy = false,
    this.errorMessage,
  });

  final TunetNetworkStatus status;
  final bool busy;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final online = status.online && status.state == 'online';
    final offline = status.state == 'offline';
    final title = online
        ? '当前设备的 TUNet 门户状态：在线'
        : offline
        ? '当前设备的 TUNet 门户状态：离线'
        : 'TUNet 门户状态未确认';
    // Portal status does not attest the device's 802.1X Wi-Fi credentials.
    final subtitle = '当前设备';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoSurface(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color:
                      (online
                              ? ThudoThemeExtension.of(context).success
                              : scheme.outline)
                          .withValues(alpha: 0.13),
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(
                  dimension: 56,
                  child: Icon(
                    online ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                    size: 28,
                    color: online
                        ? ThudoThemeExtension.of(context).success
                        : scheme.outline,
                  ),
                ),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 5),
                    Text(
                      subtitle.isEmpty ? '状态信息未提供' : subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _WorkspaceStatusPill(
                label: online
                    ? '在线'
                    : offline
                    ? '离线'
                    : '未知',
                positive: online,
                icon: online ? Icons.check_circle_outline : Icons.circle,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _WorkspaceMetricStrip(
          items: [
            _WorkspaceMetricData(
              label: '门户状态',
              value: online
                  ? '在线'
                  : offline
                  ? '离线'
                  : '未知',
              icon: online ? Icons.link_rounded : Icons.link_off_rounded,
              accent: online ? ThudoThemeExtension.of(context).success : null,
            ),
            _WorkspaceMetricData(
              label: '服务信号',
              value: _networkSignalLabel(status.signal),
              icon: Icons.router_outlined,
            ),
          ],
        ),
        if (busy) ...[
          const SizedBox(height: 14),
          const LinearProgressIndicator(),
        ],
        if (errorMessage case final message?) ...[
          const SizedBox(height: 12),
          Text(
            message,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    );
  }
}

class _WorkspaceNewsCard extends StatelessWidget {
  const _WorkspaceNewsCard({required this.item, required this.onTap});

  final InfoNewsItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final source = _trimmedText(item.source);
    final channel = _trimmedText(item.channel);
    final date = _trimmedText(item.publishedAt);
    return ThudoSurface(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 15, 15, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.title.trim(),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Icon(
                Icons.arrow_outward_rounded,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (source.isNotEmpty)
                _WorkspaceStatusPill(
                  label: source,
                  icon: Icons.account_balance_outlined,
                ),
              if (channel.isNotEmpty)
                _WorkspaceStatusPill(label: channel, icon: Icons.tag_outlined),
              if (date.isNotEmpty)
                _WorkspaceStatusPill(
                  label: _shortDate(date),
                  icon: Icons.schedule_outlined,
                ),
              if (item.topped)
                _WorkspaceStatusPill(
                  label: '置顶',
                  warning: true,
                  icon: Icons.push_pin_outlined,
                ),
              if (item.favorited)
                _WorkspaceStatusPill(
                  label: '已收藏',
                  positive: true,
                  icon: Icons.star_outline_rounded,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

String _shortDate(String value) {
  final trimmed = value.trim();
  return trimmed.length >= 10 ? trimmed.substring(0, 10) : trimmed;
}

/// Converts a finite wire/status vocabulary into copy that belongs in the
/// product UI. Unknown human text is preserved, while known protocol tokens
/// never leak into a page as if they were user-facing labels.
String _displayWireStatus(String value) {
  final trimmed = value.trim();
  return switch (trimmed.toLowerCase()) {
    '' || 'unknown' || 'undefined' => '状态未知',
    'active' || 'normal' => '正常',
    'positive' || 'verified' => '已确认',
    'online' || 'connected' => '在线',
    'inactive' || 'disabled' => '已停用',
    'negative' || 'offline' || 'disconnected' => '未连接',
    _ => trimmed,
  };
}

String _networkSignalLabel(String value) {
  final trimmed = value.trim();
  return switch (trimmed.toLowerCase()) {
    '' || 'unknown' => '暂无信号',
    'positive' || 'verified' => '已确认',
    'negative' => '未确认',
    _ => _displayWireStatus(trimmed),
  };
}

bool _paymentSucceeded(String value) {
  final normalized = value.trim().toLowerCase();
  return normalized.contains('成功') ||
      normalized == 'success' ||
      normalized == 'successful' ||
      normalized == 'paid';
}

String _paymentStatusLabel(String value) {
  final trimmed = value.trim();
  return switch (trimmed.toLowerCase()) {
    '' || 'unknown' => '状态未知',
    'success' || 'successful' || 'paid' => '缴费成功',
    'failure' || 'failed' || 'error' => '缴费失败',
    'pending' || 'processing' => '处理中',
    _ => trimmed,
  };
}

class _WorkspaceSectionHeader extends StatelessWidget {
  const _WorkspaceSectionHeader({
    required this.icon,
    required this.title,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: scheme.primary),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    );
  }
}

class _WorkspaceRefreshErrorBanner extends StatelessWidget {
  const _WorkspaceRefreshErrorBanner({
    required this.message,
    required this.busy,
    required this.onRetry,
    required this.onDismiss,
  });

  final String message;
  final bool busy;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: scheme.errorContainer.withValues(alpha: 0.45),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: scheme.error.withValues(alpha: 0.28)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 18, color: scheme.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: scheme.error),
                ),
              ),
              TextButton(
                onPressed: busy ? null : onRetry,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: const Text('重试'),
              ),
              IconButton(
                tooltip: '关闭提示',
                onPressed: onDismiss,
                icon: const Icon(Icons.close, size: 16),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkspaceSectionLoadingCard extends StatelessWidget {
  const _WorkspaceSectionLoadingCard({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceSectionEmptyBanner extends StatelessWidget {
  const _WorkspaceSectionEmptyBanner({
    required this.icon,
    required this.title,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoSurface(
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: subtitle == null || subtitle!.trim().isEmpty
                ? Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceSectionErrorCard extends StatelessWidget {
  const _WorkspaceSectionErrorCard({
    required this.message,
    required this.onRetry,
    this.sessionExpired = false,
    this.onLogin,
  });

  final String message;
  final VoidCallback onRetry;
  final bool sessionExpired;
  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context) {
    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      child: ServiceActionErrorView(
        message: message,
        sessionExpired: sessionExpired,
        onRetry: onRetry,
        onLogin: onLogin,
      ),
    );
  }
}

class _WorkspaceHeroCard extends StatelessWidget {
  const _WorkspaceHeroCard({
    required this.caption,
    required this.headline,
    this.statusLabel,
    this.supportingLabel,
    this.footer,
  });

  final String caption;
  final String headline;
  final String? statusLabel;
  final String? supportingLabel;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ThudoSurface(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  caption,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (statusLabel?.trim().isNotEmpty == true) ...[
                const SizedBox(width: 8),
                _WorkspaceStatusPill(
                  label: _displayWireStatus(statusLabel!.trim()),
                  positive: _isPositiveStatus(statusLabel!),
                  warning: !_isPositiveStatus(statusLabel!),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(
            headline,
            style: theme.textTheme.displaySmall?.copyWith(
              color: scheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (supportingLabel?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 4),
            Text(
              supportingLabel!.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (footer != null) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: scheme.outlineVariant),
            const SizedBox(height: 10),
            footer!,
          ],
        ],
      ),
    );
  }
}

class _CompactFactItem extends StatelessWidget {
  const _CompactFactItem({required this.label, required this.value});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = value?.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            text == null || text.isEmpty ? '未提供' : text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

List<Widget> _buildCampusCardTransactionWidgets(
  BuildContext context,
  CampusCardTransactionReport report,
) {
  final transactions = report.transactions;
  final total = transactions.fold<BigInt>(
    BigInt.zero,
    (sum, item) => sum + BigInt.tryParse(item.amountCents.toString())!,
  );
  final latestBalance = transactions.isEmpty
      ? null
      : _formatCents(transactions.first.postBalanceCents);
  final trendPoints = <CampusCardBalanceTrendPoint>[];
  for (final transaction in transactions) {
    final balance = BigInt.tryParse(transaction.postBalanceCents.toString());
    if (balance == null) continue;
    final point = CampusCardBalanceTrendPoint.fromLedger(
      occurredAt: transaction.occurredAt,
      balanceCents: balance,
    );
    if (point != null) trendPoints.add(point);
  }
  return [
    _WorkspaceMetricStrip(
      items: [
        _WorkspaceMetricData(
          label: '交易笔数',
          value: '${transactions.length}',
          icon: Icons.receipt_long_outlined,
        ),
        _WorkspaceMetricData(
          label: '金额合计',
          value: _formatCents(total),
          icon: Icons.account_balance_wallet_outlined,
          accent: total.isNegative ? Theme.of(context).colorScheme.error : null,
        ),
        _WorkspaceMetricData(
          label: '最新余额',
          value: latestBalance ?? '—',
          icon: Icons.savings_outlined,
        ),
      ],
    ),
    if (trendPoints.length >= 2) ...[
      const SizedBox(height: 12),
      CampusCardBalanceTrend(points: trendPoints),
    ],
    if (transactions.isEmpty) ...[
      const SizedBox(height: 12),
      const _WorkspaceSectionEmptyBanner(
        icon: Icons.receipt_long_outlined,
        title: '该日期范围没有交易',
        subtitle: '所选日期内没有交易',
      ),
    ] else ...[
      const SizedBox(height: 12),
      for (var i = 0; i < transactions.length; i++) ...[
        if (i > 0) const SizedBox(height: 9),
        Builder(
          builder: (context) {
            final item = transactions[i];
            final merchant = item.merchantName?.trim();
            final title = merchant == null || merchant.isEmpty
                ? item.transactionName
                : merchant;
            final address = item.merchantAddress.trim();
            final details = [
              item.occurredAt,
              if (item.summary.trim().isNotEmpty) item.summary.trim(),
              if (address.isNotEmpty) address,
            ].join(' · ');
            final amount = BigInt.tryParse(item.amountCents.toString());
            final color = amount != null && amount.isNegative
                ? Theme.of(context).colorScheme.error
                : ThudoThemeExtension.of(context).success;
            return _WorkspaceRecordCard(
              icon: Icons.credit_card_outlined,
              title: title,
              subtitle: details,
              trailing: _formatCents(item.amountCents),
              trailingColor: color,
              badge: _WorkspaceStatusPill(
                label: '余额 ${_formatCents(item.postBalanceCents)}',
                icon: Icons.account_balance_wallet_outlined,
              ),
            );
          },
        ),
      ],
    ],
  ];
}

List<Widget> _buildElectricityHistoryWidgets(
  BuildContext context,
  ElectricityPaymentHistory history,
) {
  final records = history.records;
  final successfulRecords = records
      .where((record) => _paymentSucceeded(record.status))
      .toList(growable: false);
  final total = successfulRecords.fold<double>(
    0,
    (sum, item) => sum + item.amount,
  );
  DateTime? latestSuccessfulTime;
  String? latestSuccessfulLabel;
  for (final record in successfulRecords) {
    final occurredAt = parseCampusLedgerTime(record.occurredAt);
    if (occurredAt == null ||
        (latestSuccessfulTime != null &&
            !occurredAt.isAfter(latestSuccessfulTime))) {
      continue;
    }
    latestSuccessfulTime = occurredAt;
    latestSuccessfulLabel = record.occurredAt;
  }
  final trendPoints = <ElectricityPaymentTrendPoint>[];
  for (final record in successfulRecords) {
    final point = ElectricityPaymentTrendPoint.fromLedger(
      occurredAt: record.occurredAt,
      amount: record.amount,
    );
    if (point != null) trendPoints.add(point);
  }
  return [
    _WorkspaceMetricStrip(
      items: [
        _WorkspaceMetricData(
          label: '缴费笔数',
          value: '${successfulRecords.length}',
          icon: Icons.receipt_long_outlined,
        ),
        _WorkspaceMetricData(
          label: '累计金额',
          value: formatYuanAmount(total),
          icon: Icons.bolt_outlined,
          accent: Theme.of(context).colorScheme.tertiary,
        ),
        _WorkspaceMetricData(
          label: '最近缴费',
          value: latestSuccessfulLabel ?? '—',
          icon: Icons.schedule_outlined,
        ),
      ],
    ),
    if (trendPoints.length >= 2) ...[
      const SizedBox(height: 12),
      ElectricityPaymentTrend(points: trendPoints),
    ],
    if (records.isEmpty) ...[
      const SizedBox(height: 12),
      const _WorkspaceSectionEmptyBanner(
        icon: Icons.history_outlined,
        title: '暂无缴费记录',
      ),
    ] else ...[
      const SizedBox(height: 12),
      for (var i = 0; i < records.length; i++) ...[
        if (i > 0) const SizedBox(height: 9),
        _buildElectricityPaymentRecordCard(context, records[i]),
      ],
    ],
  ];
}

Widget _buildElectricityPaymentRecordCard(
  BuildContext context,
  ElectricityPaymentRecord record,
) {
  final source = record.sourceColumns
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .join(' · ');
  final status = _paymentStatusLabel(record.status);
  final successful = _paymentSucceeded(record.status);
  return _WorkspaceRecordCard(
    icon: Icons.bolt_outlined,
    title: record.occurredAt,
    subtitle: source.isEmpty ? '宿舍电费缴费' : source,
    trailing: formatYuanAmount(record.amount),
    trailingColor: Theme.of(context).colorScheme.tertiary,
    badge: _WorkspaceStatusPill(
      label: status.isEmpty ? '状态未知' : status,
      positive: successful,
      warning: !successful,
      icon: successful ? Icons.check_circle_outline : Icons.info_outline,
    ),
  );
}
