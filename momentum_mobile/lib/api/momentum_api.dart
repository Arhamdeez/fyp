import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../config.dart';

/// Fail fast when the API host is unreachable so screens are not stuck on a spinner.
const Duration _kHttpTimeout = Duration(seconds: 4);

/// Writes like add-vehicle. Still short — a dead host must not freeze the garage.
const Duration _kHttpWriteTimeout = Duration(seconds: 6);

/// After one connection failure, later calls skip the wait until this elapses.
const Duration _kDownCooldown = Duration(seconds: 12);

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

class MomentumApi {
  MomentumApi({String? baseUrl}) : baseUrl = normalizeApiBaseUrl(baseUrl ?? momentumApiBaseUrl());

  String baseUrl;
  String? bearerToken;

  void setBaseUrl(String value) {
    baseUrl = normalizeApiBaseUrl(value);
    _downUntil = null;
  }

  DateTime? _downUntil;
  Future<List<dynamic>>? _vehiclesInFlight;

  /// Legacy fixed id (still treated as demo via [isOfflineDemoVehicleId]).
  static const String demoVehicleId = 'local-demo-vehicle';

  static final Random _demoRnd = Random();

  /// True for synthetic garage rows (random offline demo or the legacy fixed id).
  static bool isOfflineDemoVehicleId(String id) =>
      id == demoVehicleId || id.startsWith('local-demo-');

  /// Random placeholder when the API has no vehicles or is unreachable.
  static List<dynamic> dummyVehicles() {
    final r = _demoRnd;
    const models = [
      'Civic', 'Corolla', 'Camry', 'Accord', 'Model 3', 'Leaf', 'F-150', 'RAV4',
      'CX-5', 'Outback', 'Elantra', 'Sentra', 'Altima', 'Wrangler', 'Bronco',
    ];
    const types = ['Sedan', 'SUV', 'Truck', 'Hatchback', 'EV', 'Crossover'];
    final model = models[r.nextInt(models.length)];
    final type = types[r.nextInt(types.length)];
    final year = 2015 + r.nextInt(12);
    final id = 'local-demo-${DateTime.now().microsecondsSinceEpoch}-${r.nextInt(1 << 20)}';
    final vin = 'DEMO${List.generate(11, (_) => r.nextInt(10)).join()}';
    return [
      <String, dynamic>{
        '_id': id,
        'vehicle_model': '$model (demo)',
        'vehicle_type': type,
        'year': year,
        'vin': vin,
      },
    ];
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (bearerToken != null) 'Authorization': 'Bearer $bearerToken',
      };

  Map<String, dynamic> _asJsonMap(Object? raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    throw ApiException('Unexpected response from server.', statusCode: null);
  }

  Future<Map<String, dynamic>> _jsonOrThrow(http.Response r) async {
    Object? decoded;
    if (r.body.isNotEmpty) {
      try {
        decoded = jsonDecode(r.body);
      } catch (_) {
        decoded = null;
      }
    }
    if (r.statusCode >= 200 && r.statusCode < 300) {
      if (decoded == null) return {};
      if (decoded is Map) {
        final m = _asJsonMap(decoded);
        final inner = m['vehicle'] ?? m['data'];
        if (inner is Map) return _asJsonMap(inner);
        return m;
      }
      throw ApiException('Unexpected response from server.', statusCode: r.statusCode);
    }
    String msg = r.body;
    if (decoded is Map) {
      final m = _asJsonMap(decoded);
      final detail = m['detail'] ?? m['message'];
      if (detail is List && detail.isNotEmpty) {
        msg = detail.first.toString();
      } else if (detail != null) {
        msg = detail.toString();
      }
    } else if (r.body.isEmpty) {
      msg = 'Server returned HTTP ${r.statusCode}';
    }
    throw ApiException(msg, statusCode: r.statusCode);
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final r = await _post(
      '/auth/register',
      body: {'name': name, 'email': email, 'password': password},
    );
    await _jsonOrThrow(r);
  }

  Future<String> login({required String email, required String password}) async {
    final r = await _post('/auth/login', body: {'email': email, 'password': password});
    final m = await _jsonOrThrow(r);
    return (m['token'] ?? m['access_token']) as String;
  }

