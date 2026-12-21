import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thukit/info_portal.dart';

import '../../core/core.dart' hide ThudoColors;
import '../../data/thukit_failure.dart';
import '../../state/thukit_client_provider.dart';
import '../../state/thukit_info_portal_controller.dart';
import '../overview/overview_theme.dart';
import '../overview/widgets/overview_components.dart' as overview;

const String _infoEventsWebUrl =
    'https://info.tsinghua.edu.cn/f/info/hdrc_fg/student/index';

enum _EventFilterMode {
  all('全部', null),
  academic('学术活动', '100'),
  masterDefense('硕士答辩', '20010'),
  doctoralDefense('博士答辩', '20020'),
  extracurricular('课外活动', '800'),
  subscribed('已订阅活动', null),
  favorites('我的收藏', null);

  const _EventFilterMode(this.label, this.categoryCode);

  final String label;
  final String? categoryCode;

  bool get isFavorites => this == _EventFilterMode.favorites;
  bool get isSubscribed => this == _EventFilterMode.subscribed;
}

/// Campus Events Schedule page backed by INFO Portal (`hdrc_fg`).
enum _FavoriteLookupMode { all, byDay, byMonth }

/// Resolves an INFO event attachment download URL from a `wjid` via
/// [ThuKitInfoPortalGatewayExtensions.eventAttachmentUrl].
Future<String?> resolveEventAttachmentUrl(
  ThuKitInfoPortalGateway gateway,
  String wjid, {
  String? eventId,
}) async {
  final payload = await gateway.eventAttachmentUrl(wjid, eventId: eventId);
  final candidates = <dynamic>[
    payload['url'],
    payload['download_url'],
    payload['downloadUrl'],
    payload['file_url'],
    payload['fileUrl'],
    payload['path'],
    if (payload['data'] is Map<String, dynamic>) ...[
      (payload['data'] as Map<String, dynamic>)['url'],
      (payload['data'] as Map<String, dynamic>)['download_url'],
      (payload['data'] as Map<String, dynamic>)['downloadUrl'],
      (payload['data'] as Map<String, dynamic>)['file_url'],
      (payload['data'] as Map<String, dynamic>)['fileUrl'],
    ],
  ];
  for (final candidate in candidates) {
    if (candidate is String && candidate.trim().isNotEmpty) {
      return candidate.trim();
    }
  }
  return null;
}

Future<InfoPortalClient?> _resolveDirectInfoPortalClient(WidgetRef ref) async {
  final gateway = await ref.read(thuKitInfoPortalProvider.future);
  if (gateway is! ClientInfoPortalGateway) return null;
  final client = await ref.read(thuKitClientProvider.future);
  return client.infoPortal;
}

bool _isThesisDefenseEvent(InfoEventItem event) {
  final code = event.categoryCode?.trim() ?? '';
  final name = event.categoryName?.trim() ?? '';
  return code == '20010' || code == '20020' || name.contains('答辩');
}

String _formatYearMonth(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}';

String _shiftYearMonth(String monthStr, int deltaMonths) {
  final parts = monthStr.split('-');
  final now = DateTime.now();
  final year = parts.length >= 2
      ? (int.tryParse(parts[0]) ?? now.year)
      : now.year;
  final month = parts.length >= 2
      ? (int.tryParse(parts[1]) ?? now.month)
      : now.month;
  final shifted = DateTime(year, month + deltaMonths, 1);
  return _formatYearMonth(shifted);
}

List<InfoEventDateGroup> _groupFlatEventsByDate(List<InfoEventItem> items) {
  if (items.isEmpty) return const <InfoEventDateGroup>[];
  final datePattern = RegExp(r'(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})');
  final buckets = <String, List<InfoEventItem>>{};
  final seenPerDay = <String, Set<String>>{};

  for (final item in items) {
    final rawDate = item.date.trim();
    String dateKey;
    final match = datePattern.firstMatch(rawDate);
    if (match != null) {
      final y = match.group(1)!;
      final m = match.group(2)!.padLeft(2, '0');
      final d = match.group(3)!.padLeft(2, '0');
      dateKey = '$y-$m-$d';
    } else {
      dateKey = rawDate.isEmpty ? '待定日期' : rawDate;
    }
    final seen = seenPerDay.putIfAbsent(dateKey, () => <String>{});
    final dedupKey = item.id.trim().isNotEmpty
        ? item.id.trim()
        : '${item.title}|${item.startTime ?? ''}|${item.location ?? ''}';
    if (seen.add(dedupKey)) {
      buckets.putIfAbsent(dateKey, () => <InfoEventItem>[]).add(item);
    }
  }

  final sortedKeys = buckets.keys.toList()
    ..sort((a, b) {
      if (a == '待定日期' && b != '待定日期') return 1;
      if (b == '待定日期' && a != '待定日期') return -1;
      return a.compareTo(b);
    });

  return sortedKeys
      .map((key) {
        final dayEvents = buckets[key]!
          ..sort((a, b) => (a.startTime ?? '').compareTo(b.startTime ?? ''));
        return InfoEventDateGroup(dateLabel: key, events: dayEvents);
      })
      .toList(growable: false);
}

class InfoEventsPage extends ConsumerStatefulWidget {
  const InfoEventsPage({super.key});

  @override
  ConsumerState<InfoEventsPage> createState() => _InfoEventsPageState();
}

class _InfoEventsPageState extends ConsumerState<InfoEventsPage> {
  final TextEditingController _searchController = TextEditingController();

  _EventFilterMode _selectedFilter = _EventFilterMode.all;
  String? _selectedDynamicCategoryCode;
  String? _selectedDepartmentCode;
  bool _departmentFilterExpanded = false;
  String _activeKeyword = '';
  String _searchScope = 'future';
  String? _selectedDate;
  String? _selectedMonth;
  _FavoriteLookupMode _favoriteLookupMode = _FavoriteLookupMode.all;
  int _currentPage = 1;
  bool _hasMore = false;
  int _totalRows = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _errorMessage;
  int _requestGeneration = 0;

