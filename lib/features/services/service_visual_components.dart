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
      equalHeights: true,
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
    final stamp = instant == null ? '' : ' · ${formatRelativeCacheAge(instant)}';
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
    this.iconColor,
    this.badge,
    this.trailingWidget,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String trailing;
  final Color? trailingColor;
  final Color? iconColor;
  final Widget? badge;
  final Widget? trailingWidget;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final badgeAccent = iconColor ?? scheme.primary;
    return ThudoSurface(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: iconColor != null
                  ? badgeAccent.withValues(alpha: 0.13)
                  : scheme.primaryContainer,
              borderRadius: ThudoRadius.medium,
              border: iconColor != null
                  ? Border.all(color: badgeAccent.withValues(alpha: 0.24))
                  : null,
            ),
            child: SizedBox.square(
              dimension: 40,
              child: Icon(
                icon,
                size: 20,
                color: iconColor ?? scheme.onPrimaryContainer,
              ),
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

(IconData, Color) _campusCardCategoryVisual(
  BuildContext context, {
  required String title,
  required String details,
  required bool isIncome,
}) {
  final tokens = ThudoThemeExtension.of(context);
  final scheme = Theme.of(context).colorScheme;
  final text = '$title $details'.toLowerCase();
  if (isIncome || text.contains('充值') || text.contains('补助') || text.contains('圈存')) {
    return (Icons.add_card_rounded, tokens.success);
  }
  if (text.contains('食堂') ||
      text.contains('餐') ||
      text.contains('桃李') ||
      text.contains('紫荆') ||
      text.contains('清芬') ||
      text.contains('观畴') ||
      text.contains('听涛') ||
      text.contains('丁香') ||
      text.contains('芝兰') ||
      text.contains('玉树') ||
      text.contains('咖啡') ||
      text.contains('茶')) {
    return (Icons.restaurant_outlined, tokens.warning);
  }
  if (text.contains('超市') ||
      text.contains('商店') ||
      text.contains('便利') ||
      text.contains('书店')) {
    return (Icons.shopping_bag_outlined, tokens.info);
  }
  if (text.contains('洗浴') ||
      text.contains('淋浴') ||
      text.contains('水') ||
      text.contains('澡') ||
      text.contains('洗衣')) {
    return (Icons.water_drop_outlined, tokens.info);
  }
  if (text.contains('打印') || text.contains('复印') || text.contains('文印')) {
    return (Icons.print_outlined, scheme.secondary);
  }
  if (text.contains('校车') || text.contains('巴士') || text.contains('车')) {
    return (Icons.directions_bus_outlined, scheme.primary);
  }
  if (text.contains('医院') || text.contains('药') || text.contains('诊')) {
    return (Icons.local_hospital_outlined, tokens.danger);
  }
  return (Icons.credit_card_outlined, scheme.primary);
}


/// Normalizes signed transaction amounts (in cents) for a campus card ledger.
///
/// Pass 1 uses adjacent `postBalanceCents` deltas as ground truth (supporting
/// both newest-first and oldest-first chronological orders).
/// Pass 2 falls back to keyword heuristics for boundary/single rows where
/// upstream returned a positive magnitude for a clear consumption record.
List<BigInt> normalizeCampusCardSignedAmounts(
  List<CampusCardTransaction> transactions,
) {
  final n = transactions.length;
  final rawAmounts = List<BigInt>.generate(
    n,
    (i) => BigInt.tryParse(transactions[i].amountCents.toString()) ?? BigInt.zero,
  );
  final balances = List<BigInt?>.generate(
    n,
    (i) => BigInt.tryParse(transactions[i].postBalanceCents.toString()),
  );
  final resolved = List<bool>.filled(n, false);
  final result = List<BigInt>.from(rawAmounts);

  var isNewestFirst = true;
  if (n >= 2) {
    final firstTime = transactions.first.occurredAt.trim();
    final lastTime = transactions.last.occurredAt.trim();
    if (firstTime.isNotEmpty && lastTime.isNotEmpty && firstTime != lastTime) {
      isNewestFirst = firstTime.compareTo(lastTime) >= 0;
    }
  }

  for (var i = 0; i < n; i++) {
    final prevIdx = isNewestFirst ? i + 1 : i - 1;
    if (prevIdx < 0 || prevIdx >= n) continue;
    final curBal = balances[i];
    final prevBal = balances[prevIdx];
    final mag = rawAmounts[i].abs();
    if (curBal == null || prevBal == null || mag == BigInt.zero) continue;
    final delta = curBal - prevBal;
    if (delta.abs() == mag) {
      result[i] = delta;
      resolved[i] = true;
    }
  }

  const creditKeywords = <String>[
    '充值', '补助', '补贴', '退款', '退费', '冲正', '领款', '转入',
    '奖学金', '助学金', '发放', '圈存', '存入', '代发', '银行转', '微信充', '支付宝充',
  ];
  const debitKeywords = <String>[
    '消费', '水控', 'pos', '实体卡', '小吃', '餐饮', '超市', '食堂',
    '淋浴', '洗衣', '打印', '门禁', '乘车', '理发', '校医院', '饮水',
    '快餐', '风味', '冷饮', '面', '水果', '扣款', '支出', '缴费', '购电', '刷卡',
  ];

  for (var i = 0; i < n; i++) {
    if (resolved[i] || result[i] <= BigInt.zero) continue;
    final item = transactions[i];
    final text = [
      item.transactionName,
      item.merchantName ?? '',
      item.merchantAddress,
      item.summary,
    ].join(' ').toLowerCase();
    if (creditKeywords.any(text.contains)) continue;
    if (debitKeywords.any(text.contains)) {
      result[i] = -result[i];
    }
  }

  return result;
}

String formatCampusCardSignedCents(BigInt amount) {
  if (amount.isNegative) {
    return '-${_formatCents(-amount)}';
  }
  if (amount > BigInt.zero) {
    return '+${_formatCents(amount)}';
  }
  return _formatCents(BigInt.zero);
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
    final signedAmounts = normalizeCampusCardSignedAmounts(transactions);
    final total = signedAmounts.fold<BigInt>(
      BigInt.zero,
      (sum, amt) => sum + amt,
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
              label: total.isNegative ? '净支出' : '本期净变动',
              value: total > BigInt.zero
                  ? '+${_formatCents(total)}'
                  : _formatCents(total),
              icon: Icons.account_balance_wallet_outlined,
              accent: total.isNegative
                  ? Theme.of(context).colorScheme.error
                  : total > BigInt.zero
                  ? ThudoThemeExtension.of(context).success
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
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          summary,
          if (hasTrend) ...[
            const SizedBox(height: 10),
            CampusCardBalanceTrend(points: trendPoints),
          ],
          const SizedBox(height: 10),
          if (transactions.isEmpty)
            const ServiceActionEmptyView(
              title: '该日期范围没有交易',
              message: '所选日期内没有交易',
            )
          else
            ThudoCardGrid(
              minCardWidth: 320,
              maxColumns: 3,
              gap: 10,
              equalHeights: true,
              perRowHeights: true,
              children: [
                for (var txIndex = 0; txIndex < transactions.length; txIndex++)
                  Builder(
                    builder: (context) {
                      final item = transactions[txIndex];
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
        final amount = signedAmounts[txIndex];
        final isIncome = amount > BigInt.zero;
        final color = amount.isNegative
            ? Theme.of(context).colorScheme.error
            : ThudoThemeExtension.of(context).success;
        final (categoryIcon, categoryColor) = _campusCardCategoryVisual(
          context,
          title: title,
          details: details,
          isIncome: isIncome,
        );
        return _WorkspaceRecordCard(
          icon: categoryIcon,
          iconColor: categoryColor,
          title: title,
          subtitle: details,
          trailing: formatCampusCardSignedCents(amount),
          trailingColor: color,
          badge: _WorkspaceStatusPill(
            label: '余额 ${_formatCents(item.postBalanceCents)}',
            icon: Icons.account_balance_wallet_outlined,
          ),
        );
                    },
                  ),
              ],
            ),
        ],
      ),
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
              : SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (trend != null) ...[
                        trend,
                        const SizedBox(height: 10),
                      ],
                      ThudoCardGrid(
                        minCardWidth: 300,
                        maxColumns: 3,
                        gap: 10,
                        equalHeights: true,
                        perRowHeights: true,
                        children: [
                          for (final record in records)
                            Builder(
                              builder: (context) {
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
                        ],
                      ),
                    ],
                  ),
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
          child: SingleChildScrollView(
            child: ElectricityMeterGauge(
              headline: formatYuanAmount(remainder.remainder),
              caption: '剩余电费',
              amountValue: remainder.remainder,
              statusLabel: updateTime.isEmpty ? null : '已更新',
              supportingLabel: updateTime.isEmpty ? null : '数据时间 $updateTime',
              footer: updateTime.isEmpty
                  ? null
                  : _CompactFactItem(label: '更新时间', value: remainder.updateTime),
            ),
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
        const SizedBox(height: 10),
        ThudoFixedProgressSlot(active: busy),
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
  const _WorkspaceNewsCard({
    required this.item,
    required this.onTap,
  });

  final InfoNewsItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final source = _trimmedText(item.source);
    final channel = _trimmedText(item.channel);
    final date = _trimmedText(item.publishedAt);
    final stripeColor = item.topped
        ? tokens.warning
        : item.favorited
        ? tokens.success
        : scheme.primary;

    return ThudoSurface(
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: stripeColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(14),
                  bottomLeft: Radius.circular(14),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 13),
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
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1.32,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(5),
                            child: Icon(
                              Icons.arrow_outward_rounded,
                              size: 16,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 11),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (item.topped)
                          _WorkspaceStatusPill(
                            label: '置顶',
                            warning: true,
                            icon: Icons.push_pin_outlined,
                          ),
                        if (source.isNotEmpty)
                          _WorkspaceStatusPill(
                            label: source,
                            icon: Icons.account_balance_outlined,
                          ),
                        if (channel.isNotEmpty)
                          _WorkspaceStatusPill(
                            label: channel,
                            icon: Icons.tag_outlined,
                          ),
                        if (date.isNotEmpty)
                          _WorkspaceStatusPill(
                            label: _shortDate(date),
                            icon: Icons.schedule_outlined,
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
              ),
            ),
          ],
        ),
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
              ThudoButton(
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: busy ? null : onRetry,
                child: const Text('重试'),
              ),
              ThudoIconButton(
                tooltip: '关闭提示',
                onPressed: onDismiss,
                icon: const Icon(Icons.close, size: 16),
              ),
            ],
          ),
        ),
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

