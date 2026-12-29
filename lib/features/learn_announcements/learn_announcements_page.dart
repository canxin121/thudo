import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/gestures.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:thukit/learn.dart' as sdk;
import 'package:thukit/read.dart' as provenance;

import '../../core/core.dart';
import '../../data/thukit_failure.dart';
import '../../state/thukit_client_provider.dart';
import '../../state/thukit_learn_controller.dart';
import '../learn_files/learn_course_files_dialog.dart'
    show openSavedLearnFileOnDesktop;
import '../overview/widgets/overview_components.dart' as overview;
import '../services/widgets/service_action_views.dart';
import '../services/widgets/service_feature_frame.dart';

/// Converts only the known public Learn failure categories to UI text. Raw FFI
/// diagnostics are never rendered in the dialog.
String learnAnnouncementsErrorMessage(Object error) {
  if (error is ThuKitFailure) {
    if (error.code == 'session_expired') {
      return '网络学堂服务会话已过期，请重新建立';
    }
    if (error.code == 'session_not_established' ||
        error.code == 'unauthenticated') {
      return '网络学堂服务会话未建立，请重新建立';
    }
    return learnFailureMessage(error);
  }
  final message = error.toString();
  final normalized = message.toLowerCase();
  if (message.contains('没有网络学堂公告能力')) {
    return '网络学堂公告服务暂时不可用，请稍后重试';
  }
  if (message.contains('服务会话未建立') || message.contains('请先完成登录')) {
    return '网络学堂服务会话未建立，请重新建立';
  }
  if (message.contains('服务会话已过期')) {
    return '网络学堂服务会话已过期，请重新建立';
  }
  if (message.contains('课程列表响应未确认')) {
    return '网络学堂课程暂时无法显示，请稍后重试';
  }
  if (message.contains('公告响应未确认')) {
    return '网络学堂公告暂时无法显示，请稍后重试';
  }
  if (normalized.contains('session has expired') ||
      normalized.contains('session expired')) {
    return '网络学堂服务会话已过期，请重新建立';
  }
  if (message.contains('服务会话未建立') ||
      message.contains('请先完成登录') ||
      normalized.contains('session is not established') ||
      normalized.contains('session not established')) {
    return '网络学堂服务会话未建立，请重新建立';
  }
  if (normalized.contains('learning course') ||
      normalized.contains('learn course')) {
    return '网络学堂课程暂时无法显示，请稍后重试';
  }
  if (normalized.contains('learning announcement') ||
      normalized.contains('learn announcement')) {
    return '网络学堂公告暂时无法显示，请稍后重试';
  }
  if (normalized.contains('network') ||
      normalized.contains('transport') ||
      normalized.contains('http request failed') ||
      message.contains('网络连接失败')) {
    return '网络学堂网络连接失败，请稍后重试';
  }
  return '网络学堂公告加载失败，请稍后重试';
}

/// SDK-native view model for a Learn announcement item.
class LearnAnnouncementView {
  const LearnAnnouncementView({
    required this.courseId,
    required this.announcementId,
    required this.title,
    required this.publishedAt,
    required this.expired,
    this.publisher,
    this.content,
    this.expiresAt,
    this.read,
    this.important,
    this.favorited,
    this.attachmentName,
  });

  final String courseId;
  final String announcementId;
  final String title;
  final String? publisher;
  final String? content;
  final String publishedAt;
  final String? expiresAt;
  final bool? read;
  final bool? important;
  final bool? favorited;
  final bool expired;
  final String? attachmentName;
}

class LearnAnnouncementSpanView {
  const LearnAnnouncementSpanView({
    required this.kind,
    required this.text,
    this.url,
  });

  factory LearnAnnouncementSpanView.fromJson(Map<String, dynamic> json) =>
      LearnAnnouncementSpanView(
        kind: (json['kind'] ?? 'text').toString(),
        text: (json['text'] ?? '').toString(),
        url: json['url']?.toString(),
      );

  final String kind;
  final String text;
  final String? url;
}

class LearnAnnouncementBlockView {
  const LearnAnnouncementBlockView({
    required this.kind,
    required this.spans,
    this.imageSelector,
    this.imageAlt,
  });

  factory LearnAnnouncementBlockView.fromJson(Map<String, dynamic> json) {
    final rawSpans = json['spans'];
    final spans = rawSpans is List
        ? rawSpans
              .whereType<Map>()
              .map(
                (m) => LearnAnnouncementSpanView.fromJson(
                  Map<String, dynamic>.from(m),
                ),
              )
              .toList(growable: false)
        : const <LearnAnnouncementSpanView>[];
    return LearnAnnouncementBlockView(
      kind: (json['kind'] ?? 'paragraph').toString(),
      spans: spans,
      imageSelector: (json['image_selector'] ?? json['imageSelector'])
          ?.toString(),
      imageAlt: (json['image_alt'] ?? json['imageAlt'])?.toString(),
    );
  }

  final String kind;
  final List<LearnAnnouncementSpanView> spans;
  final String? imageSelector;
  final String? imageAlt;
}

class LearnAnnouncementAttachmentView {
  const LearnAnnouncementAttachmentView({
    required this.selector,
    required this.name,
    required this.suggestedFilename,
    this.size,
  });

  factory LearnAnnouncementAttachmentView.fromJson(Map<String, dynamic> json) =>
      LearnAnnouncementAttachmentView(
        selector: (json['selector'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        suggestedFilename:
            (json['suggested_filename'] ?? json['suggestedFilename'] ?? '')
                .toString(),
        size: json['size']?.toString(),
      );

  final String selector;
  final String name;
  final String suggestedFilename;
  final String? size;
}

class LearnAnnouncementDetailView {
  const LearnAnnouncementDetailView({
    required this.courseId,
    required this.announcementId,
    required this.blocks,
    this.attachment,
    required this.markedRead,
  });

  factory LearnAnnouncementDetailView.fromJson(Map<String, dynamic> json) {
    final rawBlocks = json['blocks'];
    final blocks = rawBlocks is List
        ? rawBlocks
              .whereType<Map>()
              .map(
                (m) => LearnAnnouncementBlockView.fromJson(
                  Map<String, dynamic>.from(m),
                ),
              )
              .toList(growable: false)
        : const <LearnAnnouncementBlockView>[];
    final rawAttachment = json['attachment'];
    final attachment = rawAttachment is Map
        ? LearnAnnouncementAttachmentView.fromJson(
            Map<String, dynamic>.from(rawAttachment),
          )
        : null;
    return LearnAnnouncementDetailView(
      courseId: (json['course_id'] ?? json['courseId'] ?? '').toString(),
      announcementId:
          (json['announcement_id'] ?? json['announcementId'] ?? '').toString(),
      blocks: blocks,
      attachment: attachment,
      markedRead: (json['marked_read'] ?? json['markedRead']) == true,
    );
  }

  final String courseId;
  final String announcementId;
  final List<LearnAnnouncementBlockView> blocks;
  final LearnAnnouncementAttachmentView? attachment;
  final bool markedRead;
}

typedef LearnAnnouncementDetailLoader =
    Future<Map<String, dynamic>> Function({
      required String courseId,
      required String announcementId,
      String? fallbackBodyHtml,
      String? fallbackAttachmentName,
    });

typedef LearnAnnouncementAttachmentDownloader =
    Future<sdk.LearnAttachmentDownload> Function({
      required String courseId,
      required String announcementId,
      required String savePath,
    });

LearnAnnouncementView _coerceAnnouncement(Object raw) {
  if (raw is LearnAnnouncementView) return raw;
  if (raw is sdk.LearnAnnouncement) {
    return LearnAnnouncementView(
      courseId: raw.courseId ?? '',
      announcementId: raw.announcementId ?? '',
      title: raw.title,
      publisher: raw.publisher,
      content: raw.content,
      publishedAt: raw.publishedAt.toUtc().toIso8601String(),
      expiresAt: raw.expiresAt?.toUtc().toIso8601String(),
      read: raw.isRead,
      important: raw.isImportant,
      favorited: raw.isFavorited,
      expired: raw.expired,
      attachmentName: raw.attachmentName,
    );
  }
  final dynamic d = raw;
  T? tryGet<T>(T? Function() fn) {
    try {
      return fn();
    } on Object {
      return null;
    }
  }

  return LearnAnnouncementView(
    courseId: tryGet(() => d.courseId as String?) ?? '',
    announcementId: tryGet(() => d.announcementId as String?) ?? '',
    title: tryGet(() => d.title as String?) ?? '',
    publisher: tryGet(() => d.publisher as String?),
    content: tryGet(() => d.content as String?),
    publishedAt: tryGet(() => d.publishedAt as String?) ?? '',
    expiresAt: tryGet(() => d.expiresAt as String?),
    read: tryGet(() => d.read as bool?),
    important: tryGet(() => d.important as bool?),
    favorited: tryGet(() => d.favorited as bool?),
    expired: tryGet(() => d.expired as bool?) ?? false,
    attachmentName: tryGet(() => d.attachmentName as String?),
  );
}

String _sdkCourseKey(sdk.LearnCourse course) {
  final code = course.code?.trim() ?? '';
  if (code.isNotEmpty) return '$code::${course.title.trim()}';
  return course.title.trim();
}

class LearnAnnouncementsDialog extends ConsumerStatefulWidget {
  const LearnAnnouncementsDialog({
    super.key,
    this.gatewayFuture,
    required this.onSessionExpired,
    this.onRequestError,
    this.initialCourseId,
    this.savePathPicker,
    this.fileOpener,
    this.p3Gateway,
    this.learnActions,
    this.detailLoader,
    this.attachmentDownloader,
    this.embedded = false,
  });

  /// Deprecated: retained only for call-site compatibility until Wave 3.
  final Object? gatewayFuture;
  final VoidCallback onSessionExpired;
  final void Function(Object error)? onRequestError;
  final String? initialCourseId;

  /// Override only for deterministic widget tests; production uses `file_selector`.
  final Future<String?> Function(String suggestedName)? savePathPicker;

  /// Override only for deterministic widget tests; production opens via host OS.
  final Future<bool> Function(String filePath)? fileOpener;

  /// Deprecated: retained only for call-site compatibility until Wave 3.
  final Object? p3Gateway;

  /// Optional `package:thukit/learn.dart` action surface for mark-read and
  /// favorite mutations (overrides provider lookup in tests).
  final ThuKitLearnActions? learnActions;

  /// Optional override for `client.learn.announcementDetail(...)` in tests.
  final LearnAnnouncementDetailLoader? detailLoader;

  /// Optional override for `client.learn.downloadAnnouncementAttachment(...)` in tests.
  final LearnAnnouncementAttachmentDownloader? attachmentDownloader;
  final bool embedded;

  @override
  ConsumerState<LearnAnnouncementsDialog> createState() =>
      _LearnAnnouncementsDialogState();
}

enum _LearnAnnouncementsPhase {
  loadingCourses,
  loadingAnnouncements,
  ready,
  emptyCourses,
  emptyAnnouncements,
  error,
}

class _LearnAnnouncementsDialogState
    extends ConsumerState<LearnAnnouncementsDialog> {
  List<sdk.LearnCourse> _courses = const [];
  String? _courseSource;
  String? _courseStatus;
  DateTime? _courseObservedAt;
  List<LearnAnnouncementView> _announcements = const [];
  String? _announcementSource;
  String? _announcementStatus;
  DateTime? _announcementObservedAt;
  String? _selectedCourseId;
  String? _errorMessage;
  String? _refreshError;
  bool _refreshing = false;
  bool _switchingCourse = false;
  _LearnAnnouncementsPhase _phase = _LearnAnnouncementsPhase.loadingCourses;
  var _generation = 0;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _filter = 'all';

  bool get _isBusy =>
      _phase == _LearnAnnouncementsPhase.loadingCourses ||
      _phase == _LearnAnnouncementsPhase.loadingAnnouncements;

  bool get _hasSessionProblem {
    final message = _errorMessage;
    return message != null &&
        (message.contains('服务会话已过期') || message.contains('服务会话未建立'));
  }

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_loadCourses);
  }

