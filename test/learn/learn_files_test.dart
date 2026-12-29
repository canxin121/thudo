import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import 'package:thudo/core/core.dart';
import 'package:thudo/data/thukit_learn_read.dart';
import 'package:thudo/features/learn_files/learn_course_files_dialog.dart';
import 'package:thudo/state/thukit_learn_controller.dart';

class _FakeCourseRef implements sdk.LearnCourseReference {
  const _FakeCourseRef(this.id);
  final String id;
}

class _FakeFileRef implements sdk.LearnCourseFileReference {
  const _FakeFileRef(this.id);
  final String id;
}

provenance.ReadMetadata _meta({
  provenance.ReadCoverage coverage = provenance.ReadCoverage.complete,
}) => provenance.ReadMetadata(
  source: provenance.ReadSource.live,
  freshness: provenance.CacheFreshness.fresh,
  observedAt: DateTime.utc(2026, 9, 24),
  coverage: coverage,
);

const _courseRef = _FakeCourseRef('synthetic-course');
const _fileRefOne = _FakeFileRef('synthetic-hash');
const _fileRefTwo = _FakeFileRef('synthetic-hash-two');

const _course = sdk.LearnCourse(
  reference: _courseRef,
  title: '合成课程',
);

class _FakeLearnRead implements ThuKitLearnRead {
  final calls = <sdk.LearnCourseReference>[];
  final categoryCalls = <sdk.LearnCourseReference>[];
  final downloadCalls = <(sdk.LearnCourseFileReference, String)>[];
  bool fail = false;
  bool failCategories = false;
  bool expire = false;
  bool partial = false;
  bool multipleCategories = false;
  bool failDownload = false;
  Completer<provenance.ReadResult<sdk.LearnCourseFileCategories>>?
  pendingCategories;

  @override
  Future<provenance.ReadResult<sdk.LearnCourseCatalog>> courses({
    provenance.ReadPolicy policy = provenance.ReadPolicy.preferFreshCache,
  }) async =>
      provenance.ReadResult(
        data: sdk.LearnCourseCatalog(
          semester: '2026-2027-1',
          courses: const [_course],
        ),
        metadata: _meta(),
      );

  @override
  Future<provenance.ReadResult<sdk.LearnCourseFiles>> files(
    sdk.LearnCourseReference course,
  ) async {
    calls.add(course);
    if (expire) throw StateError('学习平台服务会话已过期，请重新建立');
    if (fail) throw StateError('网络学堂课程资料读取失败，请稍后重试');
    final coverage = partial
        ? provenance.ReadCoverage.partialReadLimitReached
        : provenance.ReadCoverage.complete;
    return provenance.ReadResult(
      data: sdk.LearnCourseFiles(
        items: partial
            ? List.generate(
                200,
                (index) => sdk.LearnCourseFile(
                  reference: _FakeFileRef('synthetic-hash-$index'),
                  title: '课件 $index',
                  suggestedFilename: '课件 $index.pdf',
                ),
              )
            : [
                const sdk.LearnCourseFile(
                  reference: _fileRefOne,
                  title: '第一讲课件',
                  suggestedFilename: '第一讲课件.pdf',
                  description: '第一单元 · 本周课程资料',
                  sizeLabel: '2 MB',
                  uploadedAtLabel: '2026-09-24 08:00',
                  fileType: 'pdf',
                ),
                if (multipleCategories)
                  const sdk.LearnCourseFile(
                    reference: _fileRefTwo,
                    title: '第二讲课件',
                    suggestedFilename: '第二讲课件.pdf',
                    description: '第二单元',
                    fileType: 'pdf',
                  ),
              ],
        coverage: coverage,
      ),
      metadata: _meta(coverage: coverage),
    );
  }

  @override
  Future<provenance.ReadResult<sdk.LearnCourseFileCategories>> fileCategories(
    sdk.LearnCourseReference course,
  ) async {
    categoryCalls.add(course);
    if (pendingCategories != null) return pendingCategories!.future;
    if (failCategories) {
      throw StateError('网络学堂课程资料分类请求失败，请稍后重试');
    }
    return provenance.ReadResult(
      data: sdk.LearnCourseFileCategories(
        items: const [
          sdk.LearnCourseFileCategory(title: '第一单元'),
          sdk.LearnCourseFileCategory(title: '第二单元'),
        ],
      ),
      metadata: _meta(),
    );
  }

