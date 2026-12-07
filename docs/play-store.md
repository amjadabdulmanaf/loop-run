# Publishing LoopRun on Google Play

Checklist for a **personal developer account created after 13 Nov 2023** (closed test with 12+ testers for 14 days before production).

App facts used below:
- Package name: `com.amjad.looprun` (permanent after the first upload)
- Version: `1.0.0+1` in `app/pubspec.yaml` (bump the `+N` build number for every upload)
- Target SDK 36 (required for new apps since 31 Aug 2026)
- Privacy policy: `https://looprun-api-8xj6.onrender.com/privacy` (served by the backend, linked in the app's Settings)
- Contact: amjadis@live.com

---

## 1. Deploy the backend change (privacy page)

1. Commit and push to `main`; Render redeploys automatically.
2. Open `https://looprun-api-8xj6.onrender.com/privacy` in a browser and check that it loads. This is the URL you paste into Play Console.

## 2. Build the release bundle (Windows build machine)

```powershell
cd C:\Code\loop-run\app
# app/.env must contain API_BASE_URL=https://looprun-api-8xj6.onrender.com and CARTO_KEY=...
# android/key.properties + upload-keystore.jks must exist (same as the APK builds)
flutter clean
flutter pub get
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols --dart-define-from-file=.env
```

Output: `app/build/app/outputs/bundle/release/app-release.aab`.
Keep `build/symbols` for each version (needed to read obfuscated crash stack traces).

> The package name changed from `com.amjad.looprun.looprun`, so the Play version installs as a new app next to the old sideloaded APK. Testers should uninstall the old one.

## 3. Create the app in Play Console

Play Console → **Create app**
- App name: `LoopRun` · Default language: English (United States)
- App or game: **App** · Free or paid: **Free** (cannot be changed to paid later)
- Accept the declarations → Create.

## 4. Play App Signing

Accept **Play App Signing** when you upload the first bundle. Google holds the app signing key; your `upload-keystore.jks` is only the *upload* key (it can be reset via support if lost). Still back it up.

## 5. Store listing (Grow users → Store presence → Main store listing)

**App name:** LoopRun

**Short description (≤80 chars):**
```
Generate circular running & walking loops near you and track them with GPS.
```

**Full description:**
```
LoopRun plans a circular route for you. Pick a distance – 2 km, 5 km, 10 km or anything in between – and LoopRun draws several loops that start and finish right where you are (or at any place you search for). Choose one, press start, and run or walk it with live GPS tracking.

PLAN
• Loops from your current location or any searched place
• Run or walk mode with estimated time and elevation
• Shuffle for fresh loop options
• Save favourite loops and import GPX routes
• Free run / free walk without a planned route

TRACK
• Live map that follows you along the route
• Distance, pace, time and km splits
• Off-route alerts and an optional voice coach
• Auto-pause at traffic lights and water breaks
• Keeps recording with the screen off

AFTER YOUR ACTIVITY
• Summary with your path, splits and stats
• Activity history stored privately on your phone
• Export GPX to share or upload to Strava yourself

No account, no ads, no tracking. Your activities never leave your phone unless you export them.

Maps © OpenStreetMap contributors, © CARTO. Routing by openrouteservice (HeiGIT).
```

**Graphics**
- App icon 512×512: `app/assets/branding/icon_512.png`
- Feature graphic 1024×500: `docs/store/feature_graphic.png`
- Phone screenshots: 2–8 (recommend 4–6), portrait 9:16, PNG/JPEG, each side 320–3840 px. Suggested shots: planner with loops, loop picker, live tracking, summary with splits, history.

**Store settings:** Category **Health & Fitness** · Contact email amjadis@live.com · Website optional.

## 6. App content (Policy → App content) – answers

| Section | Answer |
|---|---|
| Privacy policy | `https://looprun-api-8xj6.onrender.com/privacy` |
| App access | All functionality is available without special access (no login) |
| Ads | No, the app does not contain ads |
| Content rating | Run the IARC questionnaire: category *All other app types*; answer **No** to violence, sexuality, language, drugs, gambling, user-to-user interaction/communication and sharing location with other users. Expected result: Everyone / PEGI 3 |
| Target audience | 18 and over (simplest; avoids the Families policy requirements) |
| News app | No |
| Government app | No |
| Financial features | My app doesn't provide any financial features |
| Health apps | Select **Activity and fitness**; no Health Connect, not a medical device |
| Data safety | See below |
| Foreground service | See below |
| Location permissions | See below |

### Data safety

- Does your app collect or share any required user data types? **Yes**
- Is all data encrypted in transit? **Yes** (HTTPS only; cleartext is disabled in release builds)
- Account creation: **My app does not allow users to create an account**
- Way to request deletion: **No** (nothing is linked to a user; the server route cache expires within 24 h). Users delete activities in the app.

Data types:

| Data type | Collected | Shared | Ephemeral | Required? | Purpose |
|---|---|---|---|---|---|
| Location → **Precise location** | Yes | No* | No (24 h route cache) | Required | App functionality |
| App activity → **In-app search history** (place search text) | Yes | No* | No (24 h cache) | Optional (users can choose) | App functionality |

\*Sending data to service providers that process it for you (Render hosting, HeiGIT openrouteservice) is not "sharing" in Play's definition.
Not collected: health/fitness data, photos, files, contacts, personal info, device IDs. Activities are stored on the device only, and data that never leaves the device is not declared.

### Foreground service declaration

Required because the app targets Android 14+ and uses `FOREGROUND_SERVICE_LOCATION`.
- Type: **Location**
- Task/use case: **User-initiated location tracking / activity tracking** – records the user's run or walk route while the screen is off or the app is in the background.
- Description to paste:
  ```
  When the user taps Start on a run or walk, LoopRun starts a location foreground service with a persistent notification. It records GPS positions to measure distance, pace and the route while the phone is locked or another app is open. The service stops as soon as the user finishes or discards the activity.
  ```
- Video (required): record the screen on the phone (Quick Settings → Screen record), ~30–60 s: open app → generate a loop → Start → pull down the shade to show the tracking notification → lock/unlock or switch apps → return and show the distance kept updating → Finish. Upload to YouTube as **Unlisted** and paste the link.

### Precise location (ACCESS_FINE_LOCATION) declaration

- Use case: **Live tracking of the user's location for activity tracking** (tracking a runner's progress) and navigation along the planned loop.
- Why approximate isn't enough: distance, pace, splits and route drawing need metre-level GPS accuracy; coarse location (~1–3 km) would make loops start in the wrong place and distances meaningless.
- The app does **not** request background location (`ACCESS_BACKGROUND_LOCATION`); background recording uses the user-started foreground service.