  @override
  void didUpdateWidget(covariant LearnAnnouncementsDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialCourseId != widget.initialCourseId) {
      final requested = widget.initialCourseId?.trim();
      if (requested != null && requested.isNotEmpty) {
        final matched = _findCourseForHint(_courses, requested);
        if (matched != null && _sdkCourseKey(matched) != _selectedCourseId) {
          final hasContent =
              _phase == _LearnAnnouncementsPhase.ready ||
              _phase == _LearnAnnouncementsPhase.emptyAnnouncements;
          setState(() {
            _selectedCourseId = _sdkCourseKey(matched);
            _searchCtrl.clear();
            _searchQuery = '';
            _filter = 'all';
            _errorMessage = null;
            _refreshError = null;
            if (hasContent) {
              _switchingCourse = true;
            } else {
              _phase = _LearnAnnouncementsPhase.loadingAnnouncements;
              _announcements = const [];
            }
          });
          unawaited(_loadSelectedAnnouncements(retainList: hasContent));
        }
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    _searchCtrl.dispose();
    super.dispose();
  }

  sdk.LearnCourse? _findCourseForHint(
    List<sdk.LearnCourse> courses,
    String? hint,
  ) {
    final trimmed = hint?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    for (final course in courses) {
      if (_sdkCourseKey(course) == trimmed ||
          course.code?.trim() == trimmed ||
          course.title.trim() == trimmed) {
        return course;
      }
    }
    return null;
  }

  sdk.LearnCourse? get _selectedCourse {
    final key = _selectedCourseId;
    if (key == null) return null;
    for (final course in _courses) {
      if (_sdkCourseKey(course) == key) return course;
    }
    return null;
  }

  String _pickSelectedCourseKey(
    List<sdk.LearnCourse> courses,
    String? previousKey,
  ) {
    if (courses.isEmpty) return '';
    final preferred =
        _findCourseForHint(courses, previousKey) ??
        _findCourseForHint(courses, widget.initialCourseId);
    return _sdkCourseKey(preferred ?? courses.first);
  }

  String _sourceLabel(provenance.ReadSource source) => switch (source) {
    provenance.ReadSource.live => 'live',
    provenance.ReadSource.memoryCache ||
    provenance.ReadSource.clientCache ||
    provenance.ReadSource.persistentCache => 'cache',
    provenance.ReadSource.unknown => 'live',
  };

  String _statusLabel(provenance.CacheFreshness freshness) =>
      freshness == provenance.CacheFreshness.stale ? 'stale' : 'ready';

  Future<void> _loadCourses({bool forceRefresh = false}) async {
    final generation = ++_generation;
    if (mounted) {
      setState(() {
        _phase = _LearnAnnouncementsPhase.loadingCourses;
        _courses = const [];
        _courseSource = null;
        _courseStatus = null;
        _courseObservedAt = null;
        _announcements = const [];
        _announcementSource = null;
        _announcementStatus = null;
        _announcementObservedAt = null;
        _selectedCourseId = null;
        _errorMessage = null;
        _refreshError = null;
        _refreshing = false;
      });
    }

    try {
      final read = await ref.read(thuKitLearnReadProvider.future);
      final coursesResult = await read.courses();
      if (!mounted || generation != _generation) return;
      final courses = List<sdk.LearnCourse>.unmodifiable(
        coursesResult.data.courses,
      );
      _courses = courses;
      _courseSource = _sourceLabel(coursesResult.metadata.source);
      _courseStatus = _statusLabel(coursesResult.metadata.freshness);
      _courseObservedAt = coursesResult.metadata.observedAt;
      if (courses.isEmpty) {
        setState(() => _phase = _LearnAnnouncementsPhase.emptyCourses);
        return;
      }
      _selectedCourseId = _pickSelectedCourseKey(courses, _selectedCourseId);
      setState(() {
        _phase = _LearnAnnouncementsPhase.loadingAnnouncements;
        _errorMessage = null;
      });
      await _loadSelectedAnnouncements(
        generation: generation,
        forceRefresh: forceRefresh,
      );
    } on Object catch (error) {
      _reportError(error, generation);
    }
  }

  Future<void> _loadSelectedAnnouncements({
    int? generation,
    bool forceRefresh = false,
    bool retainList = false,
  }) async {
    final course = _selectedCourse;
    if (course == null) {
      await _loadCourses(forceRefresh: forceRefresh);
      return;
    }

    final requestGeneration = generation ?? ++_generation;
    final retainExisting =
        (forceRefresh || retainList) &&
        (_phase == _LearnAnnouncementsPhase.ready ||
            _phase == _LearnAnnouncementsPhase.emptyAnnouncements);

    if (mounted) {
      if (retainExisting) {
        setState(() {
          _refreshing = true;
          _refreshError = null;
        });
      } else if (generation == null) {
        setState(() {
          _phase = _LearnAnnouncementsPhase.loadingAnnouncements;
          _announcements = const [];
          _errorMessage = null;
          _refreshError = null;
          _refreshing = false;
          _switchingCourse = false;
        });
      }
    }

    try {
      final read = await ref.read(thuKitLearnReadProvider.future);
      provenance.ReadResult<sdk.LearnAnnouncements> result;
      try {
        result = await read.announcements(course.reference);
      } on ThuKitFailure catch (error) {
        if (error.code != 'context_mismatch') rethrow;
        final refreshedCourses = await read.courses();
        if (!mounted || requestGeneration != _generation) return;
        final courses = List<sdk.LearnCourse>.unmodifiable(
          refreshedCourses.data.courses,
        );
        _courses = courses;
        _courseSource = _sourceLabel(refreshedCourses.metadata.source);
        _courseStatus = _statusLabel(refreshedCourses.metadata.freshness);
        _courseObservedAt = refreshedCourses.metadata.observedAt;
        final refreshedSelectedKey = _pickSelectedCourseKey(
          courses,
          _selectedCourseId,
        );
        _selectedCourseId = refreshedSelectedKey;
        final freshCourse = _selectedCourse;
        if (freshCourse == null) rethrow;
        result = await read.announcements(freshCourse.reference);
      }
      if (!mounted || requestGeneration != _generation) return;
      final mapped = result.data.items
          .map((item) {
            return LearnAnnouncementView(
              courseId: item.courseId ?? '',
              announcementId: item.announcementId ?? '',
              title: item.title,
              publisher: item.publisher,
              content: item.content,
              publishedAt: item.publishedAt.toUtc().toIso8601String(),
              expiresAt: item.expiresAt?.toUtc().toIso8601String(),
              read: item.isRead,
              important: item.isImportant,
              favorited: item.isFavorited,
              expired: item.expired,
              attachmentName: item.attachmentName,
            );
          })
          .toList(growable: false);
      setState(() {
        _announcements = List<LearnAnnouncementView>.unmodifiable(mapped);
        _announcementSource = _sourceLabel(result.metadata.source);
        _announcementStatus = _statusLabel(result.metadata.freshness);
        _announcementObservedAt = result.metadata.observedAt;
        _errorMessage = null;
        _refreshError = null;
        _refreshing = false;
        _switchingCourse = false;
        _phase = mapped.isEmpty
            ? _LearnAnnouncementsPhase.emptyAnnouncements
            : _LearnAnnouncementsPhase.ready;
      });
    } on Object catch (error) {
      if (retainExisting && !retainList) {
        _reportRefreshError(error, requestGeneration);
      } else {
        _reportError(error, requestGeneration);
      }
    }
  }

  void _reportError(Object error, int generation) {
    if (!mounted || generation != _generation) {
      return;
    }
    widget.onRequestError?.call(error);
    setState(() {
      _errorMessage = learnAnnouncementsErrorMessage(error);
      _refreshError = null;
      _refreshing = false;
      _switchingCourse = false;
      _phase = _LearnAnnouncementsPhase.error;
    });
  }

  void _reportRefreshError(Object error, int generation) {
    if (!mounted || generation != _generation) {
      return;
    }
    widget.onRequestError?.call(error);
    setState(() {
      _refreshError = learnAnnouncementsErrorMessage(error);
      _refreshing = false;
      _switchingCourse = false;
    });
  }

  Future<void> _selectCourse(String? courseId) async {
    if (_isBusy ||
        courseId == null ||
        courseId == _selectedCourseId) {
      return;
    }
    final hasContent =
        _phase == _LearnAnnouncementsPhase.ready ||
        _phase == _LearnAnnouncementsPhase.emptyAnnouncements;
    setState(() {
      _selectedCourseId = courseId;
      _errorMessage = null;
      _refreshError = null;
      if (hasContent) {
        _switchingCourse = true;
      } else {
        _announcements = const [];
        _phase = _LearnAnnouncementsPhase.loadingAnnouncements;
      }
    });
    await _loadSelectedAnnouncements(retainList: hasContent);
  }

  Future<void> _retry() async {
    if (_isBusy) {
      return;
    }
    if (_selectedCourse == null) {
      await _loadCourses(forceRefresh: true);
    } else {
      await _loadSelectedAnnouncements(forceRefresh: true);
    }
  }

  void _applyAnnouncementStateChange(
    String announcementId, {
    bool? read,
    bool? favorited,
  }) {
    if (!mounted || (read == null && favorited == null)) {
      return;
    }
    final index = _announcements.indexWhere(
      (item) => item.announcementId == announcementId,
    );
    if (index == -1) {
      return;
    }
    final current = _announcements[index];
    final nextRead = read ?? current.read;
    final nextFavorited = favorited ?? current.favorited;
    if (nextRead == current.read && nextFavorited == current.favorited) {
      return;
    }
    final updated = List<LearnAnnouncementView>.of(_announcements);
    updated[index] = LearnAnnouncementView(
      courseId: current.courseId,
      announcementId: current.announcementId,
      title: current.title,
      publisher: current.publisher,
      content: current.content,
      publishedAt: current.publishedAt,
      expiresAt: current.expiresAt,
      read: nextRead,
      important: current.important,
      favorited: nextFavorited,
      expired: current.expired,
      attachmentName: current.attachmentName,
    );
    setState(() {
      _announcements = List<LearnAnnouncementView>.unmodifiable(updated);
    });
  }

  Future<void> _openDetail(LearnAnnouncementView announcement) async {
    if (_isBusy) {
      return;
    }
    await showServicePage<void>(
      context: context,
      builder: (_) => LearnAnnouncementDetailDialog(
        announcement: announcement,
        source: _announcementSource,
        status: _announcementStatus,
        onStateChanged: ({bool? read, bool? favorited}) =>
            _applyAnnouncementStateChange(
              announcement.announcementId,
              read: read,
              favorited: favorited,
            ),
        onSessionExpired: widget.onSessionExpired,
        onRequestError: widget.onRequestError,
        savePathPicker: widget.savePathPicker,
        fileOpener: widget.fileOpener,
        learnActions: widget.learnActions,
        detailLoader: widget.detailLoader,
        attachmentDownloader: widget.attachmentDownloader,
      ),
    );
  }

  List<LearnAnnouncementView> get _filteredAnnouncements {
    final q = _searchQuery.trim().toLowerCase();
    return _announcements.where((item) {
      if (_filter == 'unread' && item.read != false) return false;
      if (_filter == 'important' && item.important != true) return false;
      if (q.isNotEmpty) {
        final haystack =
            '${item.title} ${item.publisher ?? ''} ${item.content ?? ''} ${item.attachmentName ?? ''}'
                .toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final showCourseSelector = !widget.embedded && _courses.isNotEmpty;
    final screen = MediaQuery.sizeOf(context);
    final dialogWidth = (screen.width * 0.90).clamp(320.0, 920.0);
    final dialogHeight = (screen.height * 0.85).clamp(400.0, 720.0);
    final isWide = widget.embedded ? screen.width >= 960 : dialogWidth >= 680;
    final unreadCount = _announcements.where((a) => a.read == false).length;
    final importantCount = _announcements
        .where((a) => a.important == true)
        .length;

    Widget buildSearchRow() => Row(
      children: [
        Expanded(
          child: ThudoTextField(
            key: const ValueKey<String>('learn-announcements-search'),
            controller: _searchCtrl,
            hint: '搜索公告标题、发布者或正文…',
            prefixIcon: const Icon(Icons.search, size: 18),
            onChanged: (value) => setState(() => _searchQuery = value),
          ),
        ),
        if (_searchQuery.isNotEmpty) ...[
          const SizedBox(width: 4),
          ThudoIconButton(
            tooltip: '清空搜索',
            icon: const Icon(Icons.close, size: 18),
            onPressed: () {
              _searchCtrl.clear();
              setState(() => _searchQuery = '');
            },
          ),
        ],
      ],
    );

    Widget buildFilterPills() => Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [
        ThudoFilterPill(
          label: '全部 (${_announcements.length})',
          selected: _filter == 'all',
          expand: false,
          onPressed: () => setState(() => _filter = 'all'),
        ),
        ThudoFilterPill(
          label: '未读 ($unreadCount)',
          selected: _filter == 'unread',
          expand: false,
          onPressed: () => setState(() => _filter = 'unread'),
        ),
        ThudoFilterPill(
          label: '重要 ($importantCount)',
          selected: _filter == 'important',
          expand: false,
          onPressed: () => setState(() => _filter = 'important'),
        ),
      ],
    );

    final actionButtons = <Widget>[
      if (_hasSessionProblem)
        _foruiButton(
          context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _isBusy
              ? null
              : () {
                  recoverServiceSession(context, widget.onSessionExpired);
                },
          child: const Text('登录'),
        ),
      if (!_isBusy &&
          (_phase == _LearnAnnouncementsPhase.ready ||
              _phase == _LearnAnnouncementsPhase.emptyAnnouncements ||
              _phase == _LearnAnnouncementsPhase.emptyCourses))
        _foruiButton(
          context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _refreshing ? null : _retry,
          prefix: _refreshing
              ? const ThudoActivityIndicator(size: 16)
              : const Icon(Icons.refresh, size: 16),
          child: Text(_refreshing ? '正在更新' : '刷新'),
        ),
      if (_phase == _LearnAnnouncementsPhase.error)
        _foruiButton(
          context,
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: _retry,
          child: const Text('重试'),
        ),
    ];

    final showToolbar =
        _phase == _LearnAnnouncementsPhase.ready && _announcements.isNotEmpty;
    final inlineEmbeddedActions =
        widget.embedded && actionButtons.isNotEmpty && isWide && showToolbar;

    final bodyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.embedded &&
            actionButtons.isNotEmpty &&
            !inlineEmbeddedActions) ...[
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              children: actionButtons,
            ),
          ),
          const SizedBox(height: 6),
        ],
        ThudoFixedProgressSlot(active: _isBusy || _refreshing),
        if (_refreshError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              _refreshError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (showCourseSelector) ...[
          ThudoSelect<String>(
            key: const ValueKey<String>('learn-announcements-course'),
            label: '课程',
            value: _selectedCourseId,
            enabled: !_isBusy,
            options: [
              for (final course in _courses)
                ThudoSelectOption<String>(
                  value: _sdkCourseKey(course),
                  label: _courseLabel(course),
                ),
            ],
            onChanged: _isBusy ? null : _selectCourse,
          ),
          if (_courseSource != null)
            ServiceReadMetadata(
              source: _courseSource,
              status: _courseStatus,
              generatedAt: _courseObservedAt,
              updating: _refreshing,
            ),
          if (_announcementSource != null)
            ServiceReadMetadata(
              key: _announcementSource == 'cache'
                  ? const ValueKey<String>(
                      'learn-announcements-cache-provenance',
                    )
                  : null,
              source: _announcementSource,
              status: _announcementStatus,
              generatedAt: _announcementObservedAt,
              error: _refreshError,
              updating: _refreshing,
            ),
          const SizedBox(height: 6),
        ],
        if (showToolbar) ...[
          if (isWide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: buildSearchRow()),
                const SizedBox(width: 8),
                buildFilterPills(),
                if (inlineEmbeddedActions) ...[
                  const SizedBox(width: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: actionButtons),
                ],
              ],
            )
          else ...[
            buildSearchRow(),
            const SizedBox(height: 6),
            buildFilterPills(),
          ],
          const SizedBox(height: 6),
        ],
        Expanded(child: _buildBody()),
      ],
    );

    if (widget.embedded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
        child: bodyColumn,
      );
    }

    return ServiceFeatureFrame(
      title: const Text('网络学堂公告'),
      content: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: bodyColumn,
      ),
      actions: [
        ...actionButtons,
        ServiceCloseButton(enabled: !_isBusy),
      ],
    );
  }

  Widget _buildBody() {
    final child = switch (_phase) {
      _LearnAnnouncementsPhase.loadingCourses ||
      _LearnAnnouncementsPhase.loadingAnnouncements => const KeyedSubtree(
        key: ValueKey<String>('learn-announcements-loading'),
        child: ThudoListSkeleton(itemCount: 5, showLeadingAccent: true),
      ),
      _LearnAnnouncementsPhase.error => KeyedSubtree(
        key: const ValueKey<String>('learn-announcements-error'),
        child: ServiceActionErrorView(
          message: _errorMessage ?? '网络学堂公告未确认，请重试',
          sessionExpired: _hasSessionProblem,
          onLogin: () =>
              recoverServiceSession(context, widget.onSessionExpired),
          onRetry: _retry,
        ),
      ),
      _LearnAnnouncementsPhase.emptyCourses => const KeyedSubtree(
        key: ValueKey<String>('learn-announcements-empty-courses'),
        child: ServiceActionEmptyView(
          title: '当前没有课程',
          message: '当前账户没有可读取公告的课程',
        ),
      ),
      _LearnAnnouncementsPhase.emptyAnnouncements => KeyedSubtree(
        key: const ValueKey<String>('learn-announcements-empty'),
        child: ThudoStaleOverlay(
          stale: _switchingCourse,
          staleOpacity: 0.9,
          child: const ServiceActionEmptyView(
            title: '当前课程暂无公告',
            message: '该课程暂无公告',
          ),
        ),
      ),
      _LearnAnnouncementsPhase.ready => KeyedSubtree(
        key: const ValueKey<String>('learn-announcements-ready'),
        child: ThudoStaleOverlay(
          stale: _switchingCourse,
          staleOpacity: 0.9,
          child: _announcementList(),
        ),
      ),
    };
    return ThudoAnimatedSwitcher(
      duration: ThudoMotion.normal,
      child: child,
    );
  }

  Widget _announcementList() {
    final visible = _filteredAnnouncements;
    if (visible.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('没有符合筛选条件的公告'),
            const SizedBox(height: 8),
            _foruiButton(
              context,
              variant: FButtonVariant.ghost,
              size: FButtonSizeVariant.sm,
              onPress: () {
                _searchCtrl.clear();
                setState(() {
                  _searchQuery = '';
                  _filter = 'all';
                });
              },
              child: const Text('重置筛选'),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _retry,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ThudoCardGrid(
          minCardWidth: 320,
          maxColumns: 3,
          gap: 10,
          equalHeights: true,
          perRowHeights: true,
          children: [
            for (final item in visible)
              _LearnAnnouncementCard(
                key: ValueKey<String>(
                  'learn-announcement-${item.announcementId}',
                ),
                announcement: item,
                enabled: !_isBusy,
                onTap: () => unawaited(_openDetail(item)),
              ),
          ],
        ),
      ),
    );
  }

  String _courseLabel(sdk.LearnCourse course) {
    final code = _trimmed(course.code);
    return code.isEmpty ? course.title : '${course.title} · $code';
  }
}

