import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/sync/data/sync_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_hive_db_provider.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/features/onboarding/domain/onboarding_draft.dart';
import 'package:opennutritracker/features/onboarding/presentation/about_you_screen.dart';
import 'package:opennutritracker/features/onboarding/presentation/welcome_screen.dart';
import 'package:opennutritracker/features/onboarding/presentation/your_goal_screen.dart';

Widget _app(Widget home) =>
    MaterialApp(theme: buildKiloTheme(Brightness.light), home: home);

void main() {
  late SupabaseClient client;
  setUpAll(() {
    client = SupabaseClient('http://127.0.0.1:1', 'anon');
    locator.registerSingleton<SyncService>(
      SyncService(FakeHiveDBProvider(), client),
    );
  });
  tearDownAll(() {
    client.dispose();
    locator.unregister<SyncService>();
  });

  testWidgets('welcome opens About you; sign in explains sync', (t) async {
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(_app(const WelcomeScreen()));
    await t.pumpAndSettle();
    expect(find.text('Kilo'), findsOneWidget);
    expect(find.text('Log workouts'), findsOneWidget);

    await t.tap(find.text('Sign in to restore a backup'));
    await t.pumpAndSettle();
    expect(find.text('Restore a backup'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    Navigator.of(t.element(find.text('Email'))).pop();
    await t.pumpAndSettle();

    await t.tap(find.text('Get started'));
    await t.pumpAndSettle();
    expect(find.text('About you'), findsOneWidget);
  });

  testWidgets('About you: Continue waits for valid input', (t) async {
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final draft = OnboardingDraft();
    await t.pumpWidget(_app(AboutYouScreen(draft: draft)));
    await t.pumpAndSettle();
    KButton button() => t.widget<KButton>(find.byType(KButton));
    expect(button().onPressed, isNull);

    await t.enterText(find.byType(TextField).at(1), '90');
    await t.pump();
    expect(find.textContaining('Enter a height'), findsOneWidget);

    await t.tap(find.text('Date of birth').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Set date'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).at(1), '178');
    await t.enterText(find.byType(TextField).at(2), '78.4');
    await t.tap(find.text('Active'));
    await t.pump();
    expect(draft.aboutYouValid, isTrue);
    expect(button().onPressed, isNotNull);
  });

  testWidgets('Your goal shows the hero, hides rate for Maintain', (t) async {
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final draft = OnboardingDraft()
      ..birthday = DateTime(1995, 3, 14)
      ..heightCm = 178
      ..weightKg = 80
      ..pal = UserPALEntity.active;
    await t.pumpWidget(_app(YourGoalScreen(draft: draft)));
    await t.pumpAndSettle();
    expect(find.text('Daily calorie goal'), findsOneWidget);
    expect(find.text('Rate'), findsOneWidget);
    expect(find.textContaining('below to lose 0.25 kg a week'), findsOneWidget);
    await t.tap(find.text('Maintain'));
    await t.pumpAndSettle();
    expect(find.text('Rate'), findsNothing);
    expect(find.textContaining('to keep your weight'), findsOneWidget);
    expect(t.widget<KButton>(find.byType(KButton)).onPressed, isNotNull);
  });
}