  List<InfoEventDateGroup> _groups = const <InfoEventDateGroup>[];
  final Map<String, bool> _favoriteOverrides = <String, bool>{};
  final Set<String> _togglingFavoriteIds = <String>{};
  final Map<String, bool> _likedOverrides = <String, bool>{};
  final Set<String> _togglingLikeIds = <String>{};
  final Map<String, Map<String, dynamic>> _eventMediaById =
      <String, Map<String, dynamic>>{};
  final Set<String> _requestedEventMediaIds = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_loadEvents(reset: true));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _isEventFavorited(InfoEventItem event) =>
      _favoriteOverrides[event.id] ?? event.isFavorited;

  bool _isEventLiked(InfoEventItem event) => _likedOverrides[event.id] ?? false;

  Future<void> _loadEvents({required bool reset}) async {
    final targetPage = reset ? 1 : _currentPage + 1;
    final generation = ++_requestGeneration;

    setState(() {
      if (reset) {
        _loading = true;
        _errorMessage = null;
      } else {
        _loadingMore = true;
      }
    });

    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      final InfoEventPage result;
      if (_selectedDate != null) {
        final dayEvents = await client.eventsDay(_selectedDate!);
        result = InfoEventPage(
          page: 1,
          totalPages: 1,
          totalRows: dayEvents.length,
          hasMore: false,
          groups: dayEvents.isEmpty
              ? const <InfoEventDateGroup>[]
              : <InfoEventDateGroup>[
                  InfoEventDateGroup(
                    dateLabel: _selectedDate!,
                    events: dayEvents,
                  ),
                ],
        );
      } else if (_selectedMonth != null) {
        final directClient = await _resolveDirectInfoPortalClient(ref);
        final List<InfoEventItem> monthItems;
        if (directClient != null) {
          monthItems = await ThuKitFailure.guard(
            () => directClient.eventsMonthFlat(
              _selectedMonth!,
              categoryCode:
                  _selectedDynamicCategoryCode ?? _selectedFilter.categoryCode,
              departmentCode: _selectedDepartmentCode,
            ),
          );
        } else {
          final parts = _selectedMonth!.split('-');
          final now = DateTime.now();
          final year = parts.length >= 2
              ? (int.tryParse(parts[0]) ?? now.year)
              : now.year;
          final month = parts.length >= 2
              ? (int.tryParse(parts[1]) ?? now.month)
              : now.month;
          final calendarDays = await client.eventsMonthCalendar(
            year: year,
            month: month,
          );
          monthItems = <InfoEventItem>[
            for (final day in calendarDays) ...day.events,
          ];
        }
        final grouped = _groupFlatEventsByDate(monthItems);
        result = InfoEventPage(
          page: 1,
          totalPages: 1,
          totalRows: monthItems.length,
          hasMore: false,
          groups: grouped,
        );
      } else if (_activeKeyword.isNotEmpty) {
        result = await client.searchEvents(
          _activeKeyword,
          scope: _searchScope,
          page: targetPage,
        );
      } else if (_selectedFilter.isFavorites) {
        final now = DateTime.now();
        final todayStr =
            '${now.year.toString().padLeft(4, '0')}-'
            '${now.month.toString().padLeft(2, '0')}-'
            '${now.day.toString().padLeft(2, '0')}';
        if (_favoriteLookupMode == _FavoriteLookupMode.byDay) {
          final dayStr = _selectedDate ?? todayStr;
          final items = await client.favoriteEventsByDay(dayStr);
          result = InfoEventPage(
            page: 1,
            totalPages: 1,
            totalRows: items.length,
            hasMore: false,
            groups: items.isEmpty
                ? const <InfoEventDateGroup>[]
                : <InfoEventDateGroup>[
                    InfoEventDateGroup(dateLabel: dayStr, events: items),
                  ],
          );
        } else if (_favoriteLookupMode == _FavoriteLookupMode.byMonth) {
          final monthStr = (_selectedDate ?? todayStr).substring(0, 7);
          final items = await client.favoriteEventsByMonth(monthStr);
          result = InfoEventPage(
            page: 1,
            totalPages: 1,
            totalRows: items.length,
            hasMore: false,
            groups: items.isEmpty
                ? const <InfoEventDateGroup>[]
                : <InfoEventDateGroup>[
                    InfoEventDateGroup(dateLabel: monthStr, events: items),
                  ],
          );
        } else {
          result = await client.favoriteEvents(page: targetPage);
        }
      } else if (_selectedFilter.isSubscribed) {
        result = await client.subscribedEvents(page: targetPage);
      } else {
        result = await client.events(
          category: _selectedDynamicCategoryCode ?? _selectedFilter.categoryCode,
          department: _selectedDepartmentCode,
          page: targetPage,
        );
      }

      if (!mounted || generation != _requestGeneration) return;
      final nextGroups = reset
          ? result.groups
          : _mergeDateGroups(_groups, result.groups);
      setState(() {
        _currentPage = result.page;
        _hasMore = result.hasMore;
        _totalRows = result.totalRows;
        _groups = nextGroups;
        _loading = false;
        _loadingMore = false;
        _errorMessage = null;
        if (reset) {
          _requestedEventMediaIds.clear();
          _eventMediaById.clear();
        }
      });
      unawaited(_prefetchEventMedia(client, nextGroups, generation));
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      final message = infoPortalFailureMessage(error);
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (reset) {
          _errorMessage = message;
        }
      });
      if (!reset) {
        showThudoToast(context, message);
      }
    }
  }

  Future<void> _prefetchEventMedia(
    ThuKitInfoPortalGateway client,
    List<InfoEventDateGroup> groups,
    int generation,
  ) async {
    final missing = <String>[];
    for (final group in groups) {
      for (final event in group.events) {
        final id = event.id.trim();
        if (id.isNotEmpty && _requestedEventMediaIds.add(id)) {
          missing.add(id);
        }
      }
    }
    if (missing.isEmpty) return;
    try {
      final rows = await client.eventMedia(missing);
      if (!mounted || generation != _requestGeneration || rows.isEmpty) return;
      final updates = indexEventMediaRows(rows, missing);
      if (updates.isNotEmpty) {
        setState(() => _eventMediaById.addAll(updates));
      }
    } on Object {
      // Event media previews are best-effort.
    }
  }

  List<InfoEventDateGroup> _mergeDateGroups(
    List<InfoEventDateGroup> existing,
    List<InfoEventDateGroup> incoming,
  ) {
    final map = <String, List<InfoEventItem>>{};
    final order = <String>[];

    void addGroup(InfoEventDateGroup group) {
      final bucket = map.putIfAbsent(group.dateLabel, () {
        order.add(group.dateLabel);
        return <InfoEventItem>[];
      });
      final existingIds = bucket.map((item) => item.id).toSet();
      for (final event in group.events) {
        if (existingIds.add(event.id)) {
          bucket.add(event);
        }
      }
    }

    for (final group in existing) {
      addGroup(group);
    }
    for (final group in incoming) {
      addGroup(group);
    }

    return order
        .map(
          (label) => InfoEventDateGroup(
            dateLabel: label,
            events: map[label] ?? const <InfoEventItem>[],
          ),
        )
        .toList(growable: false);
  }

  void _selectFilter(_EventFilterMode mode) {
    final clearsMonth =
        mode == _EventFilterMode.all || mode.isFavorites || mode.isSubscribed;
    if (_selectedFilter == mode &&
        _selectedDynamicCategoryCode == null &&
        _activeKeyword.isEmpty &&
        _selectedDate == null &&
        (!clearsMonth || _selectedMonth == null)) {
      return;
    }
    _searchController.clear();
    setState(() {
      _selectedFilter = mode;
      _selectedDynamicCategoryCode = null;
      if (mode.isFavorites || mode.isSubscribed) {
        _selectedDepartmentCode = null;
      }
      if (clearsMonth) {
        _selectedMonth = null;
      }
      _activeKeyword = '';
      _selectedDate = null;
    });
    unawaited(_loadEvents(reset: true));
  }

  void _selectDynamicCategory(String? categoryCode) {
    final normalized = categoryCode?.trim();
    final next = (normalized == null || normalized.isEmpty) ? null : normalized;
    if (_selectedDynamicCategoryCode == next &&
        _selectedFilter == _EventFilterMode.all &&
        _activeKeyword.isEmpty &&
        _selectedDate == null) {
      return;
    }
    _searchController.clear();
    setState(() {
      _selectedFilter = _EventFilterMode.all;
      _selectedDynamicCategoryCode = next;
      _activeKeyword = '';
      _selectedDate = null;
    });
    unawaited(_loadEvents(reset: true));
  }

  void _selectDepartment(String? departmentCode) {
    final normalized = departmentCode?.trim();
    final next = (normalized == null || normalized.isEmpty) ? null : normalized;
    if (_selectedDepartmentCode == next &&
        _activeKeyword.isEmpty &&
        _selectedDate == null) {
      return;
    }
    _searchController.clear();
    setState(() {
      if (_selectedFilter.isFavorites || _selectedFilter.isSubscribed) {
        _selectedFilter = _EventFilterMode.all;
      }
      _selectedDepartmentCode = next;
      _activeKeyword = '';
      _selectedDate = null;
    });
    unawaited(_loadEvents(reset: true));
  }

  Future<void> _openSubscriptionRulesDialog(InfoEventFilters? filters) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _EventSubscriptionRulesDialog(filters: filters),
    );
    if (!mounted) return;
    if (_selectedFilter.isSubscribed) {
      unawaited(_loadEvents(reset: true));
    }
  }

  void _submitSearch() {
    final keyword = _searchController.text.trim();
    setState(() {
      _activeKeyword = keyword;
      _selectedDate = null;
      if (keyword.isNotEmpty) {
        _selectedMonth = null;
      }
    });
    unawaited(_loadEvents(reset: true));
  }

  void _clearSearch() {
    _searchController.clear();
    if (_activeKeyword.isEmpty) {
      setState(() {});
      return;
    }
    setState(() {
      _activeKeyword = '';
    });
    unawaited(_loadEvents(reset: true));
  }

  void _selectSearchScope(String scope) {
    if (_searchScope == scope) return;
    setState(() {
      _searchScope = scope;
    });
    if (_activeKeyword.isNotEmpty) {
      unawaited(_loadEvents(reset: true));
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initialDate = _selectedDate != null
        ? (DateTime.tryParse(_selectedDate!) ?? now)
        : now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 2),
    );
    if (picked == null || !mounted) return;
    final formatted =
        '${picked.year.toString().padLeft(4, '0')}-'
        '${picked.month.toString().padLeft(2, '0')}-'
        '${picked.day.toString().padLeft(2, '0')}';
    _searchController.clear();
    setState(() {
      _selectedDate = formatted;
      _selectedMonth = null;
      _activeKeyword = '';
    });
    unawaited(_loadEvents(reset: true));
  }

  void _clearDate() {
    if (_selectedDate == null) return;
    setState(() {
      _selectedDate = null;
    });
    unawaited(_loadEvents(reset: true));
  }

  void _toggleMonthView() {
    _searchController.clear();
    if (_selectedMonth != null) {
      setState(() {
        _selectedMonth = null;
      });
    } else {
      final baseDate = _selectedDate != null
          ? (DateTime.tryParse(_selectedDate!) ?? DateTime.now())
          : DateTime.now();
      setState(() {
        _selectedMonth = _formatYearMonth(baseDate);
        _selectedDate = null;
        _activeKeyword = '';
        if (_selectedFilter.isFavorites || _selectedFilter.isSubscribed) {
          _selectedFilter = _EventFilterMode.all;
        }
      });
    }
    unawaited(_loadEvents(reset: true));
  }

  void _shiftSelectedMonth(int deltaMonths) {
    final current = _selectedMonth;
    if (current == null) return;
    setState(() {
      _selectedMonth = _shiftYearMonth(current, deltaMonths);
    });
    unawaited(_loadEvents(reset: true));
  }

  void _clearMonth() {
    if (_selectedMonth == null) return;
    setState(() {
      _selectedMonth = null;
    });
    unawaited(_loadEvents(reset: true));
  }

  Future<void> _openWeekCalendarSheet() async {
    final now = DateTime.now();
    final initial = _selectedDate ??
        '${now.year.toString().padLeft(4, '0')}-'
            '${now.month.toString().padLeft(2, '0')}-'
            '${now.day.toString().padLeft(2, '0')}';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680, maxHeight: 620),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: _EventWeekCalendarSheet(initialDateStr: initial),
          ),
        ),
      ),
    );
  }

  Future<void> _toggleFavorite(InfoEventItem event) async {
    if (_togglingFavoriteIds.contains(event.id)) return;
    final previous = _isEventFavorited(event);
    final next = !previous;

    setState(() {
      _togglingFavoriteIds.add(event.id);
      _favoriteOverrides[event.id] = next;
    });

    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      await client.setEventFavorite(event.id, favorited: next);
      if (!mounted) return;
      showThudoToast(context, next ? '已收藏活动' : '已取消收藏');
      if (_selectedFilter.isFavorites && !next) {
        unawaited(_loadEvents(reset: true));
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _favoriteOverrides[event.id] = previous;
      });
      showThudoToast(context, infoPortalFailureMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _togglingFavoriteIds.remove(event.id);
        });
      }
    }
  }

  Future<void> _toggleLike(InfoEventItem event) async {
    if (_togglingLikeIds.contains(event.id)) return;
    final previous = _isEventLiked(event);
    final next = !previous;

    setState(() {
      _togglingLikeIds.add(event.id);
      _likedOverrides[event.id] = next;
    });

    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      await client.setEventLike(event.id, liked: next);
      if (!mounted) return;
      showThudoToast(context, next ? '已点赞活动' : '已取消点赞');
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _likedOverrides[event.id] = previous;
      });
      showThudoToast(context, infoPortalFailureMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _togglingLikeIds.remove(event.id);
        });
      }
    }
  }

  Future<void> _openEventDetail(InfoEventItem event) async {
    await showThudoDialog<void>(
      context: context,
      builder: (dialogContext) {
        final viewport = MediaQuery.sizeOf(dialogContext);
        final dialogWidth = (viewport.width * 0.88).clamp(320.0, 780.0);
        final dialogHeight = (viewport.height * 0.82).clamp(380.0, 760.0);
        return ThudoDialog(
          constraints: BoxConstraints(
            maxWidth: dialogWidth + 48,
            maxHeight: dialogHeight + 64,
          ),
          body: SizedBox(
            width: dialogWidth,
            height: dialogHeight,
            child: _EventDetailDialogBody(
            event: event,
            initialFavorited: _isEventFavorited(event),
            initialLiked: _isEventLiked(event),
            onFavoriteChanged: (favorited) {
              if (!mounted) return;
              setState(() {
                _favoriteOverrides[event.id] = favorited;
              });
              if (_selectedFilter.isFavorites && !favorited) {
                unawaited(_loadEvents(reset: true));
              }
            },
            onLikeChanged: (liked) {
              if (!mounted) return;
              setState(() {
                _likedOverrides[event.id] = liked;
              });
            },
          ),
        ),
        );
      },
    );
  }

  void _openEventsWebView() {
    unawaited(
      openAuthenticatedWebView(
        context,
        title: '校内活动日程',
        url: _infoEventsWebUrl,
        subtitle: '信息门户活动日程网页版',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final filtersAsync = ref.watch(infoEventFiltersProvider);
    final dynamicFilters = filtersAsync.value;
    final dynamicCategories =
        dynamicFilters?.categories ?? const <InfoEventCategoryOption>[];
    final dynamicDepartments =
        dynamicFilters?.departments ?? const <InfoEventDepartmentOption>[];

    return ThudoPageScaffold(
      title: const Text('校内活动日程'),
      actions: [
        ThudoIconButton(
          tooltip: '刷新',
          onPressed: _loading ? null : () => _loadEvents(reset: true),
          icon: const Icon(Icons.refresh_rounded),
        ),
        ThudoIconButton(
          tooltip: '在网页中打开',
          onPressed: _openEventsWebView,
          icon: const Icon(Icons.open_in_browser_rounded),
        ),
      ],
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (_hasMore &&
                  !_loading &&
                  !_loadingMore &&
                  notification.metrics.maxScrollExtent > 0 &&
                  notification.metrics.pixels >=
                      notification.metrics.maxScrollExtent - 240) {
                unawaited(_loadEvents(reset: false));
              }
              return false;
            },
            child: RefreshIndicator(
              onRefresh: () => _loadEvents(reset: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                children: [
                  ThudoFixedProgressSlot(
                    active: _loading && _groups.isNotEmpty,
                  ),
                  const SizedBox(height: 4),
                ThudoSurface(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 720;
                        final searchField = ThudoTextField(
                          key: const Key('info_events_search_field'),
                          controller: _searchController,
                          hint: '搜索活动标题、主讲人或地点',
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => _submitSearch(),
                          onChanged: (_) => setState(() {}),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 18,
                          ),
                          suffixIcon: _searchController.text.isEmpty
                              ? null
                              : ThudoIconButton(
                                  tooltip: '清空搜索',
                                  onPressed: _clearSearch,
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                  ),
                                ),
                        );
                        final searchButton = ThudoButton(
                          key: const Key('info_events_search_button'),
                          variant: FButtonVariant.primary,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
                          onPress: _submitSearch,
                          prefix: const Icon(Icons.search_rounded, size: 16),
                          child: const Text('搜索'),
                        );
                        final viewSwitchPills = Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ThudoFilterPill(
                              label: _EventFilterMode.all.label,
                              selected:
                                  _activeKeyword.isEmpty &&
                                  _selectedDate == null &&
                                  _selectedMonth == null &&
                                  _selectedFilter == _EventFilterMode.all &&
                                  _selectedDynamicCategoryCode == null,
                              expand: false,
                              onPressed: () =>
                                  _selectFilter(_EventFilterMode.all),
                            ),
                            ThudoFilterPill(
                              key: const Key('info_events_date_picker_pill'),
                              label: _selectedDate ?? '单日活动',
                              icon: Icons.calendar_today_rounded,
                              selected: _selectedDate != null,
                              expand: false,
                              onPressed: _pickDate,
                            ),
                            ThudoFilterPill(
                              key: const Key('info_events_week_view_pill'),
                              label: '周视图',
                              icon: Icons.view_week_outlined,
                              selected: false,
                              expand: false,
                              onPressed: _openWeekCalendarSheet,
                            ),
                            ThudoFilterPill(
                              key: const Key('info_events_month_view_pill'),
                              label: _selectedMonth ?? '月视图',
                              icon: Icons.calendar_month_rounded,
                              selected: _selectedMonth != null,
                              expand: false,
                              onPressed: _toggleMonthView,
                            ),
                            ThudoFilterPill(
                              key: const Key('info_events_subscribed_pill'),
                              label: _EventFilterMode.subscribed.label,
                              icon: Icons.notifications_active_outlined,
                              selected:
                                  _activeKeyword.isEmpty &&
                                  _selectedDate == null &&
                                  _selectedMonth == null &&
                                  _selectedFilter ==
                                      _EventFilterMode.subscribed,
                              expand: false,
                              onPressed: () =>
                                  _selectFilter(_EventFilterMode.subscribed),
                            ),
                            ThudoFilterPill(
                              label: _EventFilterMode.favorites.label,
                              icon: Icons.star_rounded,
                              selected:
                                  _activeKeyword.isEmpty &&
                                  _selectedDate == null &&
                                  _selectedMonth == null &&
                                  _selectedFilter == _EventFilterMode.favorites,
                              expand: false,
                              onPressed: () =>
                                  _selectFilter(_EventFilterMode.favorites),
                            ),
                          ],
                        );
                        if (isWide) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 360,
                                ),
                                child: searchField,
                              ),
                              const SizedBox(width: 8),
                              searchButton,
                              const SizedBox(width: 12),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: viewSwitchPills,
                                ),
                              ),
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(child: searchField),
                                const SizedBox(width: 8),
                                searchButton,
                              ],
                            ),
                            const SizedBox(height: 8),
                            viewSwitchPills,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (dynamicCategories.isNotEmpty) ...[
                          for (final cat in dynamicCategories)
                            ThudoFilterPill(
                              key: Key('info_events_category_${cat.code}'),
                              label: cat.count != null
                                  ? '${cat.name} (${cat.count})'
                                  : cat.name,
                              selected:
                                  _activeKeyword.isEmpty &&
                                  _selectedDate == null &&
                                  _selectedFilter == _EventFilterMode.all &&
                                  _selectedDynamicCategoryCode == cat.code,
                              expand: false,
                              onPressed: () => _selectDynamicCategory(
                                _selectedDynamicCategoryCode == cat.code
                                    ? null
                                    : cat.code,
                              ),
                            ),
                        ] else ...[
                          for (final mode in _EventFilterMode.values.where(
                            (m) =>
                                m != _EventFilterMode.all &&
                                !m.isSubscribed &&
                                !m.isFavorites,
                          ))
                            ThudoFilterPill(
                              label: mode.label,
                              selected:
                                  _activeKeyword.isEmpty &&
                                  _selectedDate == null &&
                                  _selectedFilter == mode,
                              expand: false,
                              onPressed: () => _selectFilter(mode),
                            ),
                        ],
                        if (_selectedFilter.isFavorites &&
                            _activeKeyword.isEmpty &&
                            _selectedDate == null) ...[
                          ThudoFilterPill(
                            key: const Key('info_events_fav_all_pill'),
                            label: '全部收藏',
                            selected:
                                _favoriteLookupMode == _FavoriteLookupMode.all,
                            expand: false,
                            onPressed: () {
                              setState(
                                () => _favoriteLookupMode =
                                    _FavoriteLookupMode.all,
                              );
                              unawaited(_loadEvents(reset: true));
                            },
                          ),
                          ThudoFilterPill(
                            key: const Key('info_events_fav_by_day_pill'),
                            label: '按日收藏',
                            selected:
                                _favoriteLookupMode ==
                                _FavoriteLookupMode.byDay,
                            expand: false,
                            onPressed: () {
                              setState(
                                () => _favoriteLookupMode =
                                    _FavoriteLookupMode.byDay,
                              );
                              unawaited(_loadEvents(reset: true));
                            },
                          ),
                          ThudoFilterPill(
                            key: const Key('info_events_fav_by_month_pill'),
                            label: '按月收藏',
                            selected:
                                _favoriteLookupMode ==
                                _FavoriteLookupMode.byMonth,
                            expand: false,
                            onPressed: () {
                              setState(
                                () => _favoriteLookupMode =
                                    _FavoriteLookupMode.byMonth,
                              );
                              unawaited(_loadEvents(reset: true));
                            },
                          ),
                        ],
                        if (dynamicDepartments.isNotEmpty &&
                            !_selectedFilter.isFavorites &&
                            !_selectedFilter.isSubscribed)
                          Builder(
                            builder: (context) {
                              final selectedDeptName =
                                  _selectedDepartmentCode == null
                                  ? null
                                  : dynamicDepartments
                                        .where(
                                          (d) =>
                                              d.code == _selectedDepartmentCode,
                                        )
                                        .map((d) => d.name)
                                        .firstOrNull;
                              final isExpanded =
                                  _departmentFilterExpanded ||
                                  _selectedDepartmentCode != null ||
                                  _selectedDynamicCategoryCode != null;
                              return ThudoFilterPill(
                                key: const Key(
                                  'info_events_department_toggle_pill',
                                ),
                                label: selectedDeptName != null
                                    ? '部门：$selectedDeptName'
                                    : '按部门筛选',
                                icon: isExpanded
                                    ? Icons.expand_less_rounded
                                    : Icons.apartment_rounded,
                                selected:
                                    _selectedDepartmentCode != null ||
                                    _departmentFilterExpanded,
                                expand: false,
                                onPressed: () {
                                  setState(() {
                                    _departmentFilterExpanded =
                                        !_departmentFilterExpanded;
                                  });
                                },
                              );
                            },
                          ),
                        ThudoFilterPill(
                          key: const Key(
                            'info_events_subscription_rules_button',
                          ),
                          label: '订阅规则管理',
                          icon: Icons.tune_rounded,
                          selected: false,
                          expand: false,
                          onPressed: () =>
                              _openSubscriptionRulesDialog(dynamicFilters),
                        ),
                      ],
                    ),
                    ThudoCollapsibleSection(
                      expanded:
                          dynamicDepartments.isNotEmpty &&
                          !_selectedFilter.isFavorites &&
                          !_selectedFilter.isSubscribed &&
                          (_departmentFilterExpanded ||
                              _selectedDepartmentCode != null ||
                              _selectedDynamicCategoryCode != null),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Builder(
                          builder: (context) {
                            final userProfile = ref
                                .watch(infoUserProfileProvider)
                                .value;
                            final myUnitCode =
                                userProfile?.unitCode?.trim() ?? '';
                            final myUnitName =
                                userProfile?.unitName?.trim() ?? '';
                            final myDept =
                                (myUnitCode.isNotEmpty || myUnitName.isNotEmpty)
                                ? dynamicDepartments
                                      .where(
                                        (d) =>
                                            (myUnitCode.isNotEmpty &&
                                                d.code == myUnitCode) ||
                                            (myUnitName.isNotEmpty &&
                                                (d.name == myUnitName ||
                                                    d.name.contains(
                                                      myUnitName,
                                                    ))),
                                      )
                                      .firstOrNull
                                : null;
                            return SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  ThudoFilterPill(
                                    key: const Key(
                                      'info_events_department_all',
                                    ),
                                    label: '全部部门',
                                    selected: _selectedDepartmentCode == null,
                                    expand: false,
                                    onPressed: () => _selectDepartment(null),
                                  ),
                                  if (myDept != null) ...[
                                    const SizedBox(width: 6),
                                    ThudoFilterPill(
                                      key: const Key(
                                        'info_events_my_dept_pill',
                                      ),
                                      label: '我的院系 · ${myDept.name}',
                                      icon: Icons.school_outlined,
                                      selected:
                                          _selectedDepartmentCode ==
                                          myDept.code,
                                      expand: false,
                                      onPressed: () => _selectDepartment(
                                        _selectedDepartmentCode == myDept.code
                                            ? null
                                            : myDept.code,
                                      ),
                                    ),
                                  ],
                                  for (final dept in dynamicDepartments)
                                    if (myDept == null ||
                                        dept.code != myDept.code) ...[
                                      const SizedBox(width: 6),
                                      ThudoFilterPill(
                                        key: Key(
                                          'info_events_department_${dept.code}',
                                        ),
                                        label: dept.name,
                                        selected:
                                            _selectedDepartmentCode ==
                                            dept.code,
                                        expand: false,
                                        onPressed: () => _selectDepartment(
                                          _selectedDepartmentCode == dept.code
                                              ? null
                                              : dept.code,
                                        ),
                                      ),
                                    ],
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    if (_selectedDate != null) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(
                            Icons.event_rounded,
                            size: 15,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '正在查看 $_selectedDate 的单日活动'
                              '${_totalRows > 0 ? '（共 $_totalRows 场）' : ''}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.muted),
                            ),
                          ),
                          ThudoButton(
                            key: const Key('info_events_clear_date_button'),
                            variant: FButtonVariant.ghost,
                            size: FButtonSizeVariant.xs,
                            onPress: _clearDate,
                            child: const Text('清除日期'),
                          ),
                        ],
                      ),
                    ],
                    if (_selectedMonth != null) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(
                            Icons.calendar_month_rounded,
                            size: 15,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '正在查看 $_selectedMonth 月视图'
                              '${_totalRows > 0 ? '（共 $_totalRows 场 · ${_groups.length} 天）' : ''}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.muted),
                            ),
                          ),
                          ThudoIconButton(
                            key: const Key('info_events_month_prev_button'),
                            tooltip: '上个月',
                            onPressed: _loading
                                ? null
                                : () => _shiftSelectedMonth(-1),
                            icon: const Icon(
                              Icons.chevron_left_rounded,
                              size: 18,
                            ),
                          ),
                          ThudoIconButton(
                            key: const Key('info_events_month_next_button'),
                            tooltip: '下个月',
                            onPressed: _loading
                                ? null
                                : () => _shiftSelectedMonth(1),
                            icon: const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                            ),
                          ),
                          ThudoButton(
                            key: const Key('info_events_clear_month_button'),
                            variant: FButtonVariant.ghost,
                            size: FButtonSizeVariant.xs,
                            onPress: _clearMonth,
                            child: const Text('退出月视图'),
                          ),
                        ],
                      ),
                    ],
                    if (_activeKeyword.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(
                            Icons.filter_alt_outlined,
                            size: 15,
                            color: colors.muted,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '正在搜索“$_activeKeyword”'
                              '${_totalRows > 0 ? '（共 $_totalRows 条结果）' : ''}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.muted),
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
                      const SizedBox(height: 6),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final option in const [
                            ('future', '即将开始'),
                            ('past', '往期活动'),
                            ('all', '全部时间'),
                          ])
                            ChoiceChip(
                              key: Key('info_events_search_scope_${option.$1}'),
                              label: Text(option.$2),
                              selected: _searchScope == option.$1,
                              onSelected: (_) => _selectSearchScope(option.$1),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (_loading && _groups.isEmpty)
                const ThudoNewsFeedSkeleton(showBanner: false)
              else if (_errorMessage != null && _groups.isEmpty)
                _EventsErrorCard(
                  message: _errorMessage!,
                  onRetry: () => _loadEvents(reset: true),
                  onOpenWebView: _openEventsWebView,
                )
              else if (_groups.isEmpty)
                _EventsStatusCard(
                  icon: _selectedFilter.isFavorites
                      ? Icons.star_border_rounded
                      : _selectedFilter.isSubscribed
                      ? Icons.notifications_none_rounded
                      : Icons.event_busy_rounded,
                  title: _selectedDate != null
                      ? '$_selectedDate 暂无校内活动'
                      : _selectedMonth != null
                      ? '$_selectedMonth 暂无校内活动'
                      : _activeKeyword.isNotEmpty
                      ? '未找到匹配的活动'
                      : _selectedFilter.isFavorites
                      ? '暂无收藏的活动'
                      : _selectedFilter.isSubscribed
                      ? '暂无已订阅的活动'
                      : '当前分类暂无活动',
                  subtitle: _selectedDate != null
                      ? '可以切换其他日期，或清除日期筛选查看近期全部活动。'
                      : _selectedMonth != null
                      ? '可以切换其他月份、调整分类/部门筛选，或退出月视图查看全部活动。'
                      : _activeKeyword.isNotEmpty
                      ? '尝试换个关键词，或清除搜索后按分类浏览。'
                      : '可以切换其他活动分类，或点击右上角打开网页版查看。',
                )
              else ...[
                for (final group in _groups) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 8, left: 4),
                    child: Row(
                      children: [
                        Container(
                          width: 4,
                          height: 16,
                          decoration: BoxDecoration(
                            color: colors.primary,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          group.dateLabel.isEmpty ? '待定日期' : group.dateLabel,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colors.ink,
                              ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${group.events.length} 场',
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: colors.muted),
                        ),
                      ],
                    ),
                  ),
                  for (final event in group.events) ...[
                    _EventItemCard(
                      event: event,
                      groupDateLabel: group.dateLabel,
                      media: _eventMediaById[event.id],
                      favorited: _isEventFavorited(event),
                      togglingFavorite: _togglingFavoriteIds.contains(event.id),
                      liked: _isEventLiked(event),
                      togglingLike: _togglingLikeIds.contains(event.id),
                      onTap: () => _openEventDetail(event),
                      onToggleFavorite: () => _toggleFavorite(event),
                      onToggleLike: () => _toggleLike(event),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 6),
                ],
                if (_hasMore)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Center(
                      child: ThudoButton(
                        variant: FButtonVariant.outline,
                        size: FButtonSizeVariant.sm,
                        mainAxisSize: MainAxisSize.min,
                        loading: _loadingMore,
                        loadingLabel: '正在加载更多…',
                        onPress: _loadingMore
                            ? null
                            : () => _loadEvents(reset: false),
                        prefix: const Icon(
                          Icons.expand_more_rounded,
                          size: 16,
                        ),
                        child: const Text('加载更多活动'),
                      ),
                    ),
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
}

