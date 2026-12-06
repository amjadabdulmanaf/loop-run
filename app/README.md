# LoopRun – Flutter app (Android)

Dark "night run" design: neon lime on near-black, Space Grotesk numerals, motion everywhere.

## First-time setup

Only `lib/`, `tool/` and `pubspec.yaml` are in the repo. Generate the Android project once:

```bash
cd app
flutter create --project-name looprun --org com.looprun --platforms android .
dart run tool/setup_android.dart      # permissions, label, dark launch screen
flutter pub get
```

`flutter create` keeps the existing `lib/` and `pubspec.yaml`. Requires Flutter 3.27+.
If `pub get` reports version conflicts: `flutter pub upgrade --major-versions`.

## Configuration (`app/.env`, not committed)

```bash
cp .env.example .env      # then edit .env
```

| Key | What |
|---|---|
| `API_BASE_URL` | Backend URL (your Render URL, or `http://10.0.2.2:8080` for local Docker on the emulator) |
| `CARTO_KEY` | Free CARTO basemap key (https://carto.com/basemaps/apikey). Empty = OpenStreetMap tiles, darkened on-device, no offline pre-download |

Pass it to every run/build with `--dart-define-from-file=.env` (already set in `.vscode/launch.json`).
The values are compiled into the APK, so treat them as "not in git", not as truly secret.

## Run

```bash
# Android emulator against local Docker backend
flutter run

# Phone against Render
flutter run --dart-define-from-file=.env

# Release APK (smaller, smoother animations than debug)
flutter build apk --release --split-per-abi --dart-define-from-file=.env
```

### Tests

```bash
flutter test        # tracking engine, GPX export/import, tile maths, voice phrases, formatters
```

Animations look janky in **debug** mode; judge smoothness with `flutter run --profile` or a release build.

## Structure

```
lib/
  main.dart                   edge-to-edge, portrait, theme
  core/
    theme.dart                colours, typography, slider theme
    map_animator.dart         eased camera moves
    api_client.dart, config.dart, format.dart
    widgets/                  animated loop logo, glass buttons, gradient button, pulsing marker
  features/
    splash/                   self-drawing logo intro
    route_planner/            planner screen + widgets
      widgets/                mode toggle, distance picker, route carousel, countdown, search sheet
    run_tracker/
      engine/                 pure-Dart tracking engine + route matcher (unit-tested)
      run_session.dart        GPS foreground service -> engine -> SQLite, haptics
      run_tracker_screen.dart live run UI
      run_summary_screen.dart post-run summary (map replay, stats, splits)
    history/                  list of saved activities
  data/run_database.dart      on-device SQLite (activities, track points, splits)
tool/setup_android.dart       one-off Android manifest patcher
```

## Live tracking (how it works)
- GPS runs as an Android **foreground service** (ongoing notification), so tracking continues
  with the screen off. Only "while using the app" location permission is needed.
  On Android 13+ allow notifications for LoopRun to see the tracking notification.
- Each fix goes through the engine: drop >25 m accuracy, drop impossible jumps (>12 m/s,
  6 m/s when walking), ignore jitter under 3 m, auto-pause after 10 s stopped.
- Every accepted point is written to SQLite immediately; totals are checkpointed every 15 s.
  A killed app leaves an "interrupted" activity in history with everything up to that point.
- Off-route: more than 40 m from the loop for 8 s → double vibration + banner;
  back under 25 m clears it. Loop progress only moves forward along the route.
- Splits every km with a vibration and a pop-up.
- Finish = pause, then hold the finish button (prevents accidental stops).

## More features
- **Voice coach** (text-to-speech): start, every km split + average pace, halfway,
  loop complete, off-route / back on route, pause / resume, finish summary.
  Mute from the run screen; default in Settings (History → tune icon).
- **Saved loops**: heart a loop in the picker; reopen from "Saved loops" under the
  Find button. Saved loops survive across sessions (SQLite `saved_routes`).
- **Free run / walk**: record without a planned loop.
- **GPX export**: share icon on any activity summary → Strava, Garmin, Komoot, Drive…
- **Settings**: voice coach and auto-pause defaults (stored with shared_preferences).
- **Offline maps**: every tile you see is cached on the phone (up to ~250 MB, oldest pruned).
  Tapping Start pre-downloads the area around the loop (zoom 13–17, usually under 100 tiles);
  a free run pre-downloads ~1.5 km around you. No signal mid-run → the map still shows.
  Our own cache (`core/tile_cache.dart`), no GPL dependency.
- **GPX import**: "GPX" under the Find button loads a .gpx (Strava/Garmin/Komoot route or a past
  activity) as the route to follow, with off-route alerts and progress like a generated loop.

## Motion inventory
- Splash: logo track draws itself, wordmark slides up, zoom-fade into the map
- Header slides down, bottom panel slides up on open; panel blurs the map behind it
- Start point: pulsing radar rings
- Run/Walk: sliding neon pill with springy overshoot
- Distance: number counts to the new value, estimated time flips, haptic tick per 0.5 km
- Find loops: shimmering button with a comet-loop loader
- Loops draw themselves onto the map, camera glides to fit, a runner dot laps the selected loop
- Cards stagger in, scale and glow when selected; swiping cards switches the route
- Start: 3 · 2 · 1 · GO countdown with haptics
- Run screen: live distance counts up, blinking REC dot, GPS bars, loop progress bar fills,
  completed part of the loop lights up, white GPS trail, off-route banner slides in,
  km split pop-ups, pause/resume controls morph, hold-to-finish ring
- Summary: recorded track replays onto the map, stat tiles count up, split bars grow
- History: weekly total counts up, cards stagger in, swipe left to delete

Map: CARTO dark basemap (OpenStreetMap data), attribution shown in the panel.
