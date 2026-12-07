import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/features/log_food/presentation/log_sheet.dart';
import 'package:opennutritracker/features/today/presentation/today_page.dart';
import 'package:opennutritracker/features/train/presentation/train_page.dart';
import 'package:opennutritracker/features/you_tab/you_page.dart';
import 'package:opennutritracker/features/progress/presentation/progress_page.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _selectedPageIndex = 0;

  static const _tabs = [
    KTabItem(
      label: 'Today',
      icon: KIcons.calendarDot,
      selectedIcon: KIconsFill.calendarDot,
      semanticsId: 'nav-today',
    ),
    KTabItem(
      label: 'Train',
      icon: KIcons.barbell,
      selectedIcon: KIconsFill.barbell,
      semanticsId: 'nav-train',
    ),
    KTabItem(
      label: 'Progress',
      icon: KIcons.chartLineUp,
      selectedIcon: KIconsFill.chartLineUp,
      semanticsId: 'nav-progress',
    ),
    KTabItem(
      label: 'You',
      icon: KIcons.user,
      selectedIcon: KIconsFill.user,
      semanticsId: 'nav-you',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.k.bg,
      body: IndexedStack(
        index: _selectedPageIndex,
        children: [
          TodayPage(onOpenProgress: _openProgress),
          const TrainPage(),
          const ProgressPage(),
          const YouPage(),
        ],
      ),
      bottomNavigationBar: KTabBar(
        items: _tabs,
        current: _selectedPageIndex,
        onSelect: _setPage,
        onAdd: () => _onFabPressed(context),
      ),
    );
  }

  void _openProgress() => _setPage(2);

  void _setPage(int selectedIndex) {
    setState(() {
      _selectedPageIndex = selectedIndex;
    });
  }

  Future<void> _onFabPressed(BuildContext context) =>
      showLogSheet(context, onWorkout: () => _setPage(1));
}