const double _kVisualPi = 3.1415926535897932;

double? _extractNumericAmount(String raw) {
  final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(raw.replaceAll(',', ''));
  if (match == null) return null;
  return double.tryParse(match.group(0)!);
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
    if (caption.contains('校园卡')) {
      return CampusCardVisual(
        caption: caption,
        headline: headline,
        statusLabel: statusLabel,
        supportingLabel: supportingLabel,
        footer: footer,
      );
    }
    if (caption.contains('电费')) {
      return ElectricityMeterGauge(
        caption: caption,
        headline: headline,
        amountValue: _extractNumericAmount(headline),
        statusLabel: statusLabel,
        supportingLabel: supportingLabel,
        footer: footer,
      );
    }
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
            const ThudoDivider(),
            const SizedBox(height: 10),
            footer!,
          ],
        ],
      ),
    );
  }
}

/// Skeuomorphic Tsinghua University physical campus card surface with
/// Tsinghua Purple metallic gradient, EMV IC chip artwork, watermark lines,
/// prominent balance readout, and status badge.
class CampusCardVisual extends StatelessWidget {
  const CampusCardVisual({
    super.key,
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
    final isDark = theme.brightness == Brightness.dark;
    final positive =
        statusLabel != null && _isPositiveStatus(statusLabel!.trim());
    final displayStatus = statusLabel?.trim().isNotEmpty == true
        ? _displayWireStatus(statusLabel!.trim())
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF7B248E),
                Color(0xFF5A156B),
                Color(0xFF330C42),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF4B1158).withValues(
                  alpha: isDark ? 0.45 : 0.28,
                ),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _CampusCardPatternPainter(),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.24),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.account_balance_rounded,
                                  size: 13,
                                  color: Colors.white.withValues(alpha: 0.92),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  '清华大学 · TSINGHUA CARD',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.92),
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          if (displayStatus != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: (positive
                                        ? const Color(0xFF62D9A3)
                                        : const Color(0xFFF4BA68))
                                    .withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: (positive
                                          ? const Color(0xFF62D9A3)
                                          : const Color(0xFFF4BA68))
                                      .withValues(alpha: 0.55),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: positive
                                          ? const Color(0xFF62D9A3)
                                          : const Color(0xFFF4BA68),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    displayStatus,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 44,
                            height: 32,
                            child: CustomPaint(
                              painter: _EmvChipPainter(),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  caption,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.78),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                SelectableText(
                                  headline,
                                  style: theme.textTheme.displaySmall?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.contactless_outlined,
                            size: 24,
                            color: Colors.white.withValues(alpha: 0.52),
                          ),
                        ],
                      ),
                      if (supportingLabel?.trim().isNotEmpty == true) ...[
                        const SizedBox(height: 12),
                        Text(
                          supportingLabel!.trim(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.78),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (footer != null) ...[
          const SizedBox(height: 10),
          ThudoSurface(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: footer!,
          ),
        ],
      ],
    );
  }
}

