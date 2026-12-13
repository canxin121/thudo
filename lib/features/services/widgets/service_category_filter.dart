import 'package:thudo/core/core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:forui/forui.dart';

import '../service_models.dart';

class ServiceCategoryFilter extends StatelessWidget {
  const ServiceCategoryFilter({
    super.key,
    required this.categories,
    required this.selectedCategory,
    required this.onChanged,
  });

  final List<ServiceCategory> categories;
  final ServiceCategory? selectedCategory;
  final ValueChanged<ServiceCategory?> onChanged;

  @override
  Widget build(BuildContext context) {
    if (categories.isEmpty) {
      return const SizedBox.shrink();
    }

    final options = <ServiceCategory?>[null, ...categories];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var index = 0; index < options.length; index++) ...[
            if (index > 0) const SizedBox(width: 8),
            _CategoryButton(
              category: options[index],
              selected: options[index] == selectedCategory,
              onPressed: () => onChanged(options[index]),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryButton extends StatelessWidget {
  const _CategoryButton({
    required this.category,
    required this.selected,
    required this.onPressed,
  });

  final ServiceCategory? category;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ThudoButton(
      key: ValueKey<String>('service-category-${category?.name ?? 'all'}'),
      variant: selected ? FButtonVariant.primary : FButtonVariant.outline,
      size: FButtonSizeVariant.sm,
      mainAxisSize: MainAxisSize.min,
      selected: selected,
      onPress: onPressed,
      prefix: Icon(category?.icon ?? Icons.widgets_outlined, size: 17),
      child: Text(category?.label ?? '全部'),
    );
  }
}
