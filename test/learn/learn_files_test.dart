import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:shuimuli/core/core.dart';
import 'package:shuimuli/data/campus_runtime.dart';
import 'package:shuimuli/features/learn_files/learn_course_files_dialog.dart';

class _Gateway implements LearnFilesRuntimeGateway {
  final calls = <String>[];
  final categoryCalls = <String>[];
  final downloadCalls = <(String, String, String)>[];
  bool fail = false;
  bool failCategories = false;
  bool expire = false;
  bool partial = false;
  bool multipleCategories = false;
  bool failDownload = false;
  Completer<LearnFileCategoryList>? pendingCategories;

  @override
  Future<LearnFileList> loadLearnFiles({required String courseId}) async {
    calls.add(courseId);
    if (expire) throw StateError('学习平台服务会话已过期，请重新建立');
    if (fail) throw StateError('网络学堂课程资料读取失败，请稍后重试');
    return LearnFileList(
      courseId: courseId,
      files: partial
          ? List.generate(
              200,
              (index) => LearnFile(
                id: 'synthetic-hash-$index',
                title: '课件 $index',
                suggestedFilename: '课件 $index.pdf',
                description: null,
                size: null,
                uploadedAt: null,
                fileType: null,
                categorySelector: null,
              ),
            )
          : [
              const LearnFile(
                id: 'synthetic-hash',
                title: '第一讲课件',
                suggestedFilename: '第一讲课件.pdf',
                description: '本周课程资料',
                size: '2 MB',
                uploadedAt: '2026-09-24 08:00',
                fileType: 'pdf',
                categorySelector: 'synthetic-category-one',
              ),
              if (multipleCategories)
                const LearnFile(
                  id: 'synthetic-hash-two',
                  title: '第二讲课件',
                  suggestedFilename: '第二讲课件.pdf',
                  description: null,
                  size: null,
                  uploadedAt: null,
                  fileType: 'pdf',
                  categorySelector: 'synthetic-category-two',
                ),
            ],
      complete: !partial,
      generatedAt: '2026-09-24T00:00:00Z',
      source: 'live',
      status: partial ? 'partial' : 'ready',
      error: partial ? '课程资料达到单次 200 条读取上限，列表可能未完整' : null,
    );
  }

