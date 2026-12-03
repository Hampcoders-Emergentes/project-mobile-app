import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Floating translucent glass pill navigation.
///
/// Every item is icon + short label with a 48dp+ touch target. The selected
/// item sits in a light-blue pill; [featuredIndex] renders a circular primary
/// action centered inside the bar (never outside its border). The bar handles
/// the bottom system inset itself and scales text at most 1.2x so labels never
/// truncate on 360dp screens.
class MobileNavBar extends StatelessWidget {
  const MobileNavBar({
    super.key,
    required this.index,
    required this.onChanged,
    required this.items,
    this.featuredIndex,
  });

  static const barHeight = 80.0;
  static const _margin = 16.0;
  static const _verticalMargin = 8.0;

  final int index;
  final int? featuredIndex;
  final ValueChanged<int> onChanged;
  final List<NavigationDestination> items;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final radius = BorderRadius.circular(40);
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
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            _margin,
            _verticalMargin,
            _margin,
            _verticalMargin,
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: DecoratedBox(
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
                child: SizedBox(
                  height: barHeight,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: radius,
                        child: highContrast
                            ? bar
                            : BackdropFilter(
                                filter: ImageFilter.blur(
                                  sigmaX: 20,
                                  sigmaY: 20,
                                ),
                                child: bar,
                              ),
                      ),
                      Material(
                        type: MaterialType.transparency,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Row(
                            children: [
                              for (var i = 0; i < items.length; i++)
                                Expanded(
                                  child: _NavItem(
                                    item: items[i],
                                    selected: i == index,
                                    featured: i == featuredIndex,
                                    onTap: () {
                                      if (i != index) {
                                        HapticFeedback.selectionClick();
                                      }
                                      onChanged(i);
                                    },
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
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.item,
    required this.selected,
    required this.featured,
    required this.onTap,
  });

  final NavigationDestination item;
  final bool selected;
  final bool featured;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = featured
        ? colors.onPrimary
        : selected
        ? colors.onPrimaryContainer
        : colors.onSurfaceVariant;
    final icon = IconTheme(
      data: IconThemeData(color: foreground, size: 24),
      child: selected ? item.selectedIcon ?? item.icon : item.icon,
    );
    final label = Text(
      item.label,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.labelSmall?.copyWith(
        color: selected ? colors.onPrimaryContainer : colors.onSurfaceVariant,
        fontWeight: selected || featured ? FontWeight.w700 : FontWeight.w600,
      ),
    );
    final Widget content = featured
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                  border: selected
                      ? Border.all(color: colors.primaryContainer, width: 3)
                      : null,
                ),
                child: icon,
              ),
              label,
            ],
          )
        : Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            decoration: ShapeDecoration(
              color: selected ? colors.primaryContainer : Colors.transparent,
              shape: const StadiumBorder(),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [icon, const SizedBox(height: 2), label],
            ),
          );
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: ExcludeSemantics(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}