## 7. Closed testing (mandatory for this account)

1. Test and release → Testing → **Closed testing** → Create track (or use "Alpha").
2. **Testers:** create an email list (or a Google Group) with **at least 12 – recommend 15–20** Google account emails, as a buffer in case someone opts out.
3. **Countries:** select the countries your testers live in.
4. Create release → upload `app-release.aab` → release name `1.0.0 (1)` → release notes → Review → **Start rollout to Closed testing**. The first closed release goes through review (often hours, sometimes a few days).
5. Share the **opt-in link** (Testers tab). Each tester: open the link with the same Google account → Become a tester → install from Play.
6. Keep at least 12 testers opted in **continuously for 14 days**. Ask them to open the app a few times; Google asks about engagement and feedback when you apply.
7. Ship at least one update during the test (bump to `1.0.0+2`) if you fix anything; it shows active development.

Optional first: **Internal testing** (up to 100 testers, available almost instantly) to verify the bundle installs before starting the closed test clock.

## 8. Apply for production

After 14 days: Dashboard → **Apply for production** → answer the questions (how you recruited testers, feedback received, what changed, readiness). Google's review of the application can take up to about a week. Once approved: Production → Create release → promote the tested bundle → choose countries → **Send for review**.

## 9. Before every future update

- Bump `version:` build number in `pubspec.yaml`
- Rebuild the AAB with the same keystore
- Keep the privacy policy current if data handling changes

## Notes

- OpenStreetMap's public tiles are only a fallback; CARTO (with key) is the primary map. Keep the CARTO key in `app/.env` for release builds.
- Free-tier limits (ORS 2,000 route requests/day) are fine for a small audience; watch them if the app grows.
