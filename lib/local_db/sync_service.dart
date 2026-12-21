import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:geocoding/geocoding.dart';

import '../api_helper/api.dart';
import 'database_helper.dart';

class SyncService {
  static bool _isSyncing = false;

  // ─────────────────────────────────────────────────────────────────────────
  // REVERSE GEOCODING HELPER
  // ─────────────────────────────────────────────────────────────────────────

  /// Returns a human-readable address for [lat]/[lng].
  /// Falls back to "lat,lng" string if geocoding fails or coords are null.
  static Future<String> _resolveLocation(
      double? lat,
      double? lng,
      ) async {
    if (lat == null || lng == null) return '';
    try {
      final placemarks = await placemarkFromCoordinates(lat, lng);
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        final parts = [
          p.street,
          p.subLocality,
          p.locality,
          p.administrativeArea,
        ].where((s) => s != null && s.isNotEmpty).toList();
        if (parts.isNotEmpty) return parts.join(', ');
      }
    } catch (_) {}
    return '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}';
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ATTENDANCE PAYLOAD ENRICHMENT
  // ─────────────────────────────────────────────────────────────────────────

  /// Decodes every JSON-encoded field in a regular attendance payload,
  /// fills in any empty location-name strings via reverse geocoding,
  /// then re-encodes them.
  static Future<Map<String, dynamic>> _enrichAttendancePayload(
      Map<String, dynamic> payload,
      ) async {
    final enriched = Map<String, dynamic>.from(payload);

    // ── check_in ────────────────────────────────────────────────────────
    if (enriched['check_in'] != null) {
      final ci = Map<String, dynamic>.from(
        jsonDecode(enriched['check_in'] as String),
      );
      if ((ci['login_lat_lng_location_name'] as String? ?? '').isEmpty) {
        final lat = _parseDouble(ci['lat']);
        final lng = _parseDouble(ci['lng']);
        ci['login_lat_lng_location_name'] = await _resolveLocation(lat, lng);
      }
      enriched['check_in'] = jsonEncode(ci);
    }

    // ── check_out ───────────────────────────────────────────────────────
    if (enriched['check_out'] != null) {
      final co = Map<String, dynamic>.from(
        jsonDecode(enriched['check_out'] as String),
      );
      if ((co['logout_lat_lng_location_name'] as String? ?? '').isEmpty) {
        final lat = _parseDouble(co['lat']);
        final lng = _parseDouble(co['lng']);
        co['logout_lat_lng_location_name'] = await _resolveLocation(lat, lng);
      }
      enriched['check_out'] = jsonEncode(co);
    }

    // ── lunch ────────────────────────────────────────────────────────────
    if (enriched['lunch'] != null) {
      final lunchList = List<Map<String, dynamic>>.from(
        (jsonDecode(enriched['lunch'] as String) as List).map(
              (e) => Map<String, dynamic>.from(e as Map),
        ),
      );
      for (final entry in lunchList) {
        if ((entry['lunch_in_lat_lng_location_name'] as String? ?? '').isEmpty) {
          final lat = _parseDouble(entry['in_lat']);
          final lng = _parseDouble(entry['in_lng']);
          entry['lunch_in_lat_lng_location_name'] =
          await _resolveLocation(lat, lng);
        }
        if ((entry['lunch_out_lat_lng_location_name'] as String? ?? '').isEmpty) {
          final lat = _parseDouble(entry['out_lat']);
          final lng = _parseDouble(entry['out_lng']);
          entry['lunch_out_lat_lng_location_name'] =
          await _resolveLocation(lat, lng);
        }
      }
      enriched['lunch'] = jsonEncode(lunchList);
    }

    // ── breaks ───────────────────────────────────────────────────────────
    if (enriched['breaks'] != null) {
      final breakList = List<Map<String, dynamic>>.from(
        (jsonDecode(enriched['breaks'] as String) as List).map(
              (e) => Map<String, dynamic>.from(e as Map),
        ),
      );
      for (final entry in breakList) {
        if ((entry['break_in_lat_lng_location_name'] as String? ?? '').isEmpty) {
          final lat = _parseDouble(entry['in_lat']);
          final lng = _parseDouble(entry['in_lng']);
          entry['break_in_lat_lng_location_name'] =
          await _resolveLocation(lat, lng);
        }
        if ((entry['break_out_lat_lng_location_name'] as String? ?? '').isEmpty) {
          final lat = _parseDouble(entry['out_lat']);
          final lng = _parseDouble(entry['out_lng']);
          entry['break_out_lat_lng_location_name'] =
          await _resolveLocation(lat, lng);
        }
      }
      enriched['breaks'] = jsonEncode(breakList);
    }

    // ── field_office_visit ───────────────────────────────────────────────
    if (enriched['field_office_visit'] != null) {
      final fieldList = List<Map<String, dynamic>>.from(
        (jsonDecode(enriched['field_office_visit'] as String) as List).map(
              (e) => Map<String, dynamic>.from(e as Map),
        ),
      );
      for (final entry in fieldList) {
        if ((entry['office_in_lat_lng_location_name'] as String? ?? '').isEmpty) {
          final lat = _parseDouble(entry['office_in_lat']);
          final lng = _parseDouble(entry['office_in_lng']);
          entry['office_in_lat_lng_location_name'] =
          await _resolveLocation(lat, lng);
        }
        if ((entry['office_out_lat_lng_location_name'] as String? ?? '').isEmpty) {
          final lat = _parseDouble(entry['office_out_lat']);
          final lng = _parseDouble(entry['office_out_lng']);
          entry['office_out_lat_lng_location_name'] =
          await _resolveLocation(lat, lng);
        }
      }
      enriched['field_office_visit'] = jsonEncode(fieldList);
    }

    return enriched;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TOUR PAYLOAD ENRICHMENT
  // ─────────────────────────────────────────────────────────────────────────

  /// Decodes every JSON-encoded field in a tour attendance payload,
  /// fills in any empty location-name strings via reverse geocoding,
  /// then re-encodes them.
  static Future<Map<String, dynamic>> _enrichTourPayload(
      Map<String, dynamic> payload,
      ) async {
    final enriched = Map<String, dynamic>.from(payload);

    // ── check_in (tour start) ────────────────────────────────────────────
    if (enriched['check_in'] != null) {
      final ci = Map<String, dynamic>.from(
        jsonDecode(enriched['check_in'] as String),
      );
      if ((ci['login_lat_lng_location_name'] as String? ?? '').isEmpty) {
        final lat = _parseDouble(ci['lat']);
        final lng = _parseDouble(ci['lng']);
        ci['login_lat_lng_location_name'] = await _resolveLocation(lat, lng);
      }
      enriched['check_in'] = jsonEncode(ci);
    }

    // ── check_out (tour end) ─────────────────────────────────────────────
    if (enriched['check_out'] != null) {
      final co = Map<String, dynamic>.from(
        jsonDecode(enriched['check_out'] as String),
      );
      if ((co['logout_lat_lng_location_name'] as String? ?? '').isEmpty) {
        final lat = _parseDouble(co['lat']);
        final lng = _parseDouble(co['lng']);
        co['logout_lat_lng_location_name'] = await _resolveLocation(lat, lng);
      }
      enriched['check_out'] = jsonEncode(co);
    }

    // ── field_tour_visit (per-school sessions) ───────────────────────────
    if (enriched['field_tour_visit'] != null) {
      final visits = List<Map<String, dynamic>>.from(
        (jsonDecode(enriched['field_tour_visit'] as String) as List).map(
              (e) => Map<String, dynamic>.from(e as Map),
        ),
      );
      for (final visit in visits) {
        // School arrival location
        if ((visit['field_in_lat_lng_location_name'] as String? ?? '').isEmpty) {
          final lat = _parseDouble(visit['school_in_lat']);
          final lng = _parseDouble(visit['school_in_lng']);
          visit['field_in_lat_lng_location_name'] =
          await _resolveLocation(lat, lng);
        }
        // School departure location
        if ((visit['field_out_lat_lng_location_name'] as String? ?? '').isEmpty) {
          final lat = _parseDouble(visit['school_out_lat']);
          final lng = _parseDouble(visit['school_out_lng']);
          visit['field_out_lat_lng_location_name'] =
          await _resolveLocation(lat, lng);
        }
      }
      enriched['field_tour_visit'] = jsonEncode(visits);
    }

    return enriched;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // UTILITY
  // ─────────────────────────────────────────────────────────────────────────

  static double? _parseDouble(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    final s = v.toString().trim();
    if (s.isEmpty || s == 'null') return null;
    return double.tryParse(s);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // MAIN SYNC
  // ─────────────────────────────────────────────────────────────────────────

  static Future<void> syncOfflineData() async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      final connectivity = await Connectivity().checkConnectivity();
      if (connectivity == ConnectivityResult.none) {
        print('❌ No internet → skipping sync');
        return;
      }

      // ── 1. SYNC REGULAR ATTENDANCE ───────────────────────────────────
      final attendancePending = await LocalDB.instance.getPending();

      for (final item in attendancePending) {
        try {
          // Strip DB-only columns
          final raw =
          Map<String, dynamic>.from(item)
            ..remove('id')
            ..remove('is_synced')
            ..remove('created_at');

          // Fill missing location names before sending
          final payload = await _enrichAttendancePayload(raw);

          final res = await ApiHelper.saveAttendance(payload);
          if (res['status'] == 1) {
            await LocalDB.instance.delete(item['id']);
            print('✅ Attendance synced: ${item["unique_id"]}');
          }
        } catch (e) {
          print('❌ Attendance sync failed: ${item["unique_id"]} → $e');
        }
      }

      // ── 2. SYNC TOUR ATTENDANCE ──────────────────────────────────────
      final tourPending = await LocalDB.instance.getPendingTour();

      for (final item in tourPending) {
        try {
          final raw =
          Map<String, dynamic>.from(item)
            ..remove('id')
            ..remove('is_synced')
            ..remove('created_at');

          // Fill missing location names before sending
          final payload = await _enrichTourPayload(raw);

          final res = await ApiHelper.saveAttendance(payload); // same endpoint
          if (res['status'] == 1) {
            await LocalDB.instance.deleteTour(item['id']);
            print('✅ Tour synced: ${item["unique_id"]}');
          }
        } catch (e) {
          print('❌ Tour sync failed: ${item["unique_id"]} → $e');
        }
      }

      print('🎉 Sync completed');
    } finally {
      _isSyncing = false;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // CONNECTIVITY LISTENER
  // ─────────────────────────────────────────────────────────────────────────

  static void startListening() {
    Connectivity().onConnectivityChanged.listen((result) {
      if (result != ConnectivityResult.none) {
        print('🌐 Internet detected → syncing...');
        syncOfflineData();
      }
    });
  }
}