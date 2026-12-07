import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_data_source.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/l10n/app_locales.dart';
import 'package:opennutritracker/core/presentation/main_screen.dart';
import 'package:opennutritracker/core/presentation/splash_screen.dart';
import 'package:opennutritracker/core/presentation/storage_recovery_app.dart';
import 'package:opennutritracker/core/presentation/widgets/image_full_screen.dart';
import 'package:opennutritracker/core/presentation/widgets/keyboard_dismisser.dart';
import 'package:opennutritracker/core/design/kilo_theme.dart';
import 'package:opennutritracker/core/utils/app_locale_service.dart';
import 'package:opennutritracker/core/utils/app_locale_sync.dart';
import 'package:opennutritracker/core/utils/widget/calorie_widget_writer.dart';
import 'package:opennutritracker/core/utils/hive_storage_integrity_exception.dart';
import 'package:opennutritracker/core/utils/ai_credential_storage.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/clips/data/clip_service.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';
import 'package:opennutritracker/core/utils/logger_config.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/core/utils/locale_provider.dart';
import 'package:opennutritracker/core/utils/theme_mode_provider.dart';
import 'package:opennutritracker/features/onboarding/presentation/welcome_screen.dart';
import 'package:opennutritracker/features/edit_meal/presentation/edit_meal_screen.dart';
import 'package:opennutritracker/features/meal_detail/meal_detail_screen.dart';
import 'package:opennutritracker/features/scanner/scanner_screen.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/features/sync/data/sync_service.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:provider/provider.dart';

/// The locales the app resolves against: gen-l10n's list narrowed to the
/// shipped languages, computed once (WidgetsApp compares the list by
/// identity, so a fresh list per build would re-resolve on every rebuild).
final _appLocales = appLocales(S.supportedLocales);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LoggerConfig.intiLogger();
  await _bootstrapApp();
}

Future<void> _cleanUpClips() async {
  try {
    final config = await locator<GetConfigUsecase>().getConfig();
    final clips = ClipService.fromLocator();
    // Finish any save a closed app left half done, then clean up.
    await clips.resumeJobs();
    await clips.cleanup(config.deleteClipsAfterDays);
  } catch (e, st) {
    Logger('main').warning('Clip cleanup failed', e, st);
  }
}

Future<void> _bootstrapApp() async {
  final log = Logger('main');
  try {
    await initLocator();
    // Kilo: own food photos are stored as paths relative to Documents.
    await LocalPhoto.warmUp();
    // Kilo: optional account sync; never blocks start-up.
    unawaited(locator<SyncService>().start());
  } on HiveStorageIntegrityException catch (error, stackTrace) {
    // Keep diagnostics local and preserve the database files while giving
    // the user a safe, retryable recovery screen.
    log.severe(
      'Local database integrity failure during bootstrap '
      '(code=${error.code}).',
      error,
      stackTrace,
    );
    runApp(StorageRecoveryApp(errorCode: error.code, onRetry: _bootstrapApp));
    return;
  }

  // Drop cached remote-search results that haven't been touched in 90
  // days. Done once per app start; no need to schedule a recurring task.
  unawaited(
    locator<RemoteSearchCacheDataSource>().pruneStale(const Duration(days: 90)),
  );

  // Kilo: delete clips older than the "Delete clips after" setting. Sets
  // are never deleted, only their clips.
  unawaited(_cleanUpClips());
  // Read once ahead of the add-food screen, so a user who hid the AI
  // features never sees the Snap meal tile appear for a frame (#1518).
  unawaited(locator<AiCredentialStorage>().isHidden());

  final isUserInitialized = await locator<UserDataSource>().hasUserData();
  final configRepo = locator<ConfigRepository>();

  // Android's own per-app language picker and ours are two doors into the
  // same setting, so ask the system what it holds before trusting what we
  // saved. See [reconcileAppLocale] for which side wins and why.
  final systemLocale = await AppLocaleService.getApplicationLocale();
  final localeCode = await reconcileAppLocale(
    savedLocaleCode: await configRepo.getSelectedLocale(),
    systemLocaleTag: systemLocale.tag,
    systemTagReadFailed: systemLocale.readFailed,
    localeSyncSeeded: await configRepo.getLocaleSyncSeeded(),
    supportedLocales: _appLocales,
    persistSelectedLocale: configRepo.setSelectedLocale,
    pushToSystem: AppLocaleService.setApplicationLocale,
    readSystemTag: AppLocaleService.getApplicationLocale,
    markLocaleSyncSeeded: configRepo.setLocaleSyncSeeded,
    clearLocaleSyncSeeded: configRepo.clearLocaleSyncSeeded,
  );
  final savedLocale = localeCode != null ? Locale(localeCode) : null;
  final savedAppTheme = await configRepo.getConfigAppTheme();

  log.info('Starting App ...');
  runAppWithChangeNotifiers(isUserInitialized, savedAppTheme, savedLocale);
}

void runAppWithChangeNotifiers(
  bool userInitialized,
  AppThemeEntity savedAppTheme,
  Locale? savedLocale,
) => runApp(
  MultiProvider(
    providers: [
      ChangeNotifierProvider(
        create: (_) => ThemeModeProvider(appTheme: savedAppTheme),
      ),
      ChangeNotifierProvider(
        create: (_) => LocaleProvider(
          locale: savedLocale,
          calorieWidgetStore: locator<CalorieWidgetStore>(),
          relabelCalorieWidget: !userInitialized,
        ),
      ),
    ],
    child: OpenNutriTrackerApp(userInitialized: userInitialized),
  ),
);

