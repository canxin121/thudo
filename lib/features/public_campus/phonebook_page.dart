import 'dart:async';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/info_portal.dart';
import 'package:thukit/public_campus.dart';

import '../../core/core.dart' hide ThudoColors;
import '../../data/thukit_failure.dart';
import '../../state/thukit_client_provider.dart';
import '../overview/overview_theme.dart';
import '../overview/widgets/overview_components.dart' as overview;

const String _phonebookWebUrl = CampusWebViewRegistry.phoneDirectoryUrl;
const String _xjgGuideWebUrl =
    'https://info2021.tsinghua.edu.cn/f/info/xjgfwxx_fg/index';

typedef PhonebookTopUnitsLoader = Future<List<PhonebookTopUnit>> Function();
typedef PhonebookSubUnitsLoader =
    Future<List<PhonebookSubUnit>> Function(String oneCompanyName);
typedef PhonebookAliasSearchLoader =
    Future<List<PhonebookEntry>> Function(String query);
typedef PhonebookUnitEntriesLoader =
    Future<List<PhonebookEntry>> Function(
      String oneCompanyName, {
      String? twoCompanyName,
    });
typedef XjgDepartmentsLoader = Future<List<XjgDepartmentSummary>> Function();
typedef XjgServicesSearchLoader =
    Future<XjgServiceSearchResult> Function(String condition);
typedef XjgDepartmentDetailLoader =
    Future<XjgDepartmentDetail> Function(String dwbh);
typedef XjgDepartmentDirectoryLoader =
    Future<XjgDepartmentDirectory> Function(String dwbh);

enum _PhonebookTab {
  phonebook93001('校园查号台（93001）'),
  xjgGuide('校机关服务导引（62 单位）');

  const _PhonebookTab(this.label);

  final String label;
}

enum _XjgDetailSubTab {
  guide('服务导引'),
  directory('员工通讯录');

  const _XjgDetailSubTab(this.label);

  final String label;
}

enum _PhonebookCategoryFilter {
  all('全部'),
  department('部门'),
  faculty('院系'),
  lifeService('生活服务');

  const _PhonebookCategoryFilter(this.label);

  final String label;

  bool matches(PhonebookTopUnit unit) {
    if (this == _PhonebookCategoryFilter.all) return true;
    final code = unit.companyTypeCode.trim();
    final type = unit.companyType.trim().toLowerCase();
    return switch (this) {
      _PhonebookCategoryFilter.all => true,
      _PhonebookCategoryFilter.department =>
        code == '1' || type == 'department' || type == '部门',
      _PhonebookCategoryFilter.faculty =>
        code == '2' ||
            type == 'school_or_faculty' ||
            type == 'schoolorfaculty' ||
            type == '院系',
      _PhonebookCategoryFilter.lifeService =>
        code == '4' ||
            type == 'life_service' ||
            type == 'lifeservice' ||
            type == '生活服务',
    };
  }
}

/// 93001 Campus Phonebook & University Administration Service Guide page
/// (校内电话查号 + 校机关服务导引).
class PhonebookPage extends ConsumerStatefulWidget {
  const PhonebookPage({
    super.key,
    this.loadTopUnits,
    this.loadSubUnits,
    this.searchByAlias,
    this.loadEntriesByUnit,
    this.loadXjgDepartments,
    this.searchXjgServices,
    this.loadXjgDepartmentDetail,
    this.loadXjgDepartmentDirectory,
  });

  final PhonebookTopUnitsLoader? loadTopUnits;
  final PhonebookSubUnitsLoader? loadSubUnits;
  final PhonebookAliasSearchLoader? searchByAlias;
  final PhonebookUnitEntriesLoader? loadEntriesByUnit;
  final XjgDepartmentsLoader? loadXjgDepartments;
  final XjgServicesSearchLoader? searchXjgServices;
  final XjgDepartmentDetailLoader? loadXjgDepartmentDetail;
  final XjgDepartmentDirectoryLoader? loadXjgDepartmentDirectory;

  @override
  ConsumerState<PhonebookPage> createState() => _PhonebookPageState();
}