  @override
  Future<LearnFileCategoryList> loadLearnFileCategories({
    required String courseId,
  }) async {
    categoryCalls.add(courseId);
    if (pendingCategories != null) return pendingCategories!.future;
    if (failCategories) {
      throw StateError('网络学堂课程资料分类请求失败，请稍后重试');
    }
    return LearnFileCategoryList(
      courseId: courseId,
      categories: const [
        LearnFileCategory(selector: 'synthetic-category-one', title: '第一单元'),
        LearnFileCategory(selector: 'synthetic-category-two', title: '第二单元'),
      ],
      generatedAt: '2026-09-24T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }

  @override
  Future<LearnFileDownload> downloadLearnFile({
    required String courseId,
    required String fileId,
    required String outputPath,
  }) async {
    downloadCalls.add((courseId, fileId, outputPath));
    if (failDownload) {
      throw StateError('目标文件已存在，请另选保存位置');
    }
    return LearnFileDownload(
      courseId: courseId,
      fileId: fileId,
      bytesWritten: BigInt.from(20),
      generatedAt: '2026-09-24T00:00:00Z',
      source: 'live',
      status: 'ready',
    );
  }
}

const _course = LearnCourse(
  courseId: 'synthetic-course',
  courseCode: null,
  title: '合成课程',
  instructor: null,
  semester: null,
);

Widget _host(
  _Gateway gateway, {
  VoidCallback? onSessionExpired,
  void Function(Object error)? onRequestError,
  Future<String?> Function(String suggestedName)? savePathPicker,
}) => MaterialApp(
  theme: ShuimuliTheme.light(),
  home: FTheme(
    data: FTheme.neutral.light.desktop,
    platform: .macOS,
    child: Scaffold(
      body: LearnCourseFilesDialog(
        course: _course,
        gateway: gateway,
        onSessionExpired: onSessionExpired ?? () {},
        onRequestError: onRequestError,
        savePathPicker: savePathPicker,
      ),
    ),
  ),
);

void main() {
  testWidgets('Learn file save uses the suggested name and selected path', (
    tester,
  ) async {
    final gateway = _Gateway();
    final suggested = <String>[];
    await tester.pumpWidget(
      _host(
        gateway,
        savePathPicker: (name) async {
          suggested.add(name);
          return '/synthetic/lecture.pdf';
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('保存 第一讲课件'));
    await tester.pumpAndSettle();
    expect(suggested, ['第一讲课件.pdf']);
    expect(gateway.downloadCalls, [
      ('synthetic-course', 'synthetic-hash', '/synthetic/lecture.pdf'),
    ]);
    expect(find.text('已保存 第一讲课件 · 20 字节'), findsOneWidget);
  });

  testWidgets('Learn file save cancellation sends no Rust download', (
    tester,
  ) async {
    final gateway = _Gateway();
    await tester.pumpWidget(_host(gateway, savePathPicker: (_) async => null));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('保存 第一讲课件'));
    await tester.pumpAndSettle();
    expect(gateway.downloadCalls, isEmpty);
    expect(find.textContaining('已保存'), findsNothing);
  });

  testWidgets('Learn file save failure stays visible for retry', (
    tester,
  ) async {
    final gateway = _Gateway()..failDownload = true;
    await tester.pumpWidget(
      _host(gateway, savePathPicker: (_) async => '/synthetic/lecture.pdf'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('保存 第一讲课件'));
    await tester.pumpAndSettle();
    expect(find.text('目标文件已存在，请另选保存位置'), findsOneWidget);
    expect(find.textContaining('已保存'), findsNothing);
    gateway.failDownload = false;
    await tester.tap(find.byTooltip('保存 第一讲课件'));
    await tester.pumpAndSettle();
    expect(find.text('已保存 第一讲课件 · 20 字节'), findsOneWidget);
  });

  test(
    'Learn file download bridge rejects a foreign or empty confirmation',
    () {
      final foreign = LearnFileDownload(
        courseId: 'another-course',
        fileId: 'synthetic-hash',
        bytesWritten: BigInt.from(20),
        generatedAt: '2026-09-24T00:00:00Z',
        source: 'live',
        status: 'ready',
      );
      expect(
        () => validateLearnFileDownload(
          foreign,
          courseId: 'synthetic-course',
          fileId: 'synthetic-hash',
        ),
        throwsStateError,
      );
      final empty = LearnFileDownload(
        courseId: 'synthetic-course',
        fileId: 'synthetic-hash',
        bytesWritten: BigInt.zero,
        generatedAt: '2026-09-24T00:00:00Z',
        source: 'live',
        status: 'ready',
      );
      expect(
        () => validateLearnFileDownload(
          empty,
          courseId: 'synthetic-course',
          fileId: 'synthetic-hash',
        ),
        throwsStateError,
      );
    },
  );

  testWidgets('Learn course files show live metadata and refresh on demand', (
    tester,
  ) async {
    final gateway = _Gateway();
    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();
    expect(find.text('合成课程'), findsOneWidget);
    expect(find.text('第一讲课件'), findsOneWidget);
    expect(find.text('2 MB · 2026-09-24 08:00 · 本周课程资料'), findsOneWidget);
    expect(gateway.calls, ['synthetic-course']);
    await tester.tap(find.text('刷新资料'));
    await tester.pumpAndSettle();
    expect(gateway.calls, ['synthetic-course', 'synthetic-course']);
  });

  testWidgets('Learn course file failures remain visible with retry', (
    tester,
  ) async {
    final gateway = _Gateway()..fail = true;
    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();
    expect(find.text('网络学堂课程资料读取失败，请稍后重试'), findsOneWidget);
    expect(find.text('本课程暂无资料'), findsNothing);
    gateway.fail = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('第一讲课件'), findsOneWidget);
  });

  testWidgets(
    'Learn course file categories filter only verified file metadata',
    (tester) async {
      final gateway = _Gateway()..multipleCategories = true;
      await tester.pumpWidget(_host(gateway));
      await tester.pumpAndSettle();
      await tester.tap(find.text('查看资料分类'));
      await tester.pumpAndSettle();
      expect(gateway.categoryCalls, ['synthetic-course']);
      expect(find.text('第一讲课件'), findsOneWidget);
      expect(find.text('第二讲课件'), findsOneWidget);
      await tester.tap(find.text('第二单元'));
      await tester.pumpAndSettle();
      expect(find.text('第一讲课件'), findsNothing);
      expect(find.text('第二讲课件'), findsOneWidget);
      await tester.tap(find.text('全部'));
      await tester.pumpAndSettle();
      expect(find.text('第一讲课件'), findsOneWidget);
    },
  );

  testWidgets('Learn category failure is visible without hiding file list', (
    tester,
  ) async {
    final gateway = _Gateway()..failCategories = true;
    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看资料分类'));
    await tester.pumpAndSettle();
    expect(find.text('网络学堂课程资料分类请求失败，请稍后重试'), findsOneWidget);
    expect(find.text('第一讲课件'), findsOneWidget);
    gateway.failCategories = false;
    await tester.tap(find.text('重试分类'));
    await tester.pumpAndSettle();
    expect(find.text('第一单元'), findsOneWidget);
  });

  testWidgets('Discarded category failure cannot overwrite a refreshed list', (
    tester,
  ) async {
    final gateway = _Gateway()
      ..pendingCategories = Completer<LearnFileCategoryList>();
    final errors = <Object>[];
    await tester.pumpWidget(_host(gateway, onRequestError: errors.add));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看资料分类'));
    await tester.pump();
    await tester.tap(find.text('刷新资料'));
    await tester.pumpAndSettle();
    gateway.pendingCategories!.completeError(
      StateError('stale category failure'),
    );
    await tester.pump();
    expect(errors, isEmpty);
    expect(find.text('第一讲课件'), findsOneWidget);
    expect(find.text('stale category failure'), findsNothing);
  });

  test(
    'Learn file list bridge rejects unproved partial and foreign course',
    () {
      const value = LearnFileList(
        courseId: 'another-course',
        files: [],
        complete: true,
        generatedAt: '2026-09-24T00:00:00Z',
        source: 'live',
        status: 'ready',
        error: null,
      );
      expect(
        () => validateLearnFileList(value, courseId: 'synthetic-course'),
        throwsStateError,
      );
      const partial = LearnFileList(
        courseId: 'synthetic-course',
        files: [],
        complete: false,
        generatedAt: '2026-09-24T00:00:00Z',
        source: 'live',
        status: 'partial',
        error: '达到 200 条上限',
      );
      expect(
        () => validateLearnFileList(partial, courseId: 'synthetic-course'),
        throwsStateError,
      );
    },
  );

  testWidgets('Learn file expiry signals session recovery', (tester) async {
    final gateway = _Gateway()..expire = true;
    var recoveryCalls = 0;
    await tester.pumpWidget(
      _host(gateway, onSessionExpired: () => recoveryCalls++),
    );
    await tester.pumpAndSettle();
    expect(recoveryCalls, 1);
    expect(find.text('学习平台服务会话已过期，请重新建立'), findsOneWidget);
    expect(find.text('本课程暂无资料'), findsNothing);
  });

  testWidgets('Learn file limit is visibly partial', (tester) async {
    final gateway = _Gateway()..partial = true;
    await tester.pumpWidget(_host(gateway));
    await tester.pumpAndSettle();
    expect(find.text('已读取 200 项 · 结果可能未完整'), findsOneWidget);
    expect(find.text('课程资料达到单次 200 条读取上限，列表可能未完整'), findsOneWidget);
    expect(find.text('课程资料 200 项 · 实时读取'), findsNothing);
  });
}
