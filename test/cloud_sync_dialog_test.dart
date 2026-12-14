import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/data/campus_runtime.dart';
import 'package:thudo/features/services/cloud_sync_dialog.dart';
import 'package:thudo/src/rust/api/runtime.dart' as runtime_api;
import 'package:thudo/state/app_settings_controller.dart';
import 'package:thudo/state/campus_auth_controller.dart';

class _InMemoryAppSettingsStore implements AppSettingsStore {
  int loadCount = 0;
  AppSettingsState current = const AppSettingsState();

  @override
  Future<AppSettingsState> load() async {
    loadCount++;
    return current;
  }

  @override
  Future<void> save(AppSettingsState settings) async {
    current = settings;
  }
}

class _FakeCloudSyncGateway
    implements CampusRuntimeGateway, P3CampusRuntimeGateway {
  _FakeCloudSyncGateway({required this.diffResult});

  runtime_api.CloudSyncDiffResultDto diffResult;
  final List<String> inspectSyncDirs = <String>[];
  final List<List<String>> pushedPathBatches = <List<String>>[];
  final List<List<String>> pulledPathBatches = <List<String>>[];

  @override
  Future<runtime_api.CloudSyncDiffResultDto> inspectCloudSyncDiff({
    required String syncDir,
    String? repoId,
  }) async {
    inspectSyncDirs.add(syncDir);
    return diffResult;
  }

  @override
  Future<runtime_api.CloudSyncTransferResultDto> pushCloudSync({
    required String syncDir,
    String? repoId,
    required List<String> relativePaths,
  }) async {
    pushedPathBatches.add(List<String>.of(relativePaths));
    return runtime_api.CloudSyncTransferResultDto(
      repoId: diffResult.repoId,
      repoName: diffResult.repoName,
      remoteRoot: diffResult.remoteRoot,
      items: [
        for (final path in relativePaths)
          runtime_api.CloudSyncTransferItemDto(
            relativePath: path,
            direction: 'push',
            bytes: BigInt.from(128),
            ok: true,
          ),
      ],
      generatedAt: '2026-12-13T12:00:00Z',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  Future<runtime_api.CloudSyncTransferResultDto> pullCloudSync({
    required String syncDir,
    String? repoId,
    required List<String> relativePaths,
  }) async {
    pulledPathBatches.add(List<String>.of(relativePaths));
    return runtime_api.CloudSyncTransferResultDto(
      repoId: diffResult.repoId,
      repoName: diffResult.repoName,
      remoteRoot: diffResult.remoteRoot,
      items: [
        for (final path in relativePaths)
          runtime_api.CloudSyncTransferItemDto(
            relativePath: path,
            direction: 'pull',
            bytes: BigInt.from(256),
            ok: true,
          ),
      ],
      generatedAt: '2026-12-13T12:00:00Z',
      source: 'live',
      status: 'ok',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

runtime_api.CloudSyncDiffResultDto _sampleDiff() {
  return runtime_api.CloudSyncDiffResultDto(
    repoId: 'repo-default',
    repoName: '我的资料库',
    remoteRoot: '/THUdo/sync',
    files: [
      runtime_api.CloudSyncFileDiffDto(
        relativePath: 'campus/preferences.json',
        status: 'modified',
        localSize: BigInt.from(512),
        remoteSize: BigInt.from(480),
        localMtime: '2026-12-13T10:00:00Z',
        remoteMtime: '2026-12-12T10:00:00Z',
        diffLines: const [
          '~ academic.selectedSemester: "2026-2027-1" -> "2026-2027-2"',
          '+ laundry.defaultBuilding: "zijing-1"',
          '- laundry.legacyKey: true',
        ],
      ),
      runtime_api.CloudSyncFileDiffDto(
        relativePath: 'campus/todos.json',
        status: 'local_only',
        localSize: BigInt.from(1024),
        localMtime: '2026-12-13T11:00:00Z',
        diffLines: const [],
      ),
      runtime_api.CloudSyncFileDiffDto(
        relativePath: 'campus/accounts/abcd1234/residence.json',
        status: 'remote_only',
        remoteSize: BigInt.from(256),
        remoteMtime: '2026-12-11T09:00:00Z',
        diffLines: const [],
      ),
      runtime_api.CloudSyncFileDiffDto(
        relativePath: 'app/preferences.json',
        status: 'same',
        localSize: BigInt.from(320),
        remoteSize: BigInt.from(320),
        localMtime: '2026-12-10T08:00:00Z',
        remoteMtime: '2026-12-10T08:00:00Z',
        diffLines: const [],
      ),
    ],
    generatedAt: '2026-12-13T12:00:00Z',
    source: 'live',
    status: 'ok',
  );
}

Widget _wrapDialog(
  _FakeCloudSyncGateway gateway, {
  _InMemoryAppSettingsStore? settingsStore,
  Future<void> Function()? onPullCompleted,
}) {
  final store = settingsStore ?? _InMemoryAppSettingsStore();
  return ProviderScope(
    overrides: [
      campusRuntimeProvider.overrideWith((ref) async => gateway),
      appSettingsStoreProvider.overrideWithValue(store),
    ],
    child: MaterialApp(
      home: FTheme(
        data: FTheme.neutral.light.touch,
        child: FToaster(
          child: Scaffold(
            body: Center(
              child: CloudSyncDialog(
                syncDirOverride: '/tmp/thudo-test-sync',
                onPullCompleted: onPullCompleted,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('CloudSyncDialog', () {
    testWidgets(
      'renders all 4 diff statuses, friendly labels, and toggles diffLines preview',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final gateway = _FakeCloudSyncGateway(diffResult: _sampleDiff());
        await tester.pumpWidget(_wrapDialog(gateway));
        await tester.pumpAndSettle();

        expect(gateway.inspectSyncDirs, ['/tmp/thudo-test-sync']);

        // Header metadata and status count chips (no internal /THUdo/sync path).
        expect(find.text('云盘资料库：我的资料库'), findsOneWidget);
        expect(find.textContaining('/THUdo/sync'), findsNothing);
        expect(find.text('有差异 1'), findsOneWidget);
        expect(find.text('仅本地 1'), findsOneWidget);
        expect(find.text('仅云盘 1'), findsOneWidget);
        expect(find.text('已同步 1'), findsOneWidget);

        // Friendly Chinese labels; internal JSON file paths are hidden.
        expect(find.text('校园偏好设置'), findsOneWidget);
        expect(find.text('campus/preferences.json'), findsNothing);
        expect(find.text('自定义待办'), findsOneWidget);
        expect(find.text('campus/todos.json'), findsNothing);
        expect(find.text('宿舍与电费绑定'), findsOneWidget);
        expect(
          find.text('campus/accounts/abcd1234/residence.json'),
          findsNothing,
        );
        expect(find.text('应用外观与小组件偏好'), findsOneWidget);
        expect(find.text('app/preferences.json'), findsNothing);

        // Expand and collapse humanized diff preview for the modified file.
        const toggleKey = ValueKey<String>(
          'cloud-sync-diff-toggle-campus/preferences.json',
        );
        const previewKey = ValueKey<String>(
          'cloud-sync-diff-preview-campus/preferences.json',
        );
        expect(find.byKey(previewKey), findsNothing);

        await tester.tap(find.byKey(toggleKey));
        await tester.pumpAndSettle();

        expect(find.byKey(previewKey), findsOneWidget);
        expect(find.text('修改'), findsOneWidget);
        expect(find.text('新增'), findsOneWidget);
        expect(find.text('移除'), findsOneWidget);
        expect(
          find.textContaining('当前学期：2026-2027-1 → 2026-2027-2', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('默认洗衣楼栋：zijing-1', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('旧版洗衣设置：开启', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('academic.selectedSemester', findRichText: true),
          findsNothing,
        );
        expect(
          find.textContaining('laundry.defaultBuilding', findRichText: true),
          findsNothing,
        );

        await tester.tap(find.byKey(toggleKey));
        await tester.pumpAndSettle();
        expect(find.byKey(previewKey), findsNothing);
      },
    );

    testWidgets(
      'selective push sends only selected local-capable files and refreshes diff',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final gateway = _FakeCloudSyncGateway(diffResult: _sampleDiff());
        await tester.pumpWidget(_wrapDialog(gateway));
        await tester.pumpAndSettle();

        // Default selection has all 3 non-same files (modified, local_only, remote_only).
        // Pushable subset = modified + local_only (2 files).
        expect(find.text('上传到云盘 (2)'), findsOneWidget);

        // Uncheck campus/todos.json so only campus/preferences.json is pushed.
        await tester.tap(
          find.byKey(const ValueKey<String>('cloud-sync-check-campus/todos.json')),
        );
        await tester.pumpAndSettle();
        expect(find.text('上传到云盘 (1)'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('cloud-sync-push-button')),
        );
        await tester.pumpAndSettle();

        expect(gateway.pushedPathBatches, [
          ['campus/preferences.json'],
        ]);
        // Diff was re-inspected after push.
        expect(gateway.inspectSyncDirs.length, 2);
      },
    );

    testWidgets(
      'selective pull sends only selected remote-capable files and invokes reload callback',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var pullReloadCount = 0;
        final gateway = _FakeCloudSyncGateway(diffResult: _sampleDiff());
        await tester.pumpWidget(
          _wrapDialog(
            gateway,
            onPullCompleted: () async {
              pullReloadCount++;
            },
          ),
        );
        await tester.pumpAndSettle();

        // Default selection has modified + local_only + remote_only.
        // Pullable subset = modified + remote_only (2 files).
        expect(find.text('从云盘拉取 (2)'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('cloud-sync-pull-button')),
        );
        await tester.pumpAndSettle();

        expect(gateway.pulledPathBatches, [
          [
            'campus/preferences.json',
            'campus/accounts/abcd1234/residence.json',
          ],
        ]);
        expect(pullReloadCount, 1);
        expect(gateway.inspectSyncDirs.length, 2);
      },
    );

    testWidgets(
      'failed push surfaces per-item error detail when top-level error is null',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final gateway = _FailingPushCloudSyncGateway(diffResult: _sampleDiff());
        await tester.pumpWidget(_wrapDialog(gateway));
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey<String>('cloud-sync-push-button')),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('上传完成：成功 0 项，失败 2 项'), findsOneWidget);
        expect(
          find.textContaining('校园偏好设置：创建云盘目录失败（HTTP 403）'),
          findsOneWidget,
        );
      },
    );
  });
}

class _FailingPushCloudSyncGateway extends _FakeCloudSyncGateway {
  _FailingPushCloudSyncGateway({required super.diffResult});

  @override
  Future<runtime_api.CloudSyncTransferResultDto> pushCloudSync({
    required String syncDir,
    String? repoId,
    required List<String> relativePaths,
  }) async {
    pushedPathBatches.add(List<String>.of(relativePaths));
    return runtime_api.CloudSyncTransferResultDto(
      repoId: diffResult.repoId,
      repoName: diffResult.repoName,
      remoteRoot: diffResult.remoteRoot,
      items: [
        for (final path in relativePaths)
          runtime_api.CloudSyncTransferItemDto(
            relativePath: path,
            direction: 'push',
            bytes: BigInt.zero,
            ok: false,
            error: '创建云盘目录失败（HTTP 403）',
          ),
      ],
      generatedAt: '2026-12-13T12:00:00Z',
      source: 'live',
      status: 'partial',
    );
  }
}
