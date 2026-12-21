import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/public_campus.dart';

import '../../core/core.dart' hide ThudoColors;
import '../../data/thukit_failure.dart';
import '../../state/thukit_client_provider.dart';
import '../overview/overview_theme.dart';
import '../overview/widgets/overview_components.dart' as overview;

const List<String> _alphabetLetters = <String>[
  'A',
  'B',
  'C',
  'D',
  'E',
  'F',
  'G',
  'H',
  'I',
  'J',
  'K',
  'L',
  'M',
  'N',
  'O',
  'P',
  'Q',
  'R',
  'S',
  'T',
  'U',
  'V',
  'W',
  'X',
  'Y',
  'Z',
];

/// Callback for opening an electronic resource link.
typedef EcollectionUrlOpener =
    Future<void> Function(
      BuildContext context, {
      required String title,
      required String url,
      String? subtitle,
    });

/// Data loader contract for [EcollectionPage], allowing live SDK calls or
/// injected fakes in widget tests without hitting the network.
abstract interface class EcollectionDataSource {
  Future<EcollectionJournalPage> listJournals({
    String? keyword,
    String? subjectId,
    String? letter,
    int pageNum = 1,
    int pageSize = 20,
  });

  Future<List<EcollectionSubject>> journalSubjects();

  Future<EcollectionDatabasePage> selectDatabasesByLetter({
    String? letter,
    String? keyword,
    String? subjectId,
    String? databaseTypeId,
    int pageNum = 1,
    int pageSize = 20,
  });

  Future<List<EcollectionDatabaseType>> databaseTypes();

  Future<EcollectionDatabaseDetail> viewDatabaseDesc(String mmsid);
}

final class _SdkEcollectionDataSource implements EcollectionDataSource {
  const _SdkEcollectionDataSource(this._readClient);

  final Future<ThuKitClient> Function() _readClient;

  @override
  Future<EcollectionJournalPage> listJournals({
    String? keyword,
    String? subjectId,
    String? letter,
    int pageNum = 1,
    int pageSize = 20,
  }) async {
    final client = await _readClient();
    return ThuKitFailure.guard(
      () => client.publicCampus.ecollectionListJournals(
        keyword: keyword,
        subjectId: subjectId,
        letter: letter,
        pageNum: pageNum,
        pageSize: pageSize,
      ),
    );
  }

  @override
  Future<List<EcollectionSubject>> journalSubjects() async {
    final client = await _readClient();
    return ThuKitFailure.guard(client.publicCampus.ecollectionJournalSubjects);
  }

  @override
  Future<EcollectionDatabasePage> selectDatabasesByLetter({
    String? letter,
    String? keyword,
    String? subjectId,
    String? databaseTypeId,
    int pageNum = 1,
    int pageSize = 20,
  }) async {
    final client = await _readClient();
    return ThuKitFailure.guard(
      () => client.publicCampus.ecollectionSelectDatabasesByLetter(
        letter: letter,
        keyword: keyword,
        subjectId: subjectId,
        databaseTypeId: databaseTypeId,
        pageNum: pageNum,
        pageSize: pageSize,
      ),
    );
  }

  @override
  Future<List<EcollectionDatabaseType>> databaseTypes() async {
    final client = await _readClient();
    return ThuKitFailure.guard(client.publicCampus.ecollectionDatabaseTypes);
  }

  @override
  Future<EcollectionDatabaseDetail> viewDatabaseDesc(String mmsid) async {
    final client = await _readClient();
    return ThuKitFailure.guard(
      () => client.publicCampus.ecollectionViewDatabaseDesc(mmsid),
    );
  }
}

/// Tsinghua Library Electronic Resources Navigation (图书馆电子资源导航).
///
/// Provides two tabs:
/// - **期刊导航** (`ecollectionListJournals`, `ecollectionJournalSubjects`)
/// - **数据库导航** (`ecollectionSelectDatabasesByLetter`,
///   `ecollectionDatabaseTypes`, `ecollectionViewDatabaseDesc`)
class EcollectionPage extends ConsumerStatefulWidget {
  const EcollectionPage({
    super.key,
    this.initialTabIndex = 0,
    this.dataSource,
    this.onOpenUrl,
  });

  final int initialTabIndex;
  final EcollectionDataSource? dataSource;
  final EcollectionUrlOpener? onOpenUrl;

