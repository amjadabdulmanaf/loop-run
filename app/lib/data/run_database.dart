import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:latlong2/latlong.dart';
import 'package:sqflite/sqflite.dart';

import '../features/route_planner/loop_models.dart';

/// Saved activity (one run / walk).
class ActivityRecord {
  ActivityRecord({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    required this.mode,
    required this.status,
    required this.distanceM,
    required this.movingS,
    required this.elapsedS,
    required this.targetM,
    required this.routeDistanceM,
    required this.progress,
    this.route = const [],
    this.sentToStravaAt,
  });

  final int id;
  final DateTime startedAt;
  final DateTime? endedAt;
  final String mode; // run | walk
  final String status; // active | done
  final double distanceM;
  final int movingS;
  final int elapsedS;
  final int? targetM;
  final double? routeDistanceM;
  final double progress;

  /// When the user marked this activity as uploaded to Strava (null = not yet).
  final DateTime? sentToStravaAt;

  bool get sentToStrava => sentToStravaAt != null;
  final List<List<double>> route; // planned loop [[lat, lon]]

  double? get avgPaceSPerKm =>
      distanceM >= 50 ? movingS / (distanceM / 1000) : null;
  bool get interrupted => status != 'done';

  factory ActivityRecord.fromRow(Map<String, Object?> r,
          {bool withRoute = false}) =>
      ActivityRecord(
        id: r['id'] as int,
        startedAt: DateTime.fromMillisecondsSinceEpoch(r['started_at'] as int),
        endedAt: r['ended_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(r['ended_at'] as int),
        mode: r['mode'] as String,
        status: r['status'] as String,
        distanceM: (r['distance_m'] as num).toDouble(),
        movingS: r['moving_s'] as int,
        elapsedS: r['elapsed_s'] as int,
        targetM: r['target_m'] as int?,
        routeDistanceM: (r['route_distance_m'] as num?)?.toDouble(),
        progress: (r['progress'] as num).toDouble(),
        sentToStravaAt: r['strava_sent_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(r['strava_sent_at'] as int),
        route: withRoute && r['route_json'] != null
            ? (jsonDecode(r['route_json'] as String) as List)
                .map((e) =>
                    (e as List).map((v) => (v as num).toDouble()).toList())
                .toList()
            : const [],
      );
}

/// A favourite loop the user can re-run later.
class SavedRoute {
  SavedRoute({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.mode,
    required this.start,
    required this.option,
    required this.key,
  });

  final int id;
  final String name;
  final DateTime createdAt;
  final TravelMode mode;
  final LatLng start;
  final LoopOption option;
  final String key;

  /// Identity of a loop: start point + seed + target length.
  static String keyFor(LatLng start, LoopOption o) =>
      '${start.latitude.toStringAsFixed(5)},${start.longitude.toStringAsFixed(5)}|${o.seed}|${o.targetM}';
}

class StoredPoint {
  const StoredPoint(this.time, this.lat, this.lon, this.altitude, this.segment);
  final DateTime time;
  final double lat;
  final double lon;
  final double? altitude;
  final int segment;
}

class StoredSplit {
  const StoredSplit(this.km, this.durationS);
  final int km;
  final int durationS;
}

class ActivityDetail {
  ActivityDetail(this.activity, this.points, this.splits);
  final ActivityRecord activity;
  final List<StoredPoint> points;
  final List<StoredSplit> splits;
}

/// On-device SQLite store. Points are written as they arrive so a crash or a
/// killed app never loses a run.
class RunDatabase {
  RunDatabase._();
  static final RunDatabase instance = RunDatabase._();

  Future<Database>? _db;

  /// Opened once; concurrent first calls share the same future.
  Future<Database> get _database => _db ??= _open();

  Future<Database> _open() async => openDatabase(
        p.join(await getDatabasesPath(), 'looprun.db'),
        version: 4,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onUpgrade: (db, oldVersion, _) async {
          if (oldVersion < 2) await _createSavedRoutes(db);
          if (oldVersion < 4) {
            await db.execute(
                'ALTER TABLE activities ADD COLUMN strava_sent_at INTEGER');
          }
        },
        onCreate: (db, _) async {
          await _createSavedRoutes(db);
          await db.execute('''
            CREATE TABLE activities(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              started_at INTEGER NOT NULL,
              ended_at INTEGER,
              mode TEXT NOT NULL,
              status TEXT NOT NULL,
              distance_m REAL NOT NULL DEFAULT 0,
              moving_s INTEGER NOT NULL DEFAULT 0,
              elapsed_s INTEGER NOT NULL DEFAULT 0,
              target_m INTEGER,
              route_distance_m REAL,
              progress REAL NOT NULL DEFAULT 0,
              route_json TEXT,
              strava_sent_at INTEGER
            )''');
          // acc/speed columns are legacy (no longer written); kept so old databases stay valid.
          await db.execute('''
            CREATE TABLE track_points(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              activity_id INTEGER NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
              t INTEGER NOT NULL,
              lat REAL NOT NULL,
              lon REAL NOT NULL,
              alt REAL,
              acc REAL,
              speed REAL,
              segment INTEGER NOT NULL
            )''');
          await db.execute(
              'CREATE INDEX idx_points_activity ON track_points(activity_id, t)');
          await db.execute('''
            CREATE TABLE splits(
              activity_id INTEGER NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
              km INTEGER NOT NULL,
              duration_s INTEGER NOT NULL,
              PRIMARY KEY(activity_id, km)
            )''');
        },
      );

  static Future<void> _createSavedRoutes(Database db) async {
    await db.execute('''
      CREATE TABLE saved_routes(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        route_key TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        mode TEXT NOT NULL,
        start_lat REAL NOT NULL,
        start_lon REAL NOT NULL,
        option_json TEXT NOT NULL
      )''');
  }

  Future<int> saveRoute(
      {required String name,
      required TravelMode mode,
      required LatLng start,
      required LoopOption option}) async {
    final db = await _database;
    return db.insert(
      'saved_routes',
      {
        'route_key': SavedRoute.keyFor(start, option),
        'name': name,
        'created_at': DateTime.now().millisecondsSinceEpoch,
        'mode': mode.name,
        'start_lat': start.latitude,
        'start_lon': start.longitude,
        'option_json': jsonEncode(option.toJson()),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<SavedRoute>> listSavedRoutes() async {
    final db = await _database;
    final rows = await db.query('saved_routes', orderBy: 'created_at DESC');
    return [
      for (final r in rows)
        SavedRoute(
          id: r['id'] as int,
          name: r['name'] as String,
          createdAt:
              DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
          mode: r['mode'] == 'walk' ? TravelMode.walk : TravelMode.run,
          start: LatLng((r['start_lat'] as num).toDouble(),
              (r['start_lon'] as num).toDouble()),
          option: LoopOption.fromJson(
              jsonDecode(r['option_json'] as String) as Map<String, dynamic>),
          key: r['route_key'] as String,
        )
    ];
  }

  Future<void> deleteSavedRoute(int id) async {
    final db = await _database;
    await db.delete('saved_routes', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> createActivity({
    required DateTime startedAt,
    required String mode,
    int? targetM,
    double? routeDistanceM,
    List<List<double>>? route,
  }) async {
    final db = await _database;
    return db.insert('activities', {
      'started_at': startedAt.millisecondsSinceEpoch,
      'mode': mode,
      'status': 'active',
      'target_m': targetM,
      'route_distance_m': routeDistanceM,
      'route_json': route == null ? null : jsonEncode(route),
    });
  }

  Future<void> insertPoint(int activityId,
      {required DateTime t,
      required double lat,
      required double lon,
      double? alt,
      required int segment}) async {
    final db = await _database;
    await db.insert('track_points', {
      'activity_id': activityId,
      't': t.millisecondsSinceEpoch,
      'lat': lat,
      'lon': lon,
      'alt': alt,
      'segment': segment,
    });
  }

  Future<void> insertSplit(int activityId, int km, int durationS) async {
    final db = await _database;
    await db.insert('splits',
        {'activity_id': activityId, 'km': km, 'duration_s': durationS},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Periodic checkpoint of totals (so an interrupted run still shows sensible numbers).
  Future<void> updateTotals(int id,
      {required double distanceM,
      required int movingS,
      required int elapsedS,
      required double progress,
      DateTime? endedAt,
      bool done = false}) async {
    final db = await _database;
    await db.update(
      'activities',
      {
        'distance_m': distanceM,
        'moving_s': movingS,
        'elapsed_s': elapsedS,
        'progress': progress,
        if (endedAt != null) 'ended_at': endedAt.millisecondsSinceEpoch,
        if (done) 'status': 'done',
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<ActivityRecord>> listActivities() async {
    final db = await _database;
    final rows = await db.query('activities',
        columns: [
          'id',
          'started_at',
          'ended_at',
          'mode',
          'status',
          'distance_m',
          'moving_s',
          'elapsed_s',
          'target_m',
          'route_distance_m',
          'progress',
          'strava_sent_at'
        ],
        orderBy: 'started_at DESC');
    return rows.map(ActivityRecord.fromRow).toList();
  }

  Future<ActivityDetail?> getActivity(int id) async {
    final db = await _database;
    final rows = await db.query('activities', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final pts = await db.query('track_points',
        columns: ['t', 'lat', 'lon', 'alt', 'segment'],
        where: 'activity_id = ?',
        whereArgs: [id],
        orderBy: 't');
    final splits = await db.query('splits',
        where: 'activity_id = ?', whereArgs: [id], orderBy: 'km');
    return ActivityDetail(
      ActivityRecord.fromRow(rows.first, withRoute: true),
      [
        for (final r in pts)
          StoredPoint(
            DateTime.fromMillisecondsSinceEpoch(r['t'] as int),
            (r['lat'] as num).toDouble(),
            (r['lon'] as num).toDouble(),
            (r['alt'] as num?)?.toDouble(),
            r['segment'] as int,
          )
      ],
      [
        for (final r in splits)
          StoredSplit(r['km'] as int, r['duration_s'] as int)
      ],
    );
  }

  Future<void> markSentToStrava(int id) async {
    final db = await _database;
    await db.update(
        'activities', {'strava_sent_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteActivity(int id) async {
    final db = await _database;
    await db.delete('activities', where: 'id = ?', whereArgs: [id]);
  }
}