class _PhonebookPageState extends ConsumerState<PhonebookPage> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _xjgSearchController = TextEditingController();

  _PhonebookTab _activeTab = _PhonebookTab.phonebook93001;

  // --- 93001 state ---
  _PhonebookCategoryFilter _selectedCategory = _PhonebookCategoryFilter.all;
  String _activeKeyword = '';

  List<PhonebookTopUnit> _topUnits = const <PhonebookTopUnit>[];
  List<PhonebookSubUnit> _subUnits = const <PhonebookSubUnit>[];
  List<PhonebookEntry> _entries = const <PhonebookEntry>[];
  List<({String subUnitName, List<PhonebookEntry> entries})>
  _groupedAllSubUnitEntries = const [];
  final Map<String, List<PhonebookEntry>> _subUnitEntriesCache =
      <String, List<PhonebookEntry>>{};

  PhonebookTopUnit? _selectedTopUnit;
  String? _selectedSubUnitName;
  bool _showingAllEntriesForTopUnit = false;

  bool _loadingTopUnits = true;
  bool _loadingDetail = false;
  String? _topUnitsError;
  String? _detailError;
  int _detailRequestGeneration = 0;

  // --- 校机关服务导引 (xjgfwxx) state ---
  List<XjgDepartmentSummary> _xjgDepartments = const <XjgDepartmentSummary>[];
  bool _loadingXjgDepartments = false;
  String? _xjgDepartmentsError;

  String _xjgActiveKeyword = '';
  XjgServiceSearchResult? _xjgSearchResult;
  bool _loadingXjgSearch = false;
  String? _xjgSearchError;
  int _xjgSearchGeneration = 0;

  XjgDepartmentSummary? _selectedXjgDepartment;
  XjgDepartmentDetail? _xjgDetail;
  bool _loadingXjgDetail = false;
  String? _xjgDetailError;
  int _xjgDetailGeneration = 0;

  _XjgDetailSubTab _xjgDetailSubTab = _XjgDetailSubTab.guide;
  XjgDepartmentDirectory? _xjgDirectory;
  bool _loadingXjgDirectory = false;
  String? _xjgDirectoryError;
  int _xjgDirectoryGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_fetchTopUnits());
  }

  @override
  void dispose() {
    _searchController.dispose();
    _xjgSearchController.dispose();
    super.dispose();
  }

  Future<PublicCampusClient> _publicCampusClient() async {
    final client = await ref.read(thuKitClientProvider.future);
    return client.publicCampus;
  }

  Future<InfoPortalClient> _infoPortalClient() async {
    final client = await ref.read(thuKitClientProvider.future);
    return client.infoPortal;
  }

  Future<List<PhonebookTopUnit>> _callTopUnits() async {
    final loader = widget.loadTopUnits;
    if (loader != null) return loader();
    final api = await _publicCampusClient();
    return ThuKitFailure.guard(api.phonebookTopUnits);
  }

  Future<List<PhonebookSubUnit>> _callSubUnits(String oneCompanyName) async {
    final loader = widget.loadSubUnits;
    if (loader != null) return loader(oneCompanyName);
    final api = await _publicCampusClient();
    return ThuKitFailure.guard(() => api.phonebookSubUnits(oneCompanyName));
  }

  Future<List<PhonebookEntry>> _callSearchByAlias(String query) async {
    final loader = widget.searchByAlias;
    if (loader != null) return loader(query);
    final api = await _publicCampusClient();
    return ThuKitFailure.guard(() => api.phonebookSearchByAlias(query));
  }

  Future<List<PhonebookEntry>> _callListByUnit(
    String oneCompanyName, {
    String? twoCompanyName,
  }) async {
    final loader = widget.loadEntriesByUnit;
    if (loader != null) {
      return loader(oneCompanyName, twoCompanyName: twoCompanyName);
    }
    final api = await _publicCampusClient();
    return ThuKitFailure.guard(
      () => api.phonebookListByUnit(
        oneCompanyName,
        twoCompanyName: twoCompanyName,
      ),
    );
  }

  Future<List<XjgDepartmentSummary>> _callXjgDepartments() async {
    final loader = widget.loadXjgDepartments;
    if (loader != null) return loader();
    final api = await _infoPortalClient();
    return ThuKitFailure.guard(api.xjgDepartments);
  }

  Future<XjgServiceSearchResult> _callSearchXjgServices(
    String condition,
  ) async {
    final loader = widget.searchXjgServices;
    if (loader != null) return loader(condition);
    final api = await _infoPortalClient();
    return ThuKitFailure.guard(() => api.searchXjgServices(condition));
  }

  Future<XjgDepartmentDetail> _callXjgDepartmentDetail(String dwbh) async {
    final loader = widget.loadXjgDepartmentDetail;
    if (loader != null) return loader(dwbh);
    final api = await _infoPortalClient();
    return ThuKitFailure.guard(() => api.xjgDepartmentDetail(dwbh));
  }

  Future<XjgDepartmentDirectory> _callXjgDepartmentDirectory(
    String dwbh,
  ) async {
    final loader = widget.loadXjgDepartmentDirectory;
    if (loader != null) return loader(dwbh);
    final api = await _infoPortalClient();
    return ThuKitFailure.guard(() => api.xjgDepartmentDirectory(dwbh));
  }

  void _switchTab(_PhonebookTab tab) {
    if (_activeTab == tab) return;
    setState(() => _activeTab = tab);
    if (tab == _PhonebookTab.xjgGuide &&
        _xjgDepartments.isEmpty &&
        !_loadingXjgDepartments) {
      unawaited(_fetchXjgDepartments());
    }
  }

  // ---------------------------------------------------------------------------
  // 93001 Handlers
  // ---------------------------------------------------------------------------

  Future<void> _fetchTopUnits() async {
    setState(() {
      _loadingTopUnits = true;
      _topUnitsError = null;
    });

    try {
      final units = await _callTopUnits();
      if (!mounted) return;
      setState(() {
        _topUnits = units;
        _loadingTopUnits = false;
        _topUnitsError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingTopUnits = false;
        _topUnitsError = '加载单位目录失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  Future<void> _submitSearch({bool preserveExisting = false}) async {
    final keyword = _searchController.text.trim();
    if (keyword.isEmpty) {
      _clearSearch();
      return;
    }

    final keepExisting = preserveExisting || keyword == _activeKeyword;
    final generation = ++_detailRequestGeneration;
    setState(() {
      _activeKeyword = keyword;
      _selectedTopUnit = null;
      _selectedSubUnitName = null;
      _showingAllEntriesForTopUnit = false;
      if (!keepExisting) {
        _subUnits = const <PhonebookSubUnit>[];
        _entries = const <PhonebookEntry>[];
      }
      _loadingDetail = true;
      _detailError = null;
    });

    try {
      final results = await _callSearchByAlias(keyword);
      if (!mounted || generation != _detailRequestGeneration) return;
      setState(() {
        _entries = results;
        _loadingDetail = false;
        _detailError = null;
      });
    } catch (error) {
      if (!mounted || generation != _detailRequestGeneration) return;
      setState(() {
        _loadingDetail = false;
        _detailError = '搜索电话失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  void _clearSearch() {
    _searchController.clear();
    if (_activeKeyword.isEmpty) {
      setState(() {});
      return;
    }
    _detailRequestGeneration++;
    setState(() {
      _activeKeyword = '';
      _entries = const <PhonebookEntry>[];
      _loadingDetail = false;
      _detailError = null;
    });
  }

  String _subUnitCacheKey(String topUnitName, String subUnitName) =>
      '$topUnitName::$subUnitName';

  String _entryDedupeKey(PhonebookEntry entry) =>
      '${entry.oneCompanyName ?? ''}|${entry.twoCompanyName ?? ''}|'
      '${entry.companyAlias ?? ''}|${entry.phone1 ?? ''}|${entry.phone2 ?? ''}|${entry.address ?? ''}';

  Future<
    ({
      List<({String subUnitName, List<PhonebookEntry> entries})> groups,
      List<PhonebookEntry> flat,
    })
  >
  _loadAllSubUnitGroups(
    String topUnitName,
    List<PhonebookSubUnit> subUnits, {
    List<PhonebookEntry> directEntries = const <PhonebookEntry>[],
    bool bypassCache = false,
    required int generation,
  }) async {
    if (subUnits.isEmpty) {
      return (
        groups: const <({String subUnitName, List<PhonebookEntry> entries})>[],
        flat: directEntries,
      );
    }

    final fetchedBySubUnit = <String, List<PhonebookEntry>>{};
    const batchSize = 4;
    for (var i = 0; i < subUnits.length; i += batchSize) {
      if (!mounted || generation != _detailRequestGeneration) {
        return (
          groups:
              const <({String subUnitName, List<PhonebookEntry> entries})>[],
          flat: const <PhonebookEntry>[],
        );
      }
      final end = (i + batchSize) > subUnits.length
          ? subUnits.length
          : i + batchSize;
      final batch = subUnits.sublist(i, end);
      await Future.wait<void>(
        batch.map((sub) async {
          final cacheKey = _subUnitCacheKey(topUnitName, sub.name);
          if (!bypassCache && _subUnitEntriesCache.containsKey(cacheKey)) {
            fetchedBySubUnit[sub.name] = _subUnitEntriesCache[cacheKey]!;
            return;
          }
          try {
            final list = await _callListByUnit(
              topUnitName,
              twoCompanyName: sub.name,
            );
            _subUnitEntriesCache[cacheKey] = list;
            fetchedBySubUnit[sub.name] = list;
          } on Object {
            fetchedBySubUnit[sub.name] = const <PhonebookEntry>[];
          }
        }),
      );
    }

    final seenKeys = <String>{};
    final groups = <({String subUnitName, List<PhonebookEntry> entries})>[];
    final flat = <PhonebookEntry>[];

    for (final sub in subUnits) {
      final raw = fetchedBySubUnit[sub.name] ?? const <PhonebookEntry>[];
      final unique = <PhonebookEntry>[];
      for (final entry in raw) {
        if (seenKeys.add(_entryDedupeKey(entry))) {
          unique.add(entry);
          flat.add(entry);
        }
      }
      if (unique.isNotEmpty) {
        groups.add((subUnitName: sub.name, entries: unique));
      }
    }

    final extraDirect = <PhonebookEntry>[];
    for (final entry in directEntries) {
      if (seenKeys.add(_entryDedupeKey(entry))) {
        extraDirect.add(entry);
        flat.add(entry);
      }
    }
    if (extraDirect.isNotEmpty) {
      groups.insert(0, (subUnitName: topUnitName, entries: extraDirect));
    }

    return (groups: groups, flat: flat);
  }

  Future<void> _selectTopUnit(
    PhonebookTopUnit unit, {
    bool preserveExisting = false,
  }) async {
    final keepExisting =
        preserveExisting ||
        (_activeKeyword.isEmpty &&
            _selectedTopUnit?.name == unit.name &&
            _selectedSubUnitName == null &&
            !_showingAllEntriesForTopUnit);
    final generation = ++_detailRequestGeneration;
    setState(() {
      _activeKeyword = '';
      _selectedTopUnit = unit;
      _selectedSubUnitName = null;
      _showingAllEntriesForTopUnit = false;
      if (!keepExisting) {
        _subUnits = const <PhonebookSubUnit>[];
        _entries = const <PhonebookEntry>[];
        _groupedAllSubUnitEntries = const [];
      }
      _loadingDetail = true;
      _detailError = null;
    });

    try {
      Object? subUnitsError;
      Object? entriesError;
      final subUnitsFuture = _callSubUnits(unit.name).then<List<PhonebookSubUnit>>(
        (value) => value,
        onError: (Object error) {
          subUnitsError = error;
          return const <PhonebookSubUnit>[];
        },
      );
      final entriesFuture = _callListByUnit(unit.name).then<List<PhonebookEntry>>(
        (value) => value,
        onError: (Object error) {
          entriesError = error;
          return const <PhonebookEntry>[];
        },
      );
      final results = await Future.wait<Object>([
        subUnitsFuture,
        entriesFuture,
      ]);
      if (!mounted || generation != _detailRequestGeneration) return;
      if (subUnitsError != null && entriesError != null) {
        throw entriesError!;
      }
      final subUnits = results[0] as List<PhonebookSubUnit>;
      final directEntries = results[1] as List<PhonebookEntry>;
      if (subUnits.isNotEmpty) {
        setState(() {
          _subUnits = subUnits;
          if (directEntries.isNotEmpty) {
            _entries = directEntries;
          }
          _showingAllEntriesForTopUnit = true;
        });
        final aggregated = await _loadAllSubUnitGroups(
          unit.name,
          subUnits,
          directEntries: directEntries,
          bypassCache: preserveExisting,
          generation: generation,
        );
        if (!mounted || generation != _detailRequestGeneration) return;
        setState(() {
          _subUnits = subUnits;
          _groupedAllSubUnitEntries = aggregated.groups;
          _entries = aggregated.flat;
          _showingAllEntriesForTopUnit = true;
          _loadingDetail = false;
          _detailError = null;
        });
        return;
      }
      var resolvedEntries = directEntries;
      if (resolvedEntries.isEmpty) {
        try {
          final aliasHits = await _callSearchByAlias(unit.name);
          if (!mounted || generation != _detailRequestGeneration) return;
          if (aliasHits.isNotEmpty) {
            final exactOrMatching = aliasHits.where((e) {
              final one = e.oneCompanyName?.trim() ?? '';
              final alias = e.companyAlias?.trim() ?? '';
              return one == unit.name ||
                  one.contains(unit.name) ||
                  alias.contains(unit.name);
            }).toList();
            resolvedEntries = exactOrMatching.isNotEmpty
                ? exactOrMatching
                : aliasHits;
          }
        } on Object {
          // Best-effort alias fallback; keep empty if alias search also fails.
        }
      }
      setState(() {
        _subUnits = subUnits;
        _groupedAllSubUnitEntries = const [];
        _entries = resolvedEntries;
        _showingAllEntriesForTopUnit = true;
        _loadingDetail = false;
        _detailError = null;
      });
    } catch (error) {
      if (!mounted || generation != _detailRequestGeneration) return;
      setState(() {
        _loadingDetail = false;
        _detailError = '加载「${unit.name}」电话信息失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  Future<void> _selectSubUnit(
    String? subUnitName, {
    bool preserveExisting = false,
  }) async {
    final topUnit = _selectedTopUnit;
    if (topUnit == null) return;

    final keepExisting =
        preserveExisting ||
        (_selectedSubUnitName == subUnitName &&
            _showingAllEntriesForTopUnit == (subUnitName == null));
    final generation = ++_detailRequestGeneration;
    setState(() {
      _selectedSubUnitName = subUnitName;
      _showingAllEntriesForTopUnit = subUnitName == null;
      if (!keepExisting) {
        _entries = const <PhonebookEntry>[];
        if (subUnitName != null) {
          _groupedAllSubUnitEntries = const [];
        }
      }
      _loadingDetail = true;
      _detailError = null;
    });

    try {
      if (subUnitName == null && _subUnits.isNotEmpty) {
        final aggregated = await _loadAllSubUnitGroups(
          topUnit.name,
          _subUnits,
          bypassCache: preserveExisting,
          generation: generation,
        );
        if (!mounted || generation != _detailRequestGeneration) return;
        setState(() {
          _groupedAllSubUnitEntries = aggregated.groups;
          _entries = aggregated.flat;
          _loadingDetail = false;
          _detailError = null;
        });
        return;
      }
      List<PhonebookEntry> entries;
      if (subUnitName != null) {
        final cacheKey = _subUnitCacheKey(topUnit.name, subUnitName);
        if (!preserveExisting && _subUnitEntriesCache.containsKey(cacheKey)) {
          entries = _subUnitEntriesCache[cacheKey]!;
        } else {
          entries = await _callListByUnit(
            topUnit.name,
            twoCompanyName: subUnitName,
          );
          _subUnitEntriesCache[cacheKey] = entries;
        }
      } else {
        entries = await _callListByUnit(topUnit.name);
      }
      if (!mounted || generation != _detailRequestGeneration) return;
      setState(() {
        _groupedAllSubUnitEntries = const [];
        _entries = entries;
        _loadingDetail = false;
        _detailError = null;
      });
    } catch (error) {
      if (!mounted || generation != _detailRequestGeneration) return;
      setState(() {
        _loadingDetail = false;
        _detailError = '加载电话列表失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  void _backToTopUnits() {
    _detailRequestGeneration++;
    setState(() {
      _selectedTopUnit = null;
      _selectedSubUnitName = null;
      _showingAllEntriesForTopUnit = false;
      _subUnits = const <PhonebookSubUnit>[];
      _entries = const <PhonebookEntry>[];
      _groupedAllSubUnitEntries = const [];
      _loadingDetail = false;
      _detailError = null;
    });
  }



  // ---------------------------------------------------------------------------
  // 校机关服务导引 (xjgfwxx) Handlers
  // ---------------------------------------------------------------------------

  Future<void> _fetchXjgDepartments() async {
    setState(() {
      _loadingXjgDepartments = true;
      _xjgDepartmentsError = null;
    });

    try {
      final departments = await _callXjgDepartments();
      if (!mounted) return;
      setState(() {
        _xjgDepartments = departments;
        _loadingXjgDepartments = false;
        _xjgDepartmentsError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingXjgDepartments = false;
        _xjgDepartmentsError = '加载校机关单位列表失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  Future<void> _submitXjgSearch({bool preserveExisting = false}) async {
    final keyword = _xjgSearchController.text.trim();
    if (keyword.isEmpty) {
      _clearXjgSearch();
      return;
    }

    final keepExisting = preserveExisting || keyword == _xjgActiveKeyword;
    final generation = ++_xjgSearchGeneration;
    setState(() {
      _xjgActiveKeyword = keyword;
      _selectedXjgDepartment = null;
      _xjgDetail = null;
      _xjgDirectory = null;
      _xjgDetailSubTab = _XjgDetailSubTab.guide;
      if (!keepExisting) {
        _xjgSearchResult = null;
      }
      _loadingXjgSearch = true;
      _xjgSearchError = null;
    });

    try {
      final result = await _callSearchXjgServices(keyword);
      if (!mounted || generation != _xjgSearchGeneration) return;
      setState(() {
        _xjgSearchResult = result;
        _loadingXjgSearch = false;
        _xjgSearchError = null;
      });
    } catch (error) {
      if (!mounted || generation != _xjgSearchGeneration) return;
      setState(() {
        _loadingXjgSearch = false;
        _xjgSearchError = '检索办事事项失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  void _clearXjgSearch() {
    _xjgSearchController.clear();
    if (_xjgActiveKeyword.isEmpty) {
      setState(() {});
      return;
    }
    _xjgSearchGeneration++;
    setState(() {
      _xjgActiveKeyword = '';
      _xjgSearchResult = null;
      _loadingXjgSearch = false;
      _xjgSearchError = null;
    });
  }

  Future<void> _selectXjgDepartment(
    XjgDepartmentSummary department, {
    bool preserveExisting = false,
  }) async {
    final keepExisting =
        preserveExisting && _selectedXjgDepartment?.dwbh == department.dwbh;
    final generation = ++_xjgDetailGeneration;
    _xjgDirectoryGeneration++;
    setState(() {
      _xjgActiveKeyword = '';
      _selectedXjgDepartment = department;
      if (!keepExisting) {
        _xjgDetail = null;
        _xjgDirectory = null;
        _xjgDetailSubTab = _XjgDetailSubTab.guide;
      }
      _loadingXjgDetail = true;
      _xjgDetailError = null;
      _loadingXjgDirectory = false;
      _xjgDirectoryError = null;
    });

    try {
      final detail = await _callXjgDepartmentDetail(department.dwbh);
      if (!mounted || generation != _xjgDetailGeneration) return;
      setState(() {
        _xjgDetail = detail;
        _loadingXjgDetail = false;
        _xjgDetailError = null;
      });
      if (_xjgDetailSubTab == _XjgDetailSubTab.directory) {
        unawaited(_fetchXjgDepartmentDirectory(department.dwbh));
      }
    } catch (error) {
      if (!mounted || generation != _xjgDetailGeneration) return;
      setState(() {
        _loadingXjgDetail = false;
        _xjgDetailError =
            '加载「${department.dwmc}」服务导引失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  Future<void> _fetchXjgDepartmentDirectory(String dwbh) async {
    final generation = ++_xjgDirectoryGeneration;
    setState(() {
      _loadingXjgDirectory = true;
      _xjgDirectoryError = null;
    });

    try {
      final directory = await _callXjgDepartmentDirectory(dwbh);
      if (!mounted || generation != _xjgDirectoryGeneration) return;
      setState(() {
        _xjgDirectory = directory;
        _loadingXjgDirectory = false;
        _xjgDirectoryError = null;
      });
    } catch (error) {
      if (!mounted || generation != _xjgDirectoryGeneration) return;
      setState(() {
        _loadingXjgDirectory = false;
        _xjgDirectoryError = '加载单位员工通讯录失败：${thuKitErrorMessage(error)}';
      });
    }
  }

  void _selectXjgDetailSubTab(_XjgDetailSubTab tab) {
    if (_xjgDetailSubTab == tab) return;
    setState(() => _xjgDetailSubTab = tab);
    final dept = _selectedXjgDepartment;
    if (tab == _XjgDetailSubTab.directory &&
        dept != null &&
        _xjgDirectory == null &&
        !_loadingXjgDirectory) {
      unawaited(_fetchXjgDepartmentDirectory(dept.dwbh));
    }
  }

  void _backToXjgDepartments() {
    _xjgDetailGeneration++;
    _xjgDirectoryGeneration++;
    setState(() {
      _selectedXjgDepartment = null;
      _xjgDetail = null;
      _xjgDirectory = null;
      _xjgDetailSubTab = _XjgDetailSubTab.guide;
      _loadingXjgDetail = false;
      _xjgDetailError = null;
      _loadingXjgDirectory = false;
      _xjgDirectoryError = null;
    });
  }

  void _openXjgDepartmentByCode(String dwbh, String fallbackName) {
    final code = dwbh.trim();
    if (code.isEmpty) return;
    final matched = _xjgDepartments
        .where((d) => d.dwbh == code)
        .firstOrNull;
    final target =
        matched ??
        XjgDepartmentSummary(
          dwbh: code,
          dwmc: fallbackName.trim().isNotEmpty ? fallbackName.trim() : code,
        );
    unawaited(_selectXjgDepartment(target));
  }

  // ---------------------------------------------------------------------------
  // Shared Helpers
  // ---------------------------------------------------------------------------

  Future<void> _copyPhone(String phone) async {
    final trimmed = phone.trim();
    if (trimmed.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: trimmed));
    if (!mounted) return;
    showThudoToast(context, '已复制号码：$trimmed');
  }

  Future<void> _dialPhone(String phone) async {
    final trimmed = phone.trim();
    if (trimmed.isEmpty) return;
    final sanitized = trimmed.replaceAll(RegExp(r'[^0-9+#*]'), '');
    if (sanitized.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: sanitized);
    try {
      final launched = await launchUrl(uri);
      if (!launched && mounted) {
        await _copyPhone(trimmed);
      }
    } on Object {
      if (mounted) {
        await _copyPhone(trimmed);
      }
    }
  }

  Future<void> _copyText(String label, String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: trimmed));
    if (!mounted) return;
    showThudoToast(context, '已复制$label：$trimmed');
  }

  void _openWebPortal() {
    final isXjg = _activeTab == _PhonebookTab.xjgGuide;
    unawaited(
      openAuthenticatedWebView(
        context,
        title: isXjg ? '校机关服务导引' : '93001 校内电话查号',
        url: isXjg ? _xjgGuideWebUrl : _phonebookWebUrl,
        subtitle: isXjg ? 'INFO 校机关服务导引' : '后勤综合服务平台 93001',
      ),
    );
  }

  void _openCampusMap(String rawUrl, {required String title}) {
    final url = _normalizeCampusUrl(rawUrl);
    if (url.isEmpty) return;
    unawaited(
      openAuthenticatedWebView(
        context,
        title: title,
        url: url,
        subtitle: '清华校园地图',
      ),
    );
  }

  void _openServiceLink(String rawUrl, {required String title}) {
    final url = _normalizeCampusUrl(rawUrl);
    if (url.isEmpty) return;
    unawaited(
      openAuthenticatedWebView(
        context,
        title: title,
        url: url,
        subtitle: '校机关服务导引',
      ),
    );
  }

  String get _localFilterQuery =>
      _activeKeyword.isEmpty ? _searchController.text.trim().toLowerCase() : '';

  String get _xjgLocalFilterQuery => _xjgActiveKeyword.isEmpty
      ? _xjgSearchController.text.trim().toLowerCase()
      : '';

  List<PhonebookTopUnit> get _filteredTopUnits {
    final query = _localFilterQuery;
    return _topUnits
        .where((unit) {
          if (!_selectedCategory.matches(unit)) return false;
          if (query.isEmpty) return true;
          return unit.name.toLowerCase().contains(query) ||
              _categoryLabelForUnit(unit).toLowerCase().contains(query);
        })
        .toList(growable: false);
  }



  List<XjgDepartmentSummary> get _filteredXjgDepartments {
    final query = _xjgLocalFilterQuery;
    if (query.isEmpty) return _xjgDepartments;
    return _xjgDepartments
        .where(
          (d) =>
              d.dwmc.toLowerCase().contains(query) ||
              (d.bgdd?.toLowerCase().contains(query) ?? false) ||
              (d.bgdh?.toLowerCase().contains(query) ?? false),
        )
        .toList(growable: false);
  }

  String _categoryLabelForUnit(PhonebookTopUnit unit) {
    final code = unit.companyTypeCode.trim();
    final type = unit.companyType.trim().toLowerCase();
    if (code == '1' || type == 'department' || type == '部门') return '部门';
    if (code == '2' ||
        type == 'school_or_faculty' ||
        type == 'schoolorfaculty' ||
        type == '院系') {
      return '院系';
    }
    if (code == '4' ||
        type == 'life_service' ||
        type == 'lifeservice' ||
        type == '生活服务') {
      return '生活服务';
    }
    return unit.companyType.trim().isNotEmpty ? unit.companyType.trim() : '其他';
  }

  ({Color accent, ThudoStatusTone tone}) _categoryVisualForUnit(
    BuildContext context,
    OverviewColors colors,
    PhonebookTopUnit unit,
  ) {
    final tokens = ThudoThemeExtension.of(context);
    final code = unit.companyTypeCode.trim();
    final type = unit.companyType.trim().toLowerCase();
    if (code == '1' || type == 'department' || type == '部门') {
      return (accent: colors.primary, tone: ThudoStatusTone.primary);
    }
    if (code == '2' ||
        type == 'school_or_faculty' ||
        type == 'schoolorfaculty' ||
        type == '院系') {
      return (accent: tokens.info, tone: ThudoStatusTone.info);
    }
    if (code == '4' ||
        type == 'life_service' ||
        type == 'lifeservice' ||
        type == '生活服务') {
      return (accent: tokens.success, tone: ThudoStatusTone.success);
    }
    return (accent: colors.muted, tone: ThudoStatusTone.neutral);
  }

  Color _accentForLabel(BuildContext context, OverviewColors colors, String s) {
    final tokens = ThudoThemeExtension.of(context);
    final palette = <Color>[
      colors.primary,
      colors.violet,
      tokens.info,
      tokens.success,
      colors.amber,
    ];
    final hash = s.runes.fold<int>(0, (acc, r) => acc * 31 + r);
    return palette[hash.abs() % palette.length];
  }

  Future<void> _refreshCurrentViewAsync() async {
    if (_activeTab == _PhonebookTab.xjgGuide) {
      if (_xjgActiveKeyword.isNotEmpty) {
        await _submitXjgSearch(preserveExisting: true);
      } else if (_selectedXjgDepartment != null) {
        await _selectXjgDepartment(
          _selectedXjgDepartment!,
          preserveExisting: true,
        );
      } else {
        await _fetchXjgDepartments();
      }
      return;
    }

    if (_activeKeyword.isNotEmpty) {
      await _submitSearch(preserveExisting: true);
    } else if (_selectedTopUnit != null) {
      if (_selectedSubUnitName != null || _showingAllEntriesForTopUnit) {
        await _selectSubUnit(_selectedSubUnitName, preserveExisting: true);
      } else {
        await _selectTopUnit(_selectedTopUnit!, preserveExisting: true);
      }
    } else {
      await _fetchTopUnits();
    }
  }

  void _refreshCurrentView() {
    unawaited(_refreshCurrentViewAsync());
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final isXjgTab = _activeTab == _PhonebookTab.xjgGuide;

    final isSearching = _activeKeyword.isNotEmpty;

    final isBusy = isXjgTab
        ? (_loadingXjgDepartments ||
              _loadingXjgSearch ||
              _loadingXjgDetail ||
              _loadingXjgDirectory)
        : (_loadingTopUnits || _loadingDetail);

    final showTopProgress = isXjgTab
        ? ((_loadingXjgDepartments && _xjgDepartments.isNotEmpty) ||
              (_loadingXjgDetail && _xjgDetail != null) ||
              (_loadingXjgDirectory && _xjgDirectory != null) ||
              (_loadingXjgSearch && _xjgSearchResult != null))
        : ((_loadingTopUnits && _topUnits.isNotEmpty) ||
              (_loadingDetail &&
                  (_subUnits.isNotEmpty || _entries.isNotEmpty)));

    return ThudoPageScaffold(
      title: const Text('93001 校内电话查号'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: isBusy ? null : _refreshCurrentView,
          icon: const Icon(Icons.refresh_rounded),
        ),
        ThudoIconButton(
          tooltip: isXjgTab ? '校机关服务导引网页版' : '93001 网页版',
          onPressed: _openWebPortal,
          icon: const Icon(Icons.open_in_browser_rounded),
        ),
      ],
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: RefreshIndicator(
            onRefresh: _refreshCurrentViewAsync,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              children: [
                ThudoFixedProgressSlot(active: showTopProgress),
                const SizedBox(height: 4),
                _buildTopModeSwitcher(context, colors),
                const SizedBox(height: 10),
                if (isXjgTab)
                  ..._buildXjgTabContent(context, colors)
                else ...[
                  _buildSearchAndFilterHeader(context, colors),
                  const SizedBox(height: 10),
                  ThudoAnimatedSwitcher(
                    slideOffset: isSearching
                        ? const Offset(0.04, 0)
                        : const Offset(-0.04, 0),
                    child: isSearching
                        ? KeyedSubtree(
                            key: ValueKey('phonebook-search-$_activeKeyword'),
                            child: _buildEntriesSection(
                              context,
                              colors,
                              emptyTitle: '未找到“$_activeKeyword”相关的校内电话',
                              emptySubtitle: '可尝试缩短关键词或在下方单位列表中直接展开查看',
                            ),
                          )
                        : KeyedSubtree(
                            key: const ValueKey('phonebook-top-units'),
                            child: _buildTopUnitsSection(context, colors),
                          ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopModeSwitcher(BuildContext context, OverviewColors colors) {
    return overview.ThudoSurface(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: SegmentedButton<_PhonebookTab>(
        key: const Key('phonebook_mode_segmented_button'),
        showSelectedIcon: false,
        segments: const <ButtonSegment<_PhonebookTab>>[
          ButtonSegment<_PhonebookTab>(
            value: _PhonebookTab.phonebook93001,
            icon: Icon(Icons.phone_in_talk_rounded, size: 16),
            label: Text('校园查号台（93001）'),
          ),
          ButtonSegment<_PhonebookTab>(
            value: _PhonebookTab.xjgGuide,
            icon: Icon(Icons.account_balance_rounded, size: 16),
            label: Text('校机关服务导引（62 单位）'),
          ),
        ],
        selected: <_PhonebookTab>{_activeTab},
        onSelectionChanged: (selection) {
          if (selection.isNotEmpty) {
            _switchTab(selection.first);
          }
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 校机关服务导引 (xjgfwxx) UI Builders
  // ---------------------------------------------------------------------------

  List<Widget> _buildXjgTabContent(
    BuildContext context,
    OverviewColors colors,
  ) {
    final isSearching = _xjgActiveKeyword.isNotEmpty;
    final inDetailView = !isSearching && _selectedXjgDepartment != null;

    return <Widget>[
      _buildXjgSearchHeader(context, colors),
      const SizedBox(height: 10),
      if (inDetailView) ...[
        _buildXjgBreadcrumbBar(context, colors),
        const SizedBox(height: 8),
      ],
      ThudoAnimatedSwitcher(
        slideOffset: isSearching || inDetailView
            ? const Offset(0.04, 0)
            : const Offset(-0.04, 0),
        child: isSearching
            ? KeyedSubtree(
                key: ValueKey('xjg-search-$_xjgActiveKeyword'),
                child: _buildXjgSearchResultsSection(context, colors),
              )
            : inDetailView
            ? KeyedSubtree(
                key: ValueKey('xjg-detail-${_selectedXjgDepartment!.dwbh}'),
                child: _buildXjgDepartmentDetailSection(context, colors),
              )
            : KeyedSubtree(
                key: const ValueKey('xjg-departments-list'),
                child: _buildXjgDepartmentsSection(context, colors),
              ),
      ),
    ];
  }

  Widget _buildXjgSearchHeader(BuildContext context, OverviewColors colors) {
    final rawInput = _xjgSearchController.text.trim();
    final showLocalFilterBanner =
        _xjgActiveKeyword.isEmpty &&
        rawInput.isNotEmpty &&
        _selectedXjgDepartment == null;

    return overview.ThudoSurface(
      leadingAccentColor: colors.primary,
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ThudoTextField(
                  key: const Key('xjg_search_field'),
                  controller: _xjgSearchController,
                  hint: '输入办事事项关键字（如 盖章、学籍、报销）反查责任单位与科室',
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => unawaited(_submitXjgSearch()),
                  onChanged: (_) => setState(() {}),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  suffixIcon: _xjgSearchController.text.isEmpty
                      ? null
                      : ThudoIconButton(
                          tooltip: '清空搜索',
                          onPressed: _clearXjgSearch,
                          icon: const Icon(Icons.close_rounded, size: 16),
                        ),
                ),
              ),
              const SizedBox(width: 8),
              ThudoButton(
                key: const Key('xjg_search_button'),
                variant: FButtonVariant.primary,
                size: FButtonSizeVariant.sm,
                onPress: () => unawaited(_submitXjgSearch()),
                prefix: const Icon(Icons.search_rounded, size: 15),
                child: const Text('反查事项'),
              ),
            ],
          ),
          if (showLocalFilterBanner) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.bolt_rounded, size: 14, color: colors.primary),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    '已实时筛选单位列表 · 按回车或点“反查事项”检索“$rawInput”对应责任单位与科室',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colors.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ] else if (_xjgActiveKeyword.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.filter_alt_outlined, size: 15, color: colors.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '办事事项反查“$_xjgActiveKeyword”'
                    '${_xjgSearchResult != null && !_loadingXjgSearch ? '（${_xjgSearchResult!.items.length} 项事项 · ${_xjgSearchResult!.offices.length} 个科室 · ${_xjgSearchResult!.departments.length} 个单位）' : ''}',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colors.muted),
                  ),
                ),
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.xs,
                  onPress: _clearXjgSearch,
                  child: const Text('清除搜索'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildXjgBreadcrumbBar(BuildContext context, OverviewColors colors) {
    final dept = _selectedXjgDepartment!;
    final tokens = ThudoThemeExtension.of(context);
    return overview.ThudoSurface(
      leadingAccentColor: tokens.info,
      padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ThudoButton(
            key: const Key('xjg_back_root'),
            variant: FButtonVariant.ghost,
            size: FButtonSizeVariant.xs,
            onPress: _backToXjgDepartments,
            prefix: const Icon(Icons.arrow_back_rounded, size: 15),
            child: const Text('全部校机关单位'),
          ),
          Icon(Icons.chevron_right_rounded, size: 16, color: colors.muted),
          ThudoStatusPill(
            icon: Icons.account_balance_rounded,
            label: dept.dwmc,
            tone: ThudoStatusTone.primary,
          ),
        ],
      ),
    );
  }

  Widget _buildXjgDepartmentsSection(
    BuildContext context,
    OverviewColors colors,
  ) {
    if (_loadingXjgDepartments && _xjgDepartments.isEmpty) {
      return const ThudoListSkeleton(itemCount: 6, showLeadingAccent: true);
    }
    if (_xjgDepartmentsError != null && _xjgDepartments.isEmpty) {
      return _PhonebookErrorCard(
        message: _xjgDepartmentsError!,
        onRetry: _fetchXjgDepartments,
        onOpenWebView: _openWebPortal,
      );
    }

    final list = _filteredXjgDepartments;
    final rawQuery = _xjgSearchController.text.trim();
    if (list.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PhonebookStatusCard(
            icon: Icons.account_balance_outlined,
            title: rawQuery.isNotEmpty
                ? '单位名称未匹配“$rawQuery”'
                : '暂无校机关单位数据',
            subtitle: rawQuery.isNotEmpty
                ? '可点击下方按钮按办事事项关键字反查责任单位与科室'
                : '请下拉刷新或点击右上角网页版查看',
          ),
          if (rawQuery.isNotEmpty) ...[
            const SizedBox(height: 8),
            Center(
              child: ThudoButton(
                variant: FButtonVariant.primary,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                prefix: const Icon(Icons.search_rounded, size: 15),
                onPress: () => unawaited(_submitXjgSearch()),
                child: Text('按办事事项反查“$rawQuery”'),
              ),
            ),
          ],
        ],
      );
    }

    return Column(
      key: const Key('xjg_departments_list_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            '校机关服务导引（${list.length} 个单位）',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
        ),
        for (final dept in list) ...[
          Builder(
            builder: (context) {
              final accent = _accentForLabel(context, colors, dept.dwmc);
              final subtitleParts = <String>[
                if ((dept.bgdd?.trim() ?? '').isNotEmpty) dept.bgdd!.trim(),
                if ((dept.bgdh?.trim() ?? '').isNotEmpty) dept.bgdh!.trim(),
              ];
              return overview.ThudoSurface(
                leadingAccentColor: accent,
                padding: EdgeInsets.zero,
                child: InkWell(
                  key: Key('xjg_department_${dept.dwbh}'),
                  borderRadius: BorderRadius.circular(ThudoMetrics.cardRadius),
                  onTap: () => unawaited(_selectXjgDepartment(dept)),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
                    child: Row(
                      children: [
                        _SoftMonogramBadge(
                          label: dept.dwmc,
                          accentColor: accent,
                          size: 30,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                dept.dwmc,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: colors.ink,
                                    ),
                              ),
                              if (subtitleParts.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  subtitleParts.join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: colors.muted),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: colors.muted,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }

  Widget _buildXjgSearchResultsSection(
    BuildContext context,
    OverviewColors colors,
  ) {
    if (_loadingXjgSearch && _xjgSearchResult == null) {
      return const ThudoListSkeleton(itemCount: 5, dense: true);
    }
    if (_xjgSearchError != null && _xjgSearchResult == null) {
      return _PhonebookErrorCard(
        message: _xjgSearchError!,
        onRetry: () => unawaited(_submitXjgSearch(preserveExisting: true)),
        onOpenWebView: _openWebPortal,
      );
    }

    final result = _xjgSearchResult;
    if (result == null ||
        (result.items.isEmpty &&
            result.departments.isEmpty &&
            result.offices.isEmpty)) {
      return _PhonebookStatusCard(
        icon: Icons.search_off_rounded,
        title: '未反查到与“$_xjgActiveKeyword”相关的办事事项或单位',
        subtitle: '可尝试更简短的关键字，或清空搜索从 62 个校机关单位列表中浏览',
      );
    }

    return Column(
      key: const Key('xjg_search_results_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (result.departments.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text(
              '相关校机关单位（${result.departments.length}）',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.ink,
              ),
            ),
          ),
          for (final dept in result.departments) ...[
            Builder(
              builder: (context) {
                final accent = _accentForLabel(context, colors, dept.dwmc);
                return overview.ThudoSurface(
                  leadingAccentColor: accent,
                  padding: EdgeInsets.zero,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(
                      ThudoMetrics.cardRadius,
                    ),
                    onTap: () => unawaited(_selectXjgDepartment(dept)),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
                      child: Row(
                        children: [
                          _SoftMonogramBadge(
                            label: dept.dwmc,
                            accentColor: accent,
                            size: 28,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              dept.dwmc,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          const ThudoStatusPill(
                            label: '查看单位导引',
                            tone: ThudoStatusTone.primary,
                            compact: true,
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: colors.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 6),
          ],
          const SizedBox(height: 8),
        ],
        if (result.items.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text(
              '匹配办事事项（${result.items.length}）',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.ink,
              ),
            ),
          ),
          for (final item in result.items) ...[
            _XjgServiceItemCard(
              item: item,
              colors: colors,
              onCopyPhone: _copyPhone,
              onCopyText: _copyText,
              onOpenMap: _openCampusMap,
              onOpenServiceLink: _openServiceLink,
              onTapDepartment:
                  (item.dwbh?.trim().isNotEmpty ?? false)
                  ? () => _openXjgDepartmentByCode(
                      item.dwbh!,
                      item.dwmc ?? item.dwbh!,
                    )
                  : null,
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 4),
        ],
        if (result.offices.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text(
              '相关责任科室（${result.offices.length}）',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.ink,
              ),
            ),
          ),
          for (final office in result.offices) ...[
            _XjgOfficeCard(
              office: office,
              colors: colors,
              onCopyPhone: _copyPhone,
              onCopyText: _copyText,
              onOpenMap: _openCampusMap,
              onOpenWebsite: _openServiceLink,
              onJumpToDepartment:
                  (office.dwbh?.trim().isNotEmpty ?? false)
                  ? () => _openXjgDepartmentByCode(office.dwbh!, office.ksmc)
                  : null,
            ),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }

  Widget _buildXjgDepartmentDetailSection(
    BuildContext context,
    OverviewColors colors,
  ) {
    final selected = _selectedXjgDepartment!;
    if (_loadingXjgDetail && _xjgDetail == null) {
      return const ThudoListSkeleton(itemCount: 5, showLeadingAccent: true);
    }
    if (_xjgDetailError != null && _xjgDetail == null) {
      return _PhonebookErrorCard(
        message: _xjgDetailError!,
        onRetry: () => unawaited(_selectXjgDepartment(selected)),
        onOpenWebView: _openWebPortal,
      );
    }

    final detail = _xjgDetail;
    final dept = detail?.department ?? selected;

    return Column(
      key: const Key('xjg_department_detail_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Department contact overview card
        _XjgDepartmentOverviewCard(
          department: dept,
          colors: colors,
          onCopyPhone: _copyPhone,
          onCopyText: _copyText,
          onOpenWebsite: _openServiceLink,
        ),
        const SizedBox(height: 10),
        // 2. Sub-tab switcher: 服务导引 vs 员工通讯录
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            ThudoFilterPill(
              key: const Key('xjg_detail_tab_guide'),
              label: _XjgDetailSubTab.guide.label,
              icon: Icons.assignment_outlined,
              selected: _xjgDetailSubTab == _XjgDetailSubTab.guide,
              expand: false,
              onPressed: () =>
                  _selectXjgDetailSubTab(_XjgDetailSubTab.guide),
            ),
            ThudoFilterPill(
              key: const Key('xjg_detail_tab_directory'),
              label:
                  '${_XjgDetailSubTab.directory.label}${_xjgDirectory != null ? '（${_xjgDirectory!.contacts.length}）' : ''}',
              icon: Icons.badge_outlined,
              selected: _xjgDetailSubTab == _XjgDetailSubTab.directory,
              expand: false,
              onPressed: () =>
                  _selectXjgDetailSubTab(_XjgDetailSubTab.directory),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (_xjgDetailSubTab == _XjgDetailSubTab.directory)
          _buildXjgDirectorySection(context, colors, selected)
        else
          _buildXjgGuideSections(context, colors, detail),
      ],
    );
  }

  Widget _buildXjgGuideSections(
    BuildContext context,
    OverviewColors colors,
    XjgDepartmentDetail? detail,
  ) {
    if (detail == null) return const SizedBox.shrink();
    final hasAnySection =
        detail.leaders.isNotEmpty ||
        detail.offices.isNotEmpty ||
        detail.serviceItems.isNotEmpty;
    if (!hasAnySection) {
      return const _PhonebookStatusCard(
        icon: Icons.info_outline_rounded,
        title: '暂无详细导引条目',
        subtitle: '该单位仅公开了基础联系方式，可尝试切换“员工通讯录”查看。',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (detail.leaders.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text(
              '领导分工（${detail.leaders.length}）',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.ink,
              ),
            ),
          ),
          for (final leader in detail.leaders) ...[
            _XjgLeaderCard(
              leader: leader,
              colors: colors,
              onCopyPhone: _copyPhone,
              onCopyText: _copyText,
            ),
            const SizedBox(height: 6),
          ],
          const SizedBox(height: 8),
        ],
        if (detail.offices.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text(
              '下设科室（${detail.offices.length}）',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.ink,
              ),
            ),
          ),
          for (final office in detail.offices) ...[
            _XjgOfficeCard(
              office: office,
              colors: colors,
              onCopyPhone: _copyPhone,
              onCopyText: _copyText,
              onOpenMap: _openCampusMap,
              onOpenWebsite: _openServiceLink,
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 4),
        ],
        if (detail.serviceItems.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text(
              '详细办事事项（${detail.serviceItems.length}）',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.ink,
              ),
            ),
          ),
          for (final item in detail.serviceItems) ...[
            _XjgServiceItemCard(
              item: item,
              colors: colors,
              onCopyPhone: _copyPhone,
              onCopyText: _copyText,
              onOpenMap: _openCampusMap,
              onOpenServiceLink: _openServiceLink,
            ),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }

  Widget _buildXjgDirectorySection(
    BuildContext context,
    OverviewColors colors,
    XjgDepartmentSummary dept,
  ) {
    if (_loadingXjgDirectory && _xjgDirectory == null) {
      return const ThudoListSkeleton(itemCount: 5, dense: true);
    }
    if (_xjgDirectoryError != null && _xjgDirectory == null) {
      return _PhonebookErrorCard(
        message: _xjgDirectoryError!,
        onRetry: () => unawaited(_fetchXjgDepartmentDirectory(dept.dwbh)),
        onOpenWebView: _openWebPortal,
      );
    }

    final contacts = _xjgDirectory?.contacts ?? const <XjgStaffContact>[];
    if (contacts.isEmpty) {
      return const _PhonebookStatusCard(
        icon: Icons.badge_outlined,
        title: '暂无公开员工通讯录',
        subtitle: '该单位暂未在 INFO 校机关服务导引中公开员工通讯录。',
      );
    }

    return Column(
      key: const Key('xjg_department_directory_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            '单位员工通讯录（共 ${contacts.length} 人）',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
        ),
        for (final staff in contacts) ...[
          _XjgStaffCard(
            staff: staff,
            colors: colors,
            onCopyPhone: _copyPhone,
            onCopyText: _copyText,
          ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 93001 UI Builders (preserved)
  // ---------------------------------------------------------------------------

  Widget _buildSearchAndFilterHeader(
    BuildContext context,
    OverviewColors colors,
  ) {
    final rawInput = _searchController.text.trim();
    final showLocalFilterBanner =
        _activeKeyword.isEmpty &&
        rawInput.isNotEmpty &&
        !(_selectedTopUnit != null &&
            (_selectedSubUnitName != null || _showingAllEntriesForTopUnit));

    return overview.ThudoSurface(
      leadingAccentColor: colors.primary,
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ThudoTextField(
                  key: const Key('phonebook_search_field'),
                  controller: _searchController,
                  hint: '搜索单位、科室或别名（实时筛选列表，回车全局检索）',
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _submitSearch(),
                  onChanged: (_) => setState(() {}),
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : ThudoIconButton(
                          tooltip: '清空搜索',
                          onPressed: _clearSearch,
                          icon: const Icon(Icons.close_rounded, size: 16),
                        ),
                ),
              ),
              const SizedBox(width: 8),
              ThudoButton(
                key: const Key('phonebook_search_button'),
                variant: FButtonVariant.primary,
                size: FButtonSizeVariant.sm,
                onPress: _submitSearch,
                prefix: const Icon(Icons.search_rounded, size: 15),
                child: const Text('搜索'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final filter in _PhonebookCategoryFilter.values)
                ThudoFilterPill(
                  key: ValueKey<String>('phonebook_filter_${filter.name}'),
                  label: filter.label,
                  selected:
                      _activeKeyword.isEmpty && _selectedCategory == filter,
                  expand: false,
                  onPressed: () {
                    if (_activeKeyword.isNotEmpty) {
                      _clearSearch();
                    }
                    if (_selectedTopUnit != null) {
                      _backToTopUnits();
                    }
                    setState(() {
                      _selectedCategory = filter;
                    });
                  },
                ),
            ],
          ),
          if (showLocalFilterBanner) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.bolt_rounded, size: 14, color: colors.primary),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    '已实时筛选当前列表 · 按回车或点搜索可全局检索“$rawInput”',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colors.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ] else if (_activeKeyword.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.filter_alt_outlined, size: 15, color: colors.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '正在搜索“$_activeKeyword”'
                    '${!_loadingDetail ? '（共 ${_entries.length} 条结果）' : ''}',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colors.muted),
                  ),
                ),
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.xs,
                  onPress: _clearSearch,
                  child: const Text('清除搜索'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static const List<({String label, String phone})> _commonCampusHotlines = [
    (label: '校内查号台', phone: '010-62793001'),
    (label: '保卫处 24h 报警', phone: '010-62782001'),
    (label: '校医院急诊', phone: '010-62782185'),
    (label: '信息化服务', phone: '010-62784859'),
    (label: '学生心理中心', phone: '010-62782007'),
  ];

  Widget _buildQuickHotlinesSection(
    BuildContext context,
    OverviewColors colors,
  ) {
    final theme = Theme.of(context);
    return overview.ThudoSurface(
      key: const ValueKey<String>('phonebook-quick-hotlines'),
      tone: overview.ThudoSurfaceTone.subtle,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bolt_rounded, size: 15, color: colors.primary),
              const SizedBox(width: 5),
              Text(
                '常用校园热线（点击复制 / 一键拨打）',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final item in _commonCampusHotlines)
                Container(
                  padding: const EdgeInsets.fromLTRB(9, 4, 4, 4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.7,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => unawaited(_copyPhone(item.phone)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 2,
                          ),
                          child: Text(
                            '${item.label} ${item.phone}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colors.ink,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 2),
                      ThudoIconButton(
                        tooltip: '拨打 ${item.label}',
                        onPressed: () => unawaited(_dialPhone(item.phone)),
                        icon: Icon(
                          Icons.call_rounded,
                          size: 14,
                          color: colors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildExpandedUnitBody(
    BuildContext context,
    OverviewColors colors,
    PhonebookTopUnit unit,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: ValueKey<String>('phonebook-expanded-${unit.name}'),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        border: Border(
          top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        ),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(ThudoMetrics.cardRadius),
          bottomRight: Radius.circular(ThudoMetrics.cardRadius),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_subUnits.isNotEmpty) ...[
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                ThudoFilterPill(
                  key: const ValueKey<String>('phonebook-subunit-all'),
                  label: '全部下属单位',
                  selected: _selectedSubUnitName == null,
                  expand: false,
                  onPressed: () => unawaited(_selectSubUnit(null)),
                ),
                for (final sub in _subUnits)
                  ThudoFilterPill(
                    label: sub.name,
                    selected: _selectedSubUnitName == sub.name,
                    expand: false,
                    onPressed: () => unawaited(_selectSubUnit(sub.name)),
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          if (_loadingDetail && _entries.isEmpty)
            const ThudoListSkeleton(itemCount: 2, dense: true)
          else if (_detailError != null && _entries.isEmpty)
            _PhonebookErrorCard(
              message: _detailError!,
              onRetry: () => unawaited(_selectTopUnit(unit)),
              onOpenWebView: _openWebPortal,
            )
          else if (_entries.isEmpty)
            _PhonebookStatusCard(
              icon: Icons.phone_disabled_rounded,
              title: _selectedSubUnitName != null
                  ? '「$_selectedSubUnitName」暂无公开电话'
                  : '「${unit.name}」暂无公开电话',
              subtitle: _subUnits.isNotEmpty
                  ? '当前所有下属科室均未查询到公开电话，也可在顶部输入关键词全局检索'
                  : '也可在顶部输入关键词全局检索',
            )
          else if (_selectedSubUnitName == null &&
              _groupedAllSubUnitEntries.isNotEmpty) ...[
            for (var g = 0; g < _groupedAllSubUnitEntries.length; g++) ...[
              if (g > 0) const SizedBox(height: 12),
              Padding(
                key: ValueKey<String>(
                  'phonebook-group-${_groupedAllSubUnitEntries[g].subUnitName}',
                ),
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.subdirectory_arrow_right_rounded,
                      size: 15,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        _groupedAllSubUnitEntries[g].subUnitName,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.ink,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ThudoStatusPill(
                      label: '${_groupedAllSubUnitEntries[g].entries.length} 条',
                      tone: ThudoStatusTone.neutral,
                    ),
                  ],
                ),
              ),
              ThudoCardGrid(
                minCardWidth: 300,
                maxColumns: 3,
                gap: 10,
                equalHeights: true,
                perRowHeights: true,
                children: [
                  for (
                    var i = 0;
                    i < _groupedAllSubUnitEntries[g].entries.length;
                    i++
                  )
                    _PhonebookEntryCard(
                      entry: _groupedAllSubUnitEntries[g].entries[i],
                      colors: colors,
                      onCopyPhone: _copyPhone,
                      onDialPhone: _dialPhone,
                    ),
                ],
              ),
            ],
          ] else ...[
            ThudoCardGrid(
              minCardWidth: 300,
              maxColumns: 3,
              gap: 10,
              equalHeights: true,
              perRowHeights: true,
              children: [
                for (var i = 0; i < _entries.length; i++)
                  _PhonebookEntryCard(
                    entry: _entries[i],
                    colors: colors,
                    onCopyPhone: _copyPhone,
                    onDialPhone: _dialPhone,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTopUnitsSection(BuildContext context, OverviewColors colors) {
    if (_loadingTopUnits && _topUnits.isEmpty) {
      return const ThudoListSkeleton(itemCount: 6, showLeadingAccent: true);
    }
    if (_topUnitsError != null && _topUnits.isEmpty) {
      return _PhonebookErrorCard(
        message: _topUnitsError!,
        onRetry: _fetchTopUnits,
        onOpenWebView: _openWebPortal,
      );
    }

    final units = _filteredTopUnits;
    final rawQuery = _searchController.text.trim();
    if (units.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PhonebookStatusCard(
            icon: Icons.apartment_rounded,
            title: rawQuery.isNotEmpty
                ? '当前目录未匹配“$rawQuery”'
                : '当前分类下暂无单位',
            subtitle: rawQuery.isNotEmpty
                ? '可尝试全局别名检索，覆盖下属科室与简称'
                : '可切换其他分类或直接使用关键词搜索',
          ),
          if (rawQuery.isNotEmpty) ...[
            const SizedBox(height: 8),
            Center(
              child: ThudoButton(
                variant: FButtonVariant.primary,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                prefix: const Icon(Icons.search_rounded, size: 15),
                onPress: _submitSearch,
                child: Text('全局搜索“$rawQuery”'),
              ),
            ),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rawQuery.isEmpty && _selectedCategory == _PhonebookCategoryFilter.all) ...[
          _buildQuickHotlinesSection(context, colors),
          const SizedBox(height: 12),
        ],
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            '${_selectedCategory.label}（${units.length} 个单位 · 点击直接展开电话）',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
        ),
        for (final unit in units) ...[
          Builder(
            builder: (context) {
              final visual = _categoryVisualForUnit(context, colors, unit);
              final isExpanded = _selectedTopUnit?.name == unit.name;
              return overview.ThudoSurface(
                leadingAccentColor: visual.accent,
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(
                        ThudoMetrics.cardRadius,
                      ),
                      onTap: () {
                        if (isExpanded) {
                          _backToTopUnits();
                        } else {
                          unawaited(_selectTopUnit(unit));
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
                        child: Row(
                          children: [
                            _SoftMonogramBadge(
                              label: unit.name,
                              accentColor: visual.accent,
                              size: 30,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                unit.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: colors.ink,
                                    ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ThudoStatusPill(
                              label: _categoryLabelForUnit(unit),
                              tone: visual.tone,
                              compact: true,
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              isExpanded
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              size: 20,
                              color: colors.muted,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (isExpanded) _buildExpandedUnitBody(context, colors, unit),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }

  Widget _buildEntriesSection(
    BuildContext context,
    OverviewColors colors, {
    required String emptyTitle,
    required String emptySubtitle,
  }) {
    if (_loadingDetail && _entries.isEmpty) {
      return const ThudoListSkeleton(itemCount: 5, dense: true);
    }
    if (_detailError != null && _entries.isEmpty) {
      return _PhonebookErrorCard(
        message: _detailError!,
        onRetry: _refreshCurrentView,
        onOpenWebView: _openWebPortal,
      );
    }
    if (_entries.isEmpty) {
      return _PhonebookStatusCard(
        icon: Icons.phone_disabled_outlined,
        title: emptyTitle,
        subtitle: emptySubtitle,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in _entries) ...[
          _PhonebookEntryCard(
            entry: entry,
            colors: colors,
            onCopyPhone: _copyPhone,
            onDialPhone: _dialPhone,
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// 校机关服务导引 (xjgfwxx) Cards
// -----------------------------------------------------------------------------

class _XjgDepartmentOverviewCard extends StatelessWidget {
  const _XjgDepartmentOverviewCard({
    required this.department,
    required this.colors,
    required this.onCopyPhone,
    required this.onCopyText,
    required this.onOpenWebsite,
  });

  final XjgDepartmentSummary department;
  final OverviewColors colors;
  final Future<void> Function(String phone) onCopyPhone;
  final Future<void> Function(String label, String value) onCopyText;
  final void Function(String url, {required String title}) onOpenWebsite;

  @override
  Widget build(BuildContext context) {
    final bgdd = department.bgdd?.trim() ?? '';
    final bgdh = department.bgdh?.trim() ?? '';
    final bgyx = department.bgyx?.trim() ?? '';
    final bgcz = department.bgcz?.trim() ?? '';
    final zxfs = department.zxfs?.trim() ?? '';
    final wz = department.wz?.trim() ?? '';

    return overview.ThudoSurface(
      leadingAccentColor: colors.primary,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SoftMonogramBadge(
                label: department.dwmc,
                accentColor: colors.primary,
                size: 32,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  department.dwmc,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.ink,
                  ),
                ),
              ),
            ],
          ),
          if (bgdh.isNotEmpty) ...[
            const SizedBox(height: 8),
            _PhoneNumberCapsule(
              phone: bgdh,
              colors: colors,
              onTap: () => unawaited(onCopyPhone(bgdh)),
            ),
          ],
          if (bgdd.isNotEmpty) ...[
            const SizedBox(height: 7),
            _MetadataRow(
              icon: Icons.location_on_outlined,
              label: '办公地点',
              value: bgdd,
              colors: colors,
            ),
          ],
          if (bgyx.isNotEmpty) ...[
            const SizedBox(height: 4),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => unawaited(onCopyText('邮箱', bgyx)),
              child: _MetadataRow(
                icon: Icons.email_outlined,
                label: '办公邮箱',
                value: bgyx,
                colors: colors,
              ),
            ),
          ],
          if (bgcz.isNotEmpty) ...[
            const SizedBox(height: 4),
            _MetadataRow(
              icon: Icons.fax_outlined,
              label: '传真号码',
              value: bgcz,
              colors: colors,
            ),
          ],
          if (zxfs.isNotEmpty) ...[
            const SizedBox(height: 4),
            _MetadataRow(
              icon: Icons.support_agent_outlined,
              label: '咨询方式',
              value: zxfs,
              colors: colors,
            ),
          ],
          if (wz.isNotEmpty) ...[
            const SizedBox(height: 8),
            ThudoButton(
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.sm,
              mainAxisSize: MainAxisSize.min,
              prefix: const Icon(Icons.open_in_browser_rounded, size: 15),
              onPress: () => onOpenWebsite(wz, title: department.dwmc),
              child: const Text('访问单位网站'),
            ),
          ],
        ],
      ),
    );
  }
}

class _XjgLeaderCard extends StatelessWidget {
  const _XjgLeaderCard({
    required this.leader,
    required this.colors,
    required this.onCopyPhone,
    required this.onCopyText,
  });

  final XjgDepartmentLeader leader;
  final OverviewColors colors;
  final Future<void> Function(String phone) onCopyPhone;
  final Future<void> Function(String label, String value) onCopyText;

  @override
  Widget build(BuildContext context) {
    final zw = leader.zw?.trim() ?? '';
    final fgnr = leader.fgnr?.trim() ?? '';
    final bgdd = leader.bgdd?.trim() ?? '';
    final bgdh = leader.bgdh?.trim() ?? '';
    final yx = leader.yx?.trim() ?? '';

    return overview.ThudoSurface(
      leadingAccentColor: colors.violet,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SoftMonogramBadge(
                label: leader.xm,
                accentColor: colors.violet,
                fallbackChar: '领',
                size: 28,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      leader.xm.isNotEmpty ? leader.xm : '未命名',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    if (zw.isNotEmpty)
                      ThudoStatusPill(
                        label: zw,
                        tone: ThudoStatusTone.info,
                        compact: true,
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (fgnr.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '分工：$fgnr',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.ink),
            ),
          ],
          if (bgdh.isNotEmpty) ...[
            const SizedBox(height: 6),
            _PhoneNumberCapsule(
              phone: bgdh,
              colors: colors,
              onTap: () => unawaited(onCopyPhone(bgdh)),
            ),
          ],
          if (bgdd.isNotEmpty) ...[
            const SizedBox(height: 5),
            _MetadataRow(
              icon: Icons.location_on_outlined,
              label: '办公地点',
              value: bgdd,
              colors: colors,
            ),
          ],
          if (yx.isNotEmpty) ...[
            const SizedBox(height: 4),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => unawaited(onCopyText('邮箱', yx)),
              child: _MetadataRow(
                icon: Icons.email_outlined,
                label: '邮箱',
                value: yx,
                colors: colors,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _XjgOfficeCard extends StatelessWidget {
  const _XjgOfficeCard({
    required this.office,
    required this.colors,
    required this.onCopyPhone,
    required this.onCopyText,
    required this.onOpenMap,
    required this.onOpenWebsite,
    this.onJumpToDepartment,
  });

  final XjgDepartmentOffice office;
  final OverviewColors colors;
  final Future<void> Function(String phone) onCopyPhone;
  final Future<void> Function(String label, String value) onCopyText;
  final void Function(String url, {required String title}) onOpenMap;
  final void Function(String url, {required String title}) onOpenWebsite;
  final VoidCallback? onJumpToDepartment;

  @override
  Widget build(BuildContext context) {
    final tokens = ThudoThemeExtension.of(context);
    final kszz = office.kszz?.trim() ?? '';
    final bgdd = office.bgdd?.trim() ?? '';
    final bgdh = office.bgdh?.trim() ?? '';
    final bgyx = office.bgyx?.trim() ?? '';
    final wz = office.wz?.trim() ?? '';

    return overview.ThudoSurface(
      leadingAccentColor: tokens.info,
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  office.ksmc.isNotEmpty ? office.ksmc : '下设科室',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.ink,
                  ),
                ),
              ),
              if (onJumpToDepartment != null)
                ThudoButton(
                  variant: FButtonVariant.ghost,
                  size: FButtonSizeVariant.xs,
                  mainAxisSize: MainAxisSize.min,
                  onPress: onJumpToDepartment,
                  child: const Text('所属单位'),
                ),
            ],
          ),
          if (kszz.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '科室职责：$kszz',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.ink),
            ),
          ],
          if (bgdh.isNotEmpty) ...[
            const SizedBox(height: 7),
            _PhoneNumberCapsule(
              phone: bgdh,
              colors: colors,
              onTap: () => unawaited(onCopyPhone(bgdh)),
            ),
          ],
          if (bgdd.isNotEmpty) ...[
            const SizedBox(height: 6),
            _MetadataRow(
              icon: Icons.location_on_outlined,
              label: '办公地点',
              value: bgdd,
              colors: colors,
            ),
          ],
          if (bgyx.isNotEmpty) ...[
            const SizedBox(height: 4),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => unawaited(onCopyText('邮箱', bgyx)),
              child: _MetadataRow(
                icon: Icons.email_outlined,
                label: '办公邮箱',
                value: bgyx,
                colors: colors,
              ),
            ),
          ],
          if (wz.isNotEmpty) ...[
            const SizedBox(height: 6),
            ThudoButton(
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.xs,
              mainAxisSize: MainAxisSize.min,
              prefix: const Icon(Icons.open_in_browser_rounded, size: 14),
              onPress: () => onOpenWebsite(wz, title: office.ksmc),
              child: const Text('科室网页'),
            ),
          ],
          if (office.contacts.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final contact in office.contacts) ...[
              _buildOfficeContactBox(context, contact),
              const SizedBox(height: 6),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildOfficeContactBox(
    BuildContext context,
    XjgOfficeContact contact,
  ) {
    final cBgdd = contact.bgdd?.trim() ?? '';
    final cBgdh = contact.bgdh?.trim() ?? '';
    final cBgyx = contact.bgyx?.trim() ?? '';
    final cLxfs = contact.lxfs?.trim() ?? '';
    final cMapUrl = contact.mapUrl?.trim() ?? '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colors.border.withValues(alpha: 0.38),
          width: 0.75,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (cLxfs.isNotEmpty)
            Text(
              cLxfs,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.ink,
              ),
            ),
          if (cBgdd.isNotEmpty) ...[
            if (cLxfs.isNotEmpty) const SizedBox(height: 4),
            _MetadataRow(
              icon: Icons.location_on_outlined,
              label: '办公地点',
              value: cBgdd,
              colors: colors,
            ),
          ],
          if (cBgyx.isNotEmpty) ...[
            const SizedBox(height: 4),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => unawaited(onCopyText('邮箱', cBgyx)),
              child: _MetadataRow(
                icon: Icons.email_outlined,
                label: '邮箱',
                value: cBgyx,
                colors: colors,
              ),
            ),
          ],
          if (cBgdh.isNotEmpty || cMapUrl.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (cBgdh.isNotEmpty)
                  _PhoneNumberCapsule(
                    phone: cBgdh,
                    colors: colors,
                    onTap: () => unawaited(onCopyPhone(cBgdh)),
                  ),
                if (cMapUrl.isNotEmpty)
                  ThudoButton(
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.xs,
                    mainAxisSize: MainAxisSize.min,
                    prefix: const Icon(Icons.map_outlined, size: 14),
                    onPress: () => onOpenMap(
                      cMapUrl,
                      title: '${office.ksmc} · 校园地图',
                    ),
                    child: const Text('查看校园地图'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _XjgServiceItemCard extends StatelessWidget {
  const _XjgServiceItemCard({
    required this.item,
    required this.colors,
    required this.onCopyPhone,
    required this.onCopyText,
    required this.onOpenMap,
    required this.onOpenServiceLink,
    this.onTapDepartment,
  });

  final XjgServiceItem item;
  final OverviewColors colors;
  final Future<void> Function(String phone) onCopyPhone;
  final Future<void> Function(String label, String value) onCopyText;
  final void Function(String url, {required String title}) onOpenMap;
  final void Function(String url, {required String title}) onOpenServiceLink;
  final VoidCallback? onTapDepartment;

  @override
  Widget build(BuildContext context) {
    final tokens = ThudoThemeExtension.of(context);
    final dwmc = item.dwmc?.trim() ?? '';
    final ksmc = item.ksmc?.trim() ?? '';
    final bllx = item.bllx?.trim() ?? '';
    final sxnr = item.sxnr?.trim() ?? '';
    final blsj = item.blsj?.trim() ?? '';
    final bldd = item.bldd?.trim() ?? '';
    final fwlj = item.fwlj?.trim() ?? '';

    return overview.ThudoSurface(
      leadingAccentColor: tokens.success,
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.sxmc.isNotEmpty ? item.sxmc : '办事事项',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.ink,
            ),
          ),
          if (dwmc.isNotEmpty || ksmc.isNotEmpty || bllx.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                if (dwmc.isNotEmpty)
                  ThudoStatusPill(
                    icon: Icons.account_balance_rounded,
                    label: dwmc,
                    tone: ThudoStatusTone.primary,
                    compact: true,
                    onTap: onTapDepartment,
                  ),
                if (ksmc.isNotEmpty)
                  ThudoStatusPill(
                    icon: Icons.meeting_room_outlined,
                    label: ksmc,
                    tone: ThudoStatusTone.info,
                    compact: true,
                  ),
                if (bllx.isNotEmpty)
                  ThudoStatusPill(
                    label: bllx,
                    tone: ThudoStatusTone.neutral,
                    compact: true,
                  ),
              ],
            ),
          ],
          if (sxnr.isNotEmpty) ...[
            const SizedBox(height: 7),
            Text(
              sxnr,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.ink),
            ),
          ],
          if (blsj.isNotEmpty) ...[
            const SizedBox(height: 6),
            _MetadataRow(
              icon: Icons.schedule_outlined,
              label: '办理时间',
              value: blsj,
              colors: colors,
            ),
          ],
          if (bldd.isNotEmpty) ...[
            const SizedBox(height: 4),
            _MetadataRow(
              icon: Icons.location_on_outlined,
              label: '办理地点',
              value: bldd,
              colors: colors,
            ),
          ],
          if (fwlj.isNotEmpty) ...[
            const SizedBox(height: 7),
            ThudoButton(
              variant: FButtonVariant.outline,
              size: FButtonSizeVariant.xs,
              mainAxisSize: MainAxisSize.min,
              prefix: const Icon(Icons.open_in_new_rounded, size: 14),
              onPress: () => onOpenServiceLink(fwlj, title: item.sxmc),
              child: const Text('打开服务链接'),
            ),
          ],
          if (item.contacts.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final contact in item.contacts) ...[
              _buildServiceContactBox(context, contact),
              const SizedBox(height: 6),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildServiceContactBox(
    BuildContext context,
    XjgServiceContact contact,
  ) {
    final cKsmc = contact.ksmc?.trim() ?? '';
    final cBgdd = contact.bgdd?.trim() ?? '';
    final cBgdh = contact.bgdh?.trim() ?? '';
    final cBgyx = contact.bgyx?.trim() ?? '';
    final cMapUrl = contact.mapUrl?.trim() ?? '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colors.border.withValues(alpha: 0.38),
          width: 0.75,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (cKsmc.isNotEmpty)
            Text(
              cKsmc,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.ink,
              ),
            ),
          if (cBgdd.isNotEmpty) ...[
            if (cKsmc.isNotEmpty) const SizedBox(height: 4),
            _MetadataRow(
              icon: Icons.location_on_outlined,
              label: '办公地点',
              value: cBgdd,
              colors: colors,
            ),
          ],
          if (cBgyx.isNotEmpty) ...[
            const SizedBox(height: 4),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => unawaited(onCopyText('邮箱', cBgyx)),
              child: _MetadataRow(
                icon: Icons.email_outlined,
                label: '邮箱',
                value: cBgyx,
                colors: colors,
              ),
            ),
          ],
          if (cBgdh.isNotEmpty || cMapUrl.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (cBgdh.isNotEmpty)
                  _PhoneNumberCapsule(
                    phone: cBgdh,
                    colors: colors,
                    onTap: () => unawaited(onCopyPhone(cBgdh)),
                  ),
                if (cMapUrl.isNotEmpty)
                  ThudoButton(
                    variant: FButtonVariant.outline,
                    size: FButtonSizeVariant.xs,
                    mainAxisSize: MainAxisSize.min,
                    prefix: const Icon(Icons.map_outlined, size: 14),
                    onPress: () => onOpenMap(
                      cMapUrl,
                      title: '${cKsmc.isNotEmpty ? cKsmc : item.sxmc} · 校园地图',
                    ),
                    child: const Text('查看校园地图'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _XjgStaffCard extends StatelessWidget {
  const _XjgStaffCard({
    required this.staff,
    required this.colors,
    required this.onCopyPhone,
    required this.onCopyText,
  });

  final XjgStaffContact staff;
  final OverviewColors colors;
  final Future<void> Function(String phone) onCopyPhone;
  final Future<void> Function(String label, String value) onCopyText;

  @override
  Widget build(BuildContext context) {
    final zw = staff.zw?.trim() ?? '';
    final fgnr = staff.fgnr?.trim() ?? '';
    final bgdh = staff.bgdh?.trim() ?? '';
    final yx = staff.yx?.trim() ?? '';

    return overview.ThudoSurface(
      leadingAccentColor: colors.primary,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SoftMonogramBadge(
                label: staff.xm,
                accentColor: colors.primary,
                fallbackChar: '员',
                size: 28,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      staff.xm.isNotEmpty ? staff.xm : '未命名',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    if (zw.isNotEmpty)
                      ThudoStatusPill(
                        label: zw,
                        tone: ThudoStatusTone.primary,
                        compact: true,
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (fgnr.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '分工：$fgnr',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.ink),
            ),
          ],
          if (bgdh.isNotEmpty) ...[
            const SizedBox(height: 6),
            _PhoneNumberCapsule(
              phone: bgdh,
              colors: colors,
              onTap: () => unawaited(onCopyPhone(bgdh)),
            ),
          ],
          if (yx.isNotEmpty) ...[
            const SizedBox(height: 5),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => unawaited(onCopyText('邮箱', yx)),
              child: _MetadataRow(
                icon: Icons.email_outlined,
                label: '邮箱',
                value: yx,
                colors: colors,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String _normalizeCampusUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  if (trimmed.startsWith('//')) {
    return 'https:$trimmed';
  }
  if (trimmed.startsWith('/')) {
    return 'https://info2021.tsinghua.edu.cn$trimmed';
  }
  return trimmed;
}

// -----------------------------------------------------------------------------
// Shared 93001 & Common Widgets
// -----------------------------------------------------------------------------

class _PhonebookEntryCard extends StatelessWidget {
  const _PhonebookEntryCard({
    required this.entry,
    required this.colors,
    required this.onCopyPhone,
    this.onDialPhone,
  });

  final PhonebookEntry entry;
  final OverviewColors colors;
  final Future<void> Function(String phone) onCopyPhone;
  final Future<void> Function(String phone)? onDialPhone;

  String get _displayTitle {
    final alias = entry.companyAlias?.trim() ?? '';
    final two = entry.twoCompanyName?.trim() ?? '';
    final one = entry.oneCompanyName?.trim() ?? '';
    if (alias.isNotEmpty) return alias;
    if (two.isNotEmpty) return two;
    if (one.isNotEmpty) return one;
    return '未命名单位';
  }

  String? get _unitBreadcrumb {
    final parts = <String>[
      if ((entry.oneCompanyName?.trim() ?? '').isNotEmpty)
        entry.oneCompanyName!.trim(),
      if ((entry.twoCompanyName?.trim() ?? '').isNotEmpty &&
          entry.twoCompanyName!.trim() != entry.oneCompanyName?.trim())
        entry.twoCompanyName!.trim(),
    ];
    if (parts.isEmpty) return null;
    final joined = parts.join(' · ');
    if (joined == _displayTitle) return null;
    return joined;
  }

  Color _avatarAccent(BuildContext context) {
    final tokens = ThudoThemeExtension.of(context);
    final palette = <Color>[
      colors.primary,
      colors.violet,
      tokens.info,
      tokens.success,
      colors.amber,
    ];
    final hash = _displayTitle.runes.fold<int>(0, (acc, r) => acc * 31 + r);
    return palette[hash.abs() % palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phones = <String>[
      if ((entry.phone1?.trim() ?? '').isNotEmpty) entry.phone1!.trim(),
      if ((entry.phone2?.trim() ?? '').isNotEmpty &&
          entry.phone2!.trim() != entry.phone1?.trim())
        entry.phone2!.trim(),
    ];
    final location = entry.location?.trim() ?? '';
    final address = entry.address?.trim() ?? '';
    final matters = entry.handlingMatters?.trim() ?? '';
    final avatarColor = _avatarAccent(context);

    return overview.ThudoSurface(
      leadingAccentColor: avatarColor,
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _SoftMonogramBadge(
                label: _displayTitle,
                accentColor: avatarColor,
                fallbackChar: '电',
                size: 30,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _displayTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    if (_unitBreadcrumb != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        _unitBreadcrumb!,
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
          if (phones.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final phone in phones)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _PhoneNumberCapsule(
                        phone: phone,
                        colors: colors,
                        onTap: () => onCopyPhone(phone),
                      ),
                      if (onDialPhone != null) ...[
                        const SizedBox(width: 2),
                        ThudoIconButton(
                          tooltip: '拨打 $phone',
                          onPressed: () => unawaited(onDialPhone!(phone)),
                          icon: Icon(
                            Icons.call_rounded,
                            size: 16,
                            color: colors.primary,
                          ),
                        ),
                      ],
                    ],
                  ),
              ],
            ),
          ],
          if (location.isNotEmpty) ...[
            const SizedBox(height: 7),
            _MetadataRow(
              icon: Icons.location_on_outlined,
              label: '办公地点',
              value: location,
              colors: colors,
            ),
          ],
          if (address.isNotEmpty && address != location) ...[
            const SizedBox(height: 4),
            _MetadataRow(
              icon: Icons.place_outlined,
              label: '详细地址',
              value: address,
              colors: colors,
            ),
          ],
          if (matters.isNotEmpty) ...[
            const SizedBox(height: 7),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: colors.border.withValues(alpha: 0.38),
                  width: 0.75,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.assignment_outlined,
                      size: 14,
                      color: colors.muted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '办理事项：$matters',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PhoneNumberCapsule extends StatelessWidget {
  const _PhoneNumberCapsule({
    required this.phone,
    required this.colors,
    required this.onTap,
  });

  final String phone;
  final OverviewColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Tooltip(
      message: '点击复制号码',
      child: Material(
        color: colors.primary.withValues(alpha: isDark ? 0.20 : 0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: BorderSide(
            color: colors.primary.withValues(alpha: isDark ? 0.42 : 0.28),
            width: 0.9,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.phone_rounded, size: 14, color: colors.primary),
                const SizedBox(width: 6),
                Text(
                  phone,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'monospace',
                    letterSpacing: 0.3,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.content_copy_rounded,
                  size: 12,
                  color: colors.primary.withValues(alpha: 0.72),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SoftMonogramBadge extends StatelessWidget {
  const _SoftMonogramBadge({
    required this.label,
    required this.accentColor,
    this.fallbackChar = '单',
    this.size = 36,
  });

  final String label;
  final Color accentColor;
  final String fallbackChar;
  final double size;

  String get _initial {
    final trimmed = label.trim();
    if (trimmed.isEmpty) return fallbackChar;
    return String.fromCharCode(trimmed.runes.first);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: isDark ? 0.20 : 0.12),
        shape: BoxShape.circle,
        border: Border.all(
          color: accentColor.withValues(alpha: isDark ? 0.32 : 0.24),
          width: 0.8,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        _initial,
        style: theme.textTheme.titleSmall?.copyWith(
          color: accentColor,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.colors,
  });

  final IconData icon;
  final String label;
  final String value;
  final OverviewColors colors;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 15, color: colors.muted),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '$label：$value',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.ink),
          ),
        ),
      ],
    );
  }
}

class _PhonebookStatusCard extends StatelessWidget {
  const _PhonebookStatusCard({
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = colors.borderStrong;

    return overview.ThudoSurface(
      leadingAccentColor: accent,
      padding: const EdgeInsets.fromLTRB(24, 24, 22, 24),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.20 : 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: accent.withValues(alpha: isDark ? 0.30 : 0.20),
                width: 0.75,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 22, color: colors.muted),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.muted),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

class _PhonebookErrorCard extends StatelessWidget {
  const _PhonebookErrorCard({
    required this.message,
    required this.onRetry,
    required this.onOpenWebView,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onOpenWebView;

  @override
  Widget build(BuildContext context) {
    final tokens = ThudoThemeExtension.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return overview.ThudoSurface(
      leadingAccentColor: tokens.danger,
      padding: const EdgeInsets.fromLTRB(22, 22, 20, 22),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: tokens.danger.withValues(alpha: isDark ? 0.20 : 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: tokens.danger.withValues(alpha: isDark ? 0.30 : 0.20),
                width: 0.75,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.cloud_off_outlined,
              size: 22,
              color: tokens.danger,
            ),
          ),
          const SizedBox(height: 8),
          const ThudoStatusPill(
            icon: Icons.warning_amber_rounded,
            label: '加载异常',
            tone: ThudoStatusTone.danger,
            compact: true,
          ),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              ThudoButton(
                variant: FButtonVariant.primary,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                onPress: onRetry,
                prefix: const Icon(Icons.refresh_rounded, size: 16),
                child: const Text('重试'),
              ),
              ThudoButton(
                variant: FButtonVariant.outline,
                size: FButtonSizeVariant.sm,
                mainAxisSize: MainAxisSize.min,
                onPress: onOpenWebView,
                prefix: const Icon(Icons.open_in_browser_rounded, size: 16),
                child: const Text('网页版查看'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
