import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'ride_record.dart';

/// Local **SQLite** store for completed rides (see `rides` table).
class RideDb {
  RideDb._();
  static final RideDb instance = RideDb._();

  Database? _db;
  final List<void Function()> _savedListeners = [];

  void addSavedListener(void Function() listener) {
    _savedListeners.add(listener);
  }

  void removeSavedListener(void Function() listener) {
    _savedListeners.remove(listener);
  }

  void _notifySaved() {
    for (final listener in List<void Function()>.of(_savedListeners)) {
      listener();
    }
  }

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    final path = p.join(dir, 'momentum_rides.db');
    return openDatabase(
      path,
      version: 3,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onUpgrade: (db, oldVersion, _) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE rides ADD COLUMN readings_json TEXT');
        }
        if (oldVersion < 3) {
          await db.execute('ALTER TABLE rides ADD COLUMN vehicle_id TEXT');
          await db.execute('ALTER TABLE rides ADD COLUMN vehicle_name TEXT');
        }
      },
      onCreate: (db, _) async {
        await db.execute('''
CREATE TABLE rides (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  started_at_ms INTEGER NOT NULL,
  ended_at_ms INTEGER NOT NULL,
  adapter_label TEXT,
  sample_count INTEGER NOT NULL,
  max_speed_kph INTEGER NOT NULL,
  max_rpm REAL NOT NULL,
  harsh_braking_count INTEGER NOT NULL,
  harsh_accel_count INTEGER NOT NULL,
  high_rpm_samples INTEGER NOT NULL,
  avg_engine_load_pct REAL,
  verdict TEXT NOT NULL,
  readings_json TEXT,
  vehicle_id TEXT,
  vehicle_name TEXT
);
''');
        await db.execute('''
CREATE TABLE ride_summary_lines (
  ride_id INTEGER NOT NULL,
  line_index INTEGER NOT NULL,
  body TEXT NOT NULL,
  FOREIGN KEY (ride_id) REFERENCES rides (id) ON DELETE CASCADE,
  UNIQUE (ride_id, line_index)
);
''');
      },
    );
  }

  Future<int> insertRide(RideRecord record) async {
    final db = await database;
    final id = await db.transaction<int>((txn) async {
      final rideId = await txn.insert('rides', record.toRowWithoutId());
      final lines = record.summaryLines;
      for (var i = 0; i < lines.length; i++) {
        await txn.insert('ride_summary_lines', {
          'ride_id': rideId,
          'line_index': i,
          'body': lines[i],
        });
      }
      return rideId;
    });
    _notifySaved();
    return id;
  }

  Future<void> deleteRide(int id) async {
    final db = await database;
    await db.delete('rides', where: 'id = ?', whereArgs: [id]);
    _notifySaved();
  }

  Future<List<RideRecord>> listRecent({int limit = 12}) async {
    final db = await database;
    final rows = await db.query(
      'rides',
      orderBy: 'ended_at_ms DESC',
      limit: limit,
    );
    final out = <RideRecord>[];
    for (final row in rows) {
      final id = row['id'] as int;
      final lines = await _linesForRide(db, id);
      out.add(RideRecord.fromRow(row, lines));
    }
    return out;
  }

  Future<RideRecord?> latestRide() async {
    final db = await database;
    final rows = await db.query(
      'rides',
      orderBy: 'ended_at_ms DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final id = rows.first['id'] as int;
    final lines = await _linesForRide(db, id);
    return RideRecord.fromRow(rows.first, lines);
  }

  Future<List<String>> _linesForRide(Database db, int rideId) async {
    final rows = await db.query(
      'ride_summary_lines',
      where: 'ride_id = ?',
      whereArgs: [rideId],
      orderBy: 'line_index ASC',
    );
    return rows.map((r) => r['body']! as String).toList(growable: false);
  }
}
