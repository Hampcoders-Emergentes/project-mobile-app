import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/worker_theme.dart';
import '../theme/app_theme.dart';

class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    required this.index,
    required this.compact,
    required this.onChanged,
    required this.items,
    this.featuredIndex,
    this.showAllLabels = false,
  });

  static const height =
      WorkerTheme.glassHeight +
      WorkerTheme.glassInsetTop +
      WorkerTheme.glassInsetBottom;

  final int index;
  final int? featuredIndex;
  final bool compact;
  final bool showAllLabels;
  final ValueChanged<int> onChanged;
  final List<NavigationDestination> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final width = MediaQuery.sizeOf(context).width;
    final minimumWidth = items.length * WorkerTheme.touchTarget;
    final expandedWidth = math.min(
      WorkerTheme.glassMaxWidth,
      math.max(minimumWidth, width - 2 * WorkerTheme.glassMargin),
    );
    final duration = reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 400);
    final radius = BorderRadius.circular(WorkerTheme.glassRadius);

    final bar = Material(
      color: AppColors.drawerBg.withValues(alpha: highContrast ? 1 : 0.84),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: highContrast
              ? colors.outline
              : AppColors.surface.withValues(alpha: 0.78),
        ),
      ),
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(
          top: WorkerTheme.glassInsetTop,
          bottom: WorkerTheme.glassInsetBottom,
        ),
        child: Align(
          heightFactor: 1,
          alignment: Alignment.bottomCenter,
          child: AnimatedContainer(
            width: compact ? math.max(200, minimumWidth) : expandedWidth,
            height: WorkerTheme.glassHeight,
            duration: duration,
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: [
                BoxShadow(
                  color: colors.shadow.withValues(alpha: 0.16),
                  blurRadius: 22,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                ClipRRect(
                  borderRadius: radius,
                  child: highContrast
                      ? bar
                      : BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                          child: bar,
                        ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: Row(
                    children: [
                      for (
                        var itemIndex = 0;
                        itemIndex < items.length;
                        itemIndex++
                      )
                        Expanded(child: _item(context, itemIndex, duration)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, int itemIndex, Duration duration) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final item = items[itemIndex];
    final selected = itemIndex == index;
    final showLabel = !compact && (selected || showAllLabels);
    final tokens = ElectroTokens.of(context);
    final icon = IconTheme(
      data: IconThemeData(
        color: selected ? colors.onPrimaryContainer : colors.onSurfaceVariant,
      ),
      child: selected ? item.selectedIcon ?? item.icon : item.icon,
    );
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: Tooltip(
        message: item.label,
        excludeFromSemantics: true,
        child: InkWell(
          onTap: () => onChanged(itemIndex),
          customBorder: const StadiumBorder(),
          child: ExcludeSemantics(
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              margin: EdgeInsets.symmetric(
                vertical: tokens.gap,
                horizontal: tokens.gap / 4,
              ),
              decoration: ShapeDecoration(
                color: selected ? colors.primaryContainer : Colors.transparent,
                shape: const StadiumBorder(),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (itemIndex == featuredIndex)
                      Transform.translate(
                        offset: Offset(0, -tokens.sectionGap + tokens.gap / 2),
                        child: icon,
                      )
                    else
                      icon,
                    if (showLabel)
                      Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: selected
                              ? colors.onPrimaryContainer
                              : colors.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
