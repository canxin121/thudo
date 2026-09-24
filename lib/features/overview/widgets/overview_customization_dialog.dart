import 'package:flutter/material.dart';
import '../../../data/experience_preferences.dart';

const dashboardSectionLabels = {
  'schedule': '今日课程',
  'todos': '待办事项',
  'services': '常用服务',
};
const dashboardServiceLabels = {
  'learn': '网络学堂',
  'registrar': '教务',
  'info': '校园资讯',
  'library': '图书馆',
  'campus_card': '校园卡',
  'classroom': '空闲教室',
  'electricity': '宿舍电费',
  'usereg': '网络自助',
  'tunet': '校园网',
};

class OverviewCustomizationDialog extends StatefulWidget {
  const OverviewCustomizationDialog({
    super.key,
    required this.value,
    required this.onSave,
  });
  final DashboardPreferences value;
  final Future<void> Function(DashboardPreferences) onSave;

  @override
  State<OverviewCustomizationDialog> createState() => _CustomizationState();
}

class _CustomizationState extends State<OverviewCustomizationDialog> {
  late DashboardPreferences _draft = widget.value;
  bool _saving = false;
  String? _error;

  void _move(int index, int delta) {
    final order = [..._draft.sectionOrder];
    final item = order.removeAt(index);
    order.insert(index + delta, item);
    setState(() => _draft = _draft.copyWith(sectionOrder: order));
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(_draft);
      if (mounted) Navigator.of(context).pop();
    } on Object {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '设置未保存，请检查登录状态后重试';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: const Text('定制首页'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: AbsorbPointer(
            absorbing: _saving,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '模块顺序与显示',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                for (var i = 0; i < _draft.sectionOrder.length; i++)
                  Row(
                    children: [
                      Checkbox(
                        key: ValueKey('section-${_draft.sectionOrder[i]}'),
                        value: !_draft.hiddenSections.contains(
                          _draft.sectionOrder[i],
                        ),
                        onChanged: (visible) {
                          final hidden = [..._draft.hiddenSections];
                          final key = _draft.sectionOrder[i];
                          if (visible == true) {
                            hidden.remove(key);
                          } else if (hidden.length < 2) {
                            hidden.add(key);
                          }
                          setState(
                            () => _draft = _draft.copyWith(
                              hiddenSections: hidden,
                            ),
                          );
                        },
                      ),
                      Expanded(
                        child: Text(
                          dashboardSectionLabels[_draft.sectionOrder[i]]!,
                        ),
                      ),
                      IconButton(
                        tooltip:
                            '上移${dashboardSectionLabels[_draft.sectionOrder[i]]}',
                        onPressed: i == 0 ? null : () => _move(i, -1),
                        icon: const Icon(Icons.arrow_upward, size: 20),
                      ),
                      IconButton(
                        tooltip:
                            '下移${dashboardSectionLabels[_draft.sectionOrder[i]]}',
                        onPressed: i == _draft.sectionOrder.length - 1
                            ? null
                            : () => _move(i, 1),
                        icon: const Icon(Icons.arrow_downward, size: 20),
                      ),
                    ],
                  ),
                const Text('至少保留一个模块。未选中的服务仍可在「全部服务」中打开。'),
                const SizedBox(height: 20),
                const Text(
                  '常用服务 · 按选择顺序排列（1–6 项）',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final entry in dashboardServiceLabels.entries)
                      FilterChip(
                        label: Text(entry.value),
                        selected: _draft.pinnedServices.contains(entry.key),
                        onSelected: (selected) {
                          final pins = [..._draft.pinnedServices];
                          if (selected && pins.length < 6) {
                            pins.add(entry.key);
                          } else if (!selected && pins.length > 1) {
                            pins.remove(entry.key);
                          }
                          setState(
                            () =>
                                _draft = _draft.copyWith(pinnedServices: pins),
                          );
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('紧凑布局'),
                  subtitle: const Text('减少模块间距，优先显示近期内容'),
                  value: _draft.compact,
                  onChanged: (value) =>
                      setState(() => _draft = _draft.copyWith(compact: value)),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('自动更新首页'),
                  subtitle: const Text('先显示缓存，再更新；返回前台时按需检查'),
                  value: _draft.autoRefresh,
                  onChanged: (value) => setState(
                    () => _draft = _draft.copyWith(autoRefresh: value),
                  ),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('预加载常用内容'),
                  subtitle: const Text('首页就绪后准备课程与服务摘要，不触发付款或验证码操作'),
                  value: _draft.preload,
                  onChanged: (value) =>
                      setState(() => _draft = _draft.copyWith(preload: value)),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving
              ? null
              : () => setState(() => _draft = const DashboardPreferences()),
          child: const Text('恢复默认'),
        ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? '正在保存…' : '保存'),
        ),
      ],
    ),
  );
}
