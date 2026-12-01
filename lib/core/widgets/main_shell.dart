import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/feather_icon.dart';

/// Android Material 3 native bottom NavigationBar for the 5 primary tabs:
/// Today, Journal, Trends, Reminders, Support.
class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _tabs = [
    _TabItem(label: 'Today', icon: 'home'),
    _TabItem(label: 'Journal', icon: 'book-open'),
    _TabItem(label: 'Trends', icon: 'bar-chart-2'),
    _TabItem(label: 'Reminders', icon: 'bell'),
    _TabItem(label: 'Support', icon: 'heart'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: navigationShell,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border, width: 0.8)),
        ),
        child: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: (index) => navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          ),
          destinations: List.generate(_tabs.length, (index) {
            final tab = _tabs[index];
            return NavigationDestination(
              icon: FeatherIcon(
                tab.icon,
                size: 20,
                color: AppColors.mutedInk,
              ),
              selectedIcon: FeatherIcon(
                tab.icon,
                size: 20,
                color: AppColors.primary,
              ),
              label: tab.label,
            );
          }),
        ),
      ),
    );
  }
}

class _TabItem {
  const _TabItem({required this.label, required this.icon});
  final String label;
  final String icon;
}
