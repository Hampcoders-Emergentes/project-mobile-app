import 'package:flutter/material.dart';

import '../../../core/widgets/account_more.dart';
import '../../../core/widgets/glass_nav_bar.dart';

enum StaffDestination { home, alerts, energy, management, more }

class StaffSectionNavigation extends StatelessWidget {
  const StaffSectionNavigation({
    super.key,
    required this.destination,
    required this.onSelected,
  });

  final StaffDestination destination;
  final ValueChanged<StaffDestination> onSelected;

  @override
  Widget build(BuildContext context) => GlassNavBar(
    index: destination.index,
    compact: false,
    showAllLabels: true,
    onChanged: (index) {
      final selected = StaffDestination.values[index];
      if (selected != destination &&
          ModalRoute.of(context)?.isCurrent != false) {
        onSelected(selected);
      }
    },
    items: const [
      NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Inicio'),
      NavigationDestination(
        icon: Icon(Icons.notifications_outlined),
        label: 'Alertas',
      ),
      NavigationDestination(icon: Icon(Icons.show_chart), label: 'Energía'),
      NavigationDestination(
        icon: Icon(Icons.settings_outlined),
        label: 'Gestión',
      ),
      accountMoreDestination,
    ],
  );
}
