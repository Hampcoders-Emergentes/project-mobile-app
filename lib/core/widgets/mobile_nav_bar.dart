import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Standard Material 3 bottom navigation: icon + label pairs, active pill
/// indicator, 48dp+ touch targets, and automatic system-inset handling.
class MobileNavBar extends StatelessWidget {
  const MobileNavBar({
    super.key,
    required this.index,
    required this.onChanged,
    required this.items,
  });

  /// Height of the bar content, excluding the system bottom inset.
  static const height = 72.0;

  final int index;
  final ValueChanged<int> onChanged;
  final List<NavigationDestination> items;

  @override
  Widget build(BuildContext context) => NavigationBar(
    height: height,
    selectedIndex: index,
    labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
    destinations: items,
    onDestinationSelected: (selected) {
      if (selected != index) HapticFeedback.selectionClick();
      onChanged(selected);
    },
  );
}
