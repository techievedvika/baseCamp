// ===============================
// user_data_controller.dart
// ===============================
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';
import '../shared_preferences/shared_preferences.dart';

class UserDataController extends GetxController {
  // ── Basic identity ───────────────────────────────────────────────────────
  RxDouble officeLat = 0.0.obs;
  RxDouble officeLng = 0.0.obs;
  RxString userName = ''.obs;
  RxString designation = ''.obs;
  RxString initials = ''.obs;
  RxBool isTourLoaded = false.obs;

  // ── Extra profile fields ─────────────────────────────────────────────────
  RxString firstName = ''.obs;
  RxString middleName = ''.obs;
  RxString lastName = ''.obs;
  RxString emailId = ''.obs;
  RxString mobileNo = ''.obs;
  RxString dateOfBirth = ''.obs;
  RxString username = ''.obs;
  RxString location = ''.obs;
  RxString empId = ''.obs;
  RxString officeId = ''.obs;

  // ── Photo ────────────────────────────────────────────────────────────────
  RxString photoUrl = ''.obs;
  RxString localPhotoPath = ''.obs;
  RxBool isPhotoLoading = false.obs;

  // ── Office timings (NO DEFAULT VALUES) ───────────────────────────────────
  RxString officeInTime = ''.obs;
  RxString officeOutTime = ''.obs;
  RxString officeInGraceTime = ''.obs;
  RxString officeOutGraceTime = ''.obs;

  RxInt expectedInHour = 0.obs;
  RxInt expectedInMin = 0.obs;
  RxInt expectedOutHour = 0.obs;
  RxInt expectedOutMin = 0.obs;

  RxInt graceInHour = 0.obs;
  RxInt graceInMin = 0.obs;
  RxInt graceOutHour = 0.obs;
  RxInt graceOutMin = 0.obs;

  // ── State ────────────────────────────────────────────────────────────────
  RxBool isLoading = true.obs;

  // ── Internal: cached photo URL key (stored in prefs) ────────────────────
  static const _cachedPhotoUrlKey = 'cached_photo_url';

  // ─────────────────────────────────────────────────────────────────────────

  @override
  void onInit() {
    super.onInit();
    loadUserData();
  }

  Future<void> loadUserData() async {
    isLoading.value = true;
    isTourLoaded.value = false;

    // ✅ FIX 1: Load user data — single await, fast local read
    final data = await UserSession.getUserData();

    if (data == null) {
      isLoading.value = false;
      return;
    }

    // ── Name parts ──────────────────────────────────────────────────────
    final first = (data['first_name'] ?? '').toString().trim();
    final middle = (data['middle_name'] ?? '').toString().trim();
    final last = (data['last_name'] ?? '').toString().trim();

    firstName.value = first;
    middleName.value = middle;
    lastName.value = last;

    final fullName = [first, middle, last].where((e) => e.isNotEmpty).join(' ');

    userName.value = fullName;
    initials.value = buildInitials(fullName);
    designation.value = (data['role_name'] ?? '').toString().trim();

    // ── Extra fields ────────────────────────────────────────────────────
    emailId.value = (data['email_id'] ?? '').toString().trim();
    mobileNo.value = (data['mobile_no'] ?? '').toString().trim();
    dateOfBirth.value = (data['date_of_birth'] ?? '').toString().trim();
    username.value = (data['username'] ?? '').toString().trim();
    location.value = (data['office_name'] ?? '').toString().trim();
    empId.value = (data['emp_id'] ?? '').toString().trim();
    officeId.value = (data['office_id'] ?? '').toString().trim();

    // ── Office timings (NO STATIC FALLBACK) ─────────────────────────────
    officeInTime.value = (data['in_timing'] ?? '').toString();
    officeOutTime.value = (data['out_timing'] ?? '').toString();
    officeInGraceTime.value = (data['in_grace_timing'] ?? '').toString();
    officeOutGraceTime.value = (data['out_grace_timing'] ?? '').toString();

    // ✅ Parse lat_lng JSON
    final latLngRaw = data['lat_lng'];
    if (latLngRaw != null && latLngRaw.toString().isNotEmpty) {
      try {
        final decoded = jsonDecode(latLngRaw);
        final office = decoded['office'];
        if (office != null && office.toString().contains(',')) {
          final parts = office.split(',');
          officeLat.value = double.tryParse(parts[0].trim()) ?? 0.0;
          officeLng.value = double.tryParse(parts[1].trim()) ?? 0.0;
        }
      } catch (e) {
        debugPrint("LatLng parse error: $e");
      }
    }

    // ── Parse time values ───────────────────────────────────────────────
    final inTime = parseTime(officeInTime.value);
    final outTime = parseTime(officeOutTime.value);
    final inGraceTime = parseTime(officeInGraceTime.value);
    final outGraceTime = parseTime(officeOutGraceTime.value);

    if (inTime != null) {
      expectedInHour.value = inTime.hour;
      expectedInMin.value = inTime.minute;
    }
    if (outTime != null) {
      expectedOutHour.value = outTime.hour;
      expectedOutMin.value = outTime.minute;
    }
    if (inGraceTime != null) {
      graceInHour.value = inGraceTime.hour;
      graceInMin.value = inGraceTime.minute;
    }
    if (outGraceTime != null) {
      graceOutHour.value = outGraceTime.hour;
      graceOutMin.value = outGraceTime.minute;
    }

    // ── Photo ────────────────────────────────────────────────────────────
    photoUrl.value = (data['photograph'] ?? '').toString().trim();

    isLoading.value = false;


  }