class _CampusCardPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final ringPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final center = Offset(size.width * 0.88, size.height * 0.25);
    for (final r in const [36.0, 62.0, 92.0, 124.0]) {
      canvas.drawCircle(center, r, ringPaint);
    }

    final sheen = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.14),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width * 0.65, size.height));
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width * 0.56, 0)
      ..lineTo(size.width * 0.28, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, sheen);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _EmvChipPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(6),
    );
    final bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF6DF9C), Color(0xFFD6A84E), Color(0xFFAF7E2A)],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(rect, bg);

    final line = Paint()
      ..color = const Color(0xFF6B4B12).withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawRRect(rect, line);
    canvas.drawLine(
      Offset(size.width * 0.34, 0),
      Offset(size.width * 0.34, size.height),
      line,
    );
    canvas.drawLine(
      Offset(size.width * 0.66, 0),
      Offset(size.width * 0.66, size.height),
      line,
    );
    canvas.drawLine(
      Offset(0, size.height * 0.5),
      Offset(size.width * 0.34, size.height * 0.5),
      line,
    );
    canvas.drawLine(
      Offset(size.width * 0.66, size.height * 0.5),
      Offset(size.width, size.height * 0.5),
      line,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.34,
          size.height * 0.24,
          size.width * 0.32,
          size.height * 0.52,
        ),
        const Radius.circular(3),
      ),
      line,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Skeuomorphic smart dormitory electricity meter with circular/arc dial,
