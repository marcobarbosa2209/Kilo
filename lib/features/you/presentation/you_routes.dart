import 'package:flutter/material.dart';
import 'package:opennutritracker/features/you/presentation/about_screen.dart';
import 'package:opennutritracker/features/you/presentation/body_screen.dart';
import 'package:opennutritracker/features/you/presentation/export_screen.dart';
import 'package:opennutritracker/features/you/presentation/nutrient_goals_screen.dart';
import 'package:opennutritracker/features/you/presentation/nutrients_screen.dart';
import 'package:opennutritracker/features/you/presentation/profiles_sheet.dart';
import 'package:opennutritracker/features/you/presentation/sync_screen.dart';

/// Kilo: where the You tab, Goals and Today open the You screens.
abstract final class YouRoutes {
  static Future<T?> _push<T>(BuildContext context, Widget screen) =>
      Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => screen));

  static Future<void> nutrients(BuildContext context, {DateTime? day}) =>
      _push<void>(context, NutrientsScreen(day: day));

  static Future<void> nutrientGoals(BuildContext context) =>
      _push<void>(context, const NutrientGoalsScreen());

  static Future<void> body(BuildContext context) =>
      _push<void>(context, const BodyScreen());

  /// The Profiles sheet.
  static Future<void> profiles(BuildContext context) =>
      showProfilesSheet(context);

  static Future<void> sync(BuildContext context) =>
      _push<void>(context, const SyncScreen());

  static Future<void> export(BuildContext context) =>
      _push<void>(context, const ExportScreen());

  static Future<void> about(BuildContext context) =>
      _push<void>(context, const AboutScreen());
}