  // ── Computed grace durations (in minutes) ─────────────────────────────────
  int get lateGraceMinutes {
    final officeMins = expectedInHour.value * 60 + expectedInMin.value;
    final graceMins = graceInHour.value * 60 + graceInMin.value;
    final diff = graceMins - officeMins;
    return diff > 0 ? diff : 0;
  }

  int get overtimeGraceMinutes {
    final officeMins = expectedOutHour.value * 60 + expectedOutMin.value;
    final graceMins = graceOutHour.value * 60 + graceOutMin.value;
    final diff = graceMins - officeMins;
    return diff > 0 ? diff : 0;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // LEGACY HELPERS (kept for backward compat — prefer _refreshPhotoInBackground)
  // ─────────────────────────────────────────────────────────────────────────

  /// Clears the cached photo from disk and resets the UI binding.
  /// Only call this explicitly when you need a hard reset (e.g. logout).
  Future<void> clearOldPhoto() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/profile_photo.jpg');
      if (await file.exists()) {
        await file.delete();
        localPhotoPath.value = '';
      }
      await UserSession.remove(_cachedPhotoUrlKey);
    } catch (e) {
      debugPrint("Error deleting old photo: $e");
    }
  }

  /// Force-downloads and saves a photo, ignoring the URL cache.
  /// Prefer [_refreshPhotoInBackground] for normal use.
  Future<void> downloadAndSavePhoto(String url) async {
    if (url.isEmpty) return;
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/profile_photo.jpg';
    try {
      await Dio().download(
        url,
        path,
        options: Options(
          headers: {'Cache-Control': 'no-cache'},
          receiveTimeout: const Duration(seconds: 15),
        ),
      );
      localPhotoPath.value = path;
      await UserSession.setString(_cachedPhotoUrlKey, url);
    } catch (e) {
      debugPrint("Photo download failed: $e");
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TIME / STRING HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  /// Returns null on any parse failure — NO default fallback.
  TimeOfDay? parseTime(String time) {
    try {
      if (time.isEmpty) return null;
      final parts = time.trim().split(' ');
      final hm = parts[0].split(':');
      int hour = int.parse(hm[0]);
      int min = int.parse(hm[1]);
      final ampm = parts[1].toUpperCase();
      if (ampm == 'PM' && hour != 12) hour += 12;
      if (ampm == 'AM' && hour == 12) hour = 0;
      return TimeOfDay(hour: hour, minute: min);
    } catch (_) {
      return null;
    }
  }

  String buildInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts[0].isEmpty) return '?';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  void setTourLoaded(bool value) {
    isTourLoaded.value = value;
  }
}