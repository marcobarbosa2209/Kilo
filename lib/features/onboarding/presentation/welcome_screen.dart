import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/profile_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/delete_profile_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_profiles_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/core/utils/url_const.dart';
import 'package:opennutritracker/features/onboarding/domain/onboarding_draft.dart';
import 'package:opennutritracker/features/onboarding/presentation/about_you_screen.dart';
import 'package:opennutritracker/features/profile/presentation/utils/profile_switch_coordinator.dart';
import 'package:opennutritracker/features/sync/data/sync_service.dart';
import 'package:opennutritracker/features/sync/presentation/sign_in_sheet.dart';

/// Kilo, first run: what the app does, then About you and Your goal.
///
/// This is the `onboarding` route. When it is reached by adding a profile,
/// the route argument is the id of the profile to return to if the user
/// backs out.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  /// Fresh for every run through the flow, so a second profile never opens
  /// prefilled with the first one's answers.
  final _draft = OnboardingDraft();

  void _start() => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => AboutYouScreen(draft: _draft)),
  );

  /// Signs in and pulls the backup. A fresh install then has its body stats
  /// and goes straight to Today; an account with no backup stays here.
  Future<void> _restore() async {
    final signedIn = await showSignInSheet(context, restore: true);
    if (!signedIn || !mounted) return;
    final restored = locator<SyncService>().hasProfileData;
    if (!mounted) return;
    if (!restored) {
      showKToast(context, 'No backup found for this account yet.');
      return;
    }
    final config = locator<AddConfigUsecase>();
    await config.setConfigHasAcceptedPolicy(true);
    await config.setConfigPolicyNoticeRevisionSeen(URLConst.policyRevision);
    await config.setConfigIsDemoData(false);
    if (!mounted) return;
    ProfileSwitchCoordinator.reloadTabBlocs();
    Navigator.of(
      context,
    ).pushNamedAndRemoveUntil(NavigationOptions.mainRoute, (_) => false);
  }

  /// Backs out of onboarding for a freshly-added profile: deletes that
  /// half-created profile and its boxes, then returns to the profile the
  /// user came from. Keeps an abandoned add from stranding them on an
  /// empty profile on the next launch.
  Future<void> _cancelAddProfile(String cancelToProfileId) async {
    final getProfiles = locator<GetProfilesUsecase>();
    final draft = getProfiles.getActiveProfile();
    ProfileEntity? cancelTo;
    for (final profile in getProfiles.getProfiles()) {
      if (profile.id == cancelToProfileId) {
        cancelTo = profile;
        break;
      }
    }
    if (draft != null && draft.id != cancelToProfileId) {
      await locator<DeleteProfileUsecase>().deleteProfile(draft);
    }
    if (!mounted) return;
    if (cancelTo != null) {
      await locator<ProfileSwitchCoordinator>().switchTo(context, cancelTo);
    } else {
      ProfileSwitchCoordinator.reloadTabBlocs();
      Navigator.pushReplacementNamed(context, NavigationOptions.mainRoute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final cancelToProfileId =
        ModalRoute.of(context)?.settings.arguments as String?;
    final page = KPage(
      topBar: cancelToProfileId == null
          ? null
          : KTopBar.close(onBack: () => _cancelAddProfile(cancelToProfileId)),
      actionBar: KActionBar(
        stacked: true,
        children: [
          KButton(
            'Get started',
            block: true,
            semanticsId: 'welcome-start',
            onPressed: _start,
          ),
          KButton.ghost(
            'Sign in to restore a backup',
            block: true,
            semanticsId: 'welcome-restore',
            onPressed: _restore,
          ),
        ],
      ),
      children: [
        const SizedBox(height: KSpace.s8),
        KCascade(
          gap: KSpace.s8,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Kilo',
                    style: KType.titleLg.copyWith(fontSize: 48, color: k.ink),
                  ),
                ),
                const SizedBox(height: KSpace.s3),
                Text(
                  'Your food and your training in one place.',
                  style: KType.body.copyWith(
                    fontSize: 20,
                    height: 26 / 20,
                    color: k.ink2,
                  ),
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const KList(
                  topRule: true,
                  children: [
                    KRow(
                      lead: KLeadIcon(KIcons.forkKnife),
                      title: 'Log food',
                      sub: 'Search, scan a barcode or a label, or say it',
                    ),
                    KRow(
                      lead: KLeadIcon(KIcons.barbell),
                      title: 'Log workouts',
                      sub: 'Sets, reps and kg, with last time beside them',
                    ),
                    KRow(
                      lead: KLeadIcon(KIcons.chartLineUp),
                      title: 'See progress',
                      sub: 'Weight, calories and lifts over time',
                    ),
                  ],
                ),
                const SizedBox(height: KSpace.s4),
                Text(
                  'No account needed. Everything stays on this iPhone.',
                  style: KType.label.copyWith(color: k.ink2),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    if (cancelToProfileId == null) return page;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancelAddProfile(cancelToProfileId);
      },
      child: page,
    );
  }
}
