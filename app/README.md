# LoopRun – Flutter app (Android)

Dark "night run" design: neon lime on near-black, Space Grotesk numerals, motion everywhere.

## Setup

The Android project is in the repo and already configured (permissions, icon, splash, signing).

```bash
cd app
cp .env.example .env      # then edit .env
flutter pub get
```

If `pub get` reports version conflicts: `flutter pub upgrade --major-versions`.

### Configuration (`app/.env`, not committed)

| Key | What |
|---|---|
| `API_BASE_URL` | Backend URL (your Render URL, or `http://10.0.2.2:8080` for local Docker on the emulator) |
| `CARTO_KEY` | Free CARTO basemap key (https://carto.com/basemaps/apikey). Empty = OpenStreetMap tiles in the gray style, no offline pre-download |

Pass it to every run/build with `--dart-define-from-file=.env` (already set in `.vscode/launch.json`).
The values are compiled into the APK: "not in git", not truly secret.

## Run

```bash
flutter run --dart-define-from-file=.env
```

Animations look janky in **debug** mode; judge smoothness with `--profile` or `--release`.

## Release build

1. One-time: create `android/upload-keystore.jks` with `keytool` and copy
   `android/key.properties.example` to `android/key.properties` (both git-ignored; back them up).
   Without them, release builds are signed with the debug key.
2. Build:

```bash
flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols --dart-define-from-file=.env
```

Install `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`. Keep `build/symbols` per release
(needed to read obfuscated crash traces). For the Play Store use `flutter build appbundle` with the
same flags. Code/resource shrinking (R8) is enabled in `android/app/build.gradle.kts`.

## Tests

```bash
flutter test   # tracking engine, GPX export/import, tile maths, tile fallback, voice phrases, formatters
```

## Features

**Planning**
- Opens instantly at your last known location, then refines it with a fresh GPS fix in the background.
- Run / Walk, distance 0.5–21 km, **Find my loops** → 3 loops from the backend, **Shuffle** for new ones.
- Start from your location, a long-pressed point, a searched place, a **saved loop** (heart), or an
  imported **GPX** route.
- **Free run / walk** without a planned loop.
- The start point and loops are always kept in view above the bottom sheet.
- System back from the loop picker returns to the planner.

**Running**
- GPS runs as an Android **foreground service**, so tracking continues with the screen off
  (only "while using the app" location permission needed; allow notifications on Android 13+ to see it).
- Filtering: drop >25 m accuracy, impossible jumps (>12 m/s, 6 m/s walking), jitter under 3 m;
  auto-pause after 10 s stopped (toggle in Settings).
- Live distance, time, pace, average pace, GPS quality, loop progress.
- Off-route alert (>40 m for 8 s, clears under 25 m), km splits, **voice coach** (mute on the run screen).
- Finish = pause, then hold the finish button.
- **Loop complete**: back within 35 m of the start with 97% of a planned loop done (or 99.5% anywhere),
  a "Loop complete!" card + voice + haptics; auto-finishes after a 10 s countdown (works with the
  screen off) unless you tap **Keep going**. Toggle "Auto-finish at loop end" in Settings.
- Every point is saved immediately to SQLite; a killed app leaves an "interrupted" activity.

**After the run**
- Summary: map replay, stats, splits, **GPX export** (share), **delete**.
- **Flex this loop ↗** (button on the route map): a shareable poster of the loop (drawn as artwork, no map) with distance, time, pace,
  km-split bars and LoopRun branding. Story (1080×1920) or Square (1080×1080), five colour accents,
  **Hide start area** (on by default: trims 200 m at each end so a home address can't be read).
  Share to any app or save to `Pictures/LoopRun`.
- **Upload to Strava** (free, manual): saves `Download/LoopRun/LoopRun_<date>.gpx`, opens
  strava.com's upload page with a 3-step guide; "I've uploaded it" marks it (STRAVA ✓ in History).
- History: weekly total, all activities, swipe left or long-press to delete; Settings (tune icon):
  voice coach, auto-pause and auto-finish defaults.

**Maps**
- Tiles: CARTO dark (with `CARTO_KEY`), automatic fallback to OpenStreetMap / OSM France in a gray
  style when a server fails; a chip explains if no server answers.
- flutter_map's built-in disk cache keeps every viewed tile; with CARTO, tapping Start
  pre-downloads the area around the loop for offline use.

**Look & feel**
- App icon (adaptive + Android 13 themed), dark system splash handing off to an animated splash.
- Motion: self-drawing logo, sliding Run/Walk pill, counting numbers, loops drawing onto the map,
  runner dot, staggered cards, 3·2·1·GO countdown, pulsing markers, hold-to-finish ring.

## Structure

```
lib/
  main.dart                      startup (font licence, settings, tile probe), theme, splash
  core/
    config.dart                  API URL, CARTO key, user agent, paces
    theme.dart, format.dart      colours/typography, number & date formatting
    settings.dart                voice, auto-pause, last location (shared_preferences)
    api_client.dart              backend: wake-up, loops, place search
    map_animator.dart            eased camera moves, keep points above overlays
    map_tiles.dart               the app's tile layer + gray style
    tile_sources.dart            tile servers and automatic fallback
    tile_cache.dart, tile_math.dart  startup probe, pre-download into flutter_map's cache
    downloads.dart               save to Download/LoopRun, share-sheet fallback
    widgets/                     logo, brand mark, buttons, markers, delete dialog
  data/run_database.dart         SQLite: activities, track points, splits, saved loops
  features/
    splash/                      animated splash
    route_planner/               planner screen, models, location, GPX import, widgets
    run_tracker/
      engine/                    pure-Dart tracking engine + route matcher (unit-tested)
      run_session.dart           GPS service -> engine -> SQLite, haptics, voice
      run_tracker_screen.dart    live run UI
      run_summary_screen.dart    summary, export, delete
      gpx.dart, activity_gpx.dart  GPX writer and activity naming
      voice_coach.dart, voice_phrases.dart
    history/                     activities list + settings sheet
    strava/strava_widgets.dart   Upload to Strava card + guide
    share_card/                  "Flex this loop" poster: route art, layouts, preview/share screen
android/.../MainActivity.kt      MediaStore saves: GPX to Download/LoopRun, images to Pictures/LoopRun
assets/fonts/                    bundled Inter + Space Grotesk (Latin subset, OFL), declared in pubspec.yaml
```