  @override
  ConsumerState<EcollectionPage> createState() => _EcollectionPageState();
}

class _EcollectionPageState extends ConsumerState<EcollectionPage> {
  static const int _pageSize = 20;

  late final EcollectionDataSource _dataSource;
  final TextEditingController _journalSearchController =
      TextEditingController();
  final TextEditingController _databaseSearchController =
      TextEditingController();

  // Journal tab state
  List<EcollectionSubject> _journalSubjects = const [];
  bool _loadingJournalSubjects = true;
  Object? _journalSubjectsError;
  String? _selectedJournalSubjectId;
  String? _selectedJournalLetter;
  String _journalKeyword = '';
  int _journalPageNum = 1;
  EcollectionJournalPage? _journalPage;
  bool _loadingJournals = true;
  Object? _journalsError;
  int _journalRequestToken = 0;

  // Database tab state
  List<EcollectionDatabaseType> _databaseTypes = const [];
  bool _loadingDatabaseTypes = false;
  Object? _databaseTypesError;
  String? _selectedDatabaseTypeId;
  String? _selectedDatabaseLetter;
  String _databaseKeyword = '';
  int _databasePageNum = 1;
  EcollectionDatabasePage? _databasePage;
  bool _loadingDatabases = false;
  bool _databasesInitialized = false;
  Object? _databasesError;
  int _databaseRequestToken = 0;

  @override
  void initState() {
    super.initState();
    _dataSource =
        widget.dataSource ??
        _SdkEcollectionDataSource(
          () => ref.read(thuKitClientProvider.future),
        );
    final initialTab = widget.initialTabIndex.clamp(0, 1).toInt();
    unawaited(_loadJournalTab());
    if (initialTab == 1) {
      unawaited(_ensureDatabasesLoaded());
    }
  }