/// low-balance warning gradient, and LCD-inspired readout.
class ElectricityMeterGauge extends StatelessWidget {
  const ElectricityMeterGauge({
    super.key,
    required this.caption,
    required this.headline,
    this.amountValue,
    this.statusLabel,
    this.supportingLabel,
    this.footer,
  });

  final String caption;
  final String headline;
  final double? amountValue;
  final String? statusLabel;
  final String? supportingLabel;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final amount = amountValue ?? _extractNumericAmount(headline) ?? 0.0;
    final progress = (amount / 120.0).clamp(0.06, 1.0);
    final (levelLabel, accent) = amount < 20
        ? ('电量偏低 · 建议缴费', tokens.danger)
        : amount < 50
        ? ('余量适中', tokens.warning)
        : ('电量充足', tokens.success);

    return ThudoSurface(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 84,
                height: 84,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.0, end: progress),
                  duration: ThudoMotion.isTestBinding
                      ? Duration.zero
                      : ThudoMotion.durationOf(context, ThudoMotion.slow),
                  curve: ThudoMotion.standard,
                  builder: (context, animatedProgress, _) => CustomPaint(
                    painter: _ElectricityMeterArcPainter(
                      progress: animatedProgress,
                      accent: accent,
                      trackColor: scheme.outlineVariant.withValues(alpha: 0.45),
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.bolt_rounded, size: 22, color: accent),
                          Text(
                            '${(animatedProgress * 100).round()}%',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: accent,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            caption,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (statusLabel?.trim().isNotEmpty == true)
                          _WorkspaceStatusPill(
                            label: _displayWireStatus(statusLabel!.trim()),
                            positive: _isPositiveStatus(statusLabel!),
                            warning: !_isPositiveStatus(statusLabel!),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    SelectableText(
                      headline,
                      style: theme.textTheme.displaySmall?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.13),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Text(
                            levelLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (supportingLabel?.trim().isNotEmpty == true)
                          Text(
                            supportingLabel!.trim(),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (footer != null) ...[
            const SizedBox(height: 12),
            const ThudoDivider(),
            const SizedBox(height: 10),
            footer!,
          ],
        ],
      ),
    );
  }
}

class _ElectricityMeterArcPainter extends CustomPainter {
  const _ElectricityMeterArcPainter({
    required this.progress,
    required this.accent,
    required this.trackColor,
  });