  @override
  Future<sdk.SavedLearnCourseFile> saveFile({
    required sdk.LearnCourseFileReference file,
    required String destinationPath,
  }) async {
    downloadCalls.add((file, destinationPath));
    if (failDownload) {
      throw StateError('目标文件已存在，请另选保存位置');
    }
    return sdk.SavedLearnCourseFile(bytesWritten: BigInt.from(20));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

Widget _host(
  _FakeLearnRead read, {
  VoidCallback? onSessionExpired,
  void Function(Object error)? onRequestError,
  Future<String?> Function(String suggestedName)? savePathPicker,
}) => ProviderScope(
  overrides: [thuKitLearnReadProvider.overrideWith((ref) async => read)],
  child: MaterialApp(
    theme: ThudoTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.desktop,
      platform: .macOS,
      child: Scaffold(
        body: LearnCourseFilesDialog(
          course: _course,
          onSessionExpired: onSessionExpired ?? () {},
          onRequestError: onRequestError,
          savePathPicker: savePathPicker,
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('Learn file save uses the suggested name and selected path', (
    tester,
  ) async {
    final read = _FakeLearnRead();
    final suggested = <String>[];
    await tester.pumpWidget(
      _host(
        read,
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
    expect(read.downloadCalls, [(_fileRefOne, '/synthetic/lecture.pdf')]);
    expect(find.text('已保存 第一讲课件 · 20 B'), findsOneWidget);
  });

  testWidgets('Learn file save cancellation sends no SDK download', (
    tester,
  ) async {
    final read = _FakeLearnRead();
    await tester.pumpWidget(_host(read, savePathPicker: (_) async => null));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('保存 第一讲课件'));
    await tester.pumpAndSettle();
    expect(read.downloadCalls, isEmpty);
    expect(find.textContaining('已保存'), findsNothing);
  });

  testWidgets('Learn file save failure stays visible for retry', (
    tester,
  ) async {
    final read = _FakeLearnRead()..failDownload = true;
    await tester.pumpWidget(
      _host(read, savePathPicker: (_) async => '/synthetic/lecture.pdf'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('保存 第一讲课件'));
    await tester.pumpAndSettle();
    expect(find.text('目标文件已存在，请另选保存位置'), findsOneWidget);
    expect(find.textContaining('已保存'), findsNothing);
    read.failDownload = false;
    await tester.tap(find.byTooltip('保存 第一讲课件'));
    await tester.pumpAndSettle();
    expect(find.text('已保存 第一讲课件 · 20 B'), findsOneWidget);
  });

  testWidgets('Learn course files show live metadata and refresh on demand', (
    tester,
  ) async {
    final read = _FakeLearnRead();
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();
    expect(find.text('合成课程'), findsOneWidget);
    expect(find.text('第一讲课件'), findsOneWidget);
    expect(find.text('2 MB · 2026-09-24 08:00 · 第一单元 · 本周课程资料'), findsOneWidget);
    expect(read.calls, [_courseRef]);
    await tester.tap(find.text('刷新资料'));
    await tester.pumpAndSettle();
    expect(read.calls, [_courseRef, _courseRef]);
  });

  testWidgets('Learn course file failures remain visible with retry', (
    tester,
  ) async {
    final read = _FakeLearnRead()..fail = true;
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();
    expect(find.text('网络学堂课程资料读取失败，请稍后重试'), findsOneWidget);
    read.fail = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('第一讲课件'), findsOneWidget);
  });

  testWidgets('Learn course file category filter toggles cleanly', (
    tester,
  ) async {
    final read = _FakeLearnRead()..multipleCategories = true;
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();
    expect(find.text('第一讲课件'), findsOneWidget);
    expect(find.text('第二讲课件'), findsOneWidget);
    await tester.tap(find.text('第二单元').first);
    await tester.pumpAndSettle();
    expect(find.text('第一讲课件'), findsNothing);
    expect(find.text('第二讲课件'), findsOneWidget);
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(find.text('第一讲课件'), findsOneWidget);
  });

  testWidgets('Learn category failure is visible without hiding file list', (
    tester,
  ) async {
    final read = _FakeLearnRead()..failCategories = true;
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();
    expect(find.text('网络学堂课程资料分类请求失败，请稍后重试'), findsOneWidget);
    expect(find.text('第一讲课件'), findsOneWidget);
    read.failCategories = false;
    await tester.tap(find.text('重试分类'));
    await tester.pumpAndSettle();
    expect(find.text('第一单元'), findsOneWidget);
  });

  testWidgets('Discarded category failure cannot overwrite a refreshed list', (
    tester,
  ) async {
    final staleCompleter =
        Completer<provenance.ReadResult<sdk.LearnCourseFileCategories>>();
    final read = _FakeLearnRead()..pendingCategories = staleCompleter;
    final errors = <Object>[];
    await tester.pumpWidget(_host(read, onRequestError: errors.add));
    await tester.pump();
    await tester.pump();
    read.pendingCategories = null;
    await tester.tap(find.text('刷新资料'));
    await tester.pumpAndSettle();
    staleCompleter.completeError(StateError('stale category failure'));
    await tester.pump();
    expect(errors, isEmpty);
    expect(find.text('第一讲课件'), findsOneWidget);
    expect(find.text('stale category failure'), findsNothing);
  });

  testWidgets('Learn file expiry signals session recovery', (tester) async {
    final read = _FakeLearnRead()..expire = true;
    var recoveryCalls = 0;
    await tester.pumpWidget(
      _host(read, onSessionExpired: () => recoveryCalls++),
    );
    await tester.pumpAndSettle();
    expect(recoveryCalls, 1);
    expect(find.text('学习平台服务会话已过期，请重新建立'), findsOneWidget);
    expect(find.text('本课程暂无资料'), findsNothing);
  });

  testWidgets('Learn file limit is visibly partial', (tester) async {
    final read = _FakeLearnRead()..partial = true;
    await tester.pumpWidget(_host(read));
    await tester.pumpAndSettle();
    expect(find.text('已读取 200 项 · 结果可能未完整'), findsOneWidget);
    expect(find.text('课程资料达到单次读取上限，列表可能未完整'), findsOneWidget);
    expect(find.text('课程资料 200 项 · 实时读取'), findsNothing);
  });
}