  @override
  void dispose() {
    _journalSearchController.dispose();
    _databaseSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadJournalTab() async {
    await Future.wait<void>([
      _loadJournalSubjects(),
      _loadJournals(pageNum: 1),
    ]);
  }

  Future<void> _ensureDatabasesLoaded() async {
    if (_databasesInitialized) return;
    _databasesInitialized = true;
    await Future.wait<void>([
      _loadDatabaseTypes(),
      _loadDatabases(pageNum: 1),
    ]);
  }

  Future<void> _loadAll() async {
    final futures = <Future<void>>[
      _loadJournalSubjects(),
      _loadJournals(pageNum: 1),
    ];
    if (_databasesInitialized) {
      futures.addAll([
        _loadDatabaseTypes(),
        _loadDatabases(pageNum: 1),
      ]);
    }
    await Future.wait<void>(futures);
  }

  Future<void> _loadJournalSubjects() async {
    if (mounted) {
      setState(() {
        _loadingJournalSubjects = true;
        _journalSubjectsError = null;
      });
    }
    try {
      final subjects = await _dataSource.journalSubjects();
      if (!mounted) return;
      setState(() {
        _journalSubjects = subjects;
        _loadingJournalSubjects = false;
        _journalSubjectsError = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingJournalSubjects = false;
        _journalSubjectsError = error;
      });
    }
  }

  Future<void> _loadJournals({required int pageNum}) async {
    final token = ++_journalRequestToken;
    if (mounted) {
      setState(() {
        _loadingJournals = true;
        _journalsError = null;
        _journalPageNum = pageNum;
      });
    }
    final trimmedKeyword = _journalKeyword.trim();
    try {
      final page = await _dataSource.listJournals(
        keyword: trimmedKeyword.isEmpty ? null : trimmedKeyword,
        subjectId: _selectedJournalSubjectId,
        letter: _selectedJournalLetter,
        pageNum: pageNum,
        pageSize: _pageSize,
      );
      if (!mounted || token != _journalRequestToken) return;
      setState(() {
        _journalPage = page;
        _loadingJournals = false;
      });
    } catch (error) {
      if (!mounted || token != _journalRequestToken) return;
      setState(() {
        _journalsError = error;
        _loadingJournals = false;
      });
    }
  }

  Future<void> _loadDatabaseTypes() async {
    if (mounted) {
      setState(() {
        _loadingDatabaseTypes = true;
        _databaseTypesError = null;
      });
    }
    try {
      final types = await _dataSource.databaseTypes();
      if (!mounted) return;
      setState(() {
        _databaseTypes = types;
        _loadingDatabaseTypes = false;
        _databaseTypesError = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingDatabaseTypes = false;
        _databaseTypesError = error;
      });
    }
  }

  Future<void> _loadDatabases({required int pageNum}) async {
    final token = ++_databaseRequestToken;
    if (mounted) {
      setState(() {
        _loadingDatabases = true;
        _databasesError = null;
        _databasePageNum = pageNum;
      });
    }
    final trimmedKeyword = _databaseKeyword.trim();
    try {
      final page = await _dataSource.selectDatabasesByLetter(
        letter: _selectedDatabaseLetter,
        keyword: trimmedKeyword.isEmpty ? null : trimmedKeyword,
        databaseTypeId: _selectedDatabaseTypeId,
        pageNum: pageNum,
        pageSize: _pageSize,
      );
      if (!mounted || token != _databaseRequestToken) return;
      setState(() {
        _databasePage = page;
        _loadingDatabases = false;
      });
    } catch (error) {
      if (!mounted || token != _databaseRequestToken) return;
      setState(() {
        _databasesError = error;
        _loadingDatabases = false;
      });
    }
  }

  Future<void> _openUrl({
    required String title,
    required String url,
    String? subtitle,
  }) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      showThudoToast(context, '该资源暂无直达链接');
      return;
    }
    final opener = widget.onOpenUrl;
    if (opener != null) {
      await opener(context, title: title, url: trimmed, subtitle: subtitle);
      return;
    }
    await openAuthenticatedWebView(
      context,
      title: title,
      url: trimmed,
      subtitle: subtitle,
    );
  }

  Future<void> _showDatabaseDetailModal(
    EcollectionDatabaseSummary summary,
  ) async {
    await showThudoDialog<void>(
      context: context,
      builder: (dialogContext) => _DatabaseDetailDialog(
        summary: summary,
        loader: () => _dataSource.viewDatabaseDesc(summary.mmsid),
        onOpenUrl: (title, url, subtitle) {
          Navigator.of(dialogContext).pop();
          unawaited(_openUrl(title: title, url: url, subtitle: subtitle));
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ThudoPageScaffold(
      title: const Text('图书馆电子资源导航'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: () => unawaited(_loadAll()),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: Column(
        children: [
          Expanded(
            child: ThudoTabs(
              initialIndex: widget.initialTabIndex.clamp(0, 1).toInt(),
              scrollable: false,
              expands: true,
              onChanged: (index) {
                if (index == 1) {
                  unawaited(_ensureDatabasesLoaded());
                }
              },
              tabs: [
                ThudoTabItem(
                  label: '期刊导航',
                  child: _buildJournalsTab(context),
                ),
                ThudoTabItem(
                  label: '数据库导航',
                  child: _buildDatabasesTab(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildJournalsTab(BuildContext context) {
    final colors = ThudoColors.of(context);
    final page = _journalPage;
    final items = page?.items ?? const <EcollectionJournalItem>[];
    final total = page?.total ?? 0;
    final totalPages = total == 0 ? 1 : ((total - 1) ~/ _pageSize) + 1;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: RefreshIndicator(
          onRefresh: () => _loadJournals(pageNum: _journalPageNum),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: [
              ThudoFixedProgressSlot(active: _loadingJournals),
              const SizedBox(height: 6),
              ThudoSurface(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: ThudoTextField(
                          key: const Key('ecollection_journal_search_field'),
                          controller: _journalSearchController,
                          hint: '搜索期刊名称、ISSN 或出版商',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 18,
                          ),
                          suffixIcon: _journalKeyword.isEmpty
                              ? null
                              : ThudoIconButton(
                                  tooltip: '清空搜索',
                                  onPressed: () {
                                    _journalSearchController.clear();
                                    setState(() => _journalKeyword = '');
                                    unawaited(_loadJournals(pageNum: 1));
                                  },
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                  ),
                                ),
                          onChanged: (value) =>
                              setState(() => _journalKeyword = value),
                          onSubmitted: (_) =>
                              unawaited(_loadJournals(pageNum: 1)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ThudoButton(
                        key: const Key('ecollection_journal_search_button'),
                        size: FButtonSizeVariant.sm,
                        onPress: () => unawaited(_loadJournals(pageNum: 1)),
                        child: const Text('检索'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _LetterQuickBar(
                    keyPrefix: 'journal_letter',
                    selectedLetter: _selectedJournalLetter,
                    onSelect: (letter) {
                      setState(() => _selectedJournalLetter = letter);
                      unawaited(_loadJournals(pageNum: 1));
                    },
                  ),
                  if (_journalSubjects.isNotEmpty ||
                      _loadingJournalSubjects ||
                      _journalSubjectsError != null) ...[
                    const SizedBox(height: 7),
                    if (_loadingJournalSubjects && _journalSubjects.isEmpty)
                      Text(
                        '正在加载学科分类…',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: colors.muted),
                      )
                    else if (_journalSubjectsError != null &&
                        _journalSubjects.isEmpty)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '学科分类加载失败：${thuKitErrorMessage(_journalSubjectsError!)}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ThudoButton(
                            key: const Key('ecollection_retry_journal_subjects'),
                            variant: FButtonVariant.ghost,
                            size: FButtonSizeVariant.sm,
                            onPress: () => unawaited(_loadJournalSubjects()),
                            child: const Text('重试'),
                          ),
                        ],
                      )
                    else
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ThudoFilterPill(
                            label: '全部学科',
                            selected: _selectedJournalSubjectId == null,
                            expand: false,
                            onPressed: () {
                              setState(
                                () => _selectedJournalSubjectId = null,
                              );
                              unawaited(_loadJournals(pageNum: 1));
                            },
                          ),
                          for (final subject in _journalSubjects)
                            ThudoFilterPill(
                              label: subject.count != null
                                  ? '${subject.name} (${subject.count})'
                                  : subject.name,
                              selected: _selectedJournalSubjectId == subject.id,
                              expand: false,
                              onPressed: () {
                                setState(() {
                                  _selectedJournalSubjectId =
                                      _selectedJournalSubjectId == subject.id
                                      ? null
                                      : subject.id;
                                });
                                unawaited(_loadJournals(pageNum: 1));
                              },
                            ),
                        ],
                      ),
                  ],
                  if (!_loadingJournals && _journalsError == null) ...[
                    const SizedBox(height: 6),
                    Text(
                      '共 $total 种电子期刊 · 第 $_journalPageNum / $totalPages 页',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (_loadingJournals && items.isEmpty)
              const ThudoListSkeleton(itemCount: 5, dense: true)
            else if (_journalsError != null && items.isEmpty)
              _ErrorCard(
                message: '电子期刊加载失败：${thuKitErrorMessage(_journalsError!)}',
                onRetry: () =>
                    unawaited(_loadJournals(pageNum: _journalPageNum)),
              )
            else if (items.isEmpty)
              const _StatusCard(
                icon: Icons.search_off_rounded,
                title: '未找到匹配的电子期刊',
                subtitle: '请调整检索关键词、首字母或学科筛选条件。',
              )
            else
              Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final journal in items) ...[
                      _JournalCard(
                        journal: journal,
                        onOpen:
                            journal.url == null || journal.url!.trim().isEmpty
                            ? null
                            : () => unawaited(
                                _openUrl(
                                  title: journal.title,
                                  url: journal.url!,
                                  subtitle:
                                      journal.publisher ?? journal.subject,
                                ),
                              ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (totalPages > 1)
                      _PaginationBar(
                        pageNum: _journalPageNum,
                        totalPages: totalPages,
                        onPageChanged: (nextPage) =>
                            unawaited(_loadJournals(pageNum: nextPage)),
                      ),
                  ],
                ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildDatabasesTab(BuildContext context) {
    final colors = ThudoColors.of(context);
    final page = _databasePage;
    final items = page?.items ?? const <EcollectionDatabaseSummary>[];
    final total = page?.total ?? 0;
    final totalPages = total == 0 ? 1 : ((total - 1) ~/ _pageSize) + 1;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: RefreshIndicator(
          onRefresh: () => _loadDatabases(pageNum: _databasePageNum),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: [
              ThudoFixedProgressSlot(active: _loadingDatabases),
              const SizedBox(height: 6),
              ThudoSurface(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: ThudoTextField(
                          key: const Key('ecollection_database_search_field'),
                          controller: _databaseSearchController,
                          hint: '搜索数据库名称、英文名或简介',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 18,
                          ),
                          suffixIcon: _databaseKeyword.isEmpty
                              ? null
                              : ThudoIconButton(
                                  tooltip: '清空搜索',
                                  onPressed: () {
                                    _databaseSearchController.clear();
                                    setState(() => _databaseKeyword = '');
                                    unawaited(_loadDatabases(pageNum: 1));
                                  },
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                  ),
                                ),
                          onChanged: (value) =>
                              setState(() => _databaseKeyword = value),
                          onSubmitted: (_) =>
                              unawaited(_loadDatabases(pageNum: 1)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ThudoButton(
                        key: const Key('ecollection_database_search_button'),
                        size: FButtonSizeVariant.sm,
                        onPress: () => unawaited(_loadDatabases(pageNum: 1)),
                        child: const Text('检索'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _LetterQuickBar(
                    keyPrefix: 'db_letter',
                    selectedLetter: _selectedDatabaseLetter,
                    onSelect: (letter) {
                      setState(() => _selectedDatabaseLetter = letter);
                      unawaited(_loadDatabases(pageNum: 1));
                    },
                  ),
                  if (_databaseTypes.isNotEmpty ||
                      _loadingDatabaseTypes ||
                      _databaseTypesError != null) ...[
                    const SizedBox(height: 7),
                    if (_loadingDatabaseTypes && _databaseTypes.isEmpty)
                      Text(
                        '正在加载数据库类型…',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: colors.muted),
                      )
                    else if (_databaseTypesError != null &&
                        _databaseTypes.isEmpty)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '数据库类型加载失败：${thuKitErrorMessage(_databaseTypesError!)}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ThudoButton(
                            key: const Key('ecollection_retry_database_types'),
                            variant: FButtonVariant.ghost,
                            size: FButtonSizeVariant.sm,
                            onPress: () => unawaited(_loadDatabaseTypes()),
                            child: const Text('重试'),
                          ),
                        ],
                      )
                    else
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ThudoFilterPill(
                            label: '全部类型',
                            selected: _selectedDatabaseTypeId == null,
                            expand: false,
                            onPressed: () {
                              setState(
                                () => _selectedDatabaseTypeId = null,
                              );
                              unawaited(_loadDatabases(pageNum: 1));
                            },
                          ),
                          for (final type in _databaseTypes)
                            ThudoFilterPill(
                              label: type.count != null
                                  ? '${type.name} (${type.count})'
                                  : type.name,
                              selected: _selectedDatabaseTypeId == type.id,
                              expand: false,
                              onPressed: () {
                                setState(() {
                                  _selectedDatabaseTypeId =
                                      _selectedDatabaseTypeId == type.id
                                      ? null
                                      : type.id;
                                });
                                unawaited(_loadDatabases(pageNum: 1));
                              },
                            ),
                        ],
                      ),
                  ],
                  if (!_loadingDatabases && _databasesError == null) ...[
                    const SizedBox(height: 6),
                    Text(
                      '共 $total 个电子数据库 · 第 $_databasePageNum / $totalPages 页',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: colors.muted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (_loadingDatabases && items.isEmpty)
              const ThudoListSkeleton(itemCount: 5, dense: true)
            else if (_databasesError != null && items.isEmpty)
              _ErrorCard(
                message: '数据库导航加载失败：${thuKitErrorMessage(_databasesError!)}',
                onRetry: () =>
                    unawaited(_loadDatabases(pageNum: _databasePageNum)),
              )
            else if (items.isEmpty)
              const _StatusCard(
                icon: Icons.search_off_rounded,
                title: '未找到匹配的数据库',
                subtitle: '请切换 A–Z 首字母、数据库类型或检索关键词。',
              )
            else
              Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final db in items) ...[
                      _DatabaseCard(
                        database: db,
                        onViewDetail: () =>
                            unawaited(_showDatabaseDetailModal(db)),
                        onOpen:
                            db.accessUrl == null ||
                                db.accessUrl!.trim().isEmpty
                            ? null
                            : () => unawaited(
                                _openUrl(
                                  title: db.title,
                                  url: db.accessUrl!,
                                  subtitle: db.databaseType ?? db.subject,
                                ),
                              ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (totalPages > 1)
                      _PaginationBar(
                        pageNum: _databasePageNum,
                        totalPages: totalPages,
                        onPageChanged: (nextPage) =>
                            unawaited(_loadDatabases(pageNum: nextPage)),
                      ),
                  ],
                ),
          ],
        ),
        ),
      ),
    );
  }
}

class _LetterQuickBar extends StatelessWidget {
  const _LetterQuickBar({
    required this.keyPrefix,
    required this.selectedLetter,
    required this.onSelect,
  });

  final String keyPrefix;
  final String? selectedLetter;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        _LetterCapsule(
          key: Key('${keyPrefix}_ALL'),
          label: '全部',
          selected: selectedLetter == null,
          isWide: true,
          onTap: () => onSelect(null),
        ),
        for (final letter in _alphabetLetters)
          _LetterCapsule(
            key: Key('${keyPrefix}_$letter'),
            label: letter,
            selected: selectedLetter == letter,
            onTap: () => onSelect(selectedLetter == letter ? null : letter),
          ),
      ],
    );
  }
}

class _LetterCapsule extends StatelessWidget {
  const _LetterCapsule({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.isWide = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool isWide;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: ThudoMotion.durationOf(context, ThudoMotion.fast),
          curve: ThudoMotion.standard,
          constraints: BoxConstraints(
            minWidth: isWide ? 42 : 28,
            minHeight: 26,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: isWide ? 10 : 7,
            vertical: 4,
          ),
          decoration: BoxDecoration(
            color: selected
                ? colors.primary
                : colors.surfaceSubtle.withValues(alpha: isDark ? 0.65 : 0.9),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? colors.primary
                  : colors.border.withValues(alpha: 0.40),
              width: 0.75,
            ),
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              maxLines: 1,
              style: theme.textTheme.labelSmall?.copyWith(
                color: selected ? Colors.white : colors.ink,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                height: 1.1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _JournalCard extends StatelessWidget {
  const _JournalCard({
    required this.journal,
    this.onOpen,
  });

  final EcollectionJournalItem journal;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final theme = Theme.of(context);
    final isOpenAccess = journal.openAccess == true;
    final accentColor = isOpenAccess ? tokens.success : colors.primary;
    final publisher = journal.publisher?.trim() ?? '';
    final issn = journal.issn?.trim() ?? '';
    final eissn = journal.eissn?.trim() ?? '';
    final coverage = journal.coverage?.trim() ?? '';
    final subject = journal.subject?.trim() ?? '';
    final language = journal.language?.trim() ?? '';
    final hasMeta =
        publisher.isNotEmpty ||
        issn.isNotEmpty ||
        eissn.isNotEmpty ||
        coverage.isNotEmpty;

    return overview.ThudoSurface(
      leadingAccentColor: accentColor,
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  journal.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.ink,
                  ),
                ),
              ),
              if (onOpen != null) ...[
                const SizedBox(width: 8),
                ThudoButton(
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.xs,
                  prefix: const Icon(Icons.open_in_new_rounded, size: 13),
                  onPress: onOpen,
                  child: const Text('直达'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              ThudoStatusPill(
                icon: isOpenAccess
                    ? Icons.lock_open_rounded
                    : Icons.school_outlined,
                label: isOpenAccess ? 'OA 开放获取' : '电子期刊',
                tone: isOpenAccess
                    ? ThudoStatusTone.success
                    : ThudoStatusTone.primary,
                compact: true,
              ),
              if (subject.isNotEmpty)
                ThudoStatusPill(
                  icon: Icons.category_outlined,
                  label: subject,
                  tone: ThudoStatusTone.info,
                  compact: true,
                ),
              if (language.isNotEmpty)
                ThudoStatusPill(
                  icon: Icons.translate_rounded,
                  label: language,
                  tone: ThudoStatusTone.neutral,
                  compact: true,
                ),
            ],
          ),
          if (hasMeta) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 5,
              children: [
                if (publisher.isNotEmpty)
                  _CompactMetaItem(
                    icon: Icons.business_outlined,
                    label: publisher,
                  ),
                if (issn.isNotEmpty)
                  _CompactMetaItem(
                    icon: Icons.tag_rounded,
                    label: 'ISSN $issn',
                  ),
                if (eissn.isNotEmpty)
                  _CompactMetaItem(
                    icon: Icons.qr_code_2_rounded,
                    label: 'eISSN $eissn',
                  ),
                if (coverage.isNotEmpty)
                  _CompactMetaItem(
                    icon: Icons.date_range_outlined,
                    label: coverage,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DatabaseCard extends StatelessWidget {
  const _DatabaseCard({
    required this.database,
    required this.onViewDetail,
    this.onOpen,
  });

  final EcollectionDatabaseSummary database;
  final VoidCallback onViewDetail;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final letter = database.letter?.trim() ?? '';
    final databaseType = database.databaseType?.trim() ?? '';
    final subject = database.subject?.trim() ?? '';
    final language = database.language?.trim() ?? '';
    final brief = database.brief?.trim() ?? '';
    final titleEn = database.titleEn?.trim() ?? '';
    final accentColor = onOpen != null ? colors.primary : tokens.info;

    return overview.ThudoSurface(
      leadingAccentColor: accentColor,
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: isDark ? 0.20 : 0.11),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: accentColor.withValues(alpha: isDark ? 0.34 : 0.20),
                    width: 0.75,
                  ),
                ),
                child: letter.isNotEmpty
                    ? Text(
                        letter,
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: accentColor,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : Icon(
                        Icons.storage_rounded,
                        size: 18,
                        color: accentColor,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      database.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    if (titleEn.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        titleEn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              if (databaseType.isNotEmpty)
                ThudoStatusPill(
                  icon: Icons.layers_outlined,
                  label: databaseType,
                  tone: ThudoStatusTone.primary,
                  compact: true,
                ),
              if (onOpen != null)
                const ThudoStatusPill(
                  icon: Icons.public_rounded,
                  label: '在线访问',
                  tone: ThudoStatusTone.success,
                  compact: true,
                ),
              if (subject.isNotEmpty)
                ThudoStatusPill(
                  icon: Icons.menu_book_outlined,
                  label: subject,
                  tone: ThudoStatusTone.info,
                  compact: true,
                ),
              if (language.isNotEmpty)
                ThudoStatusPill(
                  icon: Icons.translate_rounded,
                  label: language,
                  tone: ThudoStatusTone.neutral,
                  compact: true,
                ),
            ],
          ),
          if (brief.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              brief,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.muted,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 6,
              children: [
                ThudoButton(
                  key: Key('db_detail_${database.mmsid}'),
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.xs,
                  mainAxisSize: MainAxisSize.min,
                  prefix: const Icon(Icons.info_outline_rounded, size: 14),
                  onPress: onViewDetail,
                  child: const Text('简介'),
                ),
                if (onOpen != null)
                  ThudoButton(
                    key: Key('db_open_${database.mmsid}'),
                    variant: FButtonVariant.primary,
                    size: FButtonSizeVariant.xs,
                    mainAxisSize: MainAxisSize.min,
                    prefix: const Icon(Icons.open_in_new_rounded, size: 14),
                    onPress: onOpen,
                    child: const Text('访问'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactMetaItem extends StatelessWidget {
  const _CompactMetaItem({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: colors.muted),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.muted,
            ),
          ),
        ),
      ],
    );
  }
}

class _DatabaseDetailDialog extends StatefulWidget {
  const _DatabaseDetailDialog({
    required this.summary,
    required this.loader,
    required this.onOpenUrl,
  });

  final EcollectionDatabaseSummary summary;
  final Future<EcollectionDatabaseDetail> Function() loader;
  final void Function(String title, String url, String? subtitle) onOpenUrl;

  @override
  State<_DatabaseDetailDialog> createState() => _DatabaseDetailDialogState();
}

class _DatabaseDetailDialogState extends State<_DatabaseDetailDialog> {
  EcollectionDatabaseDetail? _detail;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await widget.loader();
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    final detail = _detail;
    final accessUrl = detail?.accessUrl ?? widget.summary.accessUrl;
    final offCampusUrl = detail?.offCampusUrl;

    final screenSize = MediaQuery.sizeOf(context);
    final dialogMaxWidth = (screenSize.width - 32).clamp(280.0, 560.0);
    final dialogMinWidth = (screenSize.width - 32).clamp(260.0, 320.0);
    final bodyMaxHeight = (screenSize.height * 0.62).clamp(240.0, 520.0);

    return ThudoDialog(
      title: Text(detail?.title ?? widget.summary.title),
      subtitle:
          (detail?.titleEn ?? widget.summary.titleEn)?.trim().isNotEmpty == true
          ? Text((detail?.titleEn ?? widget.summary.titleEn)!.trim())
          : null,
      constraints: BoxConstraints(
        minWidth: dialogMinWidth,
        maxWidth: dialogMaxWidth,
      ),
      body: _loading
          ? const ThudoDetailDialogSkeleton(minHeight: 160)
          : _error != null
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '无法加载数据库详情：${thuKitErrorMessage(_error!)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.danger,
                  ),
                ),
                const SizedBox(height: 12),
                ThudoButton(
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  onPress: () => unawaited(_load()),
                  child: const Text('重试'),
                ),
              ],
            )
          : ConstrainedBox(
              constraints: BoxConstraints(maxHeight: bodyMaxHeight),
              child: SingleChildScrollView(
                child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (detail?.databaseType != null &&
                          detail!.databaseType!.trim().isNotEmpty)
                        ThudoStatusPill(
                          icon: Icons.layers_outlined,
                          label: detail.databaseType!.trim(),
                          tone: ThudoStatusTone.primary,
                          compact: true,
                        ),
                      if (detail?.provider != null &&
                          detail!.provider!.trim().isNotEmpty)
                        ThudoStatusPill(
                          icon: Icons.business_outlined,
                          label: detail.provider!.trim(),
                          tone: ThudoStatusTone.info,
                          compact: true,
                        ),
                      if (detail?.language != null &&
                          detail!.language!.trim().isNotEmpty)
                        ThudoStatusPill(
                          icon: Icons.translate_rounded,
                          label: detail.language!.trim(),
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                      if (detail?.coverage != null &&
                          detail!.coverage!.trim().isNotEmpty)
                        ThudoStatusPill(
                          icon: Icons.date_range_outlined,
                          label: detail.coverage!.trim(),
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                      for (final subject in detail?.subjects ?? const <String>[])
                        ThudoStatusPill(
                          label: subject,
                          tone: ThudoStatusTone.neutral,
                          compact: true,
                        ),
                    ],
                  ),
                  if (detail?.description != null &&
                      detail!.description!.trim().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      '资源简介',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      detail.description!.trim(),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.ink,
                        height: 1.5,
                      ),
                    ),
                  ],
                  if (detail?.usageGuide != null &&
                      detail!.usageGuide!.trim().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      '使用指南',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      detail.usageGuide!.trim(),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                        height: 1.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      actions: [
        if (offCampusUrl != null && offCampusUrl.trim().isNotEmpty)
          ThudoButton(
            variant: FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
            prefix: const Icon(Icons.vpn_lock_rounded, size: 15),
            onPress: () => widget.onOpenUrl(
              detail?.title ?? widget.summary.title,
              offCampusUrl,
              '校外访问',
            ),
            child: const Text('校外访问'),
          ),
        if (accessUrl != null && accessUrl.trim().isNotEmpty)
          ThudoButton(
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            prefix: const Icon(Icons.open_in_new_rounded, size: 15),
            onPress: () => widget.onOpenUrl(
              detail?.title ?? widget.summary.title,
              accessUrl,
              detail?.databaseType ?? widget.summary.databaseType,
            ),
            child: const Text('立即访问'),
          ),
        ThudoButton(
          variant: FButtonVariant.ghost,
          size: FButtonSizeVariant.sm,
          onPress: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

class _PaginationBar extends StatelessWidget {
  const _PaginationBar({
    required this.pageNum,
    required this.totalPages,
    required this.onPageChanged,
  });

  final int pageNum;
  final int totalPages;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Center(
        child: ThudoSurface(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ThudoButton(
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.xs,
                mainAxisSize: MainAxisSize.min,
                prefix: const Icon(Icons.chevron_left_rounded, size: 15),
                onPress: pageNum > 1 ? () => onPageChanged(pageNum - 1) : null,
                child: const Text('上一页'),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$pageNum / $totalPages',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.ink,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              ThudoButton(
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.xs,
                mainAxisSize: MainAxisSize.min,
                suffix: const Icon(Icons.chevron_right_rounded, size: 15),
                onPress: pageNum < totalPages
                    ? () => onPageChanged(pageNum + 1)
                    : null,
                child: const Text('下一页'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.icon,
    required this.title,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final theme = Theme.of(context);
    return ThudoSurface(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 28, color: colors.muted),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              color: colors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ThudoSurface(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ThudoAlertBanner(
            destructive: true,
            icon: const Icon(Icons.error_outline_rounded, size: 18),
            title: const Text('加载失败'),
            subtitle: Text(message),
          ),
          const SizedBox(height: 12),
          ThudoButton(
            variant: FButtonVariant.outline,
            size: FButtonSizeVariant.sm,
            prefix: const Icon(Icons.refresh_rounded, size: 15),
            onPress: onRetry,
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}