  Future<http.Response> _request(
    Future<http.Response> Function() send, {
    Duration? timeout,
  }) async {
    final down = _downUntil;
    if (down != null && DateTime.now().isBefore(down)) {
      throw ApiException('Could not reach server', statusCode: null);
    }
    try {
      final response = await send().timeout(timeout ?? _kHttpTimeout);
      _downUntil = null;
      return response;
    } on TimeoutException {
      _downUntil = DateTime.now().add(_kDownCooldown);
      throw ApiException('Request timed out — check network and API URL.', statusCode: null);
    } on SocketException catch (e) {
      _downUntil = DateTime.now().add(_kDownCooldown);
      throw ApiException('Could not reach server — ${e.message}', statusCode: null);
    } on http.ClientException catch (e) {
      _downUntil = DateTime.now().add(_kDownCooldown);
      throw ApiException('Could not reach server — ${e.message}', statusCode: null);
    }
  }

  Future<http.Response> _get(String path, {Duration? timeout}) => _request(
        () => http.get(Uri.parse('$baseUrl$path'), headers: _headers),
        timeout: timeout,
      );

  Future<http.Response> _post(String path, {Object? body, Duration? timeout}) => _request(
        () => http.post(
          Uri.parse('$baseUrl$path'),
          headers: _headers,
          body: body is String ? body : (body != null ? jsonEncode(body) : null),
        ),
        timeout: timeout,
      );

  Future<http.Response> _delete(String path) => _request(
        () => http.delete(Uri.parse('$baseUrl$path'), headers: _headers),
        timeout: _kHttpWriteTimeout,
      );

  static List<dynamic> _decodeVehicleList(Object? raw) {
    if (raw is List<dynamic>) return raw;
    if (raw is List) return raw;
    return const [];
  }

  Future<List<dynamic>> vehicles() {
    final current = _vehiclesInFlight;
    if (current != null) return current;
    final flight = _fetchVehicles();
    _vehiclesInFlight = flight;
    return flight.whenComplete(() {
      if (identical(_vehiclesInFlight, flight)) _vehiclesInFlight = null;
    });
  }

  Future<List<dynamic>> _fetchVehicles() async {
    final r = await _get('/vehicles');
    Object? raw;
    try {
      raw = r.body.isEmpty ? const <dynamic>[] : jsonDecode(r.body);
    } catch (_) {
      raw = const <dynamic>[];
    }
    if (r.statusCode >= 200 && r.statusCode < 300) {
      return _decodeVehicleList(raw);
    }
    throw ApiException(raw.toString(), statusCode: r.statusCode);
  }

  Future<Map<String, dynamic>> createVehicle({
    required String model,
    required String type,
    int? year,
    String? vin,
  }) async {
    final y = year ?? DateTime.now().year;
    final v = vin ?? 'DEMO${DateTime.now().millisecondsSinceEpoch}';
    late final http.Response r;
    try {
      r = await _post(
        '/vehicles',
        body: {
          'vehicle_model': model,
          'vehicle_type': type,
          'year': y,
          'vin': v,
        },
        timeout: _kHttpWriteTimeout,
      );
    } on TimeoutException {
      throw ApiException('Request timed out — check network and API URL.', statusCode: null);
    } on SocketException catch (e) {
      throw ApiException('Could not reach server — ${e.message}', statusCode: null);
    } on http.ClientException catch (e) {
      throw ApiException('Could not reach server — ${e.message}', statusCode: null);
    }
    return _jsonOrThrow(r);
  }

  Future<void> deleteVehicle(String vehicleId) async {
    final r = await _delete('/vehicles/$vehicleId');
    if (r.statusCode >= 200 && r.statusCode < 300) return;
    throw ApiException('Failed to delete vehicle: ${r.body}', statusCode: r.statusCode);
  }

  Future<void> postVehicleData({
    required String vehicleId,
    required double speed,
    required double rpm,
    double? fuelConsumption,
  }) async {
    final r = await _post(
      '/vehicle-data',
      body: {
        'vehicle_id': vehicleId,
        'speed': speed,
        'rpm': rpm.round(),
        'fuel_consumption': fuelConsumption ?? 0,
        'fuel_level': 50,
        'engine_temp': 90,
        'engine_load': 20,
        'throttle_position': 15,
        'error_codes': <String>[],
      },
    );
    await _jsonOrThrow(r);
  }

