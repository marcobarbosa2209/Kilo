# CLAUDE.md — Kilo

Kilo is Marco's personal iPhone app: a food diary (kcal, macros) plus a gym log (sets, reps, kg). It is a restyled and extended fork of OpenNutriTracker (ONT), installed through TestFlight, not published. "Kilo" is a working name.

## Where the hand-off lives

The parent folder (`../`) is the hand-off and the source of truth:

- `../docs/01-feature-spec.md` what the app does (Marco's YES / NO list)
- `../docs/05-architecture.md` keep / change / remove per ONT feature, new modules, the phases (section 11)
- `../docs/06-data-model.md` storage on the phone and in Supabase
- `../docs/04-screens.md` every screen and every control
- `../design/` tokens (`tokens.json`), component styles (`components.css`), rules (`design-system.md`), one HTML file and one capture per screen (`screens/`, `screenshots/`, `screenshots/dark/`)
- `../PROGRESS.md` the build log: append an entry at the end of every phase

When a document and a capture disagree, the capture decides how it looks and the document decides how it behaves.

## Rules

- **Extend ONT, do not rewrite it.** Keep its data layer, blocs, calorie maths, food search, recipes, profiles and export. Replace the presentation layer. Remove completely (routes, blocs, strings, tests) what architecture section 3 marks Remove.
- **The design system is the only source of style.** Tokens live in `lib/core/design/` and are generated from `../design/tokens.json` (`dart run tool/kilo/gen_tokens.dart`). One widget per component (`KButton`, `KRow`, ...). No colour, size or font literals in screens.
- One filled blue button per screen. Blue = progress or the primary action, nothing else. Selection is ink (inverted), never blue. Rows with hairlines, not cards. Left-aligned. One hero number per screen.
- Numbers use Archivo Narrow with tabular figures. Units are fixed: kcal, g, ml, L, kg.
- Works with no account and no network, except food search, GIF download, label scan and sync.
- Exercise media: never larger than 180 x 180, white tile in both themes, "© Gym visual" on every screen that shows it. GIFs fetched once and cached; the still is the fallback.
- Warm-up sets are never counted and never plotted.
- A nutrient or muscle line is shown only when the data has a value.
- Label scan always crops and compresses the photo before sending.
- **Loading, error and motion (Marco, 27 Nov 2026; overrides design-system.md "nothing moves on its own"):** every screen that loads data has a skeleton (`KSkeleton`, a gentle pulse only while loading) and an error state (`KErrorState`: what went wrong, what to do, a retry). Content reveals with a short cascade (`KCascade`, staggered fade and rise, once per load). Micro-animations on every action (press scale, check fills, numbers count, rows slide in and out). Optimistic updates: change the screen first, write in the background, roll back with a toast on failure. Reduce Motion turns all of it off.
- Sub-agents: Sonnet is fine for self-contained pieces; review their work against the captures.
- **English only.** Strings go in `lib/l10n/intl_en.arb`; other ARBs are not maintained. Sentence case, verb-first buttons, no emoji, no praise, no streaks.

## Upstream conventions that still apply

`AGENTS.md` is ONT's file. Follow it for code style (`dart format`, 80 columns), codegen (`just build` after any DBO / DTO / `.env` change), clean-architecture layout, naming (`DBO`, `DTO`, `Entity`, `Bloc`), `Semantics(identifier:)` on interactive widgets, and conventional commits. Ignore its translation, Weblate, PR-review and upstream contribution rules: this hand-off wins.

## Commands

- Flutter is pinned by `.fvmrc` (3.44.6): always `fvm flutter ...` / `fvm dart ...`.
- `fvm flutter analyze` and `fvm flutter test` must be clean at the end of every phase.
- `tool/kilo/sim.sh run` builds the develop flavour and launches it on the "Kilo - iPhone 18 Pro" simulator; `tool/kilo/sim.sh shot <name>`; `tool/kilo/sim.sh dark|light`.
- `.env` holds placeholders until the Supabase phase. Never commit it.
- Xcode 27 rejects deployment targets under 15.0: the Podfile forces 15.5 on every pod.

## Ask Marco, do not guess

Bundle ID and Apple team; anything in his Supabase account and its keys; the label-scan API key; whether to ship the Gym visual media; anything that deletes data, pushes anywhere but his fork, or costs money; a real contradiction between documents.