class _LearnAnnouncementCard extends StatelessWidget {
  const _LearnAnnouncementCard({
    super.key,
    required this.announcement,
    required this.enabled,
    required this.onTap,
  });

  final LearnAnnouncementView announcement;
  final bool enabled;
  final VoidCallback onTap;

  ({IconData icon, Color color}) _attachmentStyle(
    BuildContext context,
    String filename,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final lower = filename.toLowerCase();
    if (lower.endsWith('.pdf')) {
      return (icon: Icons.picture_as_pdf_outlined, color: tokens.danger);
    }
    if (lower.endsWith('.doc') || lower.endsWith('.docx')) {
      return (icon: Icons.description_outlined, color: tokens.info);
    }
    if (lower.endsWith('.xls') || lower.endsWith('.xlsx') || lower.endsWith('.csv')) {
      return (icon: Icons.table_chart_outlined, color: tokens.success);
    }
    if (lower.endsWith('.ppt') || lower.endsWith('.pptx')) {
      return (icon: Icons.slideshow_outlined, color: tokens.warning);
    }
    if (lower.endsWith('.zip') ||
        lower.endsWith('.rar') ||
        lower.endsWith('.7z') ||
        lower.endsWith('.tar') ||
        lower.endsWith('.gz')) {
      return (icon: Icons.folder_zip_outlined, color: scheme.primary);
    }
    return (icon: Icons.insert_drive_file_outlined, color: scheme.primary);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = ThudoThemeExtension.of(context);
    final unread = announcement.read == false;
    final important = announcement.important == true;
    final favorited = announcement.favorited == true;
    final rawAttachment = announcement.attachmentName;
    final hasAttachment = _hasValidAttachmentName(rawAttachment);
    final attachmentLabel = _trimmed(rawAttachment).isNotEmpty
        ? _trimmed(rawAttachment)
        : '附件';
    final leadingAccent = important
        ? tokens.danger
        : unread
        ? scheme.primary
        : null;
    final accent = important
        ? tokens.danger
        : unread
        ? scheme.primary
        : scheme.onSurfaceVariant.withValues(alpha: 0.72);
    final starColor = _favoriteStarColor(context);
    final publisher = _trimmed(announcement.publisher);
    final dateText = _formatDate(announcement.publishedAt);
    final metaLine = [
      if (publisher.isNotEmpty) publisher,
      if (dateText.isNotEmpty) dateText,
    ].join(' · ');
    final attachmentStyle = _attachmentStyle(context, attachmentLabel);

    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: overview.ThudoSurface(
        onTap: enabled ? onTap : null,
        radius: 13,
        leadingAccentColor: leadingAccent,
        leadingAccentWidth: 3.0,
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: unread || important ? 0.13 : 0.08),
                    borderRadius: ThudoRadius.small,
                  ),
                  child: SizedBox.square(
                    dimension: 34,
                    child: Icon(
                      important
                          ? Icons.priority_high_rounded
                          : unread
                          ? Icons.markunread_outlined
                          : Icons.notifications_none_outlined,
                      color: accent,
                      size: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (unread)
                            Padding(
                              padding: const EdgeInsets.only(top: 5, right: 6),
                              child: DecoratedBox(
                                key: ValueKey<String>(
                                  'learn-announcement-unread-${announcement.announcementId}',
                                ),
                                decoration: BoxDecoration(
                                  color: scheme.primary,
                                  shape: BoxShape.circle,
                                ),
                                child: const SizedBox.square(dimension: 7),
                              ),
                            ),
                          Expanded(
                            child: Text(
                              announcement.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                height: 1.3,
                                fontWeight: unread
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: unread || important
                                    ? scheme.onSurface
                                    : scheme.onSurface.withValues(alpha: 0.78),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (metaLine.isNotEmpty)
                            Expanded(
                              child: Text(
                                metaLine,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          if (important) ...[
                            const SizedBox(width: 6),
                            const ThudoStatusPill(
                              label: '重要',
                              icon: Icons.priority_high_rounded,
                              tone: ThudoStatusTone.danger,
                              compact: true,
                            ),
                          ],
                          if (announcement.expired) ...[
                            const SizedBox(width: 6),
                            const ThudoStatusPill(
                              label: '已过期',
                              icon: Icons.history_outlined,
                              tone: ThudoStatusTone.neutral,
                              compact: true,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.arrow_outward_rounded, size: 17, color: accent),
                    if (favorited) ...[
                      const SizedBox(height: 6),
                      Icon(
                        Icons.star_rounded,
                        key: ValueKey<String>(
                          'learn-announcement-favorite-${announcement.announcementId}',
                        ),
                        size: 18,
                        color: starColor,
                        semanticLabel: '已收藏',
                      ),
                    ],
                  ],
                ),
              ],
            ),
            if (hasAttachment) ...[
              const SizedBox(height: 7),
              Container(
                key: ValueKey<String>(
                  'learn-announcement-attachment-${announcement.announcementId}',
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: tokens.surfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.65),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      attachmentStyle.icon,
                      size: 16,
                      color: attachmentStyle.color,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        attachmentLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.attach_file_rounded,
                      size: 14,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LearnAnnouncementPill extends StatelessWidget {
  const _LearnAnnouncementPill({
    required this.label,
    required this.icon,
    this.color,
  });

  final String label;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: 0.1),
        borderRadius: ThudoRadius.pillRadius,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: foreground),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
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

typedef LearnAnnouncementStateChanged =
    void Function({bool? read, bool? favorited});

class LearnAnnouncementDetailDialog extends ConsumerStatefulWidget {
  const LearnAnnouncementDetailDialog({
    super.key,
    required this.announcement,
    this.source,
    this.status,
    this.runtime,
    this.detailGateway,
    this.p3Gateway,
    this.onStateChanged,
    this.onSessionExpired,
    this.onRequestError,
    this.savePathPicker,
    this.fileOpener,
    this.onBack,
    this.learnActions,
    this.detailLoader,
    this.attachmentDownloader,
  });

  /// Accepts [LearnAnnouncementView], [sdk.LearnAnnouncement], or legacy DTO.
  final Object announcement;
  final String? source;
  final String? status;

  /// Deprecated: retained only for call-site compatibility until Wave 3.
  final Object? runtime;

  /// Deprecated: retained only for call-site compatibility until Wave 3.
  final Object? detailGateway;

  /// Deprecated: retained only for call-site compatibility until Wave 3.
  final Object? p3Gateway;
  final LearnAnnouncementStateChanged? onStateChanged;
  final VoidCallback? onSessionExpired;
  final void Function(Object error)? onRequestError;

  /// Override only for deterministic widget tests; production uses `file_selector`.
  final Future<String?> Function(String suggestedName)? savePathPicker;

  /// Override only for deterministic widget tests; production opens via host OS.
  final Future<bool> Function(String filePath)? fileOpener;

  /// When rendered inline inside [LearnAnnouncementsDialog], returns to the list
  /// without stacking a nested modal dialog.
  final VoidCallback? onBack;

  /// Optional `package:thukit/learn.dart` action surface for mark-read and
  /// favorite mutations.
  final ThuKitLearnActions? learnActions;

  /// Optional override for `client.learn.announcementDetail(...)` in tests.
  final LearnAnnouncementDetailLoader? detailLoader;

  /// Optional override for `client.learn.downloadAnnouncementAttachment(...)` in tests.
  final LearnAnnouncementAttachmentDownloader? attachmentDownloader;

  @override
  ConsumerState<LearnAnnouncementDetailDialog> createState() =>
      _LearnAnnouncementDetailDialogState();
}

class _LearnAnnouncementDetailDialogState
    extends ConsumerState<LearnAnnouncementDetailDialog> {
  LearnAnnouncementDetailView? _detail;
  bool _loadingDetail = false;
  String? _detailError;
  bool _detailSessionProblem = false;
  int _detailGeneration = 0;

  bool? _read;
  bool _favorited = false;
  bool _togglingFavorite = false;
  bool _markingRead = false;
  String? _favoriteError;

  bool _downloadingAttachment = false;
  String? _downloadNotice;
  String? _downloadError;
  String? _lastSavedAttachmentPath;
  int _downloadGeneration = 0;

  LearnAnnouncementView get _announcement =>
      _coerceAnnouncement(widget.announcement);

  bool get _hasRemoteIds =>
      _announcement.courseId.trim().isNotEmpty &&
      _announcement.announcementId.trim().isNotEmpty;

  Future<ThuKitLearnActions?> _resolveLearnActions() async {
    if (widget.learnActions != null) {
      return widget.learnActions;
    }
    if (!mounted) return null;
    try {
      return await ref.read(thuKitLearnActionsProvider.future);
    } on Object {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _read = _announcement.read;
    _favorited = _announcement.favorited ?? false;
    if (_hasRemoteIds) {
      _loadingDetail = true;
      unawaited(Future<void>.microtask(_loadDetail));
    }
  }

  Future<void> _autoMarkRead() async {
    final actions = await _resolveLearnActions();
    if (actions == null || !mounted || _read == true || !_hasRemoteIds) return;
    try {
      await actions.markAnnouncementRead(
        courseId: _announcement.courseId,
        announcementId: _announcement.announcementId,
      );
      if (!mounted || _read == true) return;
      setState(() => _read = true);
      widget.onStateChanged?.call(read: true);
    } on Object {
      // Best-effort auto mark-read on detail open; never block reading.
    }
  }

  Future<void> _markAsRead() async {
    if (_markingRead || _read == true || !_hasRemoteIds) return;
    setState(() => _markingRead = true);
    try {
      final actions = await _resolveLearnActions();
      if (actions == null) {
        if (mounted) setState(() => _markingRead = false);
        return;
      }
      await actions.markAnnouncementRead(
        courseId: _announcement.courseId,
        announcementId: _announcement.announcementId,
      );
      if (!mounted) return;
      setState(() {
        _read = true;
        _markingRead = false;
      });
      widget.onStateChanged?.call(read: true);
      _showSnackBar('已标记为已读');
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted) return;
      setState(() => _markingRead = false);
      _showSnackBar(
        _announcementDetailErrorMessage(error, fallback: '标记已读失败，请重试'),
        isError: true,
      );
    }
  }

  @override
  void dispose() {
    _detailGeneration++;
    _downloadGeneration++;
    super.dispose();
  }

  Future<void> _loadDetail() async {
    if (!_hasRemoteIds) return;
    final generation = ++_detailGeneration;
    if (mounted) {
      setState(() {
        _loadingDetail = true;
        _detailError = null;
        _detailSessionProblem = false;
      });
    }
    try {
      final Map<String, dynamic> raw;
      final customLoader = widget.detailLoader;
      if (customLoader != null) {
        raw = await customLoader(
          courseId: _announcement.courseId,
          announcementId: _announcement.announcementId,
          fallbackBodyHtml: _announcement.content,
          fallbackAttachmentName: _announcement.attachmentName,
        );
      } else {
        final client = await ref.read(thuKitClientProvider.future);
        raw = await ThuKitFailure.guard(
          () => client.learn.announcementDetail(
            courseId: _announcement.courseId,
            announcementId: _announcement.announcementId,
            fallbackBodyHtml: _announcement.content,
            fallbackAttachmentName: _announcement.attachmentName,
          ),
        );
      }
      final detail = _validateAnnouncementDetail(
        LearnAnnouncementDetailView.fromJson(raw),
        courseId: _announcement.courseId,
        announcementId: _announcement.announcementId,
      );
      if (!mounted || generation != _detailGeneration) {
        return;
      }
      if (_read != true && !detail.markedRead) {
        unawaited(_autoMarkRead());
      }
      setState(() {
        _detail = detail;
        _loadingDetail = false;
        _detailError = null;
        _detailSessionProblem = false;
        if (detail.markedRead && _read != true) {
          _read = true;
        }
      });
      if (detail.markedRead) {
        widget.onStateChanged?.call(read: true);
      }
    } on Object catch (error) {
      if (!mounted || generation != _detailGeneration) {
        return;
      }
      widget.onRequestError?.call(error);
      final message = _announcementDetailErrorMessage(
        error,
        fallback: '网络学堂公告详情加载失败，请稍后重试',
      );
      setState(() {
        _loadingDetail = false;
        _detailError = message;
        _detailSessionProblem = _isSessionProblemMessage(message);
      });
    }
  }

  Future<void> _toggleFavorite() async {
    if (_togglingFavorite || !_hasRemoteIds) {
      return;
    }
    final actions = await _resolveLearnActions();
    if (actions == null) return;
    final desired = !_favorited;
    setState(() {
      _togglingFavorite = true;
      _favoriteError = null;
    });
    try {
      final confirmed = await actions.setAnnouncementFavorite(
        announcementId: _announcement.announcementId,
        favorited: desired,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _favorited = confirmed;
        _togglingFavorite = false;
        _favoriteError = null;
      });
      widget.onStateChanged?.call(favorited: confirmed);
      _showSnackBar(confirmed ? '已收藏公告' : '已取消收藏');
    } on Object catch (error) {
      widget.onRequestError?.call(error);
      if (!mounted) {
        return;
      }
      final message = _announcementDetailErrorMessage(
        error,
        fallback: '收藏状态更新失败，请重试',
      );
      setState(() {
        _togglingFavorite = false;
        _favoriteError = message;
      });
      _showSnackBar(message, isError: true);
    }
  }

  Future<void> _downloadAttachment({
    LearnAnnouncementAttachmentView? attachment,
    String? fallbackName,
  }) async {
    if (!_hasRemoteIds || _downloadingAttachment) {
      return;
    }
    final trimmedFallback = _trimmed(fallbackName);
    final suggestedName =
        attachment?.suggestedFilename ??
        (trimmedFallback.isNotEmpty
            ? trimmedFallback
            : 'announcement_attachment');
    final displayName =
        attachment?.name ??
        (trimmedFallback.isNotEmpty ? trimmedFallback : '附件');
    final generation = ++_downloadGeneration;
    var choosingLocation = true;
    setState(() {
      _downloadingAttachment = true;
      _downloadNotice = null;
      _downloadError = null;
      _lastSavedAttachmentPath = null;
    });
    try {
      final path = widget.savePathPicker != null
          ? await widget.savePathPicker!(suggestedName)
          : (await getSaveLocation(suggestedName: suggestedName))?.path;
      if (!mounted || generation != _downloadGeneration) {
        return;
      }
      if (path == null || path.trim().isEmpty) {
        setState(() => _downloadingAttachment = false);
        return;
      }
      choosingLocation = false;
      final sdk.LearnAttachmentDownload dto;
      final customDownloader = widget.attachmentDownloader;
      if (customDownloader != null) {
        dto = await customDownloader(
          courseId: _announcement.courseId,
          announcementId: _announcement.announcementId,
          savePath: path,
        );
      } else {
        final client = await ref.read(thuKitClientProvider.future);
        dto = await ThuKitFailure.guard(
          () => client.learn.downloadAnnouncementAttachment(
            courseId: _announcement.courseId,
            announcementId: _announcement.announcementId,
            savePath: path,
          ),
        );
      }
      final savedPath = dto.savePath.trim().isNotEmpty ? dto.savePath.trim() : path;
      final bytesWritten = dto.bytesWritten;
      final resolvedName = dto.fileName.trim().isNotEmpty
          ? dto.fileName.trim()
          : displayName;
      if (!mounted || generation != _downloadGeneration) {
        return;
      }
      final notice =
          '已保存附件（$resolvedName · ${_formatBytes(bytesWritten)}）';
      setState(() {
        _downloadingAttachment = false;
        _downloadNotice = notice;
        _downloadError = null;
        _lastSavedAttachmentPath = savedPath;
      });
      _showSnackBar(notice);
    } on Object catch (error) {
      if (!mounted || generation != _downloadGeneration) {
        return;
      }
      final message = choosingLocation
          ? '无法选择保存位置，请重试'
          : _announcementDetailErrorMessage(error, fallback: '附件保存失败，请稍后重试');
      widget.onRequestError?.call(
        choosingLocation ? StateError(message) : error,
      );
      setState(() {
        _downloadingAttachment = false;
        _downloadError = message;
      });
      _showSnackBar(message, isError: true);
    }
  }

  Future<void> _openSavedAttachment() async {
    final savedPath = _lastSavedAttachmentPath;
    if (savedPath == null || savedPath.isEmpty) {
      return;
    }
    final opener = widget.fileOpener ?? openSavedLearnFileOnDesktop;
    final opened = await opener(savedPath);
    if (!mounted) {
      return;
    }
    if (!opened) {
      setState(() {
        _downloadError = '无法直接拉起默认应用打开文件，请使用「复制路径」手动查看';
      });
    } else {
      setState(() {
        _downloadError = null;
      });
    }
  }

  Future<void> _copySavedAttachmentPath() async {
    final savedPath = _lastSavedAttachmentPath;
    if (savedPath == null || savedPath.isEmpty) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: savedPath));
    if (!mounted) {
      return;
    }
    _showSnackBar('已复制保存路径');
  }

  Future<void> _copyLink(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    _showSnackBar('已复制链接');
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) {
      return;
    }
    showThudoToast(context, message, isError: isError);
  }

  @override
  Widget build(BuildContext context) {
    final announcement = _announcement;
    final scheme = Theme.of(context).colorScheme;
    final starColor = _favoriteStarColor(context);
        final metadata = <String>[
      if (_trimmed(announcement.publisher).isNotEmpty)
        '发布者：${_trimmed(announcement.publisher)}',
      '发布时间：${_formatDate(announcement.publishedAt)}',
      if (_trimmed(announcement.expiresAt).isNotEmpty)
        '截止时间：${_formatDate(announcement.expiresAt!)}',
    ];

    final screen = MediaQuery.sizeOf(context);
    final dialogWidth = (screen.width * 0.90).clamp(320.0, 920.0);
    final dialogHeight = (screen.height * 0.85).clamp(400.0, 740.0);

    return ServiceFeatureFrame(
      key: const ValueKey<String>('learn-announcement-detail'),
      title: Text(announcement.title),
      actions: [
        if (widget.onBack != null)
          _foruiButton(
            context,
            key: const ValueKey<String>('learn-announcement-detail-back'),
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.sm,
            onPress: widget.onBack,
            prefix: const Icon(Icons.arrow_back, size: 16),
            child: const Text('返回列表'),
          ),
        if (_read == false && _hasRemoteIds)
          ThudoIconButton(
            key: const ValueKey<String>('learn-announcement-mark-read-button'),
            tooltip: '标记已读',
            onPressed: _markingRead ? null : _markAsRead,
            icon: _markingRead
                ? const ThudoActivityIndicator(size: 18)
                : const Icon(Icons.mark_email_read_outlined),
          ),
        if (_hasRemoteIds)
          ThudoIconButton(
            key: const ValueKey<String>('learn-announcement-favorite-button'),
            tooltip: _favorited ? '取消收藏' : '收藏公告',
            onPressed: _togglingFavorite ? null : _toggleFavorite,
            icon: _togglingFavorite
                ? const ThudoActivityIndicator(size: 18)
                : Icon(
                    _favorited
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: _favorited ? starColor : null,
                  ),
          ),
        const ServiceCloseButton(),
      ],
      content: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_read != null ||
                  announcement.important == true ||
                  announcement.expired ||
                  metadata.isNotEmpty) ...[
                ThudoSurface(
                  tone: ThudoSurfaceTone.subtle,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_read != null ||
                          announcement.important == true ||
                          announcement.expired) ...[
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (_read == true)
                              _LearnAnnouncementPill(
                                label: '已读',
                                icon: Icons.mark_email_read_outlined,
                                color: scheme.primary,
                              )
                            else if (_read == false)
                              _LearnAnnouncementPill(
                                label: '未读',
                                icon: Icons.markunread_outlined,
                                color: scheme.tertiary,
                              ),
                            if (announcement.important == true)
                              _LearnAnnouncementPill(
                                label: '重要',
                                icon: Icons.priority_high_rounded,
                                color: scheme.error,
                              ),
                            if (announcement.expired)
                              _LearnAnnouncementPill(
                                label: '已过期',
                                icon: Icons.history_outlined,
                                color: scheme.onSurfaceVariant,
                              ),
                          ],
                        ),
                        if (metadata.isNotEmpty) const SizedBox(height: 8),
                      ],
                      if (metadata.isNotEmpty)
                        Wrap(
                          spacing: 14,
                          runSpacing: 4,
                          children: [
                            for (final line in metadata)
                              Text(
                                line,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              if (_favoriteError != null) ...[
                _buildInlineErrorBanner(
                  context,
                  message: _favoriteError!,
                  onDismiss: () => setState(() => _favoriteError = null),
                ),
                const SizedBox(height: 12),
              ],
              _buildBodySection(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBodySection(BuildContext context) {
    final fallbackContent = _trimmed(_announcement.content);
    final rawFallbackAttachmentName = _trimmed(
      _announcement.attachmentName,
    );
    final fallbackAttachmentName =
        _hasValidAttachmentName(rawFallbackAttachmentName)
        ? rawFallbackAttachmentName
        : '';
    final detail = _detail;

    if (!_hasRemoteIds) {
      final missingContentMessage = widget.source == 'cache'
          ? '联网后刷新以查看公告正文。'
          : '网络学堂没有提供这条公告的正文';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('正文', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          SelectableText(
            fallbackContent.isEmpty ? missingContentMessage : fallbackContent,
            key: const ValueKey<String>('learn-announcement-content'),
          ),
          if (fallbackAttachmentName.isNotEmpty) ...[
            const SizedBox(height: 18),
            _buildAttachmentCard(
              context,
              attachment: null,
              fallbackName: fallbackAttachmentName,
              statusHint: '请从已登录的网络学堂会话打开详情以下载附件',
            ),
          ],
        ],
      );
    }

    if (_loadingDetail && detail == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            key: ValueKey<String>('learn-announcement-detail-loading'),
            padding: EdgeInsets.symmetric(vertical: 8),
            child: ThudoDetailDialogSkeleton(),
          ),
          if (fallbackAttachmentName.isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildAttachmentCard(
              context,
              attachment: null,
              fallbackName: fallbackAttachmentName,
              statusHint: '正在读取附件信息…',
              loadingMetadata: true,
            ),
          ],
        ],
      );
    }

    if (_detailError != null && detail == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildInlineErrorBanner(
            context,
            key: const ValueKey<String>('learn-announcement-detail-error'),
            message: _detailError!,
            onRetry: _loadDetail,
            onLogin: _detailSessionProblem && widget.onSessionExpired != null
                ? () => recoverServiceSession(context, widget.onSessionExpired!)
                : null,
          ),
          if (fallbackContent.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              '正文预览（详情与附件未加载）',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(
              fallbackContent,
              key: const ValueKey<String>('learn-announcement-content'),
            ),
          ],
          if (fallbackAttachmentName.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildAttachmentCard(
              context,
              attachment: null,
              fallbackName: fallbackAttachmentName,
              statusHint: '详情加载失败，点击上方重试后可下载附件',
            ),
          ],
        ],
      );
    }