  final double progress;
  final Color accent;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width < size.height ? size.width : size.height) / 2 - 5;
    final rect = Rect.fromCircle(center: center, radius: radius);
    const startAngle = _kVisualPi * 0.75;
    const sweepTotal = _kVisualPi * 1.5;

    canvas.drawArc(
      rect,
      startAngle,
      sweepTotal,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawArc(
      rect,
      startAngle,
      sweepTotal * progress.clamp(0.0, 1.0),
      false,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _ElectricityMeterArcPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.accent != accent ||
      oldDelegate.trackColor != trackColor;
}

/// Reusable occupancy ring gauge for library traffic or venue capacity displays.
class OccupancyRingGauge extends StatelessWidget {
  const OccupancyRingGauge({
    super.key,
    required this.ratio,
    required this.centerText,
    this.size = 60,
  });

  final double ratio;
  final String centerText;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = ThudoThemeExtension.of(context);
    final scheme = Theme.of(context).colorScheme;
    final clamped = ratio.clamp(0.0, 1.0);
    final color = clamped >= 0.8
        ? tokens.danger
        : clamped >= 0.55
        ? tokens.warning
        : tokens.success;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ElectricityMeterArcPainter(
          progress: clamped,
          accent: color,
          trackColor: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
        child: Center(
          child: Text(
            centerText,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

/// Reusable 6-session classroom occupancy matrix (green = free, muted = busy).
class ClassroomSlotMatrix extends StatelessWidget {
  const ClassroomSlotMatrix({
    super.key,
    required this.freeSlots,
    this.totalSlots = 6,
  });

  final Set<int> freeSlots;
  final int totalSlots;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    return Row(
      children: [
        for (var slot = 1; slot <= totalSlots; slot++) ...[
          if (slot > 1) const SizedBox(width: 4),
          Expanded(
            child: Container(
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: freeSlots.contains(slot)
                    ? tokens.success.withValues(alpha: 0.16)
                    : scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: freeSlots.contains(slot)
                      ? tokens.success.withValues(alpha: 0.45)
                      : scheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Text(
                '$slot',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: freeSlots.contains(slot)
                      ? tokens.success
                      : scheme.onSurfaceVariant.withValues(alpha: 0.65),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ],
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
  CampusCardTransactionReport report, {
  List<BigInt>? precomputedSignedAmounts,
}) {
  final transactions = report.transactions;
  final signedAmounts =
      (precomputedSignedAmounts != null &&
          precomputedSignedAmounts.length == transactions.length)
      ? precomputedSignedAmounts
      : normalizeCampusCardSignedAmounts(transactions);
  final total = signedAmounts.fold<BigInt>(
    BigInt.zero,
    (sum, amt) => sum + amt,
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
          label: total.isNegative ? '净支出' : '本期净变动',
          value: total > BigInt.zero
              ? '+${_formatCents(total)}'
              : _formatCents(total),
          icon: Icons.account_balance_wallet_outlined,
          accent: total.isNegative
              ? Theme.of(context).colorScheme.error
              : total > BigInt.zero
              ? ThudoThemeExtension.of(context).success
              : null,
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
            final amount = signedAmounts[i];
            final isIncome = amount > BigInt.zero;
            final color = amount.isNegative
                ? Theme.of(context).colorScheme.error
                : ThudoThemeExtension.of(context).success;
            final (categoryIcon, categoryColor) = _campusCardCategoryVisual(
              context,
              title: title,
              details: details,
              isIncome: isIncome,
            );
            return _WorkspaceRecordCard(
              icon: categoryIcon,
              iconColor: categoryColor,
              title: title,
              subtitle: details,
              trailing: formatCampusCardSignedCents(amount),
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
