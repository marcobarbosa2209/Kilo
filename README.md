# Kilo

Kilo is a personal iPhone app that keeps a food diary and a gym log in one place. You log meals (calories and macros), log workouts (exercises, sets, reps, kg), and can attach a short video clip to any set. Everything is stored on the phone. Syncing to your own Supabase project is optional.

I built it for myself, so it is opinionated and small. It is shared here so you can read the code, run it, or borrow parts of it.

Kilo is a fork of [OpenNutriTracker](https://github.com/simonoppowa/OpenNutriTracker) and is released under the GPL-3.0, see [Based on OpenNutriTracker](#based-on-opennutritracker-gpl-30) below.

## Screenshots

Captured from the iOS simulator with demo data only (a made-up profile).

<table>
  <tr>
    <td align="center" width="33%"><img alt="Today: calories left, macros, today's training and meals" src="docs/screenshots/1-today.png" /><br /><sub>Today</sub></td>
    <td align="center" width="33%"><img alt="Train: routines, history and the exercise library" src="docs/screenshots/2-train.png" /><br /><sub>Train</sub></td>
    <td align="center" width="33%"><img alt="An active workout with a rest timer and checked sets" src="docs/screenshots/3-workout.png" /><br /><sub>Workout in progress</sub></td>
  </tr>
  <tr>
    <td align="center" width="33%"><img alt="Exercise page with muscles, top set and a per-set chart" src="docs/screenshots/4-exercise.png" /><br /><sub>Exercise history</sub></td>
    <td align="center" width="33%"><img alt="Progress: weight and calories against the goal" src="docs/screenshots/5-progress.png" /><br /><sub>Progress</sub></td>
    <td align="center" width="33%"><img alt="The Log sheet: food, water, weight, workout" src="docs/screenshots/6-log.png" /><br /><sub>Quick log</sub></td>
  </tr>
</table>

Exercise images are credited to Gym visual, see [Credits](#credits).

## Features

Food
- Daily calories and macros against a goal, with a week strip and a month calendar.
- Meals are configurable slots (rename, add, reorder, set each one's share of the day).
- Add food by search (Open Food Facts), barcode, voice, quick add, or your own foods, recipes and saved meals.
- Optional label scan that reads a nutrition label with your own AI key (Anthropic, OpenAI, OpenRouter or your own server). The key is kept in the iOS keychain.
- Water, weight, a day note, nutrient views and nutrient goals.
- Workouts never change the calorie goal.

Training
- Exercise library of 1,324 exercises with images, muscles and instructions, plus your own exercises and favourites.
- Routines (for example Push, Pull, Legs) and empty workouts. Each routine exercise can have substitutes.
- Log sets with warm-ups. Checking a set fills it from last time and starts a rest timer.
- Per-exercise history with a top set and a per-set chart.
- Cardio entries.
- Set clips: record or pick a video for a set, trim it (the app proposes the part with motion), and keep it with the workout. Trimming and compression run on the phone.

Other
- Progress tab: weight, calories per day, training volume, progress photos kept on the phone.
- Home screen widgets (small and medium) showing calories left and the next workout.
- Light and dark themes.
- Export to JSON or CSV.
- Optional sync (email and password) to a Supabase project you run yourself. Schema and row-level security policies are in `backend/supabase/migrations`.

## Tech stack

- Flutter (version pinned in `.fvmrc`) and Dart, iOS first.
- State: `flutter_bloc`, dependency injection with `get_it`.
- Local storage: Hive CE.
- Native Swift for video trimming, compression, the clip camera and picker, and the WidgetKit widgets.
- Supabase (Postgres with row-level security) for the optional sync.
- A small design system (tokens and widgets) in `lib/core/design`.

## Run it

You need a Mac with Xcode, [FVM](https://fvm.app) (or the Flutter version listed in `.fvmrc`) and CocoaPods.

```sh
cp .env.example .env              # placeholders are fine for a local run
fvm flutter pub get
fvm dart run build_runner build -d
fvm flutter run --flavor develop  # on an iOS simulator
```

To start with demo data (a made-up profile, meals and eight weeks of workouts) instead of going through onboarding:

```sh
fvm flutter run --flavor develop -t lib/dev/main_dev.dart
```

Notes
- Before building for a device or the App Store, set your own Apple team in Xcode. The project file contains the placeholder `YOUR_TEAM_ID`. The bundle IDs are `app.kilo.gym` and `app.kilo.gym.widget`; change them to your own.
- Sync needs your own Supabase project. Put its URL and anon key in `.env`. `docs/supabase-self-hosting.md` has the notes inherited from OpenNutriTracker.
- Tests: `fvm flutter test`. One upstream test (`plaintext_destination_guard_test`, a link-local address case) fails on macOS because of how the OS resolves that address.
- The `android/` folder comes from upstream and has not been built or tested for Kilo.

## Based on OpenNutriTracker (GPL-3.0)

Kilo started as a fork of [OpenNutriTracker](https://github.com/simonoppowa/OpenNutriTracker) by Simon Oppowa and contributors, and still contains much of its code: the food, intake and tracked-day data layer, the calorie goal maths, the Open Food Facts client, the export format and more. The user interface was rebuilt, and the gym training, clips, sync and widgets were added.

OpenNutriTracker is licensed under the GNU General Public License v3.0, so Kilo is too. The full text is in [LICENSE](LICENSE). If you distribute a modified version, you must also release its source under the GPL-3.0. Upstream's own documentation is kept in `docs/` and in the other Markdown files at the root.

## Credits

- [OpenNutriTracker](https://github.com/simonoppowa/OpenNutriTracker) (GPL-3.0).
- Exercise data and images from [hasaneyldrm/exercises-dataset](https://github.com/hasaneyldrm/exercises-dataset), with its licence and notice in `assets/exercises`. Images are credited to Gym visual in the app.
- Food data from [Open Food Facts](https://world.openfoodfacts.org) (ODbL).
- Phosphor Icons (MIT, licence in `assets/fonts/kilo/phosphor`) and the Archivo typeface (SIL Open Font License).

## Licence

GPL-3.0. See [LICENSE](LICENSE).
