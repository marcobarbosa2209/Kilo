import 'dart:io';

import 'package:opennutritracker/features/label_scan/presentation/label_scan_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_profiles_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/theme_mode_provider.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/features/goals/domain/goals_service.dart';
import 'package:opennutritracker/features/goals/presentation/goals_screen.dart';
import 'package:opennutritracker/features/goals/presentation/meals_screen.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';
import 'package:opennutritracker/features/today/presentation/customise_today_screen.dart';
import 'package:opennutritracker/features/you/presentation/you_routes.dart';
import 'package:provider/provider.dart';

/// Kilo: the You tab. Profile, goals and settings.
class YouPage extends StatefulWidget {
  const YouPage({super.key});

  @override
  State<YouPage> createState() => _YouPageState();
}

class _YouPageState extends State<YouPage> {
  GoalsSnapshot? _s;
  String _name = '';
  String? _image;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
    // Reload when goals or profiles change elsewhere (Today reloads then).
    locator<TodayCubit>().stream.listen((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    try {
      final s = await locator<GoalsService>().load();
      final p = locator<GetProfilesUsecase>().getActiveProfile();
      String? image;
      if (p?.imagePath != null) {
        image = await UserImageStorage.absolutePath(p!.imagePath!);
      }
      if (!mounted) return;
      setState(() {
        _s = s;
        _name = p?.name ?? '';
        _image = image;
        _error = false;
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  String get _initials {
    final parts = _name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'Me';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  Future<void> _setTheme(AppThemeEntity theme) async {
    Provider.of<ThemeModeProvider>(context, listen: false).updateTheme(theme);
    await locator<AddConfigUsecase>().setConfigAppTheme(theme);
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final s = _s;
    final theme = Provider.of<ThemeModeProvider>(context).appTheme;
    final shown = s == null
        ? 0
        : ConfigEntity.todaySectionIds
              .where(s.config.isTodaySectionVisible)
              .length;
    return KPage(
      onRefresh: _load,
      children: [
        Semantics(
          header: true,
          child: Text('You', style: KType.titleLg.copyWith(color: k.ink)),
        ),
        if (_error)
          KErrorState(
            title: 'Your settings could not be loaded',
            text: 'Nothing was changed. Try again.',
            onRetry: _load,
          )
        else
          KLoadSwitch(
            loading: s == null,
            skeleton: Column(
              children: [
                const Row(
                  children: [
                    KSkeleton.circle(size: 64),
                    SizedBox(width: KSpace.s4),
                    KSkeleton.line(width: 120, height: 20),
                  ],
                ),
                const SizedBox(height: KSpace.s6),
                for (var i = 0; i < 6; i++) const KSkeletonRow(),
              ],
            ),
            child: s == null
                ? const SizedBox.shrink()
                : KCascade(
                    children: [
                      Row(
                        children: [
                          KAvatar(
                            initials: _initials,
                            large: true,
                            image: _image == null
                                ? null
                                : ResizeImage(
                                    FileImage(File(_image!)),
                                    width: 192,
                                  ),
                            onPressed: () => YouRoutes.profiles(context),
                          ),
                          const SizedBox(width: KSpace.s4),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _name.isEmpty ? 'Your profile' : _name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: KType.title.copyWith(color: k.ink),
                                ),
                                Text(
                                  'This profile',
                                  style: KType.label.copyWith(color: k.ink2),
                                ),
                              ],
                            ),
                          ),
                          Transform.translate(
                            offset: const Offset(KSpace.s3, 0),
                            child: KButton.ghost(
                              'Switch profile',
                              semanticsId: 'you-switch-profile',
                              onPressed: () => YouRoutes.profiles(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: KSpace.s6),
                      KList(
                        topRule: true,
                        children: [
                          KRow(
                            lead: const KLeadIcon(KIcons.target),
                            title: 'Goals',
                            sub:
                                '${KFormat.kcal(s.kcalGoal)}. '
                                '${KFormat.integer(s.carbsG)} g carbs, '
                                '${KFormat.integer(s.proteinG)} g protein, '
                                '${KFormat.integer(s.fatG)} g fat',
                            chevron: true,
                            semanticsId: 'you-goals',
                            onTap: () => _push(
                              GoalsScreen(
                                onNutrientGoals: YouRoutes.nutrientGoals,
                              ),
                            ),
                          ),
                          KRow(
                            lead: const KLeadIcon(KIcons.forkKnife),
                            title: 'Meals',
                            sub: '${s.config.mealSlots.length} meals',
                            chevron: true,
                            semanticsId: 'you-meals',
                            onTap: () => _push(const MealsScreen()),
                          ),
                          KRow(
                            lead: const KLeadIcon(KIcons.slidersHorizontal),
                            title: 'Customise Today',
                            sub:
                                '$shown of ${ConfigEntity.todaySectionIds.length} '
                                'sections shown',
                            chevron: true,
                            semanticsId: 'you-customise-today',
                            onTap: () => _push(const CustomiseTodayScreen()),
                          ),
                          KRow(
                            lead: const KLeadIcon(KIcons.personSimple),
                            title: 'Body',
                            sub: 'Height, activity level, date of birth',
                            chevron: true,
                            semanticsId: 'you-body',
                            onTap: () async {
                              await YouRoutes.body(context);
                              _load();
                            },
                          ),
                          KRow(
                            lead: const KLeadIcon(KIcons.cloud),
                            title: 'Sync and storage',
                            sub: 'Off. Everything stays on this iPhone.',
                            chevron: true,
                            semanticsId: 'you-sync',
                            onTap: () => YouRoutes.sync(context),
                          ),
                          KRow(
                            lead: const KLeadIcon(KIcons.scan),
                            title: 'Label scan',
                            sub: 'Reads nutrition labels with your own AI key',
                            chevron: true,
                            semanticsId: 'you-label-scan',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<bool>(
                                builder: (_) => const LabelScanSettingsScreen(),
                              ),
                            ),
                          ),
                          KRow(
                            lead: const KLeadIcon(KIcons.squaresFour),
                            title: 'Widgets',
                            sub: 'Small and medium',
                            chevron: true,
                            semanticsId: 'you-widgets',
                            onTap: () => showKToast(
                              context,
                              'Widgets arrive with the home screen widgets.',
                            ),
                          ),
                          KRow(
                            lead: const KLeadIcon(KIcons.export),
                            title: 'Export data',
                            sub: 'JSON or CSV',
                            chevron: true,
                            semanticsId: 'you-export',
                            onTap: () => YouRoutes.export(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: KLayout.section),
                      const KSectionHead('Appearance'),
                      const SizedBox(height: KSpace.s4),
                      KSegmented<AppThemeEntity>(
                        semanticsId: 'you-appearance',
                        options: const [
                          (AppThemeEntity.system, 'System'),
                          (AppThemeEntity.light, 'Light'),
                          (AppThemeEntity.dark, 'Dark'),
                        ],
                        selected: theme,
                        onChanged: _setTheme,
                      ),
                      const SizedBox(height: KLayout.section),
                      KList(
                        topRule: true,
                        children: [
                          KRow(
                            lead: const KLeadIcon(KIcons.info),
                            title: 'About',
                            sub: 'Based on OpenNutriTracker, GPL-3.0',
                            chevron: true,
                            semanticsId: 'you-about',
                            onTap: () => YouRoutes.about(context),
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
      ],
    );
  }
}