class OpenNutriTrackerApp extends StatefulWidget {
  final bool userInitialized;

  const OpenNutriTrackerApp({super.key, required this.userInitialized});

  @override
  State<OpenNutriTrackerApp> createState() => _OpenNutriTrackerAppState();
}

class _OpenNutriTrackerAppState extends State<OpenNutriTrackerApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Android delivers this when someone changes the app's language from
  /// Settings -> Apps -> OpenNutriTracker -> Language while the app is alive.
  /// `MaterialApp.locale` is pinned to our own saved choice, so without
  /// adopting the new value here that picker would appear to do nothing.
  @override
  void didChangeLocales(List<Locale>? locales) {
    super.didChangeLocales(locales);
    unawaited(_adoptSystemLocale());
  }

  /// True while [_adoptSystemLocale] is between its awaits; a second entry
  /// then only queues a re-run instead of racing the first.
  bool _adoptingSystemLocale = false;
  bool _adoptSystemLocaleQueued = false;

  /// The same [reconcileAppLocale] the launch path runs, deliberately: this
  /// fires for any locale change — the per-app picker, but also a plain
  /// system-language change on platforms with no per-app override — and a
  /// second hand-rolled copy of the decision table here could disagree with
  /// the launch one about the same OS state within one session. Only the
  /// screen update is local; every persistence decision stays in one place.
  ///
  /// Serialized against itself: reconciling can change the locale (the
  /// migration push), which re-fires [didChangeLocales] while the first run
  /// is still mid-flight. Overlapping runs would read the same pre-write
  /// config snapshot and double-apply it, so a run arriving early is queued
  /// and replayed once the current one finishes — dropped instead of
  /// queued, it could miss a clear that arrived mid-run.
  Future<void> _adoptSystemLocale() async {
    if (_adoptingSystemLocale) {
      _adoptSystemLocaleQueued = true;
      return;
    }
    _adoptingSystemLocale = true;
    try {
      do {
        _adoptSystemLocaleQueued = false;
        // Shared with the in-app picker: see [LocaleSyncLock].
        await localeSyncLock.run(_reconcileAndAdoptLocale);
      } while (_adoptSystemLocaleQueued);
    } finally {
      _adoptingSystemLocale = false;
    }
  }

  Future<void> _reconcileAndAdoptLocale() async {
    final configRepo = locator<ConfigRepository>();
    final systemLocale = await AppLocaleService.getApplicationLocale();
    final localeCode = await reconcileAppLocale(
      savedLocaleCode: await configRepo.getSelectedLocale(),
      systemLocaleTag: systemLocale.tag,
      systemTagReadFailed: systemLocale.readFailed,
      localeSyncSeeded: await configRepo.getLocaleSyncSeeded(),
      supportedLocales: _appLocales,
      persistSelectedLocale: configRepo.setSelectedLocale,
      pushToSystem: AppLocaleService.setApplicationLocale,
      readSystemTag: AppLocaleService.getApplicationLocale,
      markLocaleSyncSeeded: configRepo.setLocaleSyncSeeded,
      clearLocaleSyncSeeded: configRepo.clearLocaleSyncSeeded,
    );
    // Persistence above deliberately ran to completion regardless of widget
    // lifetime — what is saved must not depend on whether this State is
    // still mounted. Only the on-screen update needs the live context.
    if (!mounted) return;

    final localeProvider = Provider.of<LocaleProvider>(context, listen: false);
    if (localeProvider.locale?.languageCode == localeCode) {
      // Reconciliation kept the in-app language. While that is "System
      // default", this event may be a device language change: MaterialApp
      // follows it by itself.
      localeProvider.systemLocalesChanged();
      return;
    }

    localeProvider.updateLocale(localeCode != null ? Locale(localeCode) : null);
    // The config was rewritten above, and the singleton SettingsBloc only
    // reloads on LoadSettingsEvent: without this the Language tile and the
    // picker's preselection keep the pre-reconcile value, and confirming the
    // picker would push back the override the user just cleared in the OS.
    locator<SettingsBloc>().add(LoadSettingsEvent());
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => S.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      theme: buildKiloTheme(Brightness.light),
      darkTheme: buildKiloTheme(Brightness.dark),
      themeMode: Provider.of<ThemeModeProvider>(context).themeMode,
      locale: Provider.of<LocaleProvider>(context).locale,
      localizationsDelegates: const [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: _appLocales,
      // Above the Navigator, so dialogs and sheets are covered too.
      builder: (context, child) =>
          KeyboardDismisser(child: child ?? const SizedBox.shrink()),
      initialRoute: NavigationOptions.splashRoute,
      routes: {
        NavigationOptions.splashRoute: (context) =>
            SplashScreen(userInitialized: widget.userInitialized),
        NavigationOptions.mainRoute: (context) => const MainScreen(),
        NavigationOptions.onboardingRoute: (context) => const WelcomeScreen(),
        NavigationOptions.scannerRoute: (context) => const ScannerScreen(),
        // Reached only through ScannerScreen (barcode scan, non-pick mode).
        NavigationOptions.mealDetailRoute: (context) =>
            const MealDetailScreen(),
        NavigationOptions.editMealRoute: (context) => const EditMealScreen(),
        NavigationOptions.imageFullScreenRoute: (context) =>
            const ImageFullScreen(),
      },
    );
  }
}
