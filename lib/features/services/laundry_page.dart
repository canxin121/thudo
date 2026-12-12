import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:thukit/laundry.dart' as sdk;

import '../../core/widgets/thudo_surface.dart';
import '../../core/widgets/thudo_responsive.dart';
import '../../data/campus_clock.dart';
import '../../data/laundry_read.dart';
import '../../data/residence_preferences.dart';
import '../../state/residence_preferences_controller.dart';
import '../../state/thukit_laundry_controller.dart';
import '../overview/overview_theme.dart';
import '../overview/widgets/residence_settings_dialog.dart';

class LaundryPage extends ConsumerWidget {
  const LaundryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = ref.watch(residencePreferencesProvider);
    final report = ref.watch(preferredLaundryRoomsProvider);
    final preferences = location.value ?? const ResidencePreferences();
    return Scaffold(
      backgroundColor: ThudoColors.of(context).background,
      appBar: AppBar(
        title: const Text('洗衣机'),
        actions: [
          IconButton(
            tooltip: '设置默认楼栋',
            onPressed: location.isLoading
                ? null
                : () => _editLocation(context, preferences),
            icon: const Icon(Icons.tune_rounded),
          ),
          IconButton(
            tooltip: '刷新设备状态',
            onPressed: report.isLoading
                ? null
                : () => ref.invalidate(preferredLaundryRoomsProvider),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(preferredLaundryRoomsProvider);
                try {
                  await ref.read(preferredLaundryRoomsProvider.future);
                } on Object {
                  // Error state is rendered by the provider watcher.
                }
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
                children: [
                if (location.isLoading)
                  const _LaundryLoadingCard(label: '正在读取已保存的位置…')
                else if (location.hasError)
                  _LaundryErrorCard(
                    message: '已保存的位置暂时无法读取，请重试或重新设置默认楼栋。',
                    onRetry: () => ref.invalidate(residencePreferencesProvider),
                    onEditLocation: () => _editLocation(context, preferences),
                  )
                else if (!preferences.hasLaundryBuilding)
                  _LocationPrompt(
                    onTap: () => _editLocation(context, preferences),
                  )
                else ...[
                  _LaundryLocationHeader(
                    dormitory: preferences.dormitory,
                    building: preferences.laundryBuilding!,
                  ),
                  const SizedBox(height: 14),
                  report.when(
                    loading: () =>
                        const _LaundryLoadingCard(label: '正在读取这栋楼的设备状态…'),
                    error: (error, _) => _LaundryErrorCard(
                      message: _laundryErrorMessage(error),
                      onRetry: () =>
                          ref.invalidate(preferredLaundryRoomsProvider),
                      onEditLocation: () => _editLocation(context, preferences),
                    ),
                    data: (value) => value == null
                        ? _LocationPrompt(
                            onTap: () => _editLocation(context, preferences),
                          )
                        : _LaundryReportView(report: value),
                  ),
                ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editLocation(
    BuildContext context,
    ResidencePreferences value,
  ) => showDialog<void>(
    context: context,
    builder: (_) => ResidenceSettingsDialog(initialValue: value),
  );
}

class _LaundryLocationHeader extends StatelessWidget {
  const _LaundryLocationHeader({
    required this.dormitory,
    required this.building,
  });

  final DormitoryLocationPreference? dormitory;
  final LaundryBuildingPreference building;

  @override
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.fromLTRB(22, 19, 22, 19),
    child: Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: ThudoColors.of(context).primarySoft,
            borderRadius: BorderRadius.circular(15),
          ),
          child: SizedBox.square(
            dimension: 48,
            child: Icon(
              Icons.local_laundry_service_outlined,
              color: ThudoColors.of(context).primary,
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                building.buildingName,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 3),
              Text(
                dormitory?.label ?? '默认洗衣楼栋',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _LaundryReportView extends StatelessWidget {
  const _LaundryReportView({required this.report});
  final sdk.LaundryRoomsReport report;

  @override
  Widget build(BuildContext context) {
    final machines = report.rooms.expand((room) => room.machines).toList();
    final idle = machines
        .where((machine) => machine.status == sdk.LaundryStatus.idle)
        .length;
    final working = machines
        .where((machine) => machine.status == sdk.LaundryStatus.working)
        .length;
    final timestamp = report.fetchedAt == null
        ? null
        : DateFormat('M月d日 HH:mm').format(campusWallTime(report.fetchedAt!));
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoCardGrid(
          minCardWidth: 80,
          maxColumns: 3,
          gap: 10,
          children: [
            _LaundryMetric(label: '空闲', value: idle, color: scheme.primary),
            _LaundryMetric(label: '使用中', value: working, color: scheme.primary),
            _LaundryMetric(
              label: '已读取',
              value: machines.length,
              color: scheme.onSurface,
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (report.failedCategories.isNotEmpty) const _PartialLaundryNotice(),
        if (machines.isEmpty)
          const ThudoSurface(
            padding: EdgeInsets.all(24),
            child: Text('暂未取得设备信息，请稍后刷新。'),
          )
        else
          ThudoCardGrid(
            minCardWidth: 280,
            maxColumns: 3,
            gap: 12,
            children: [
              for (final machine in machines)
                _LaundryMachineCard(machine: machine),
            ],
          ),
        const SizedBox(height: 16),
        Text(
          timestamp == null
              ? '设备状态来自洗衣服务，部分来源未提供更新时间。'
              : '设备状态 · $timestamp 更新（北京时间）',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _LaundryMetric extends StatelessWidget {
  const _LaundryMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$value',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}

class _LaundryMachineCard extends StatelessWidget {
  const _LaundryMachineCard({required this.machine});
  final sdk.LaundryMachine machine;

  @override
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              _machineIcon(machine.status),
              color: _machineColor(context, machine.status),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                machine.name.trim().isEmpty ? machine.kind : machine.name,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            const SizedBox(width: 8),
            _LaundryStatusPill(status: machine.status),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          [
            machine.kind,
            if (machine.room.trim().isNotEmpty) machine.room,
          ].join(' · '),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (machine.status == sdk.LaundryStatus.working &&
            machine.etaMinutes != null) ...[
          const SizedBox(height: 6),
          Text(
            '约 ${machine.etaMinutes} 分钟结束',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    ),
  );
}

class _LaundryStatusPill extends StatelessWidget {
  const _LaundryStatusPill({required this.status});

  final sdk.LaundryStatus status;

  @override
  Widget build(BuildContext context) {
    final color = _machineColor(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        _machineLabel(status),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _PartialLaundryNotice extends StatelessWidget {
  const _PartialLaundryNotice();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: Theme.of(context).colorScheme.tertiaryContainer,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.info_outline_rounded),
            const SizedBox(width: 10),
            Expanded(child: Text('部分设备状态暂时无法读取，下面显示已取得的结果。')),
          ],
        ),
      ),
    ),
  );
}

class _LaundryLoadingCard extends StatelessWidget {
  const _LaundryLoadingCard({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.all(28),
    child: Column(
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 14),
        Text(label),
      ],
    ),
  );
}

class _LaundryErrorCard extends StatelessWidget {
  const _LaundryErrorCard({
    required this.message,
    required this.onRetry,
    required this.onEditLocation,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onEditLocation;

  @override
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.all(22),
    child: Column(
      children: [
        const Icon(Icons.cloud_off_outlined, size: 30),
        const SizedBox(height: 8),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: onEditLocation,
              icon: const Icon(Icons.tune_rounded),
              label: const Text('检查默认楼栋'),
            ),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('重试'),
            ),
          ],
        ),
      ],
    ),
  );
}

class _LocationPrompt extends StatelessWidget {
  const _LocationPrompt({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ThudoSurface(
    padding: const EdgeInsets.fromLTRB(24, 28, 24, 26),
    child: Column(
      children: [
        const Icon(Icons.add_location_alt_outlined, size: 34),
        const SizedBox(height: 10),
        Text('先设置常用洗衣楼栋', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        const Text('选择楼栋后，即可一起查看这栋楼内的洗衣设备。', textAlign: TextAlign.center),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.tune_rounded),
          label: const Text('设置默认楼栋'),
        ),
      ],
    ),
  );
}

String _laundryErrorMessage(Object error) => switch (error) {
  LaundryLocationNoLongerAvailable() => '默认洗衣楼已不在服务商目录中，请重新选择楼栋。',
  LaundryLocationNotConfigured() => '还没有设置默认洗衣楼栋。',
  _ => '暂时无法读取洗衣设备状态，请检查网络或稍后重试。',
};

String _machineLabel(sdk.LaundryStatus status) => switch (status) {
  sdk.LaundryStatus.idle => '空闲',
  sdk.LaundryStatus.working => '使用中',
  sdk.LaundryStatus.error => '故障',
  sdk.LaundryStatus.offline => '离线',
  sdk.LaundryStatus.standby => '待机',
  sdk.LaundryStatus.unknown => '状态未知',
};

IconData _machineIcon(sdk.LaundryStatus status) => switch (status) {
  sdk.LaundryStatus.idle => Icons.check_circle_outline_rounded,
  sdk.LaundryStatus.working => Icons.autorenew_rounded,
  sdk.LaundryStatus.error => Icons.warning_amber_rounded,
  sdk.LaundryStatus.offline => Icons.power_off_outlined,
  sdk.LaundryStatus.standby => Icons.power_outlined,
  sdk.LaundryStatus.unknown => Icons.help_outline_rounded,
};

Color _machineColor(BuildContext context, sdk.LaundryStatus status) {
  final scheme = Theme.of(context).colorScheme;
  return switch (status) {
    sdk.LaundryStatus.idle => scheme.primary,
    sdk.LaundryStatus.working => ThudoColors.of(context).amber,
    sdk.LaundryStatus.error || sdk.LaundryStatus.offline => scheme.error,
    sdk.LaundryStatus.standby => scheme.secondary,
    sdk.LaundryStatus.unknown => scheme.onSurfaceVariant,
  };
}
