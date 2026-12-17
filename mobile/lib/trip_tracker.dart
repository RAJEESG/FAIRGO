import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// GPS trace collector for foreground-app use.
/// Not a substitute for a native Android foreground location service.
class FairGoTripTracker {
  final SupabaseClient db = Supabase.instance.client;
  StreamSubscription<Position>? _subscription;
  String? _tripId;
  Position? _lastAccepted;
  DateTime? _lastMovingAt;
  double _distanceKm = 0;
  double _waitingSeconds = 0;
  bool _running = false;

  bool get isRunning => _running;
  double get distanceKm => _distanceKm;
  double get waitingMinutes => _waitingSeconds / 60;

  Future<bool> _requestLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw Exception('Location services are disabled.');
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
      throw Exception('Location permission was not granted.');
    }
    return true;
  }

  Future<void> start({
    required String vehicleCategory,
    required String countryCode,
    String? stateCode,
    String? cityCode,
  }) async {
    if (_running) throw Exception('A journey is already active.');
    await _requestLocation();
    final first = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.bestForNavigation),
    );
    final user = db.auth.currentUser;
    if (user == null) throw Exception('Please sign in first.');

    final inserted = await db.from('trip_sessions').insert({
      'user_id': user.id,
      'vehicle_category': vehicleCategory,
      'country_code': countryCode,
      'state_code': stateCode,
      'city_code': cityCode,
      'start_lat': first.latitude,
      'start_lng': first.longitude,
      'started_at': first.timestamp.toUtc().toIso8601String(),
    }).select('id').single();

    _tripId = inserted['id'] as String;
    _distanceKm = 0;
    _waitingSeconds = 0;
    _lastAccepted = null;
    _lastMovingAt = first.timestamp;
    _running = true;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('fairgo_active_trip_id', _tripId!);
    await prefs.setString('fairgo_active_trip_started_at', first.timestamp.toIso8601String());

    await _accept(first);
    _subscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 5,
      ),
    ).listen(_accept, onError: (e) {
      debugPrint('FAIRGO GPS stream error: $e');
    });
  }

  Future<void> _accept(Position p) async {
    if (!_running || _tripId == null) return;
    final at = p.timestamp;
    String? rejection;
    if (p.accuracy > 50) rejection = 'poor_accuracy';
    if (_lastAccepted != null) {
      final previous = _lastAccepted!;
      final seconds = at.difference(previous.timestamp).inMilliseconds / 1000.0;
      if (seconds <= 0) rejection = 'non_increasing_timestamp';
      final metres = Geolocator.distanceBetween(
        previous.latitude, previous.longitude, p.latitude, p.longitude,
      );
      final impliedSpeed = seconds > 0 ? metres / seconds : double.infinity;
      // Reject implausible jumps; threshold is a data-quality guard, not a legal speed limit.
      if (impliedSpeed > 70) rejection = 'implausible_gps_jump';
      if (metres < 8 && seconds > 0 && seconds <= 120) {
        _waitingSeconds += seconds;
      }
      if (metres >= 8) _lastMovingAt = at;
      if (rejection == null && metres >= 3) _distanceKm += metres / 1000;
    }

    final user = db.auth.currentUser;
    if (user == null) return;
    try {
      await db.from('trip_gps_points').upsert({
        'trip_id': _tripId,
        'user_id': user.id,
        'recorded_at': at.toUtc().toIso8601String(),
        'latitude': p.latitude,
        'longitude': p.longitude,
        'accuracy_m': p.accuracy,
        'speed_mps': p.speed,
        'accepted': rejection == null,
        'rejection_reason': rejection,
      }, onConflict: 'trip_id,recorded_at,latitude,longitude');
    } catch (e) {
      // Production version must queue locally and retry idempotently when offline.
      debugPrint('FAIRGO point sync failed: $e');
    }

    if (rejection == null) _lastAccepted = p;
  }

  Future<Map<String, dynamic>> stopAndCalculate() async {
    if (!_running || _tripId == null) throw Exception('No active journey.');
    await _subscription?.cancel();
    _subscription = null;
    final end = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.bestForNavigation),
    );
    await _accept(end);
    _running = false;

    final user = db.auth.currentUser;
    if (user == null) throw Exception('Please sign in again.');
    await db.from('trip_sessions').update({
      'status': 'completed',
      'ended_at': DateTime.now().toUtc().toIso8601String(),
      'end_lat': end.latitude,
      'end_lng': end.longitude,
      'gps_distance_km': _distanceKm,
      'waiting_minutes': waitingMinutes,
    }).eq('id', _tripId!).eq('user_id', user.id);

    final result = await db.functions.invoke('calculate-trip', body: {'trip_id': _tripId});
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('fairgo_active_trip_id');
    await prefs.remove('fairgo_active_trip_started_at');
    _tripId = null;
    _lastAccepted = null;
    return Map<String, dynamic>.from(result.data as Map);
  }

  /// Finds a locally remembered active session after the Flutter app is reopened.
  /// It does not restore a killed GPS stream; it only exposes the trip ID for recovery UI.
  Future<String?> recoverSavedTripId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('fairgo_active_trip_id');
  }

  Future<void> cancel() async {
    await _subscription?.cancel();
    _subscription = null;
    _running = false;
    if (_tripId != null) {
      await db.from('trip_sessions').update({
        'status': 'cancelled',
        'ended_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', _tripId!);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('fairgo_active_trip_id');
    await prefs.remove('fairgo_active_trip_started_at');
    _tripId = null;
  }
}
