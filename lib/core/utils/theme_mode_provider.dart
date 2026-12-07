import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';

/// System / Light / Dark, the only appearance setting Kilo has.
class ThemeModeProvider extends ChangeNotifier {
  AppThemeEntity appTheme;

  ThemeModeProvider({required this.appTheme});

  ThemeMode get themeMode => appTheme.toThemeMode();

  void updateTheme(AppThemeEntity appTheme) {
    this.appTheme = appTheme;
    notifyListeners();
  }
}
