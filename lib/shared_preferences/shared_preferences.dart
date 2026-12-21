import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../local_db/database_helper.dart';

class UserSession {
  static const String _isLoggedInKey = "isLoggedIn";
  static const String _userDataKey = "userData";
  static const String _attendanceDataKey = "attendanceData";
  static const String _attendanceModeKey = "attendanceMode";
  static const String _tourDataKey = "tourData";
  // In shared_preferences.dart — add these if not already present
  static Future<String?> getString(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }

  static Future<void> setString(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }

  static Future<void> remove(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  static Future<void> setAttendanceMode(bool isTour) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_attendanceModeKey, isTour);
  }

  static Future<bool> getAttendanceMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_attendanceModeKey) ?? false; // default = Office
  }

  static Future<void> saveTourData(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tourDataKey, jsonEncode(data));
  }

  /// Load the persisted tour session. Returns null if nothing is saved.
  static Future<Map<String, dynamic>?> getTourData() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_tourDataKey);
    if (jsonString == null) return null;
    try {
      return jsonDecode(jsonString) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Clear tour data — call on explicit tour reset, tour complete, or logout.
  static Future<void> clearTourData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tourDataKey);
  }

  /// Save login state
  static Future<void> setUserLoggedIn(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_isLoggedInKey, value);
  }

  /// Save full user data as JSON string
  static Future<void> setUserData(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    String jsonString = jsonEncode(data);
    print(jsonString);
    await prefs.setString(_userDataKey, jsonString);
  }

  /// Get user data
  static Future<Map<String, dynamic>?> getUserData() async {
    final prefs = await SharedPreferences.getInstance();
    String? jsonString = prefs.getString(_userDataKey);
    if (jsonString == null) return null;
    return jsonDecode(jsonString);
  }

  /// Get login state
  static Future<bool> isUserLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_isLoggedInKey) ?? false;
  }

  static Future<void> saveTourSchoolData(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('tour_school_data', jsonEncode(data));
  }

  static Future<Map<String, dynamic>?> getTourSchoolData() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('tour_school_data');
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearTourSchoolData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('tour_school_data'); // use whatever key saveTourSchoolData uses
  }

  /// Logout user — clears everything including attendance
  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool(_isLoggedInKey, false);
    await prefs.remove(_userDataKey);
    await prefs.remove(_attendanceDataKey);
    await prefs.remove(_tourDataKey);

    await prefs.remove(_attendanceModeKey);

    await LocalDB.instance.clearTourTable();

    print("🧹 Logout: Tour data cleared, attendance & mode reset");
  }

  // ── Attendance persistence ───────────────────────────────────────────────

  /// Save attendance session data
  static Future<void> saveAttendanceData(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_attendanceDataKey, jsonEncode(data));
  }

  /// Load attendance session data
  static Future<Map<String, dynamic>?> getAttendanceData() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString(_attendanceDataKey);
    if (jsonString == null) return null;
    return jsonDecode(jsonString);
  }

  /// Clear attendance data (called on checkout/day complete or logout)
  static Future<void> clearAttendanceData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_attendanceDataKey);
  }

  static Future<Map<String, dynamic>?> getStaleAttendanceIfAny({
    required int officeInHour,
    required int officeInMin,
  }) async {
    final data = await getAttendanceData();
    if (data == null) return null;

    final storedDate = data['sessionDate'];
    final todayStr = _todayString();

    // ✅ Same day → no reset
    if (storedDate == null || storedDate == todayStr) return null;

    final workState = data['workState'] ?? 'notStarted';

    // ✅ Already checked out → no action
    if (workState == 'checkedOut') return null;

    // 🔥 NEW LOGIC (END OF DAY RESET)
    // If date changed → it means midnight has passed
    print("🌙 Midnight passed → stale detected");

    return data;
  }

  static String _todayString() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }
}
