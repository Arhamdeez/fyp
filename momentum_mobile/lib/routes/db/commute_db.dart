import 'package:geolocator/geolocator.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/detected_route.dart';

class CommuteDb {
  CommuteDb._();
  static final CommuteDb instance = CommuteDb._();

  Database? _db;

  Future<Database> get _database async {
    if (_db != null) return _db!;
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, 'commute_legs.db'),
      version: 1,
      onCreate: (db, _) => db.execute('''
        CREATE TABLE trip_legs (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          started_at_ms INTEGER NOT NULL,
          ended_at_ms INTEGER NOT NULL,
          origin_lat REAL NOT NULL,
          origin_lng REAL NOT NULL,
          origin_name TEXT NOT NULL,
          dest_lat REAL NOT NULL,
          dest_lng REAL NOT NULL,
          dest_name TEXT NOT NULL,
          source TEXT NOT NULL
        )
      '''),
    );
    return _db!;
  }

  Future<void> insertLeg({
    required DateTime startedAt,
    required DateTime endedAt,
    required double originLat,
    required double originLng,
    required String originName,
    required double destLat,
    required double destLng,
    required String destName,
    required String source,
  }) async {
    final db = await _database;
    await db.insert('trip_legs', {
      'started_at_ms': startedAt.millisecondsSinceEpoch,
      'ended_at_ms': endedAt.millisecondsSinceEpoch,
      'origin_lat': originLat,
      'origin_lng': originLng,
      'origin_name': originName,
      'dest_lat': destLat,
      'dest_lng': destLng,
      'dest_name': destName,
      'source': source,
    });
  }

  Future<List<DetectedRoute>> detectRoutes({
    Duration lookback = const Duration(days: 21),
  }) async {
    final db = await _database;
    final since = DateTime.now().subtract(lookback).millisecondsSinceEpoch;
    final rows = await db.query(
      'trip_legs',
      where: 'ended_at_ms >= ?',
      whereArgs: [since],
      orderBy: 'ended_at_ms DESC',
    );
    if (rows.isEmpty) return const [];

    final buckets = <String, _Bucket>{};
    for (final row in rows) {
      final oLat = (row['origin_lat'] as num).toDouble();
      final oLng = (row['origin_lng'] as num).toDouble();
      final dLat = (row['dest_lat'] as num).toDouble();
      final dLng = (row['dest_lng'] as num).toDouble();
      final key = _clusterKey(oLat, oLng, dLat, dLng);
      final bucket = buckets.putIfAbsent(key, _Bucket.new);
      bucket.add(row);
    }

    final out = buckets.entries
        .map((e) => e.value.toRoute(e.key))
        .where((r) => r.distanceKm >= 0.7)
        .toList()
      ..sort((a, b) {
        if (a.daysSeen != b.daysSeen) return b.daysSeen.compareTo(a.daysSeen);
        return b.lastSeen.compareTo(a.lastSeen);
      });
    return out;
  }
}

class _Bucket {
  final namesA = <String, int>{};
  final namesB = <String, int>{};
  final days = <String>{};
  final latsA = <double>[];
  final lngsA = <double>[];
  final latsB = <double>[];
  final lngsB = <double>[];
  DateTime last = DateTime.fromMillisecondsSinceEpoch(0);
  int count = 0;

  void add(Map<String, Object?> row) {
    count++;
    final oLat = (row['origin_lat'] as num).toDouble();
    final oLng = (row['origin_lng'] as num).toDouble();
    final dLat = (row['dest_lat'] as num).toDouble();
    final dLng = (row['dest_lng'] as num).toDouble();
    final flip = _shouldFlip(oLat, oLng, dLat, dLng);
    final aLat = flip ? dLat : oLat;
    final aLng = flip ? dLng : oLng;
    final bLat = flip ? oLat : dLat;
    final bLng = flip ? oLng : dLng;
    final aName = flip ? (row['dest_name'] as String) : (row['origin_name'] as String);
    final bName = flip ? (row['origin_name'] as String) : (row['dest_name'] as String);
    latsA.add(aLat);
    lngsA.add(aLng);
    latsB.add(bLat);
    lngsB.add(bLng);
    namesA[aName] = (namesA[aName] ?? 0) + 1;
    namesB[bName] = (namesB[bName] ?? 0) + 1;
    final ended = DateTime.fromMillisecondsSinceEpoch(row['ended_at_ms'] as int);
    days.add('${ended.year}-${ended.month}-${ended.day}');
    if (ended.isAfter(last)) last = ended;
  }

  DetectedRoute toRoute(String id) {
    final oLat = _avg(latsA);
    final oLng = _avg(lngsA);
    final dLat = _avg(latsB);
    final dLng = _avg(lngsB);
    final km = Geolocator.distanceBetween(oLat, oLng, dLat, dLng) / 1000;
    return DetectedRoute(
      clusterId: id,
      originName: _top(namesA),
      destName: _top(namesB),
      originLat: oLat,
      originLng: oLng,
      destLat: dLat,
      destLng: dLng,
      tripCount: count,
      daysSeen: days.length,
      lastSeen: last,
      distanceKm: km,
    );
  }
}

bool _shouldFlip(double oLat, double oLng, double dLat, double dLng) {
  if (oLat != dLat) return oLat > dLat;
  return oLng > dLng;
}

String _clusterKey(double oLat, double oLng, double dLat, double dLng) {
  // ~1.4 km cells; reverse legs share a key.
  final a = _cell(oLat, oLng);
  final b = _cell(dLat, dLng);
  final first = a.compareTo(b) <= 0 ? a : b;
  final second = a.compareTo(b) <= 0 ? b : a;
  return '$first|$second';
}

String _cell(double lat, double lng) =>
    '${(lat * 80).round()}_${(lng * 80).round()}';

double _avg(List<double> xs) =>
    xs.isEmpty ? 0 : xs.reduce((a, b) => a + b) / xs.length;

String _top(Map<String, int> counts) {
  if (counts.isEmpty) return 'Unknown';
  return counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
}