  Future<List<dynamic>> vehicleData(String vehicleId, {int limit = 100}) async {
    late final http.Response r;
    try {
      r = await _get('/vehicle-data/$vehicleId?limit=$limit');
    } on TimeoutException {
      throw ApiException('Request timed out — check network and API URL.', statusCode: null);
    }
    Object? raw;
    try {
      raw = r.body.isEmpty ? const <dynamic>[] : jsonDecode(r.body);
    } catch (_) {
      raw = const <dynamic>[];
    }
    if (r.statusCode >= 200 && r.statusCode < 300) {
      if (raw is Map<String, dynamic> && raw['data'] != null) {
        final d = raw['data'];
        if (d is List<dynamic>) return d;
        if (d is List) return d;
        return const [];
      }
      return _decodeVehicleList(raw);
    }
    throw ApiException(raw.toString(), statusCode: r.statusCode);
  }

  Future<Map<String, dynamic>> analyze(String vehicleId) async {
    final r = await _post('/analysis/generate/$vehicleId');
    return _jsonOrThrow(r);
  }

  Future<List<dynamic>> analysisHistory(String vehicleId) async {
    late final http.Response r;
    try {
      r = await _get('/analysis/vehicle/$vehicleId');
    } on TimeoutException {
      throw ApiException('Request timed out — check network and API URL.', statusCode: null);
    }
    Object? raw;
    try {
      raw = r.body.isEmpty ? const <dynamic>[] : jsonDecode(r.body);
    } catch (_) {
      raw = const <dynamic>[];
    }
    if (r.statusCode >= 200 && r.statusCode < 300) {
      return _decodeVehicleList(raw);
    }
    throw ApiException(raw.toString(), statusCode: r.statusCode);
  }

  Future<Map<String, dynamic>> routeInsights({
    required double destLat,
    required double destLng,
    double? originLat,
    double? originLng,
  }) async {
    final r = await _post(
      '/route/insights',
      body: {
        'dest_lat': destLat,
        'dest_lng': destLng,
        'origin_lat': ?originLat,
        'origin_lng': ?originLng,
      },
    );
    return _jsonOrThrow(r);
  }

  Future<void> shareRoute({
    required double oLat,
    required double oLng,
    required double dLat,
    required double dLng,
    String? label,
    String? departWindow,
  }) async {
    final r = await _post(
      '/routes/share',
      body: {
        'origin_lat': oLat,
        'origin_lng': oLng,
        'dest_lat': dLat,
        'dest_lng': dLng,
        'label': ?label,
        'depart_window': ?departWindow,
      },
    );
    await _jsonOrThrow(r);
  }

  Future<List<dynamic>> routeMatches({
    required double oLat,
    required double oLng,
    required double dLat,
    required double dLng,
  }) async {
    final q =
        'origin_lat=$oLat&origin_lng=$oLng&dest_lat=$dLat&dest_lng=$dLng&threshold_km=5';
    final r = await _get('/routes/matches?$q');
    final raw = jsonDecode(r.body);
    if (r.statusCode >= 200 && r.statusCode < 300) {
      return raw as List<dynamic>;
    }
    throw ApiException(raw.toString(), statusCode: r.statusCode);
  }

  Future<List<dynamic>> generateRecommendations(String vehicleId, {double? commuteKm}) async {
    var path = '/recommendations/generate?vehicle_id=$vehicleId';
    if (commuteKm != null) path += '&commute_km_estimate=$commuteKm';
    final r = await _post(path);
    final raw = jsonDecode(r.body);
    if (r.statusCode >= 200 && r.statusCode < 300) {
      return raw as List<dynamic>;
    }
    throw ApiException(raw.toString(), statusCode: r.statusCode);
  }

  Future<List<dynamic>> listRecommendations() async {
    final r = await _get('/recommendations/vehicle');
    final raw = jsonDecode(r.body);
    if (r.statusCode >= 200 && r.statusCode < 300) {
      return raw as List<dynamic>;
    }
    throw ApiException(raw.toString(), statusCode: r.statusCode);
  }

  /// Server: `GET /recommendations/maintenance/:vehicleId`
  Future<List<dynamic>> maintenanceRecommendations(String vehicleId) async {
    final id = Uri.encodeComponent(vehicleId);
    late final http.Response r;
    try {
      r = await _get('/recommendations/maintenance/$id');
    } catch (_) {
      return const [];
    }
    Object? raw;
    try {
      raw = r.body.isEmpty ? const <dynamic>[] : jsonDecode(r.body);
    } catch (_) {
      return const [];
    }
    if (r.statusCode >= 200 && r.statusCode < 300) {
      if (raw is List<dynamic>) return raw;
      if (raw is List) return raw;
      return const [];
    }
    return const [];
  }
}