class _EventItemCard extends StatelessWidget {
  const _EventItemCard({
    required this.event,
    this.groupDateLabel = '',
    this.media,
    required this.favorited,
    required this.togglingFavorite,
    required this.liked,
    required this.togglingLike,
    required this.onTap,
    required this.onToggleFavorite,
    required this.onToggleLike,
  });

  final InfoEventItem event;
  final String groupDateLabel;
  final Map<String, dynamic>? media;
  final bool favorited;
  final bool togglingFavorite;
  final bool liked;
  final bool togglingLike;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;
  final VoidCallback onToggleLike;

  ({String topLabel, String dayText, String? bottomLabel, bool isToday})
  _parseBadgeDate() {
    final now = DateTime.now();
    final candidates = <String>[
      event.date.trim(),
      groupDateLabel.trim(),
    ];
    DateTime? parsed;
    int? parsedMonth;
    int? parsedDay;

    for (final raw in candidates) {
      if (raw.isEmpty) continue;
      final isoMatch = RegExp(r'(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})').firstMatch(raw);
      if (isoMatch != null) {
        final y = int.tryParse(isoMatch.group(1)!);
        final m = int.tryParse(isoMatch.group(2)!);
        final d = int.tryParse(isoMatch.group(3)!);
        if (y != null && m != null && d != null) {
          parsed = DateTime(y, m, d);
          parsedMonth = m;
          parsedDay = d;
          break;
        }
      }
      final cnMatch = RegExp(r'(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]?').firstMatch(raw);
      if (cnMatch != null) {
        final m = int.tryParse(cnMatch.group(1)!);
        final d = int.tryParse(cnMatch.group(2)!);
        if (m != null && d != null) {
          parsed = DateTime(now.year, m, d);
          parsedMonth = m;
          parsedDay = d;
          break;
        }
      }
    }

    final isToday = parsed != null &&
        parsed.year == now.year &&
        parsed.month == now.month &&
        parsed.day == now.day;
    final start = event.startTime?.trim() ?? '';
    final bottom = start.isNotEmpty ? start : null;
    if (parsedMonth != null && parsedDay != null) {
      return (
        topLabel: isToday ? '今天' : '$parsedMonth月',
        dayText: parsedDay.toString().padLeft(2, '0'),
        bottomLabel: bottom,
        isToday: isToday,
      );
    }
    return (
      topLabel: '活动',
      dayText: '--',
      bottomLabel: bottom,
      isToday: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final timeText = _formatEventTime(event);
    final badge = _parseBadgeDate();
    final isDefense = _isThesisDefenseEvent(event);
    final titleEn = event.titleEn?.trim() ?? '';
    final onlineUrl = event.onlineUrl?.trim() ?? '';
    final handoutUrl = event.handoutUrl?.trim() ?? '';
    final visibleTags = event.tags
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList(growable: false);

    return ThudoSurface(
      padding: EdgeInsets.zero,
      child: ThudoTappable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ThudoTearOffDateBadge(
                    topLabel: badge.topLabel,
                    dayText: badge.dayText,
                    bottomLabel: badge.bottomLabel,
                    accentColor: badge.isToday ? tokens.danger : colors.primary,
                    width: 52,
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (event.categoryName != null &&
                            event.categoryName!.trim().isNotEmpty) ...[
                          ThudoStatusPill(
                            label: event.categoryName!.trim(),
                            tone: badge.isToday
                                ? ThudoStatusTone.danger
                                : ThudoStatusTone.primary,
                            compact: true,
                          ),
                          const SizedBox(height: 6),
                        ],
                        Text(
                          event.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.ink,
                            height: 1.3,
                          ),
                        ),
                        if (titleEn.isNotEmpty &&
                            titleEn != event.title.trim()) ...[
                          const SizedBox(height: 3),
                          Text(
                            titleEn,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.muted,
                              height: 1.25,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 12,
                          runSpacing: 5,
                          children: [
                            if (timeText.isNotEmpty)
                              _EventMetaRow(
                                icon: Icons.schedule_rounded,
                                text: timeText,
                              ),
                            if (event.location != null &&
                                event.location!.trim().isNotEmpty)
                              _EventMetaRow(
                                icon: Icons.location_on_outlined,
                                text: event.location!.trim(),
                              ),
                            if (event.speaker != null &&
                                event.speaker!.trim().isNotEmpty)
                              _EventMetaRow(
                                icon: Icons.person_outline_rounded,
                                text:
                                    '${isDefense ? '答辩人' : '主讲'}：${event.speaker!.trim()}',
                              ),
                            if (event.publisherName != null &&
                                event.publisherName!.trim().isNotEmpty)
                              _EventMetaRow(
                                icon: Icons.apartment_rounded,
                                text: event.publisherName!.trim(),
                              )
                            else if (event.organizer != null &&
                                event.organizer!.trim().isNotEmpty)
                              _EventMetaRow(
                                icon: Icons.apartment_rounded,
                                text: event.organizer!.trim(),
                              ),
                            if (onlineUrl.isNotEmpty)
                              const ThudoStatusPill(
                                icon: Icons.videocam_outlined,
                                label: '线上会议',
                                tone: ThudoStatusTone.info,
                                compact: true,
                              ),
                            if (handoutUrl.isNotEmpty)
                              const ThudoStatusPill(
                                icon: Icons.menu_book_outlined,
                                label: '含讲义',
                                tone: ThudoStatusTone.neutral,
                                compact: true,
                              ),
                            if (_extractEventMediaInfo(media)
                                case final mediaInfo?
                                when mediaInfo.imageUrl.isEmpty)
                              ThudoStatusPill(
                                key: ValueKey('event-media-pill-${event.id}'),
                                icon: mediaInfo.isVideo
                                    ? Icons.play_circle_outline_rounded
                                    : Icons.image_outlined,
                                label: mediaInfo.badgeLabel,
                                tone: ThudoStatusTone.info,
                                compact: true,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_extractEventMediaInfo(media) case final mediaInfo?
                      when mediaInfo.imageUrl.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    _EventMediaThumbnail(
                      key: ValueKey('event-media-thumb-${event.id}'),
                      imageUrl: mediaInfo.imageUrl,
                      isVideo: mediaInfo.isVideo,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: colors.border.withValues(alpha: 0.38),
                      width: 0.75,
                    ),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: visibleTags.isNotEmpty
                          ? Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              runSpacing: 5,
                              children: [
                                for (final tag in visibleTags)
                                  ThudoStatusPill(
                                    label: '#$tag',
                                    tone: ThudoStatusTone.neutral,
                                    compact: true,
                                  ),
                              ],
                            )
                          : const SizedBox.shrink(),
                    ),
                    const SizedBox(width: 8),
                    ThudoIconButton(
                      key: Key('info_event_like_${event.id}'),
                      tooltip: liked ? '取消点赞' : '点赞活动',
                      onPressed: togglingLike ? null : onToggleLike,
                      icon: Icon(
                        liked
                            ? Icons.thumb_up_rounded
                            : Icons.thumb_up_outlined,
                        size: 18,
                        color: liked ? colors.primary : colors.muted,
                      ),
                    ),
                    ThudoIconButton(
                      tooltip: favorited ? '取消收藏' : '收藏活动',
                      onPressed: togglingFavorite ? null : onToggleFavorite,
                      icon: Icon(
                        favorited
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: favorited ? colors.amber : colors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EventDetailDialogBody extends ConsumerStatefulWidget {
  const _EventDetailDialogBody({
    required this.event,
    required this.initialFavorited,
    required this.initialLiked,
    required this.onFavoriteChanged,
    required this.onLikeChanged,
  });

  final InfoEventItem event;
  final bool initialFavorited;
  final bool initialLiked;
  final ValueChanged<bool> onFavoriteChanged;
  final ValueChanged<bool> onLikeChanged;

  @override
  ConsumerState<_EventDetailDialogBody> createState() =>
      _EventDetailDialogBodyState();
}

class _EventDetailDialogBodyState
    extends ConsumerState<_EventDetailDialogBody> {
  InfoEventDetail? _detail;
  bool _loading = true;
  String? _errorMessage;
  bool _exportingIcs = false;
  bool _togglingFavorite = false;
  bool _togglingLike = false;
  bool _translating = false;
  String? _translatedText;
  String? _translateError;
  late bool _favorited;
  late bool _liked;

  @override
  void initState() {
    super.initState();
    _favorited = widget.initialFavorited;
    _liked = widget.initialLiked;
    unawaited(_loadDetail());
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      final detail = await client.eventDetail(widget.event.id);
      bool? liveLiked;
      try {
        liveLiked = await client.eventIsLike(widget.event.id);
      } catch (_) {
        liveLiked = null;
      }
      if (!mounted) return;
      setState(() {
        _detail = detail;
        if (liveLiked != null) {
          _liked = liveLiked;
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = infoPortalFailureMessage(error);
      });
    }
  }

  Future<void> _translateEvent() async {
    if (_translating) return;
    setState(() {
      _translating = true;
      _translateError = null;
    });
    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      final text = await client.eventAiTranslate(widget.event.id);
      if (!mounted) return;
      setState(() {
        _translatedText = text;
        _translating = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _translating = false;
        _translateError = infoPortalFailureMessage(error);
      });
    }
  }

  Future<void> _exportIcs() async {
    if (_exportingIcs) return;
    setState(() => _exportingIcs = true);
    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      final icsText = await client.exportEventIcs(
        _detail?.event ?? widget.event,
      );
      await Clipboard.setData(ClipboardData(text: icsText));
      if (!mounted) return;
      showThudoToast(context, '已复制 ICS 日历内容到剪贴板');
    } catch (error) {
      if (!mounted) return;
      showThudoToast(context, infoPortalFailureMessage(error));
    } finally {
      if (mounted) {
        setState(() => _exportingIcs = false);
      }
    }
  }

  Future<void> _toggleFavorite() async {
    if (_togglingFavorite) return;
    final previous = _favorited;
    final next = !previous;
    setState(() {
      _togglingFavorite = true;
      _favorited = next;
    });
    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      await client.setEventFavorite(widget.event.id, favorited: next);
      if (!mounted) return;
      widget.onFavoriteChanged(next);
      showThudoToast(context, next ? '已收藏活动' : '已取消收藏');
    } catch (error) {
      if (!mounted) return;
      setState(() => _favorited = previous);
      showThudoToast(context, infoPortalFailureMessage(error));
    } finally {
      if (mounted) {
        setState(() => _togglingFavorite = false);
      }
    }
  }

  Future<void> _toggleLike() async {
    if (_togglingLike) return;
    final previous = _liked;
    final next = !previous;
    setState(() {
      _togglingLike = true;
      _liked = next;
    });
    try {
      final client = await ref.read(thuKitInfoPortalProvider.future);
      await client.setEventLike(widget.event.id, liked: next);
      if (!mounted) return;
      widget.onLikeChanged(next);
      showThudoToast(context, next ? '已点赞活动' : '已取消点赞');
    } catch (error) {
      if (!mounted) return;
      setState(() => _liked = previous);
      showThudoToast(context, infoPortalFailureMessage(error));
    } finally {
      if (mounted) {
        setState(() => _togglingLike = false);
      }
    }
  }

  void _openExternalLink(
    String url, {
    String? title,
    String subtitle = '活动报名 / 外部链接',
  }) {
    unawaited(
      openAuthenticatedWebView(
        context,
        title: (title != null && title.trim().isNotEmpty)
            ? title.trim()
            : (_detail?.event ?? widget.event).title,
        url: url,
        subtitle: subtitle,
      ),
    );
  }

  List<String> _extractAttachmentIds() {
    final ids = <String>[];
    final seen = <String>{};
    final pattern = RegExp(r'wjid=([A-Za-z0-9_-]+)');
    final sources = <String>[
      if (_detail != null) _detail!.bodyHtml,
      if (_detail != null) ..._detail!.externalLinks,
    ];
    for (final text in sources) {
      for (final match in pattern.allMatches(text)) {
        final id = match.group(1);
        if (id != null && id.isNotEmpty && seen.add(id)) {
          ids.add(id);
        }
      }
    }
    return ids;
  }

  List<InfoEventAttachment> _resolvedAttachments() {
    final result = <InfoEventAttachment>[];
    final seenWjids = <String>{};
    final seenUrls = <String>{};

    for (final item in _detail?.attachments ?? const <InfoEventAttachment>[]) {
      final wjid = item.wjid?.trim() ?? '';
      final url = item.url?.trim() ?? '';
      if (wjid.isEmpty && url.isEmpty) continue;
      if (wjid.isNotEmpty && !seenWjids.add(wjid)) continue;
      if (url.isNotEmpty && !seenUrls.add(url)) continue;
      result.add(item);
    }

    for (final wjid in _extractAttachmentIds()) {
      if (seenWjids.add(wjid)) {
        result.add(
          InfoEventAttachment(
            name: '活动附件 ${result.length + 1}',
            wjid: wjid,
          ),
        );
      }
    }
    return result;
  }

  Future<void> _openEventAttachment(
    String wjid, {
    String? eventId,
    String? title,
  }) async {
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      final url = await resolveEventAttachmentUrl(
        gateway,
        wjid,
        eventId: eventId,
      );
      if (!mounted) return;
      if (url == null || url.isEmpty) {
        showThudoToast(context, '未获取到附件下载地址', isError: true);
        return;
      }
      _openExternalLink(url, title: title, subtitle: '活动附件');
    } on Object catch (error) {
      if (!mounted) return;
      showThudoToast(context, infoPortalFailureMessage(error), isError: true);
    }
  }

  Future<void> _openAttachmentItem(InfoEventAttachment attachment) async {
    final title = attachment.name.trim();
    final directUrl = attachment.url?.trim() ?? '';
    if (directUrl.isNotEmpty) {
      _openExternalLink(directUrl, title: title, subtitle: '活动附件');
      return;
    }
    final wjid = attachment.wjid?.trim() ?? '';
    if (wjid.isNotEmpty) {
      final eventId = (_detail?.event ?? widget.event).id.trim();
      await _openEventAttachment(
        wjid,
        eventId: eventId.isEmpty ? null : eventId,
        title: title,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final event = _detail?.event ?? widget.event;
    final isDefense = _isThesisDefenseEvent(event);
    final timeText = _formatEventTime(event);
    final titleEn = event.titleEn?.trim() ?? '';
    final categoryName = event.categoryName?.trim() ?? '';
    final eventTypeEn = event.eventTypeEn?.trim() ?? '';
    final organizer = event.organizer?.trim() ?? '';
    final publisherName = event.publisherName?.trim() ?? '';
    final departmentEn = event.departmentEn?.trim() ?? '';
    final onlineUrl = event.onlineUrl?.trim() ?? '';
    final handoutUrl = event.handoutUrl?.trim() ?? '';
    final bodyText = (_detail?.bodyText ?? '').trim().isNotEmpty
        ? _detail!.bodyText.trim()
        : (event.summaryText ?? '').trim();
    final attachments = _resolvedAttachments();
    final attachmentUrls = attachments
        .map((a) => a.url?.trim() ?? '')
        .where((u) => u.isNotEmpty)
        .toSet();
    final externalLinks = (_detail?.externalLinks ?? const <String>[])
        .map((u) => u.trim())
        .where(
          (u) =>
              u.isNotEmpty &&
              u != onlineUrl &&
              u != handoutUrl &&
              !attachmentUrls.contains(u),
        )
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (categoryName.isNotEmpty || eventTypeEn.isNotEmpty) ...[
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (categoryName.isNotEmpty)
                          _EventBadge(
                            label: categoryName,
                            background: colors.primarySoft,
                            foreground: colors.primary,
                          ),
                        if (eventTypeEn.isNotEmpty &&
                            eventTypeEn != categoryName)
                          _EventBadge(
                            label: eventTypeEn,
                            background: colors.surfaceSubtle,
                            foreground: colors.muted,
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    event.title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.ink,
                    ),
                  ),
                  if (titleEn.isNotEmpty && titleEn != event.title.trim()) ...[
                    const SizedBox(height: 4),
                    SelectableText(
                      titleEn,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.muted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            ThudoIconButton(
              tooltip: _liked ? '取消点赞' : '点赞活动',
              onPressed: _togglingLike ? null : _toggleLike,
              icon: Icon(
                _liked ? Icons.thumb_up_rounded : Icons.thumb_up_outlined,
                size: 18,
                color: _liked ? colors.primary : colors.muted,
              ),
            ),
            ThudoIconButton(
              tooltip: _favorited ? '取消收藏' : '收藏活动',
              onPressed: _togglingFavorite ? null : _toggleFavorite,
              icon: Icon(
                _favorited ? Icons.star_rounded : Icons.star_border_rounded,
                color: _favorited ? colors.amber : colors.muted,
              ),
            ),
            ThudoIconButton(
              tooltip: '关闭',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const ThudoDivider(),
        const SizedBox(height: 10),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ThudoSurface(
                  tone: ThudoSurfaceTone.subtle,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (timeText.isNotEmpty)
                        _DetailInfoLine(label: '时间', value: timeText),
                      if (event.location != null &&
                          event.location!.trim().isNotEmpty)
                        _DetailInfoLine(
                          label: '地点',
                          value: event.location!.trim(),
                        ),
                      if (event.speaker != null &&
                          event.speaker!.trim().isNotEmpty)
                        _DetailInfoLine(
                          label: isDefense ? '答辩人' : '主讲人',
                          value: event.speaker!.trim(),
                        ),
                      if (organizer.isNotEmpty)
                        _DetailInfoLine(
                          label: isDefense ? '培养单位' : '主办方',
                          value: organizer,
                        ),
                      if (publisherName.isNotEmpty &&
                          publisherName != organizer)
                        _DetailInfoLine(
                          label: '发布单位',
                          value: publisherName,
                        ),
                      if (departmentEn.isNotEmpty &&
                          departmentEn != publisherName &&
                          departmentEn != organizer)
                        _DetailInfoLine(
                          label: '英文单位',
                          value: departmentEn,
                        ),
                    ],
                  ),
                ),
                if (onlineUrl.isNotEmpty || handoutUrl.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (onlineUrl.isNotEmpty)
                        ThudoButton(
                          key: const Key('info_event_online_url_button'),
                          variant: FButtonVariant.primary,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
                          onPress: () => _openExternalLink(
                            onlineUrl,
                            title: '${event.title} · 线上会议',
                            subtitle: '线上会议链接',
                          ),
                          prefix: const Icon(Icons.videocam_rounded, size: 16),
                          child: Text('进入线上会议（${_shortUrlLabel(onlineUrl)}）'),
                        ),
                      if (handoutUrl.isNotEmpty)
                        ThudoButton(
                          key: const Key('info_event_handout_url_button'),
                          variant: FButtonVariant.secondary,
                          size: FButtonSizeVariant.sm,
                          mainAxisSize: MainAxisSize.min,
                          onPress: () => _openExternalLink(
                            handoutUrl,
                            title: '${event.title} · 活动讲义',
                            subtitle: '活动讲义链接',
                          ),
                          prefix: const Icon(Icons.menu_book_rounded, size: 16),
                          child: const Text('查看活动讲义'),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    ThudoButton(
                      key: const Key('info_event_ai_translate_button'),
                      variant: FButtonVariant.outline,
                      size: FButtonSizeVariant.sm,
                      onPress: _translating ? null : _translateEvent,
                      prefix: const Icon(Icons.translate_rounded, size: 15),
                      child: Text(
                        _translating
                            ? 'AI 翻译中…'
                            : (_translatedText == null ? 'AI 英文翻译' : '重新翻译'),
                      ),
                    ),
                  ],
                ),
                if (_translateError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _translateError!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.danger,
                    ),
                  ),
                ],
                if (_translatedText != null &&
                    _translatedText!.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ThudoSurface(
                    tone: ThudoSurfaceTone.subtle,
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const ThudoStatusPill(
                          label: 'AI Translation',
                          tone: ThudoStatusTone.info,
                          compact: true,
                        ),
                        const SizedBox(height: 6),
                        SelectableText(
                          _translatedText!.trim(),
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: colors.ink,
                            height: 1.55,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                if (_loading)
                  const ThudoDetailDialogSkeleton(minHeight: 180)
                else if (_errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _errorMessage!,
                          style: TextStyle(color: colors.danger),
                        ),
                        const SizedBox(height: 8),
                        ThudoButton(
                          variant: FButtonVariant.outline,
                          size: FButtonSizeVariant.sm,
                          onPress: _loadDetail,
                          prefix: const Icon(Icons.refresh_rounded, size: 15),
                          child: const Text('重试加载详情'),
                        ),
                      ],
                    ),
                  )
                else ...[
                  Text(
                    '活动详情',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    bodyText.isEmpty ? '暂无详细活动说明。' : bodyText,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      height: 1.55,
                      color: colors.ink,
                    ),
                  ),
                  if (attachments.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      '活动附件（${attachments.length}）',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (idx, attachment) in attachments.indexed)
                          ThudoButton(
                            key: ValueKey('info_event_attachment_open_$idx'),
                            variant: FButtonVariant.secondary,
                            size: FButtonSizeVariant.sm,
                            mainAxisSize: MainAxisSize.min,
                            onPress: () =>
                                unawaited(_openAttachmentItem(attachment)),
                            prefix: const Icon(
                              Icons.attach_file_rounded,
                              size: 16,
                            ),
                            child: Text(
                              attachment.name.trim().isNotEmpty
                                  ? attachment.name.trim()
                                  : '打开活动附件 ${idx + 1}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (externalLinks.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      '报名与相关链接',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < externalLinks.length; i++)
                          ThudoButton(
                            variant: FButtonVariant.outline,
                            size: FButtonSizeVariant.sm,
                            mainAxisSize: MainAxisSize.min,
                            onPress: () => _openExternalLink(externalLinks[i]),
                            prefix: const Icon(
                              Icons.open_in_browser_rounded,
                              size: 16,
                            ),
                            child: Text(
                              externalLinks.length == 1
                                  ? '在内置浏览器中打开报名/详情链接'
                                  : '打开链接 ${i + 1}：${_shortUrlLabel(externalLinks[i])}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        const ThudoDivider(),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: ThudoButton(
            variant: FButtonVariant.primary,
            size: FButtonSizeVariant.sm,
            mainAxisSize: MainAxisSize.min,
            onPress: _exportingIcs ? null : _exportIcs,
            prefix: _exportingIcs
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: ThudoActivityIndicator(size: 14),
                  )
                : const Icon(Icons.calendar_today_rounded, size: 15),
            child: Text(_exportingIcs ? '正在导出…' : '导出 ICS 日历'),
          ),
        ),
      ],
    );
  }
}

class _DetailInfoLine extends StatelessWidget {
  const _DetailInfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 68,
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.muted),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.ink),
            ),
          ),
        ],
      ),
    );
  }
}

