import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/delete_all_user_data_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/clips/data/clip_service.dart';
import 'package:opennutritracker/features/sync/data/sync_service.dart';
import 'package:opennutritracker/features/sync/presentation/sign_in_sheet.dart';
import 'package:opennutritracker/features/you/presentation/you_routes.dart';

class _ClipStats {
  final int count;
  final int bytes;

  const _ClipStats(this.count, this.bytes);

  /// Count and size of the clip records (the files are what they point to).
  static Future<_ClipStats> read() async {
    final s = ClipService.fromLocator().stats();
    return _ClipStats(s.count, s.bytes);
  }
}

String _quality(String q) => q == 'p720' ? '720p' : '480p';

/// Kilo: Sync and storage. Optional account, workout clip storage, and the
/// data export and delete.
class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  final _getConfig = locator<GetConfigUsecase>();
  final _addConfig = locator<AddConfigUsecase>();
  ConfigEntity? _config;
  _ClipStats _stats = const _ClipStats(0, 0);
  bool _loading = true;
  bool _failed = false;
  final _sync = locator<SyncService>();

  @override
  void initState() {
    super.initState();
    _sync.addListener(_onSyncChanged);
    _load();
  }

  @override
  void dispose() {
    _sync.removeListener(_onSyncChanged);
    super.dispose();
  }

  void _onSyncChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = _config == null;
      _failed = false;
    });
    try {
      final config = await _getConfig.getConfig();
      final stats = await _ClipStats.read().catchError(
        (_) => const _ClipStats(0, 0),
      );
      if (!mounted) return;
      setState(() {
        _config = config;
        _stats = stats;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  /// Applies [change] to the screen first, writes in the background, and
  /// reloads (rolls back) with a toast when the write fails.
  Future<void> _save(Future<void> Function() write) async {
    try {
      await write();
    } catch (_) {
      if (!mounted) return;
      showKToast(context, 'Setting not saved. Try again.');
      _load();
    }
  }

  Future<void> _pickQuality() async {
    final c = _config;
    if (c == null) return;
    final picked = await showKSheet<String>(
      context: context,
      title: 'Clip quality',
      builder: (ctx) => KList(
        topRule: true,
        children: [
          _choice(
            ctx,
            '480p',
            'Smallest. About 1.6 MB a clip',
            c.clipQuality == 'p480',
            'p480',
          ),
          _choice(
            ctx,
            '720p',
            'Sharper. About 4 MB a clip',
            c.clipQuality == 'p720',
            'p720',
          ),
        ],
      ),
    );
    if (picked == null || picked == c.clipQuality || !mounted) return;
    setState(() => _config = _with(c, clipQuality: picked));
    _save(() => _addConfig.setClipQuality(picked));
  }

  Future<void> _pickDelete() async {
    final c = _config;
    if (c == null) return;
    final days = c.deleteClipsAfterDays;
    // A sentinel: the sheet returns -1 for "Never" since null means dismissed.
    final picked = await showKSheet<int>(
      context: context,
      title: 'Delete clips after',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KList(
            topRule: true,
            children: [
              _choice(ctx, 'Never', null, days == null, -1),
              _choice(ctx, '90 days', null, days == 90, 90),
              _choice(ctx, '30 days', null, days == 30, 30),
            ],
          ),
          const SizedBox(height: KSpace.s4),
          Text(
            'Deleting a clip never deletes the set.',
            style: KType.callout.copyWith(color: ctx.k.ink2),
          ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    final next = picked < 0 ? null : picked;
    if (next == days) return;
    setState(() => _config = _with(c, days: next, clearDays: next == null));
    _save(() => _addConfig.setDeleteClipsAfterDays(next));
  }

  Widget _choice<T>(
    BuildContext ctx,
    String title,
    String? sub,
    bool selected,
    T value,
  ) => KRow(
    title: title,
    sub: sub,
    semanticsId: 'sync-choice-$title',
    trailing: selected ? Icon(KIcons.check, size: 24, color: ctx.k.ink) : null,
    onTap: () => Navigator.of(ctx).pop(value),
  );

  ConfigEntity _with(
    ConfigEntity c, {
    String? clipQuality,
    int? days,
    bool clearDays = false,
    bool? backUp,
  }) => ConfigEntity(
    c.hasAcceptedDisclaimer,
    c.hasAcceptedPolicy,
    c.hasAcceptedSendAnonymousData,
    c.appTheme,
    mealSlots: c.mealSlots,
    todaySectionOrder: c.todaySectionOrder,
    todaySectionVisibility: c.todaySectionVisibility,
    showFoodPhotos: c.showFoodPhotos,
    macroGoalsInGrams: c.macroGoalsInGrams,
    carbsGoalG: c.carbsGoalG,
    proteinGoalG: c.proteinGoalG,
    fatGoalG: c.fatGoalG,
    clipQuality: clipQuality ?? c.clipQuality,
    deleteClipsAfterDays: clearDays ? null : (days ?? c.deleteClipsAfterDays),
    backUpClips: backUp ?? c.backUpClips,
  );

  Future<void> _signIn() async {
    await showSignInSheet(context);
    if (mounted) setState(() {});
  }

  Future<void> _setSync(bool on) async {
    await _sync.setEnabled(on);
    final c = _config;
    if (!on && c != null && c.backUpClips) {
      setState(() => _config = _with(c, backUp: false));
      _save(() => _addConfig.setBackUpClips(false));
    }
  }

  void _setBackUp(bool on) {
    final c = _config;
    if (c == null) return;
    setState(() => _config = _with(c, backUp: on));
    _save(() => _addConfig.setBackUpClips(on));
    if (on) _sync.syncNow();
  }

  Future<void> _signOut() async {
    await _sync.signOut();
    final c = _config;
    if (c != null && c.backUpClips) {
      setState(() => _config = _with(c, backUp: false));
      _save(() => _addConfig.setBackUpClips(false));
    }
    if (mounted) {
      showKToast(context, 'Signed out. Your data stays on this iPhone.');
    }
  }

  Future<void> _deleteAll() async {
    final confirmed = await showKSheet<bool>(
      context: context,
      title: 'Delete all data?',
      subtitle:
          'This profile\'s diary, workouts, weight and goals are deleted '
          'from this iPhone. This cannot be undone.',
      builder: (ctx) => const SizedBox.shrink(),
      primary: Builder(
        builder: (ctx) => KButton.danger(
          'Delete all data',
          block: true,
          semanticsId: 'sync-delete-all-confirm',
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final navigator = Navigator.of(context);
    try {
      await locator<DeleteAllUserDataUsecase>().deleteAll();
      // Forget what was synced, so a sync restores the backup instead of
      // deleting it.
      await _sync.forgetLocalState();
    } catch (_) {
      if (mounted) showKToast(context, 'Data not deleted. Try again.');
      return;
    }
    navigator.pushNamedAndRemoveUntil(
      NavigationOptions.onboardingRoute,
      (_) => false,
    );
  }

  static String _mb(int bytes) {
    final mb = bytes / (1024 * 1024);
    return mb < 10 ? KFormat.decimal(mb) : KFormat.integer(mb);
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final c = _config;
    return KPage(
      topBar: const KTopBar(),
      gap: KSpace.s6,
      children: [
        const KScreenTitle('Sync and storage'),
        KLoadSwitch(
          loading: _loading,
          skeleton: const Column(
            children: [
              KSkeletonRow(lead: false),
              KSkeletonRow(lead: false),
              KSkeletonRow(lead: false),
            ],
          ),
          child: _failed || c == null
              ? KErrorState(
                  title: 'Settings did not load',
                  text: 'Check that the app data is available, then try again.',
                  onRetry: _load,
                )
              : KCascade(
                  gap: KSpace.s6,
                  children: [
                    KList(
                      topRule: true,
                      children: [
                        KRow(
                          title: 'Sync with your account',
                          sub: !_sync.signedIn
                              ? 'Off. Everything stays on this iPhone.'
                              : _sync.enabled
                              ? syncStatusLine(
                                  lastSyncedAt: _sync.lastSyncedAt,
                                  failed: _sync.lastFailed,
                                  syncing: _sync.syncing,
                                )
                              : 'Off. Signed in, nothing is sent.',
                          semanticsId: 'sync-switch',
                          trailing: KSwitch(
                            value: _sync.enabled,
                            onChanged: _sync.signedIn ? _setSync : null,
                            label: 'Sync with your account',
                          ),
                        ),
                        if (_sync.signedIn) ...[
                          KRow(
                            title: 'Account',
                            sub: _sync.email ?? 'Signed in',
                            semanticsId: 'sync-account',
                          ),
                          if (_sync.enabled)
                            KRow(
                              title: 'Sync now',
                              chevron: true,
                              semanticsId: 'sync-now',
                              onTap: _sync.syncing ? null : _sync.syncNow,
                            ),
                          KRow(
                            title: 'Sign out',
                            sub: 'Keeps your data on this iPhone.',
                            semanticsId: 'sync-sign-out',
                            onTap: _signOut,
                          ),
                        ],
                      ],
                    ),
                    if (!_sync.signedIn) ...[
                      KWell(
                        child: Text(
                          'Kilo works fully without an account. Sign in only '
                          'if you want a backup and the same data on another '
                          'device.',
                          style: KType.body.copyWith(color: k.ink),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: KButton.tonal(
                          'Sign in with email',
                          icon: KIcons.envelope,
                          semanticsId: 'sync-sign-in',
                          onPressed: _signIn,
                        ),
                      ),
                    ],
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const KSectionHead('Workout clips'),
                        KList(
                          children: [
                            KRow(
                              title: 'On this iPhone',
                              sub:
                                  '${KFormat.integer(_stats.count)} clips at '
                                  '${_quality(c.clipQuality)}',
                              trailing: KRowValue(
                                _mb(_stats.bytes),
                                unit: 'MB',
                              ),
                            ),
                            KRow(
                              title: 'Clip quality',
                              sub: c.clipQuality == 'p720'
                                  ? '720p, sharper'
                                  : '480p, smallest size',
                              chevron: true,
                              semanticsId: 'sync-clip-quality',
                              onTap: _pickQuality,
                            ),
                            KRow(
                              title: 'Back up clips',
                              sub: 'Needs sync. About 2 MB a clip.',
                              semanticsId: 'sync-back-up',
                              trailing: KSwitch(
                                value: _sync.enabled && c.backUpClips,
                                onChanged: _sync.enabled ? _setBackUp : null,
                                label: 'Back up clips',
                              ),
                            ),
                            KRow(
                              title: 'Delete clips after',
                              chevron: true,
                              semanticsId: 'sync-delete-after',
                              trailing: Text(
                                c.deleteClipsAfterDays == null
                                    ? 'Never'
                                    : '${c.deleteClipsAfterDays} days',
                                style: KType.body.copyWith(color: k.ink2),
                              ),
                              onTap: _pickDelete,
                            ),
                          ],
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const KSectionHead('Your data'),
                        KList(
                          children: [
                            KRow(
                              title: 'Export data',
                              sub: 'JSON or CSV',
                              chevron: true,
                              semanticsId: 'sync-export',
                              onTap: () => YouRoutes.export(context),
                            ),
                            KRow(
                              title: 'Delete all data',
                              semanticsId: 'sync-delete-all',
                              titleStyle: KType.body.copyWith(color: k.over),
                              onTap: _deleteAll,
                            ),
                          ],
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
