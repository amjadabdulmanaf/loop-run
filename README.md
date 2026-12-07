# LoopRun

Generate circular running / walking routes of roughly the distance you want,
starting from your location (or any place), then run them with GPS tracking.

```
loop-run/
├── docker-compose.yml     backend stack (runs in WSL)
├── .env.example           copy to .env, add your ORS key
├── backend/               FastAPI "route-api" (loop builder)
├── app/                   Flutter mobile app
└── docs/                  setup notes (networking WSL <-> phone)
```

## 1. Backend (Docker Compose in WSL)

1. Get a free OpenRouteService key: https://account.heigit.org (the API now lives at `api.heigit.org`)
2. In your WSL shell:

```bash
cd /mnt/d/Code/AI/loop-run
cp .env.example .env        # then edit .env and paste ORS_API_KEY
docker compose up -d --build
curl http://localhost:8080/health
```

3. Try a 2 km loop (replace lat/lon with somewhere near you):

```bash
curl -s -X POST http://localhost:8080/routes/loop \
  -H 'Content-Type: application/json' \
  -d '{"lat":12.9716,"lon":77.5946,"distance_m":2000,"mode":"run"}' | head -c 600
```

Interactive API docs: http://localhost:8080/docs

### API

| Method | Path | Body / query | Returns |
|---|---|---|---|
| GET | `/health` | | status, cache, ORS config |
| POST | `/routes/loop` | `lat, lon, distance_m, mode (run/walk), count=3, variant=0` | loop options: distance, ascent, est. time, overlap, `points [[lat,lon]]` |
| GET | `/geocode` | `q`, optional `lat`,`lon` to bias results | `[{label, lat, lon}]` |

`variant` = "shuffle". The same variant returns the same loops (cached in Redis for 24h);
increment it to get new loops.

### How loops are built
For each of a few random seeds the API asks ORS for a `round_trip` of the target length,
rescales and retries if the result is more than ±10% off, then scores candidates
(length error + penalty for streets run twice) and returns the best 3.

### Running tests

```bash
cd backend
python3 -m venv .venv && . .venv/bin/activate
pip install -r requirements-dev.txt
pytest -q
```

### Optional: self-hosted ORS (no daily limits)
See the `ors` service in `docker-compose.yml` (`docker compose --profile selfhost up -d`).
Needs a region `.osm.pbf` extract and ~3 GB RAM. Geocoding is not included when self-hosting.

## 2. Deploy to Render (free)

1. Push this folder to a GitHub repo (`.env` is git-ignored, your key stays local).
2. On https://dashboard.render.com choose **New > Blueprint**, pick the repo.
   Render reads `render.yaml` and creates the `looprun-api` web service (Docker, free plan).
3. When asked, paste your `ORS_API_KEY`.
4. After the build, open `https://<your-service>.onrender.com/health`.
5. Put that URL in `app/.env` as `API_BASE_URL` and run the app with
   `flutter run --dart-define-from-file=.env` (see app/README.md).

Notes: the free instance sleeps after 15 min idle and takes up to ~1 min to wake. The app
pings `/health` on launch so it's usually awake by the time you tap Find my loops. No Redis on
Render (the API runs fine without a cache). Every push to `main` redeploys automatically.

## 3. Mobile app (Flutter)

See [app/README.md](app/README.md).

## 4. Local development networking

With the Render deployment your phone just uses the HTTPS URL. For testing against the
local Docker backend see [docs/networking.md](docs/networking.md) (emulator works out of the
box via `10.0.2.2`).

## Strava upload

Free and manual: **Upload to Strava** on an activity summary saves the run as
`Download/LoopRun/LoopRun_<date>.gpx` and opens Strava's upload page (strava.com/upload/select)
with a short guide; pick the file there. "I've uploaded it" marks the activity (STRAVA ✓ in History).
No Strava API app or subscription is needed.

## Status
- [x] Backend: loop builder, geocoding, cache, tests, Render blueprint, gzip + geometry simplification
- [x] App: route planner (location, search, distance, 3 loop options, shuffle, server wake-up)
- [x] App: dark neon redesign with animations (splash, route reveal, carousel, countdown)
- [x] App: live run tracking (foreground service, GPS filtering, auto-pause, pace, splits, off-route)
- [x] App: activity summary + history (on-device SQLite)
- [x] GPX export / share
- [x] Voice coach, saved (favourite) loops, free run without a planned loop, settings
- [x] Offline map tiles (flutter_map disk cache + pre-download around the loop), GPX route import
- [x] Strava upload (free manual flow: save GPX + Strava upload page)

## Publishing

Google Play submission checklist, store text and declaration answers: [docs/play-store.md](docs/play-store.md). The privacy policy is served by the backend at `/privacy`.