    final liveDetail = detail!;
    final validAttachment = _resolveValidAnnouncementAttachment(
      liveDetail.attachment,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ThudoFixedProgressSlot(active: _loadingDetail),
        if (_detailError != null) ...[
          _buildInlineErrorBanner(
            context,
            key: const ValueKey<String>('learn-announcement-detail-error'),
            message: _detailError!,
            onRetry: _loadDetail,
            onLogin: _detailSessionProblem && widget.onSessionExpired != null
                ? () => recoverServiceSession(context, widget.onSessionExpired!)
                : null,
          ),
          const SizedBox(height: 12),
        ],
        Text('正文', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 10),
        if (liveDetail.blocks.isEmpty)
          SelectableText(
            validAttachment != null
                ? '该公告无正文文本，请查看下方附件。'
                : '网络学堂没有提供这条公告的正文',
            key: const ValueKey<String>('learn-announcement-content'),
          )
        else
          Column(
            key: const ValueKey<String>('learn-announcement-content'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < liveDetail.blocks.length; i++) ...[
                if (i > 0)
                  SizedBox(
                    height: _blockGap(
                      liveDetail.blocks[i - 1],
                      liveDetail.blocks[i],
                    ),
                  ),
                _buildBlock(context, liveDetail.blocks[i]),
              ],
            ],
          ),
        if (validAttachment != null) ...[
          const SizedBox(height: 20),
          _buildAttachmentCard(context, attachment: validAttachment),
        ],
      ],
    );
  }

  double _blockGap(
    LearnAnnouncementBlockView previous,
    LearnAnnouncementBlockView current,
  ) {
    if (previous.kind == 'list_item' && current.kind == 'list_item') {
      return 6;
    }
    if (previous.kind == 'image' || current.kind == 'image') {
      return 14;
    }
    return 12;
  }

  bool _isHeadingParagraph(LearnAnnouncementBlockView block) {
    if (block.kind != 'paragraph') return false;
    if (block.spans.any((span) => span.kind == 'link')) return false;
    final plain = block.spans.map((span) => span.text).join().trim();
    if (plain.isEmpty || plain.length > 28 || plain.contains('\n')) {
      return false;
    }
    return plain.endsWith('：') ||
        plain.endsWith(':') ||
        RegExp(r'^[一二三四五六七八九十]+[、.]').hasMatch(plain);
  }

  Widget _buildBlock(
    BuildContext context,
    LearnAnnouncementBlockView block,
  ) {
    final scheme = Theme.of(context).colorScheme;
    switch (block.kind) {
      case 'paragraph':
        return _AnnouncementRichTextBlock(
          spans: block.spans,
          onCopyLink: _copyLink,
          isHeading: _isHeadingParagraph(block),
        );
      case 'list_item':
        return Padding(
          padding: const EdgeInsets.only(left: 10, right: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1, right: 8),
                child: Text(
                  '•',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                    height: 1.6,
                  ),
                ),
              ),
              Expanded(
                child: _AnnouncementRichTextBlock(
                  spans: block.spans,
                  onCopyLink: _copyLink,
                ),
              ),
            ],
          ),
        );
      case 'image':
        final selector = block.imageSelector ?? '';
        final alt = _trimmed(block.imageAlt);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: ThudoSurface(
            key: ValueKey<String>('learn-announcement-image-$selector'),
            tone: ThudoSurfaceTone.subtle,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(Icons.image_outlined, size: 18, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    alt.isNotEmpty ? alt : '公告内嵌图片（请在网络学堂网页查看）',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildAttachmentCard(
    BuildContext context, {
    required LearnAnnouncementAttachmentView? attachment,
    String? fallbackName,
    String? statusHint,
    bool loadingMetadata = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final displayName = attachment != null
        ? (!_isPlaceholderAttachmentName(attachment.name)
              ? attachment.name.trim()
              : attachment.suggestedFilename.trim())
        : (fallbackName ?? '附件');
    final sizeText = _trimmed(attachment?.size);

    return ThudoSurface(
      key: const ValueKey<String>('learn-announcement-attachment-card'),
      tone: ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: ThudoRadius.medium,
                ),
                child: SizedBox.square(
                  dimension: 40,
                  child: Icon(
                    Icons.attach_file_rounded,
                    color: scheme.primary,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (sizeText.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        sizeText,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ] else if (statusHint != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        statusHint,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (attachment != null ||
                  (_hasRemoteIds && _trimmed(fallbackName).isNotEmpty))
                _foruiButton(
        context,
                  key: const ValueKey<String>(
                    'learn-announcement-attachment-download',
                  ),
                  variant: FButtonVariant.secondary,
                  size: FButtonSizeVariant.sm,
                  onPress: _downloadingAttachment
                      ? null
                      : () => _downloadAttachment(
                          attachment: attachment,
                          fallbackName: fallbackName,
                        ),
                  prefix: _downloadingAttachment
                      ? const ThudoActivityIndicator(size: 16)
                      : const Icon(Icons.download_rounded, size: 16),
                  child: Text(_downloadingAttachment ? '保存中…' : '下载保存'),
                )
              else if (loadingMetadata)
                const ThudoActivityIndicator(size: 18),
            ],
          ),
          if (_downloadNotice != null) ...[
            const SizedBox(height: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _downloadNotice!,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: scheme.primary),
                ),
                if (_lastSavedAttachmentPath != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _foruiButton(
                        context,
                        key: const ValueKey<String>(
                          'learn-announcement-attachment-open',
                        ),
                        variant: FButtonVariant.secondary,
                        size: FButtonSizeVariant.sm,
                        onPress: _openSavedAttachment,
                        prefix: const Icon(
                          Icons.open_in_new_rounded,
                          size: 16,
                        ),
                        child: const Text('打开文件'),
                      ),
                      _foruiButton(
                        context,
                        key: const ValueKey<String>(
                          'learn-announcement-attachment-copy-path',
                        ),
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        onPress: _copySavedAttachmentPath,
                        prefix: const Icon(Icons.copy_rounded, size: 16),
                        child: const Text('复制路径'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ],
          if (_downloadError != null) ...[
            const SizedBox(height: 10),
            Text(
              _downloadError!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInlineErrorBanner(
    BuildContext context, {
    Key? key,
    required String message,
    VoidCallback? onRetry,
    VoidCallback? onLogin,
    VoidCallback? onDismiss,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: key,
      color: scheme.errorContainer.withValues(alpha: 0.45),
      shape: RoundedRectangleBorder(
        borderRadius: ThudoRadius.medium,
        side: BorderSide(color: scheme.error.withValues(alpha: 0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 18, color: scheme.error),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ),
            if (onLogin != null) ...[
              const SizedBox(width: 6),
              _foruiButton(
        context,
                variant: FButtonVariant.ghost,
                size: FButtonSizeVariant.sm,
                onPress: onLogin,
                child: const Text('登录'),
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(width: 6),
              _foruiButton(
        context,
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                onPress: onRetry,
                prefix: const Icon(Icons.refresh, size: 16),
                child: const Text('重试'),
              ),
            ],
            if (onDismiss != null)
              ThudoIconButton(
                tooltip: '关闭提示',
                onPressed: onDismiss,
                icon: const Icon(Icons.close, size: 16),
              ),
          ],
        ),
      ),
    );
  }
}

class _AnnouncementRichTextBlock extends StatefulWidget {
  const _AnnouncementRichTextBlock({
    required this.spans,
    required this.onCopyLink,
    this.isHeading = false,
  });

  final List<LearnAnnouncementSpanView> spans;
  final ValueChanged<String> onCopyLink;
  final bool isHeading;

  @override
  State<_AnnouncementRichTextBlock> createState() =>
      _AnnouncementRichTextBlockState();
}

class _AnnouncementRichTextBlockState
    extends State<_AnnouncementRichTextBlock> {
  final List<TapGestureRecognizer> _recognizers = <TapGestureRecognizer>[];

  @override
  void initState() {
    super.initState();
    _rebuildRecognizers();
  }

  @override
  void didUpdateWidget(covariant _AnnouncementRichTextBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spans != widget.spans) {
      _rebuildRecognizers();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  void _rebuildRecognizers() {
    _disposeRecognizers();
    for (final span in widget.spans) {
      final url = span.url?.trim();
      if (span.kind == 'link' && url != null && url.isNotEmpty) {
        final recognizer = TapGestureRecognizer()
          ..onTap = () => widget.onCopyLink(url);
        _recognizers.add(recognizer);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bodyStyle = widget.isHeading
        ? theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
            height: 1.45,
            color: scheme.onSurface,
          )
        : theme.textTheme.bodyMedium?.copyWith(
            height: 1.65,
            color: scheme.onSurface,
          );
    final linkStyle = bodyStyle?.copyWith(
      color: scheme.primary,
      decoration: TextDecoration.underline,
      decorationColor: scheme.primary,
    );

    final textSpans = <InlineSpan>[];
    final linkEntries = <({String label, String url})>[];
    final seenUrls = <String>{};
    var recognizerIndex = 0;

    for (final span in widget.spans) {
      final url = span.url?.trim();
      if (span.kind == 'link' && url != null && url.isNotEmpty) {
        final recognizer = recognizerIndex < _recognizers.length
            ? _recognizers[recognizerIndex++]
            : null;
        textSpans.add(
          TextSpan(text: span.text, style: linkStyle, recognizer: recognizer),
        );
        if (seenUrls.add(url)) {
          linkEntries.add((label: span.text.trim(), url: url));
        }
      } else {
        textSpans.add(TextSpan(text: span.text));
      }
    }

    final plainText = widget.spans.map((span) => span.text).join().trim();

    String linkChipLabel(({String label, String url}) entry) {
      if (plainText == entry.url) return '复制链接';
      final isWebVpnMapped = entry.url.contains('webvpn.tsinghua.edu.cn/');
      if (isWebVpnMapped &&
          entry.label.isNotEmpty &&
          entry.label != entry.url) {
        return '复制「${entry.label}」链接';
      }
      return entry.url;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText.rich(TextSpan(style: bodyStyle, children: textSpans)),
        if (linkEntries.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in linkEntries)
                Tooltip(
                  message: '复制链接：${entry.url}',
                  child: ThudoTappable(
                    onTap: () => widget.onCopyLink(entry.url),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.08),
                        borderRadius: ThudoRadius.pillRadius,
                        border: Border.all(
                          color: scheme.primary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.link_rounded,
                            size: 14,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 5),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 360),
                            child: Text(
                              linkChipLabel(entry),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: scheme.primary),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Icon(
                            Icons.content_copy_rounded,
                            size: 12,
                            color: scheme.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

Color _favoriteStarColor(BuildContext context) {
  return Theme.of(context).brightness == Brightness.dark
      ? Colors.amber.shade400
      : Colors.amber.shade700;
}

const _knownSafeAnnouncementErrors = <String>[
  '仅学生角色支持收藏或取消收藏课程公告',
  '目标文件已存在，请另选保存位置',
  '所选保存位置无法写入，请重新选择',
  '网络学堂公告附件保存路径无效，请重新选择',
  '公告内嵌图片超过 12 MB 大小上限',
  '公告内嵌图片内容未确认，无法显示',
  '公告附件超过 512 MB 下载上限',
  '网络学堂公告附件返回内容未确认，已停止保存',
  '公告图片选择无效，请重新打开公告详情',
  '公告附件选择无效，请重新打开公告详情',
  '公告图片链接已过期，请重新打开公告详情',
  '公告附件链接已过期，请重新打开公告详情',
  '网络学堂账号会话已变更，请重新打开公告详情',
  '网络学堂账号会话未确认，请重新登录',
  '网络学堂拒绝了本次公告收藏操作',
  '网络学堂公告收藏结果未确认，请刷新后查看',
  '网络学堂公告收藏来源路径未确认，已停止操作',
  '网络学堂公告收藏网络连接失败，请稍后重试',
  '网络学堂公告收藏请求失败，请稍后重试',
  '网络学堂课程不在当前真实课程列表中',
  '网络学堂公告来源路径未确认，已停止读取',
  '网络学堂公告响应来源未确认，已停止读取',
  '网络学堂公告数据格式未确认，请稍后重试',
  '网络学堂公告网络连接失败，请稍后重试',
  '网络学堂公告请求失败，请稍后重试',
  '网络学堂资料下载结果未确认，请检查所选文件',
  '学习平台 CSRF 未确认，请重新建立会话',
];

bool _isSessionProblemMessage(String message) =>
    message.contains('服务会话已过期') ||
    message.contains('服务会话未建立') ||
    message.contains('重新建立会话') ||
    message.contains('重新登录');

String _announcementDetailErrorMessage(
  Object error, {
  required String fallback,
}) {
  final message = error.toString();
  final normalized = message.toLowerCase();
  for (final known in _knownSafeAnnouncementErrors) {
    if (message.contains(known)) {
      return known;
    }
  }
  if (normalized.contains('session has expired') ||
      normalized.contains('session expired') ||
      message.contains('服务会话已过期') ||
      message.contains('会话已过期')) {
    return '网络学堂服务会话已过期，请重新建立';
  }
  if (message.contains('服务会话未建立') ||
      message.contains('请先完成登录') ||
      normalized.contains('session is not established') ||
      normalized.contains('session not established')) {
    return '网络学堂服务会话未建立，请重新建立';
  }
  if (normalized.contains('network') ||
      normalized.contains('transport') ||
      normalized.contains('http request failed') ||
      message.contains('网络连接失败')) {
    return '网络学堂网络连接失败，请稍后重试';
  }
  return fallback;
}

LearnAnnouncementDetailView _validateAnnouncementDetail(
  LearnAnnouncementDetailView detail, {
  required String courseId,
  required String announcementId,
}) {
  if (detail.courseId.trim() != courseId.trim() ||
      detail.announcementId.trim() != announcementId.trim()) {
    throw StateError('网络学堂公告数据格式未确认，请稍后重试');
  }
  for (final block in detail.blocks) {
    if (!const {'paragraph', 'list_item', 'image'}.contains(block.kind)) {
      throw StateError('网络学堂公告数据格式未确认，请稍后重试');
    }
    if (block.kind == 'image') {
      final selector = block.imageSelector?.trim();
      if (selector == null || selector.isEmpty || !_isSafeText(selector)) {
        throw StateError('网络学堂公告数据格式未确认，请稍后重试');
      }
      final alt = block.imageAlt;
      if (alt != null && !_isSafeMultilineText(alt)) {
        throw StateError('网络学堂公告数据格式未确认，请稍后重试');
      }
    } else {
      for (final span in block.spans) {
        if (!const {'text', 'link'}.contains(span.kind)) {
          throw StateError('网络学堂公告数据格式未确认，请稍后重试');
        }
        if (!_isSafeMultilineText(span.text)) {
          throw StateError('网络学堂公告数据格式未确认，请稍后重试');
        }
        if (span.kind == 'link') {
          final url = span.url?.trim();
          if (url == null || url.isEmpty || !_isSafeAnnouncementUrl(url)) {
            throw StateError('网络学堂公告数据格式未确认，请稍后重试');
          }
        }
      }
    }
  }
  final attachment = detail.attachment;
  if (attachment != null) {
    final selector = attachment.selector.trim();
    final name = attachment.name.trim();
    final suggested = attachment.suggestedFilename.trim();
    if (suggested == '.' ||
        suggested == '..' ||
        suggested.contains(RegExp(r'[/\\]')) ||
        !_isSafeText(selector, name, suggested) ||
        (attachment.size != null && !_isSafeText(attachment.size!))) {
      throw StateError('网络学堂公告数据格式未确认，请稍后重试');
    }
  }
  return detail;
}

const Set<String> _placeholderAttachmentNames = <String>{
  '下载',
  '下载保存',
  '下载附件',
  '附件',
  '附件下载',
  '点击下载',
  '无',
  '无附件',
  '暂无',
  '暂无附件',
  'download',
  'attachment',
  'announcement_attachment',
  'none',
  'null',
  'undefined',
  '-',
  '--',
  '—',
};

final RegExp _attachmentFileExtensionPattern = RegExp(
  r'^[^./\\][^/\\]*\.[A-Za-z0-9]{1,10}$',
);

bool _isPlaceholderAttachmentName(String? raw) {
  final normalized = raw?.trim().toLowerCase() ?? '';
  if (normalized.isEmpty) {
    return true;
  }
  return _placeholderAttachmentNames.contains(normalized);
}

bool _hasValidAttachmentName(String? raw) => !_isPlaceholderAttachmentName(raw);

bool _hasAttachmentFileExtension(String filename) =>
    _attachmentFileExtensionPattern.hasMatch(filename.trim());

bool _isValidAttachmentSelector(String selector) {
  final trimmed = selector.trim();
  if (trimmed.isEmpty) {
    return false;
  }
  final lower = trimmed.toLowerCase();
  if (trimmed == '#' ||
      lower == 'null' ||
      lower == 'undefined' ||
      lower.startsWith('javascript:') ||
      lower.startsWith('data:') ||
      lower.startsWith('about:')) {
    return false;
  }
  if (trimmed.contains('://')) {
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) {
      return false;
    }
    final scheme = uri.scheme.toLowerCase();
    return scheme == 'http' || scheme == 'https';
  }
  return true;
}

LearnAnnouncementAttachmentView? _resolveValidAnnouncementAttachment(
  LearnAnnouncementAttachmentView? attachment,
) {
  if (attachment == null) {
    return null;
  }
  final selector = attachment.selector.trim();
  final name = attachment.name.trim();
  final suggested = attachment.suggestedFilename.trim();
  if (!_isValidAttachmentSelector(selector)) {
    return null;
  }
  if (suggested.isEmpty ||
      suggested == '.' ||
      suggested == '..' ||
      suggested.contains(RegExp(r'[/\\]'))) {
    return null;
  }
  if (_isPlaceholderAttachmentName(name)) {
    if (_isPlaceholderAttachmentName(suggested) ||
        !_hasAttachmentFileExtension(suggested)) {
      return null;
    }
  }
  return attachment;
}

bool _isSafeAnnouncementUrl(String url) {
  if (!_isSafeText(url)) {
    return false;
  }
  final uri = Uri.tryParse(url);
  if (uri == null) {
    return false;
  }
  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'http' || scheme == 'https') {
    return uri.host.isNotEmpty;
  }
  if (scheme == 'mailto') {
    return uri.path.trim().isNotEmpty;
  }
  return false;
}

bool _isSafeMultilineText(String value) {
  return !value.contains(
    RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]'),
  );
}

String _formatBytes(BigInt bytes) {
  final value = bytes.toDouble();
  if (value < 1024) {
    return '$bytes B';
  }
  if (value < 1024 * 1024) {
    return '${(value / 1024).toStringAsFixed(1)} KB';
  }
  return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String _trimmed(String? value) => value?.trim() ?? '';

String _formatDate(String value) {
  final parsed = DateTime.tryParse(value)?.toLocal();
  if (parsed == null) {
    return value.trim();
  }
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${parsed.year}-${twoDigits(parsed.month)}-${twoDigits(parsed.day)} '
      '${twoDigits(parsed.hour)}:${twoDigits(parsed.minute)}';
}

bool _isSafeText(String first, [String? second, String? third]) {
  return [first, second, third].whereType<String>().every(
    (value) => !value.contains(RegExp(r'[\u0000-\u001F\u007F]')),
  );
}

Widget _foruiButton(
  BuildContext context, {
  Key? key,
  required FButtonVariant variant,
  FButtonSizeVariant size = FButtonSizeVariant.sm,
  required VoidCallback? onPress,
  Widget? prefix,
  required Widget child,
}) {
  final button = FButton(
    key: key,
    variant: variant,
    size: size,
    mainAxisSize: MainAxisSize.min,
    onPress: onPress,
    prefix: prefix,
    child: child,
  );
  if (hasForuiTheme(context)) return button;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return FTheme(
    data: isDark ? FTheme.neutral.dark.touch : FTheme.neutral.light.touch,
    child: button,
  );
}