class _EventMetaRow extends StatelessWidget {
  const _EventMetaRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: colors.muted),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.muted),
          ),
        ),
      ],
    );
  }
}

class _EventBadge extends StatelessWidget {
  const _EventBadge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _EventsStatusCard extends StatelessWidget {
  const _EventsStatusCard({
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
    return ThudoSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Icon(icon, size: 30, color: colors.muted),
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

class _EventsErrorCard extends StatelessWidget {
  const _EventsErrorCard({
    required this.message,
    required this.onRetry,
    required this.onOpenWebView,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onOpenWebView;

  @override
  Widget build(BuildContext context) {
    return ThudoSurface(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_outlined, size: 30),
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

String _formatEventTime(InfoEventItem event) {
  final parts = <String>[];
  if (event.date.trim().isNotEmpty) {
    parts.add(event.date.trim());
  }
  final start = event.startTime?.trim() ?? '';
  final end = event.endTime?.trim() ?? '';
  if (start.isNotEmpty && end.isNotEmpty) {
    parts.add('$start - $end');
  } else if (start.isNotEmpty) {
    parts.add(start);
  } else if (end.isNotEmpty) {
    parts.add(end);
  }
  return parts.join(' ');
}

String _shortUrlLabel(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return url;
  return uri.host;
}


class _EventSubscriptionRulesDialog extends ConsumerStatefulWidget {
  const _EventSubscriptionRulesDialog({this.filters});

  final InfoEventFilters? filters;

  @override
  ConsumerState<_EventSubscriptionRulesDialog> createState() =>
      _EventSubscriptionRulesDialogState();
}

class _EventSubscriptionRulesDialogState
    extends ConsumerState<_EventSubscriptionRulesDialog> {
  final TextEditingController _keywordController = TextEditingController();
  String? _editingRuleId;
  String? _selectedCategoryCode;
  String? _selectedDepartmentCode;
  bool _submitting = false;
  bool _loadingOptions = false;
  int _optionsGeneration = 0;
  List<InfoEventCategoryOption> _categories = const <InfoEventCategoryOption>[];
  List<InfoEventDepartmentOption> _departments =
      const <InfoEventDepartmentOption>[];
  List<String> _hotTags = const <String>[];
  final Set<String> _deletingRuleIds = <String>{};

  @override
  void initState() {
    super.initState();
    _categories =
        widget.filters?.categories ?? const <InfoEventCategoryOption>[];
    _departments =
        widget.filters?.departments ?? const <InfoEventDepartmentOption>[];
    unawaited(_loadSubscriptionOptions());
  }

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  Future<void> _loadSubscriptionOptions({
    String? categoryCode,
    String? departmentCode,
  }) async {
    final generation = ++_optionsGeneration;
    setState(() => _loadingOptions = true);
    try {
      final directClient = await _resolveDirectInfoPortalClient(ref);
      if (directClient == null) {
        if (mounted && generation == _optionsGeneration) {
          setState(() => _loadingOptions = false);
        }
        return;
      }
      final results = await Future.wait<Object>([
        ThuKitFailure.guard(
          () => directClient.subscribeEventTypes(
            departmentCode: departmentCode,
          ),
        ).catchError((_) => const <InfoEventCategoryOption>[]),
        ThuKitFailure.guard(
          () => directClient.subscribeEventUnits(
            categoryCode: categoryCode,
          ),
        ).catchError((_) => const <InfoEventDepartmentOption>[]),
        ThuKitFailure.guard(
          () => directClient.eventHotTags(categoryCode: categoryCode),
        ).catchError((_) => const <String>[]),
      ]);
      if (!mounted || generation != _optionsGeneration) return;
      final fetchedCategories = results[0] as List<InfoEventCategoryOption>;
      final fetchedDepartments = results[1] as List<InfoEventDepartmentOption>;
      final fetchedHotTags = (results[2] as List<String>)
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList(growable: false);
      setState(() {
        if (fetchedCategories.isNotEmpty) {
          _categories = fetchedCategories;
        }
        if (fetchedDepartments.isNotEmpty) {
          _departments = fetchedDepartments;
        }
        _hotTags = fetchedHotTags;
        _loadingOptions = false;
      });
    } on Object {
      if (mounted && generation == _optionsGeneration) {
        setState(() => _loadingOptions = false);
      }
    }
  }

  String? _resolveCategoryCodeFromRule(InfoEventSubscriptionRule rule) {
    final raw = rule.categories.firstOrNull?.trim() ?? '';
    if (raw.isEmpty) return null;
    for (final cat in _categories) {
      if (cat.code == raw || cat.name == raw) return cat.code;
    }
    return raw;
  }

  String? _resolveDepartmentCodeFromRule(InfoEventSubscriptionRule rule) {
    final raw = rule.departments.firstOrNull?.trim() ?? '';
    if (raw.isEmpty) return null;
    for (final dept in _departments) {
      if (dept.code == raw || dept.name == raw) return dept.code;
    }
    return raw;
  }

  void _startEditingRule(InfoEventSubscriptionRule rule) {
    final nextCat = _resolveCategoryCodeFromRule(rule);
    final nextDept = _resolveDepartmentCodeFromRule(rule);
    _keywordController.text = rule.keyword?.trim() ?? '';
    setState(() {
      _editingRuleId = rule.id;
      _selectedCategoryCode = nextCat;
      _selectedDepartmentCode = nextDept;
    });
    unawaited(
      _loadSubscriptionOptions(
        categoryCode: nextCat,
        departmentCode: nextDept,
      ),
    );
  }

  void _cancelEditing() {
    _keywordController.clear();
    setState(() {
      _editingRuleId = null;
      _selectedCategoryCode = null;
      _selectedDepartmentCode = null;
    });
    unawaited(_loadSubscriptionOptions());
  }

  Future<void> _submitRule() async {
    if (_submitting) return;
    final keyword = _keywordController.text.trim();
    if (_selectedCategoryCode == null &&
        _selectedDepartmentCode == null &&
        keyword.isEmpty) {
      showThudoToast(context, '请至少选择一个分类、部门或输入关键词');
      return;
    }
    final editingId = _editingRuleId;
    setState(() => _submitting = true);
    try {
      final InfoEventWriteResult res;
      if (editingId != null) {
        final directClient = await _resolveDirectInfoPortalClient(ref);
        if (directClient == null) {
          if (!mounted) return;
          showThudoToast(context, '当前环境暂不支持编辑订阅规则');
          return;
        }
        res = await ThuKitFailure.guard(
          () => directClient.editEventSubscription(
            editingId,
            categoryCode: _selectedCategoryCode,
            departmentCode: _selectedDepartmentCode,
            keyword: keyword.isEmpty ? null : keyword,
          ),
        );
      } else {
        final gateway = await ref.read(thuKitInfoPortalProvider.future);
        res = await gateway.addEventSubscription(
          categoryCode: _selectedCategoryCode,
          departmentCode: _selectedDepartmentCode,
          keyword: keyword.isEmpty ? null : keyword,
        );
      }
      if (!mounted) return;
      _keywordController.clear();
      setState(() {
        _editingRuleId = null;
        _selectedCategoryCode = null;
        _selectedDepartmentCode = null;
      });
      ref.invalidate(infoEventSubscriptionRulesProvider);
      showThudoToast(
        context,
        (res.message?.trim().isNotEmpty ?? false)
            ? res.message!.trim()
            : (editingId != null ? '已更新订阅规则' : '已添加订阅规则'),
      );
    } catch (error) {
      if (!mounted) return;
      showThudoToast(context, infoPortalFailureMessage(error));
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _deleteRule(String ruleId) async {
    final trimmed = ruleId.trim();
    if (trimmed.isEmpty || _deletingRuleIds.contains(trimmed)) return;
    setState(() => _deletingRuleIds.add(trimmed));
    try {
      final gateway = await ref.read(thuKitInfoPortalProvider.future);
      await gateway.deleteEventSubscription(trimmed);
      if (!mounted) return;
      if (_editingRuleId == trimmed) {
        _keywordController.clear();
        setState(() {
          _editingRuleId = null;
          _selectedCategoryCode = null;
          _selectedDepartmentCode = null;
        });
      }
      ref.invalidate(infoEventSubscriptionRulesProvider);
      showThudoToast(context, '已删除订阅规则');
    } catch (error) {
      if (!mounted) return;
      showThudoToast(context, infoPortalFailureMessage(error));
    } finally {
      if (mounted) {
        setState(() => _deletingRuleIds.remove(trimmed));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colors = ThudoColors.of(context);
    final tokens = ThudoThemeExtension.of(context);
    final rulesAsync = ref.watch(infoEventSubscriptionRulesProvider);
    final categories = _categories;
    final departments = _departments;
    final ruleCount = rulesAsync.asData?.value.length;
    final isEditing = _editingRuleId != null;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(
                        alpha: isDark ? 0.24 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: colors.primary.withValues(
                          alpha: isDark ? 0.40 : 0.22,
                        ),
                        width: 0.85,
                      ),
                    ),
                    child: Icon(
                      Icons.tune_rounded,
                      size: 18,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '订阅规则管理',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colors.ink,
                          ),
                        ),
                        if (ruleCount != null)
                          ThudoStatusPill(
                            label: '$ruleCount 条规则',
                            tone: ruleCount > 0
                                ? ThudoStatusTone.primary
                                : ThudoStatusTone.neutral,
                            compact: true,
                          ),
                      ],
                    ),
                  ),
                  ThudoIconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '已有订阅规则',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.ink,
                        ),
                      ),
                      const SizedBox(height: 8),
                      rulesAsync.when(
                        skipLoadingOnRefresh: true,
                        skipLoadingOnReload: true,
                        loading: () => overview.ThudoSurface(
                          tone: overview.ThudoSurfaceTone.subtle,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ThudoActivityIndicator(size: 16),
                              SizedBox(width: 8),
                              Text('正在加载订阅规则…'),
                            ],
                          ),
                        ),
                        error: (error, _) => overview.ThudoSurface(
                          tone: overview.ThudoSurfaceTone.subtle,
                          leadingAccentColor: colors.danger,
                          padding: const EdgeInsets.all(14),
                          child: Text(
                            infoPortalFailureMessage(error),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.danger,
                            ),
                          ),
                        ),
                        data: (rules) {
                          if (rules.isEmpty) {
                            return overview.ThudoSurface(
                              tone: overview.ThudoSurfaceTone.subtle,
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.notifications_none_rounded,
                                    size: 18,
                                    color: colors.muted,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '暂无订阅规则，可在下方按分类、部门或关键词添加。',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: colors.muted),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }
                          return Column(
                            children: [
                              for (var i = 0; i < rules.length; i++) ...[
                                overview.ThudoSurface(
                                  tone: overview.ThudoSurfaceTone.subtle,
                                  leadingAccentColor:
                                      _editingRuleId == rules[i].id
                                      ? tokens.info
                                      : colors.primary,
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    10,
                                    10,
                                    10,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Wrap(
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: [
                                            for (final cat
                                                in rules[i].categories)
                                              ThudoStatusPill(
                                                icon: Icons.category_outlined,
                                                label: '分类：$cat',
                                                tone: ThudoStatusTone.primary,
                                                compact: true,
                                              ),
                                            for (final dept
                                                in rules[i].departments)
                                              ThudoStatusPill(
                                                icon: Icons.apartment_rounded,
                                                label: '部门：$dept',
                                                tone: ThudoStatusTone.info,
                                                compact: true,
                                              ),
                                            if (rules[i].keyword
                                                    ?.trim()
                                                    .isNotEmpty ??
                                                false)
                                              ThudoStatusPill(
                                                icon: Icons.search_rounded,
                                                label:
                                                    '关键词：${rules[i].keyword!.trim()}',
                                                tone: ThudoStatusTone.warning,
                                                compact: true,
                                              ),
                                          ],
                                        ),
                                      ),
                                      ThudoIconButton(
                                        key: Key(
                                          'info_events_edit_rule_${rules[i].id}',
                                        ),
                                        tooltip: '编辑规则',
                                        onPressed: _submitting
                                            ? null
                                            : () =>
                                                  _startEditingRule(rules[i]),
                                        icon: Icon(
                                          Icons.edit_outlined,
                                          size: 18,
                                          color: _editingRuleId == rules[i].id
                                              ? tokens.info
                                              : colors.muted,
                                        ),
                                      ),
                                      ThudoIconButton(
                                        key: Key(
                                          'info_events_delete_rule_${rules[i].id}',
                                        ),
                                        tooltip: '删除规则',
                                        onPressed:
                                            _deletingRuleIds.contains(
                                              rules[i].id,
                                            )
                                            ? null
                                            : () => _deleteRule(rules[i].id),
                                        icon:
                                            _deletingRuleIds.contains(
                                              rules[i].id,
                                            )
                                            ? const ThudoActivityIndicator(
                                                size: 14,
                                              )
                                            : Icon(
                                                Icons.delete_outline_rounded,
                                                size: 18,
                                                color: colors.danger,
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),
                              ],
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 14),
                      overview.ThudoSurface(
                        tone: overview.ThudoSurfaceTone.subtle,
                        leadingAccentColor: isEditing
                            ? colors.primary
                            : tokens.info,
                        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        isEditing ? '编辑订阅规则' : '新增订阅规则',
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: colors.ink,
                                            ),
                                      ),
                                      if (isEditing)
                                        const ThudoStatusPill(
                                          label: '编辑中',
                                          tone: ThudoStatusTone.info,
                                          compact: true,
                                        ),
                                      if (_loadingOptions)
                                        const ThudoActivityIndicator(size: 12),
                                    ],
                                  ),
                                ),
                                if (isEditing)
                                  ThudoButton(
                                    key: const Key(
                                      'info_events_cancel_edit_rule_button',
                                    ),
                                    variant: FButtonVariant.ghost,
                                    size: FButtonSizeVariant.xs,
                                    mainAxisSize: MainAxisSize.min,
                                    onPress: _submitting
                                        ? null
                                        : _cancelEditing,
                                    child: const Text('取消编辑'),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ThudoTextField(
                              key: const Key('info_events_rule_keyword_field'),
                              controller: _keywordController,
                              hint: '订阅关键词（可选，如：人工智能、讲座）',
                              onChanged: (_) => setState(() {}),
                            ),
                            if (_hotTags.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                '热门标签（点击一键填入）',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.muted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final tag in _hotTags)
                                    ThudoFilterPill(
                                      key: Key(
                                        'info_events_rule_hot_tag_$tag',
                                      ),
                                      label: '#$tag',
                                      selected:
                                          _keywordController.text.trim() == tag,
                                      expand: false,
                                      onPressed: () {
                                        final current = _keywordController.text
                                            .trim();
                                        _keywordController.text = current == tag
                                            ? ''
                                            : tag;
                                        setState(() {});
                                      },
                                    ),
                                ],
                              ),
                            ],
                            if (categories.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                '活动类型',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.muted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final cat in categories)
                                    ThudoFilterPill(
                                      key: Key(
                                        'info_events_rule_cat_${cat.code}',
                                      ),
                                      label: cat.name,
                                      selected:
                                          _selectedCategoryCode == cat.code,
                                      expand: false,
                                      onPressed: () {
                                        final next =
                                            _selectedCategoryCode == cat.code
                                            ? null
                                            : cat.code;
                                        setState(() {
                                          _selectedCategoryCode = next;
                                        });
                                        unawaited(
                                          _loadSubscriptionOptions(
                                            categoryCode: next,
                                            departmentCode:
                                                _selectedDepartmentCode,
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ],
                            if (departments.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text(
                                '发布单位',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.muted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final dept in departments)
                                    ThudoFilterPill(
                                      key: Key(
                                        'info_events_rule_dept_${dept.code}',
                                      ),
                                      label: dept.name,
                                      selected:
                                          _selectedDepartmentCode == dept.code,
                                      expand: false,
                                      onPressed: () {
                                        final next =
                                            _selectedDepartmentCode == dept.code
                                            ? null
                                            : dept.code;
                                        setState(() {
                                          _selectedDepartmentCode = next;
                                        });
                                        unawaited(
                                          _loadSubscriptionOptions(
                                            categoryCode: _selectedCategoryCode,
                                            departmentCode: next,
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 14),
                            Align(
                              alignment: Alignment.centerRight,
                              child: ThudoButton(
                                key: const Key('info_events_add_rule_button'),
                                variant: FButtonVariant.primary,
                                size: FButtonSizeVariant.sm,
                                mainAxisSize: MainAxisSize.min,
                                onPress: _submitting ? null : _submitRule,
                                prefix: _submitting
                                    ? const ThudoActivityIndicator(size: 14)
                                    : Icon(
                                        isEditing
                                            ? Icons.check_rounded
                                            : Icons.add_rounded,
                                        size: 16,
                                      ),
                                child: Text(
                                  _submitting
                                      ? (isEditing ? '保存中…' : '添加中…')
                                      : (isEditing ? '保存修改' : '添加订阅规则'),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


class _EventWeekCalendarSheet extends ConsumerStatefulWidget {
  const _EventWeekCalendarSheet({required this.initialDateStr});

  final String initialDateStr;

  @override
  ConsumerState<_EventWeekCalendarSheet> createState() =>
      _EventWeekCalendarSheetState();
}

class _EventWeekCalendarSheetState
    extends ConsumerState<_EventWeekCalendarSheet> {
  late String _dateStr;

  @override
  void initState() {
    super.initState();
    _dateStr = widget.initialDateStr;
  }

  void _shiftWeek(int days) {
    final parsed = DateTime.tryParse(_dateStr) ?? DateTime.now();
    final next = parsed.add(Duration(days: days));
    setState(() {
      _dateStr =
          '${next.year.toString().padLeft(4, '0')}-'
          '${next.month.toString().padLeft(2, '0')}-'
          '${next.day.toString().padLeft(2, '0')}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = ThudoColors.of(context);
    final asyncWeek = ref.watch(infoEventWeekCalendarProvider(_dateStr));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.view_week_outlined, size: 20, color: colors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '活动周视图（$_dateStr 所在周）',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.ink,
                ),
              ),
            ),
            ThudoIconButton(
              key: const Key('info_events_week_prev_button'),
              tooltip: '上一周',
              onPressed: () => _shiftWeek(-7),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            ThudoIconButton(
              key: const Key('info_events_week_next_button'),
              tooltip: '下一周',
              onPressed: () => _shiftWeek(7),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
            ThudoIconButton(
              tooltip: '关闭',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const ThudoDivider(),
        const SizedBox(height: 10),
        Expanded(
          child: asyncWeek.when(
            skipLoadingOnRefresh: true,
            skipLoadingOnReload: true,
            loading: () => const Center(child: ThudoActivityIndicator()),
            error: (error, _) => _EventsErrorCard(
              message: infoPortalFailureMessage(error),
              onRetry: () =>
                  ref.invalidate(infoEventWeekCalendarProvider(_dateStr)),
              onOpenWebView: () => unawaited(
                openAuthenticatedWebView(
                  context,
                  title: '校内活动日程',
                  url: CampusWebViewRegistry.campusEventsUrl,
                  subtitle: 'INFO 活动日程网页版',
                ),
              ),
            ),
            data: (items) {
              final dayGroups = parseInfoEventWeekDays(items);
              if (dayGroups.isEmpty) {
                return const Center(
                  child: _EventsStatusCard(
                    icon: Icons.event_busy_rounded,
                    title: '本周暂无活动日程',
                    subtitle: '可点击右上角切换上一周或下一周查看。',
                  ),
                );
              }
              return ListView.separated(
                key: const Key('info_events_week_list'),
                itemCount: dayGroups.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, groupIndex) {
                  final group = dayGroups[groupIndex];
                  final headerText = [
                    if (group.date.isNotEmpty) group.date,
                    if (group.weekday.isNotEmpty) group.weekday,
                  ].join(' · ');
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (headerText.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Text(
                                headerText,
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: colors.primary,
                                    ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${group.events.length} 场',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(color: colors.muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                      ThudoCardGrid(
                        minCardWidth: 320,
                        maxColumns: 3,
                        gap: 10,
                        equalHeights: true,
                        perRowHeights: true,
                        children: [
                          for (var i = 0; i < group.events.length; i++)
                            Builder(
                          builder: (context) {
                            final ev = group.events[i];
                            final metaParts = <String>[
                              if (ev.timeRange.isNotEmpty) ev.timeRange,
                              if (ev.location.isNotEmpty) ev.location,
                              if (ev.organizer.isNotEmpty) ev.organizer,
                            ];
                            return ThudoSurface(
                              tone: ThudoSurfaceTone.subtle,
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                10,
                                12,
                                10,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ev.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  if (metaParts.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      metaParts.join(' · '),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: colors.muted),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                        ],
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

String _pickEventMapString(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value is String && value.trim().isNotEmpty) {
      return value.trim();
    }
  }
  return '';
}

@visibleForTesting
class InfoEventWeekEntry {
  const InfoEventWeekEntry({
    required this.id,
    required this.title,
    required this.date,
    required this.timeRange,
    required this.location,
    required this.organizer,
  });

  final String id;
  final String title;
  final String date;
  final String timeRange;
  final String location;
  final String organizer;
}

@visibleForTesting
class InfoEventWeekDayGroup {
  const InfoEventWeekDayGroup({
    required this.date,
    required this.weekday,
    required this.events,
  });

  final String date;
  final String weekday;
  final List<InfoEventWeekEntry> events;
}

InfoEventWeekEntry? _parseWeekEventEntry(
  Map<String, dynamic> map, {
  String fallbackDate = '',
}) {
  final title = _pickEventMapString(map, const [
    'title',
    'hdmc',
    'name',
    'bt',
  ]);
  if (title.isEmpty) return null;
  final id = _pickEventMapString(map, const ['id', 'hdrc_id', 'hdrcId', 'hdrcid']);
  final date = _pickEventMapString(map, const ['date', 'rq']);
  final start = _pickEventMapString(map, const ['start_time', 'startTime', 'kssj']);
  final end = _pickEventMapString(map, const ['end_time', 'endTime', 'jssj']);
  var timeRange = '';
  if (start.isNotEmpty && end.isNotEmpty) {
    timeRange = '$start-$end';
  } else if (start.isNotEmpty) {
    timeRange = start;
  } else if (end.isNotEmpty) {
    timeRange = end;
  } else {
    timeRange = _pickEventMapString(map, const ['time']);
  }
  final location = _pickEventMapString(map, const ['location', 'hddd', 'dd']);
  final organizer = _pickEventMapString(map, const [
    'organizer',
    'zbdw',
    'publisher_name',
    'fbdwmc',
  ]);
  return InfoEventWeekEntry(
    id: id,
    title: title,
    date: date.isNotEmpty ? date : fallbackDate,
    timeRange: timeRange,
    location: location,
    organizer: organizer,
  );
}

@visibleForTesting
List<InfoEventWeekDayGroup> parseInfoEventWeekDays(
  List<Map<String, dynamic>> rawItems,
) {
  if (rawItems.isEmpty) return const <InfoEventWeekDayGroup>[];
  final hasNestedDayBuckets = rawItems.any((item) => item['events'] is List);
  if (hasNestedDayBuckets) {
    final groups = <InfoEventWeekDayGroup>[];
    for (final day in rawItems) {
      final date = _pickEventMapString(day, const ['date', 'rq']);
      final weekday = _pickEventMapString(day, const ['weekday', 'weekDay', 'xq']);
      final rawEvents = day['events'];
      if (rawEvents is! List) continue;
      final parsedEvents = <InfoEventWeekEntry>[];
      for (final rawEvent in rawEvents) {
        if (rawEvent is! Map) continue;
        final entry = _parseWeekEventEntry(
          Map<String, dynamic>.from(rawEvent),
          fallbackDate: date,
        );
        if (entry != null) {
          parsedEvents.add(entry);
        }
      }
      if (parsedEvents.isNotEmpty) {
        groups.add(
          InfoEventWeekDayGroup(
            date: date,
            weekday: weekday,
            events: parsedEvents,
          ),
        );
      }
    }
    return groups;
  }

  // Backward compatibility: legacy flat list of event maps.
  final byDate = <String, List<InfoEventWeekEntry>>{};
  final order = <String>[];
  for (final item in rawItems) {
    final entry = _parseWeekEventEntry(item);
    if (entry == null) continue;
    final key = entry.date;
    final bucket = byDate.putIfAbsent(key, () {
      order.add(key);
      return <InfoEventWeekEntry>[];
    });
    bucket.add(entry);
  }
  return order
      .map(
        (date) => InfoEventWeekDayGroup(
          date: date,
          weekday: '',
          events: byDate[date]!,
        ),
      )
      .toList(growable: false);
}

@visibleForTesting
Map<String, Map<String, dynamic>> indexEventMediaRows(
  List<Map<String, dynamic>> rows,
  List<String> requestedIds,
) {
  final updates = <String, Map<String, dynamic>>{};
  for (var i = 0; i < rows.length; i++) {
    final row = rows[i];
    var id = '';
    for (final key in const ['hdrc_id', 'hdrcId', 'hdrcid', 'id', 'eventId']) {
      final v = row[key];
      if (v is String && v.trim().isNotEmpty) {
        id = v.trim();
        break;
      }
    }
    if (id.isEmpty && i < requestedIds.length) {
      id = requestedIds[i];
    }
    if (id.isNotEmpty) {
      updates[id] = row;
    }
  }
  return updates;
}

@visibleForTesting
({String imageUrl, bool isVideo, String badgeLabel})? extractEventMediaInfo(
  Map<String, dynamic>? row,
) => _extractEventMediaInfo(row);

({String imageUrl, bool isVideo, String badgeLabel})? _extractEventMediaInfo(
  Map<String, dynamic>? row,
) {
  if (row == null || row.isEmpty) return null;
  String pickUrl(Map<String, dynamic> map, List<String> keys) {
    for (final k in keys) {
      final v = map[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
    return '';
  }

  var imageUrl = pickUrl(row, const [
    'cover_url',
    'coverUrl',
    'image_url',
    'pic_url',
    'picUrl',
    'imgUrl',
    'imageUrl',
    'thumb_url',
    'thumbUrl',
    'tpUrl',
    'tp',
    'url',
    'file_url',
    'fileUrl',
    'media_url',
    'mediaUrl',
    'src',
  ]);
  final videoUrl = pickUrl(row, const [
    'video_url',
    'videoUrl',
    'spUrl',
    'play_url',
    'playUrl',
  ]);
  final typeText =
      '${row['media_type'] ?? row['mediaType'] ?? row['type'] ?? row['lx'] ?? ''}'
          .toLowerCase();
  final isVideo =
      videoUrl.isNotEmpty ||
      typeText.contains('video') ||
      typeText.contains('mp4') ||
      typeText.contains('视频');

  var count = 0;
  for (final listKey in const ['images', 'pics', 'media', 'files', 'list']) {
    final nested = row[listKey];
    if (nested is List && nested.isNotEmpty) {
      count = nested.length;
      if (imageUrl.isEmpty) {
        final first = nested.first;
        if (first is String && first.trim().isNotEmpty) {
          imageUrl = first.trim();
        } else if (first is Map) {
          imageUrl = pickUrl(Map<String, dynamic>.from(first), const [
            'cover_url',
            'coverUrl',
            'image_url',
            'picUrl',
            'imgUrl',
            'imageUrl',
            'thumbUrl',
            'url',
            'fileUrl',
          ]);
        }
      }
      break;
    }
  }

  if (imageUrl.isEmpty && !isVideo && count == 0) return null;
  return (
    imageUrl: imageUrl,
    isVideo: isVideo,
    badgeLabel: isVideo ? '含视频' : (count > 1 ? '$count 张图' : '含图片'),
  );
}

class _EventMediaThumbnail extends StatelessWidget {
  const _EventMediaThumbnail({
    super.key,
    required this.imageUrl,
    required this.isVideo,
  });

  final String imageUrl;
  final bool isVideo;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 68,
        height: 52,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.network(
              imageUrl,
              fit: BoxFit.cover,
              frameBuilder: thudoImageFrameBuilder(),
              errorBuilder: (_, _, _) => DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
                ),
                child: Center(
                  child: Icon(
                    isVideo
                        ? Icons.play_circle_outline_rounded
                        : Icons.image_outlined,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            if (isVideo)
              Align(
                alignment: Alignment.bottomRight,
                child: Container(
                  margin: const EdgeInsets.all(3),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    size: 12,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
