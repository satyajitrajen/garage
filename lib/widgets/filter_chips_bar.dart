import 'package:flutter/material.dart';

import '../theme/app_fonts.dart';
import '../theme/app_palette.dart';
import '../theme/app_text.dart';

/// One option in a [FilterChipsBar].
class FilterOption<T> {
  const FilterOption(this.label, this.value, this.count);

  final String label;

  /// `null` means "All".
  final T? value;
  final int count;
}

/// Compact status filter for list screens. Replaces a scrolling TabBar that
/// ran off the screen and listed empty statuses ("Partial (0)"): options with
/// no records are hidden, except "All" and whichever one is selected.
class FilterChipsBar<T> extends StatelessWidget {
  const FilterChipsBar({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final List<FilterOption<T>> options;
  final T? selected;
  final ValueChanged<T?> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final visible = options
        .where((o) => o.value == null || o.count > 0 || o.value == selected)
        .toList();
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: visible.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final o = visible[i];
          final isSelected = o.value == selected;
          return Semantics(
            selected: isSelected,
            button: true,
            child: Material(
              color: isSelected ? palette.textPrimary : palette.card,
              shape: StadiumBorder(
                side: BorderSide(
                  color: isSelected ? palette.textPrimary : palette.border,
                ),
              ),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => onSelected(o.value),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Center(
                    child: Text(
                      '${o.label}  ${o.count}',
                      style: AppFonts.body(
                        fontSize: AppText.label,
                        fontWeight: FontWeight.w700,
                        color: isSelected
                            ? palette.background
                            : palette.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// App bar for the main tab screens (Jobs, Customers, Bills, More): one
/// large left-aligned title so every tab reads the same.
PreferredSizeWidget tabScreenAppBar(
  BuildContext context,
  String title, {
  List<Widget>? actions,
}) {
  return AppBar(
    centerTitle: false,
    toolbarHeight: 60,
    // The screen's own route, not the navigator: while a pushed detail
    // screen is popping, the navigator can still pop, which used to leave
    // the tab title flush against the edge.
    titleSpacing: (ModalRoute.of(context)?.canPop ?? false) ? 0 : 16,
    title: Text(
      title,
      style: AppFonts.display(
        fontSize: AppText.display,
        fontWeight: FontWeight.w700,
        color: context.palette.textPrimary,
      ),
    ),
    actions: actions,
  );
}
