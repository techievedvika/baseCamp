import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:get/get.dart';
import 'package:geolocator/geolocator.dart';

import '../../api_helper/api.dart';
import '../../components/color_const.dart';
import '../../components/custom_appbar.dart';
import '../../components/device_service.dart';
import '../../components/drawer.dart' show AppDrawer;
import '../../components/location_helper.dart';
import '../../components/notification.dart';
import '../../components/snackbar.dart';
import '../../controller/user_data_controller.dart';
import '../../local_db/database_helper.dart';
import '../../shared_preferences/shared_preferences.dart';
import '../attendance_widgets.dart';
import '../location_match.dart';

// ─────────────────────────────────────────────────────────────────────────────
// STATE ENUM
// ─────────────────────────────────────────────────────────────────────────────

enum TourState {
  notStarted,
  tourSelected,
  tourActive,
  schoolSelected,
  tourComplete,
}

// ─────────────────────────────────────────────────────────────────────────────
// SCHOOL SESSION MODEL
// ─────────────────────────────────────────────────────────────────────────────

class SchoolSession {
  final String schoolName;

  String? tourId;

  DateTime? inTime;
  DateTime? outTime;
  double? inLat, inLng;
  double? outLat, outLng;
  double? schoolLat, schoolLng;

  SchoolSession({
    required this.schoolName,
    this.schoolLat,
    this.schoolLng,
    this.tourId,
  });

  bool get isActive => inTime != null && outTime == null;
  bool get isComplete => inTime != null && outTime != null;

  Duration? get duration =>
      (inTime != null && outTime != null) ? outTime!.difference(inTime!) : null;

  Map<String, dynamic> toJson() => {
    'schoolName': schoolName,
    'tourId': tourId,
    'schoolLat': schoolLat,
    'schoolLng': schoolLng,
    'inTime': inTime?.toIso8601String(),
    'outTime': outTime?.toIso8601String(),
    'inLat': inLat,
    'inLng': inLng,
    'outLat': outLat,
    'outLng': outLng,
  };
}

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class TourAttendanceScreen extends StatefulWidget {
  const TourAttendanceScreen({super.key});
  @override
  State<TourAttendanceScreen> createState() => _TourAttendanceScreenState();
}

class _TourAttendanceScreenState extends State<TourAttendanceScreen>
    with TickerProviderStateMixin {
  late final UserDataController _userCtrl;
  bool _isLoadingTourData = false;
  DateTime _now = DateTime.now();
  late Timer _clockTimer;
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;

  TourState _tourState = TourState.notStarted;

  bool _isNATour = false;
  String _naReason = '';
  final TextEditingController _naReasonController = TextEditingController();
  bool _naReasonSubmitted = false;

  final List<String> _selectedTourIds = [];
  final List<String> _selectedSchools = [];
  final List<SchoolSession> _schoolSessions = [];
  final Map<String, bool> _schoolInLoading = {};
  final Map<String, bool> _schoolOutLoading = {};
// Custom locations added via "Add Location" button
  final List<Map<String, dynamic>> _customLocations = [];
// {name: String, reason: String}
  final Map<String, bool> _customLocationInLoading = {};
  final Map<String, bool> _customLocationOutLoading = {};
  // ── NEW: loader flags for start / end tour ──────────────────────────────
  bool _startTourLoading = false;
  bool _endTourLoading = false;

  DateTime? _tourStartDateTime;
  DateTime? _tourEndDateTime;

  Map<String, List<Map<String, dynamic>>> _tourSchoolData = {};

  // ─────────────────────────────────────────────────────────────────────────
  // COMPUTED
  // ─────────────────────────────────────────────────────────────────────────

  bool get _shouldShowSchoolSection {
    if (_isNATour) return false;
    return _selectedTourIds.isNotEmpty;
  }

  List<Map<String, dynamic>> get _availableSchoolMaps {
    final List<Map<String, dynamic>> schools = [];
    for (final tourId in _selectedTourIds) {
      for (final s in _tourSchoolData[tourId] ?? []) {
        schools.add({
          "name": s['name'],
          "lat": s['lat'],
          "lng": s['lng'],
          "tour_id": tourId,
        });
      }
    }
    return schools;
  }

  List<String> get _availableSchools =>
      _availableSchoolMaps.map((s) => s['name'] as String).toList();

  bool get _isTourIdStepComplete {
    if (_isNATour) return _naReasonSubmitted && _naReason.trim().isNotEmpty;
    return _selectedTourIds.isNotEmpty;
  }

  bool get _shouldShowNAReasonSessionCard {
    if (!_isNATour) return false;
    if (_tourStartDateTime == null) return false;
    if (_tourState == TourState.tourComplete) return false;
    if (!_naReasonSubmitted) return false;
    return true;
  }

  bool get _shouldShowNACustomLocationSection {
    if (!_isNATour) return false;
    if (_tourStartDateTime == null) return false;
    if (!_naReasonSubmitted) return false;
    return true;
  }

  String _todayStr() {
    final n = _tourStartDateTime ?? DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }



  void _persistTourState() {
    const naKey = '__NA_REASON__';

    final List<Map<String, dynamic>> schoolsPayload;

    final customPayload = _customLocations.map((cl) {
      final session = _getSessionFor('__CUSTOM__${cl['name']}');
      return {
        'name': cl['name'],
        'reason': cl['reason'],
        'isCustom': true,
        'inTime': session?.inTime?.toIso8601String(),
        'outTime': session?.outTime?.toIso8601String(),
        'inLat': session?.inLat,
        'inLng': session?.inLng,
        'outLat': session?.outLat,
        'outLng': session?.outLng,
      };
    }).toList();

    if (_isNATour) {
      final naSession =
          _schoolSessions.where((s) => s.schoolName == naKey).firstOrNull;
      schoolsPayload = [
        {
          'name': 'N/A',
          'naReason': _naReason,
          'naReasonSubmitted': _naReasonSubmitted,
          'inTime': naSession?.inTime?.toIso8601String(),
          'outTime': naSession?.outTime?.toIso8601String(),
          'inLat': naSession?.inLat,
          'inLng': naSession?.inLng,
          'outLat': naSession?.outLat,
          'outLng': naSession?.outLng,
        },
      ];
    } else {
      schoolsPayload = _selectedSchools.map((schoolName) {
        final session = _getSessionFor(schoolName);
        final meta = _getSchoolMeta(schoolName);
        return {
          'name': schoolName,
          'schoolLat': meta?['lat'],
          'schoolLng': meta?['lng'],
          'tourId': session?.tourId ??
              _availableSchoolMaps
                  .where((m) => m['name'] == schoolName)
                  .firstOrNull?['tour_id'] as String?,
          'inTime': session?.inTime?.toIso8601String(),
          'outTime': session?.outTime?.toIso8601String(),
          'inLat': session?.inLat,
          'inLng': session?.inLng,
          'outLat': session?.outLat,
          'outLng': session?.outLng,
        };
      }).toList();
    }

    UserSession.saveTourData({
      'sessionDate': _todayStr(),
      'selectedTourIds': _isNATour ? ['N/A'] : List<String>.from(_selectedTourIds),
      'selectedSchools': schoolsPayload,
      'customLocations': customPayload,          // ← persisted separately
      'tourStartDateTime': _tourStartDateTime?.toIso8601String(),
      'tourEndDateTime': _tourEndDateTime?.toIso8601String(),
      'tourStartLat': _tourStartLat,
      'tourStartLng': _tourStartLng,
      'tourEndLat': _tourEndLat,
      'tourEndLng': _tourEndLng,
      'tourSchoolData': _tourSchoolData.map((k, v) => MapEntry(k, v)),
      'tourStartDates': Map<String, String>.from(_tourStartDates),
    });
  }

  Future<void> _restoreTourState() async {
    final data = await UserSession.getTourData();
    if (data == null) return;

    setState(() {
      final storedTourIds = List<String>.from(data['selectedTourIds'] ?? []);
      final rawSchools = data['selectedSchools'] as List? ?? [];
      final storedSchools =
      rawSchools.map((e) => Map<String, dynamic>.from(e as Map)).toList();

      _isNATour = storedTourIds.length == 1 && storedTourIds.first == 'N/A';

      if (_isNATour) {
        _selectedTourIds.clear();

        if (storedSchools.isNotEmpty) {
          final naEntry = storedSchools.first;
          _naReason = naEntry['naReason'] as String? ?? '';
          _naReasonSubmitted = naEntry['naReasonSubmitted'] as bool? ?? false;
          _naReasonController.text = _naReason;

          _schoolSessions.clear();
          const naKey = '__NA_REASON__';
          final s = SchoolSession(schoolName: naKey);
          s.inTime = naEntry['inTime'] != null
              ? DateTime.parse(naEntry['inTime'] as String)
              : null;
          s.outTime = naEntry['outTime'] != null
              ? DateTime.parse(naEntry['outTime'] as String)
              : null;
          s.inLat = (naEntry['inLat'] as num?)?.toDouble();
          s.inLng = (naEntry['inLng'] as num?)?.toDouble();
          s.outLat = (naEntry['outLat'] as num?)?.toDouble();
          s.outLng = (naEntry['outLng'] as num?)?.toDouble();
          _schoolSessions.add(s);
        }
      } else {
        _naReason = '';
        _naReasonSubmitted = false;
        _naReasonController.clear();

        _selectedTourIds
          ..clear()
          ..addAll(storedTourIds);

        _selectedSchools
          ..clear()
          ..addAll(storedSchools.map((e) => e['name'] as String));

        _schoolSessions.clear();
        for (final entry in storedSchools) {
          final session = SchoolSession(
            schoolName: entry['name'] as String,
            schoolLat: (entry['schoolLat'] as num?)?.toDouble(),
            schoolLng: (entry['schoolLng'] as num?)?.toDouble(),
            tourId: entry['tourId'] as String?,
          );
          session.inTime = entry['inTime'] != null
              ? DateTime.parse(entry['inTime'] as String)
              : null;
          session.outTime = entry['outTime'] != null
              ? DateTime.parse(entry['outTime'] as String)
              : null;
          session.inLat = (entry['inLat'] as num?)?.toDouble();
          session.inLng = (entry['inLng'] as num?)?.toDouble();
          session.outLat = (entry['outLat'] as num?)?.toDouble();
          session.outLng = (entry['outLng'] as num?)?.toDouble();
          _schoolSessions.add(session);
        }
      }

      // ── Restore custom locations ─────────────────────────────────────────
      final rawCustom = data['customLocations'] as List? ?? [];
      _customLocations.clear();
      for (final raw in rawCustom) {
        final entry = Map<String, dynamic>.from(raw as Map);
        final clName = entry['name'] as String;
        final clReason = entry['reason'] as String? ?? clName;

        _customLocations.add({'name': clName, 'reason': clReason});

        final key = '__CUSTOM__$clName';
        final s = SchoolSession(schoolName: key);
        s.inTime = entry['inTime'] != null
            ? DateTime.parse(entry['inTime'] as String)
            : null;
        s.outTime = entry['outTime'] != null
            ? DateTime.parse(entry['outTime'] as String)
            : null;
        s.inLat = (entry['inLat'] as num?)?.toDouble();
        s.inLng = (entry['inLng'] as num?)?.toDouble();
        s.outLat = (entry['outLat'] as num?)?.toDouble();
        s.outLng = (entry['outLng'] as num?)?.toDouble();
        _schoolSessions.add(s);
      }

      _tourStartDateTime = data['tourStartDateTime'] != null
          ? DateTime.parse(data['tourStartDateTime'] as String)
          : null;
      _tourEndDateTime = data['tourEndDateTime'] != null
          ? DateTime.parse(data['tourEndDateTime'] as String)
          : null;

      _tourStartLat = (data['tourStartLat'] as num?)?.toDouble();
      _tourStartLng = (data['tourStartLng'] as num?)?.toDouble();
      _tourEndLat = (data['tourEndLat'] as num?)?.toDouble();
      _tourEndLng = (data['tourEndLng'] as num?)?.toDouble();

      final rawTourSchoolData =
          data['tourSchoolData'] as Map<String, dynamic>? ?? {};
      _tourSchoolData.clear();
      for (final entry in rawTourSchoolData.entries) {
        final list = entry.value as List<dynamic>? ?? [];
        _tourSchoolData[entry.key] =
            list.map((s) => Map<String, dynamic>.from(s as Map)).toList();
      }

      final rawStartDates =
          data['tourStartDates'] as Map<String, dynamic>? ?? {};
      _tourStartDates.clear();
      rawStartDates.forEach((k, v) => _tourStartDates[k] = v.toString());

      _updateTourState();
    });
  }

  // Add this map at the top of your state class
  final Map<String, String> _tourStartDates = {};

  // ─────────────────────────────────────────────────────────────────────────
  // LIFECYCLE
  // ─────────────────────────────────────────────────────────────────────────

  // Future<void> _loadTourData() async {
  //   final data = await LocalDB.instance.getTourSchoolData();
  //   setState(() => _tourSchoolData = data);
  // }

  Future<void> _loadTourData() async {
    final empId = _userCtrl.empId.value.toString();
    final officeName = _userCtrl.location.value.toString();
    if (empId.isEmpty) return;

    setState(() {
      _isLoadingTourData = true;
      _tourSchoolData.clear();
      _tourStartDates.clear();
    });

    try {
      final res = await ApiHelper.getTourData(empId,officeName);
      if (res["status"] == 1) {
        final List<dynamic> tours = res["data"] as List<dynamic>;
        final Map<String, List<Map<String, dynamic>>> parsed = {};
        final Map<String, String> startDates = {};

        for (final tour in tours) {
          final tourId = tour["tourId"]?.toString() ?? "";
          if (tourId.isEmpty) continue;

          final tourStart = tour["tour_start"]?.toString() ?? "";
          if (tourStart.isNotEmpty) {
            startDates[tourId] = tourStart;
          }

          final List<dynamic> schools =
              tour["AllSchool"] as List<dynamic>? ?? [];
          parsed[tourId] =
              schools.map<Map<String, dynamic>>((s) {
                return {
                  "name": s["name"]?.toString() ?? "",
                  "lat": (s["lat"] as num?)?.toDouble() ?? 0.0,
                  "lng": (s["lng"] as num?)?.toDouble() ?? 0.0,
                };
              }).toList();
        }

        setState(() {
          _tourSchoolData = parsed;
          _tourStartDates.clear();
          _tourStartDates.addAll(startDates);
        });
      }
    } catch (e) {
      debugPrint("⚠️ Failed to load tour data: $e");
    } finally {
      if (mounted) setState(() => _isLoadingTourData = false);
    }
  }

  Future<void> _saveTourDataToLocal(
    Map<String, List<Map<String, dynamic>>> tourData,
    Map<String, String> startDates,
  ) async {
    await UserSession.saveTourSchoolData({
      'tourSchoolData': tourData.map((k, v) => MapEntry(k, v)),
      'tourStartDates': startDates,
    });
  }



  // Future<void> _loadTourDataFromLocal() async {
  //   final data = await UserSession.getTourSchoolData();
  //   if (data == null) return;
  //
  //   final rawTourData = data['tourSchoolData'] as Map<String, dynamic>? ?? {};
  //   final rawStartDates = data['tourStartDates'] as Map<String, dynamic>? ?? {};
  //
  //   final Map<String, List<Map<String, dynamic>>> parsed = {};
  //   for (final entry in rawTourData.entries) {
  //     final list = entry.value as List<dynamic>? ?? [];
  //     parsed[entry.key] =
  //         list.map((s) => Map<String, dynamic>.from(s as Map)).toList();
  //   }
  //
  //   final Map<String, String> startDates = rawStartDates.map(
  //     (k, v) => MapEntry(k, v.toString()),
  //   );
  //
  //   if (mounted) {
  //     setState(() {
  //       _tourSchoolData = parsed;
  //       _tourStartDates.clear();
  //       _tourStartDates.addAll(startDates);
  //     });
  //   }
  // }

  @override
  void initState() {
    super.initState();
    _userCtrl = Get.put(UserDataController());

    ever(_userCtrl.empId, (String id) async {
      if (id.isNotEmpty) {
        await _restoreTourState();
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (_userCtrl.empId.value.isNotEmpty) {
        await _restoreTourState();
      }
    });

    _clockTimer = Timer.periodic(
      const Duration(seconds: 1),
          (_) => setState(() => _now = DateTime.now()),
    );
    _pulseCtrl = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(
      begin: 0.85,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    _pulseCtrl.dispose();
    _naReasonController.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // LOCATION
  // ─────────────────────────────────────────────────────────────────────────

  Future<Position?> _getLocationOrShowError({
    required VoidCallback onRetry,
  }) async {
    try {
      return await LocationHelper.getCurrentLocation();
    } on LocationException catch (e) {
      if (!mounted) return null;
      switch (e.type) {
        case LocationErrorType.serviceDisabled:
          showCustomAlertDialog(
            context: context,
            icon: Icons.location_off_rounded,
            iconColor: Colors.red,
            title: "Location Turned Off",
            message: e.message,
            badgeLabel: "GPS OFF",
            badgeColor: Colors.red,
            buttonText: "Turn On Location",
            onPressed: () async {
              Navigator.pop(context);
              await Geolocator.openLocationSettings();
            },
          );
          break;
        case LocationErrorType.permissionDenied:
          showCustomAlertDialog(
            context: context,
            icon: Icons.location_disabled,
            iconColor: Colors.orange,
            title: "Permission Required",
            message: e.message,
            badgeLabel: "ALLOW LOCATION",
            badgeColor: Colors.orange,
            buttonText: "Allow Now",
            onPressed: () async {
              Navigator.pop(context);
              await Geolocator.requestPermission();
              await Future.delayed(const Duration(milliseconds: 800));
              onRetry();
            },
          );
          break;
        case LocationErrorType.permissionDeniedForever:
          showCustomAlertDialog(
            context: context,
            icon: Icons.settings,
            iconColor: Colors.blue,
            title: "Permission Permanently Denied",
            message: e.message,
            badgeLabel: "OPEN SETTINGS",
            badgeColor: Colors.blue,
            buttonText: "Go to Settings",
            onPressed: () async {
              Navigator.pop(context);
              await Geolocator.openAppSettings();
            },
          );
          break;
      }
      return null;
    } catch (_) {
      if (!mounted) return null;
      showCustomAlertDialog(
        context: context,
        icon: Icons.error_outline,
        iconColor: Colors.red,
        title: "Location Error",
        message: "Unable to fetch location. Please try again.",
        badgeLabel: "ERROR",
        badgeColor: Colors.red,
        buttonText: "Retry",
        onPressed: () {
          Navigator.pop(context);
          onRetry();
        },
      );
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  String _liveTime() {
    final h =
        _now.hour > 12 ? _now.hour - 12 : (_now.hour == 0 ? 12 : _now.hour);
    final m = _now.minute.toString().padLeft(2, '0');
    final s = _now.second.toString().padLeft(2, '0');
    return '$h:$m:$s ${_now.hour >= 12 ? 'PM' : 'AM'}';
  }

  String _dateStr() {
    const mo = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    const dy = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return '${dy[_now.weekday - 1]}, ${_now.day} ${mo[_now.month - 1]} ${_now.year}';
  }

  String _fmtDateTime(DateTime? dt) {
    if (dt == null) return '--:-- --, -- --- --';
    const mo = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    const dy = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m ${dt.hour >= 12 ? 'PM' : 'AM'}, ${dy[dt.weekday - 1]}, ${dt.day} ${mo[dt.month - 1]} ${dt.year}';
  }

  String _fmtTimeOnly(DateTime dt) {
    final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m ${dt.hour >= 12 ? 'PM' : 'AM'}';
  }

  String _fmtDuration(Duration? d) {
    if (d == null || d.isNegative) return '0h 00m';
    return '${d.inHours}h ${d.inMinutes.remainder(60).toString().padLeft(2, '0')}m';
  }

  String _statusLabel() {
    switch (_tourState) {
      case TourState.notStarted:
        return 'No Tour Selected';
      case TourState.tourSelected:
        if (_isNATour) return 'N/A Tour — Reason Provided';
        return '${_selectedTourIds.length} Tour${_selectedTourIds.length > 1 ? 's' : ''} Selected';
      case TourState.tourActive:
        return 'Tour In Progress';
      case TourState.schoolSelected:
        return '${_selectedSchools.length} School${_selectedSchools.length > 1 ? 's' : ''} Selected';
      case TourState.tourComplete:
        return 'Tour Complete';
    }
  }

  Color _statusColor() {
    switch (_tourState) {
      case TourState.notStarted:
        return AppColors.textSecondary;
      case TourState.tourSelected:
        return AppColors.warning;
      case TourState.tourActive:
        return AppColors.success;
      case TourState.schoolSelected:
        return AppColors.secondary;
      case TourState.tourComplete:
        return AppColors.primary;
    }
  }

  IconData _statusIcon() {
    switch (_tourState) {
      case TourState.notStarted:
        return Icons.radio_button_unchecked;
      case TourState.tourSelected:
        return _isNATour
            ? Icons.do_not_disturb_alt_rounded
            : Icons.confirmation_number_rounded;
      case TourState.tourActive:
        return Icons.directions_bus_rounded;
      case TourState.schoolSelected:
        return Icons.school_rounded;
      case TourState.tourComplete:
        return Icons.check_circle_rounded;
    }
  }

  void _updateTourState() {
    if (_tourEndDateTime != null) {
      _tourState = TourState.tourComplete;
    } else if (_tourStartDateTime != null &&
        _selectedSchools.isNotEmpty &&
        _shouldShowSchoolSection) {
      _tourState = TourState.schoolSelected;
    } else if (_tourStartDateTime != null) {
      _tourState = TourState.tourActive;
    } else if (_isTourIdStepComplete) {
      _tourState = TourState.tourSelected;
    } else {
      _tourState = TourState.notStarted;
    }
  }

  Duration? _getTourDuration() {
    if (_tourStartDateTime == null) return null;
    return (_tourEndDateTime ?? DateTime.now()).difference(_tourStartDateTime!);
  }

  Map<String, dynamic>? _getSchoolMeta(String schoolName) {
    for (final list in _tourSchoolData.values) {
      for (final s in list) {
        if (s['name'] == schoolName) return s;
      }
    }
    return null;
  }

  SchoolSession? _getSessionFor(String schoolName) {
    try {
      return _schoolSessions.firstWhere((s) => s.schoolName == schoolName);
    } catch (_) {
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SCHOOL ACTIONS
  // ─────────────────────────────────────────────────────────────────────────

  void _schoolCheckIn(String schoolName) async {
    final key = '${schoolName}_in';
    if (_schoolInLoading[key] == true) return;
    HapticFeedback.mediumImpact();
    setState(() => _schoolInLoading[key] = true);

    final position = await _getLocationOrShowError(
      onRetry: () => _schoolCheckIn(schoolName),
    );
    if (position == null) {
      setState(() => _schoolInLoading[key] = false);
      return;
    }

    final n = DateTime.now();
    final meta = _availableSchoolMaps.firstWhere(
      (m) => m['name'] == schoolName,
    );
    setState(() {
      final session = _schoolSessions.firstWhere(
        (s) => s.schoolName == schoolName,
        orElse: () {
          final newS = SchoolSession(
            schoolName: schoolName,
            schoolLat: (meta['lat'] as num?)?.toDouble(),
            schoolLng: (meta['lng'] as num?)?.toDouble(),
            tourId: meta['tour_id'],
          );
          _schoolSessions.add(newS);
          return newS;
        },
      );
      session.inTime = n;
      session.inLat = position.latitude;
      session.inLng = position.longitude;
      _schoolInLoading[key] = false;
    });
    _persistTourState();
  }

  void _schoolCheckOut(String schoolName) async {
    final key = '${schoolName}_out';
    if (_schoolOutLoading[key] == true) return;
    HapticFeedback.mediumImpact();
    setState(() => _schoolOutLoading[key] = true);

    final position = await _getLocationOrShowError(
      onRetry: () => _schoolCheckOut(schoolName),
    );
    if (position == null) {
      setState(() => _schoolOutLoading[key] = false);
      return;
    }

    final n = DateTime.now();
    setState(() {
      _schoolSessions.firstWhere((s) => s.schoolName == schoolName)
        ..outTime = n
        ..outLat = position.latitude
        ..outLng = position.longitude;
      _schoolOutLoading[key] = false;
    });
    _persistTourState();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TOUR ACTIONS
  // ─────────────────────────────────────────────────────────────────────────

  double? _tourStartLat, _tourStartLng;
  double? _tourEndLat, _tourEndLng;

  /// ── START TOUR ──────────────────────────────────────────────────────────
  /// Shows LocationLoadingBar on the button until GPS resolves.
  void _startTour() async {
    HapticFeedback.mediumImpact();

    setState(() => _startTourLoading = true);

    final position = await _getLocationOrShowError(
      onRetry: _startTour,
    );

    if (position == null) {
      setState(() => _startTourLoading = false);
      return;
    }

    final n = DateTime.now();

    // ─────────────────────────────────────────────────────────────
    // CHECK-IN OFFICE LOG FOR TOUR
    // is_tour = 1
    // ─────────────────────────────────────────────────────────────

    try {
      await ApiHelper.checkinOfficeLog(
        attendanceDate: _todayStr(),
        empId: _userCtrl.empId.value.toString(),
        officeId: _userCtrl.officeId.value.toString(),
        isTour: "1",
        checkIn: {
          "check_in_time": n.toIso8601String(),
          "lat": position.latitude,
          "lng": position.longitude,

          "office_lat": _userCtrl.officeLat.value,
          "office_lng": _userCtrl.officeLng.value,
        },
      );
    } catch (e) {
      debugPrint("Tour check-in office log failed: $e");
    }



    // ─────────────────────────────────────────────────────────────
    // SAVE TOUR START DATA
    // ─────────────────────────────────────────────────────────────
    setState(() {
      _tourStartDateTime = n;
      _tourStartLat = position.latitude;
      _tourStartLng = position.longitude;
      _startTourLoading = false;
      _updateTourState();
    });

    _persistTourState();
  }
  void _endTour() async {
    if (_tourStartDateTime == null) return;
    HapticFeedback.mediumImpact();

    // Show loader immediately — stays visible until save completes
    setState(() => _endTourLoading = true);

    final position = await _getLocationOrShowError(onRetry: _endTour);

    if (position == null) {
      // GPS failed — hide loader, let user try again
      setState(() => _endTourLoading = false);
      return;
    }

    // Capture end time & location
    setState(() {
      _tourEndDateTime = DateTime.now();
      _tourEndLat = position.latitude;
      _tourEndLng = position.longitude;
      _tourState = TourState.tourComplete;
    });

    // Submit (API first, local DB fallback) — loader stays on during this
    await _submitTourAttendance();

    // Persist final state to shared prefs
    _persistTourState();

    // NOW hide the loader — tour complete card is already visible
    if (mounted) {
      setState(() => _endTourLoading = false);
    }

    // ⚠️  NO auto-reset here — user must tap "Go to New Tour" button
  }

  // ← ADD THIS
  String formatDateOnly(DateTime? dt) {
    if (dt == null) return "";
    return "${dt.year}-"
        "${dt.month.toString().padLeft(2, '0')}-"
        "${dt.day.toString().padLeft(2, '0')}";
  }

  Future<String> _resolveLocation(double? lat, double? lng) async {
    if (lat == null || lng == null) return "";
    try {
      final placemarks = await placemarkFromCoordinates(lat, lng);
      if (placemarks.isNotEmpty) {
        final p = placemarks.first;
        final parts =
            [
              p.street,
              p.subLocality,
              p.locality,
              p.administrativeArea,
            ].where((s) => s != null && s.isNotEmpty).toList();
        if (parts.isNotEmpty) return parts.join(', ');
      }
    } catch (_) {}
    // fallback to lat,lng string
    return "${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}";
  }

  Future<Map<String, dynamic>> _buildTourPayload() async {
    final deviceId = await DeviceService.getDeviceId();

    List<SchoolSession> sessionsToMap;

    if (_isNATour) {
      const naKey = '__NA_REASON__';
      final existing =
          _schoolSessions.where((s) => s.schoolName == naKey).firstOrNull;
      final naSession = existing ?? SchoolSession(schoolName: naKey);

      final customSessions = _customLocations.map((cl) {
        final key = '__CUSTOM__${cl['name']}';
        return _schoolSessions.where((s) => s.schoolName == key).firstOrNull ??
            SchoolSession(schoolName: key);
      }).toList();

      sessionsToMap = [naSession, ...customSessions];
    } else {
      // Regular schools
      sessionsToMap = _selectedSchools.map((schoolName) {
        final existing = _schoolSessions
            .where((s) => s.schoolName == schoolName)
            .firstOrNull;
        if (existing != null) return existing;

        final meta = _availableSchoolMaps
            .where((m) => m['name'] == schoolName)
            .firstOrNull;

        return SchoolSession(
          schoolName: schoolName,
          schoolLat: (meta?['lat'] as num?)?.toDouble(),
          schoolLng: (meta?['lng'] as num?)?.toDouble(),
          tourId: meta?['tour_id'] as String?,
        );
      }).toList();

      // ── Append custom location sessions ─────────────────────────────────
      final customSessions = _customLocations.map((cl) {
        final key = '__CUSTOM__${cl['name']}';
        return _schoolSessions.where((s) => s.schoolName == key).firstOrNull ??
            SchoolSession(schoolName: key);
      }).toList();

      sessionsToMap = [...sessionsToMap, ...customSessions];
    }

    final checkInLocationName =
    await _resolveLocation(_tourStartLat, _tourStartLng);
    final checkOutLocationName =
    await _resolveLocation(_tourEndLat, _tourEndLng);

    final schoolData = await Future.wait(
      sessionsToMap.map((s) async {
        String? duration;
        if (s.inTime != null && s.outTime != null) {
          final diff = s.outTime!.difference(s.inTime!);
          final h = diff.inHours.toString().padLeft(2, '0');
          final m = diff.inMinutes.remainder(60).toString().padLeft(2, '0');
          final sec = diff.inSeconds.remainder(60).toString().padLeft(2, '0');
          duration = "$h:$m:$sec";
        }

        bool inInside = LocationUtils.isInsideRadius(
            s.inLat, s.inLng, s.schoolLat, s.schoolLng);
        bool outInside = LocationUtils.isInsideRadius(
            s.outLat, s.outLng, s.schoolLat, s.schoolLng);

        final isNA = s.schoolName == "__NA_REASON__";
        final isCustom = s.schoolName.startsWith("__CUSTOM__");

        // For custom locations, look up the reason text
        String resolvedName;
        if (isNA) {
          resolvedName = _naReason;
        } else if (isCustom) {
          final rawKey = s.schoolName.replaceFirst("__CUSTOM__", "");
          final cl = _customLocations
              .where((c) => c['name'] == rawKey)
              .firstOrNull;
          resolvedName = cl?['reason'] as String? ?? rawKey;
        } else {
          resolvedName = s.schoolName;
        }

        return {
          "tour_id": (isNA || isCustom)
              ? "NA"
              : (s.tourId ??
              _availableSchoolMaps
                  .where((m) => m['name'] == s.schoolName)
                  .firstOrNull?['tour_id'] as String? ??
              _selectedTourIds.firstOrNull ??
              ""),

          "school_name": resolvedName,

          "school_lat": s.schoolLat?.toString() ?? "",
          "school_lng": s.schoolLng?.toString() ?? "",
          "school_in_date": formatDateOnly(s.inTime),
          "school_out_date": formatDateOnly(s.outTime),
          "school_in_time": formatTimeOnly(s.inTime),
          "school_in_lat": s.inLat?.toString() ?? "",
          "school_in_lng": s.inLng?.toString() ?? "",
          "field_in_lat_lng_location_name":
          await _resolveLocation(s.inLat, s.inLng),

          "school_out_time": formatTimeOnly(s.outTime),
          "school_out_lat": s.outLat?.toString() ?? "",
          "school_out_lng": s.outLng?.toString() ?? "",
          "field_out_lat_lng_location_name":
          await _resolveLocation(s.outLat, s.outLng),

          "field_in_location":
          s.inLat != null ? (inInside ? "School" : "Outside School") : "",
          "field_out_location":
          s.outLat != null ? (outInside ? "School" : "Outside School") : "",

          "is_inside_in": s.inLat != null ? (inInside ? 1 : 0) : 0,
          "is_inside_out": s.outLat != null ? (outInside ? 1 : 0) : 0,

          "duration": duration,
        };
      }),
    );

    final officeLat = _userCtrl.officeLat.value;
    final officeLng = _userCtrl.officeLng.value;

    bool isCheckInInsideOffice = LocationUtils.isInsideRadius(
        _tourStartLat, _tourStartLng, officeLat, officeLng);
    bool isCheckOutInsideOffice = LocationUtils.isInsideRadius(
        _tourEndLat, _tourEndLng, officeLat, officeLng);

    return {
      "unique_id": DateTime.now().millisecondsSinceEpoch.toString(),
      "emp_id": _userCtrl.empId.value.toString(),
      "office_id": _userCtrl.officeId.value.toString(),
      "attendance_date": _todayStr(),
      "device_id": deviceId.toString(),
      "check_in": jsonEncode({
        "time": formatTimeOnly(_tourStartDateTime),
        "lat": _tourStartLat.toString(),
        "lng": _tourStartLng.toString(),
        "type": "tour_login",
        "location": isCheckInInsideOffice ? "Office" : "Outside",
        "login_lat_lng_location_name": checkInLocationName,
      }),
      "check_out": jsonEncode({
        "time": formatTimeOnly(_tourEndDateTime),
        "tour_end_date": formatDateOnly(_tourEndDateTime),
        "lat": _tourEndLat.toString(),
        "lng": _tourEndLng.toString(),
        "type": "tour_logout",
        "location": isCheckOutInsideOffice ? "Office" : "Outside",
        "logout_lat_lng_location_name": checkOutLocationName,
      }),
      "tour_id": jsonEncode(_isNATour ? ["NA"] : _selectedTourIds),
      "field_tour_visit": jsonEncode(schoolData),
    };
  }
  String formatTimeOnly(DateTime? dt) {
    if (dt == null) return "";
    return "${dt.hour.toString().padLeft(2, '0')}:"
        "${dt.minute.toString().padLeft(2, '0')}:"
        "${dt.second.toString().padLeft(2, '0')}";
  }

  Future<void> _saveTourToLocalDB(Map<String, dynamic> payload) async {
    await LocalDB.instance.insertTourAttendance({
      "unique_id": payload["unique_id"],
      "emp_id": payload["emp_id"],
      "office_id": payload["office_id"],
      "attendance_date": payload["attendance_date"],
      "device_id": payload["device_id"],
      "check_in": payload["check_in"],
      "check_out": payload["check_out"],
      "tour_id": payload["tour_id"],
      "field_tour_visit": payload["field_tour_visit"],
      "is_synced": 0,
      "created_at": DateTime.now().toIso8601String(),
    });
  }

  /// Tries online API first; falls back to local DB on any failure.
  /// The end-tour loader stays visible for the entire duration of this call.
  Future<void> _submitTourAttendance() async {
    final payload = await _buildTourPayload();
    bool isSaved = false;

    try {
      final res = await ApiHelper.saveAttendance({...payload});
      print("📡 TOUR API RESPONSE: $res");
      isSaved = res["status"] == 1;

      if (!isSaved) {
        // API returned non-success — save offline
        await _saveTourToLocalDB(payload);
        isSaved = true;
      }
    } catch (e) {
      // Network / server error — save offline
      print("❌ API FAILED → saving offline: $e");
      await _saveTourToLocalDB(payload);
      isSaved = true;
    }

    if (isSaved) {
      print("✅ TOUR SAVED (API or LOCAL)");
    }
  }

  void _showEndTourDialog() {
    if (_tourStartDateTime == null) return;
    showDialog(
      context: context,
      builder:
          (_) => ConfirmDialog(
            icon: Icons.stop_circle_rounded,
            iconColor: AppColors.primary,
            title: 'End Tour?',
            message:
                'Tour has been running for ${_fmtDuration(_getTourDuration())}.\nAre you sure you want to end it?',
            confirmLabel: 'End Tour',
            onConfirm: _endTour,
          ),
    );
  }

  void _showResetDialog() {
    showDialog(
      context: context,
      builder:
          (_) => ConfirmDialog(
            icon: Icons.refresh_rounded,
            iconColor: AppColors.primary,
            title: 'Go to New Tour?',
            message:
                'This will clear the current tour record\nand let you start a new one.',
            confirmLabel: 'Yes, Reset',
            onConfirm: _resetTour,
          ),
    );
  }

  void _resetTour() {
    HapticFeedback.mediumImpact();
    setState(() {
      _selectedTourIds.clear();
      _selectedSchools.clear();
      _schoolSessions.clear();
      _schoolInLoading.clear();
      _schoolOutLoading.clear();
      _tourStartDateTime = null;
      _tourEndDateTime = null;
      _startTourLoading = false;
      _endTourLoading = false;
      _isNATour = false;
      _naReason = '';
      _customLocations.clear();           // ADD
      _customLocationInLoading.clear();   // ADD
      _customLocationOutLoading.clear();  // ADD
      _naReasonSubmitted = false;
      _naReasonController.clear();
      _tourState = TourState.notStarted;
      _tourSchoolData.clear(); // ← ADD THIS
      _tourStartDates.clear(); // ← ADD THIS
    });
    UserSession.clearTourData();
    UserSession.clearTourSchoolData(); // ← ADD THIS (see note below)
  }

  void _applyTourIdChange(bool newIsNA, List<String> newTourIds) {
    HapticFeedback.mediumImpact();

    // ── Capture the relevant school data BEFORE clearing ─────────────────
    final filteredData =
        newIsNA
            ? <String, List<Map<String, dynamic>>>{}
            : Map.fromEntries(
              _tourSchoolData.entries.where((e) => newTourIds.contains(e.key)),
            );
    final filteredDates =
        newIsNA
            ? <String, String>{}
            : Map.fromEntries(
              _tourStartDates.entries.where((e) => newTourIds.contains(e.key)),
            );

    setState(() {
      _isNATour = newIsNA;
      _selectedTourIds
        ..clear()
        ..addAll(newTourIds);
      _tourStartDateTime = null;
      _tourEndDateTime = null;
      _startTourLoading = false;
      _endTourLoading = false;
      _naReasonSubmitted = false;
      _naReason = '';
      _naReasonController.clear();
      _selectedSchools.clear();
      _schoolSessions.clear();
      _schoolInLoading.clear();
      _schoolOutLoading.clear();

      // ← Only keep data for selected tours, don't wipe everything
      if (newIsNA) {
        _tourSchoolData.clear();
        _tourStartDates.clear();
      } else {
        _tourSchoolData
          ..removeWhere((key, _) => !newTourIds.contains(key));
        _tourStartDates
          ..removeWhere((key, _) => !newTourIds.contains(key));
      }

      _updateTourState();
    });
    // ── Save selected tour+school data locally right after confirm ────────
    if (!newIsNA && newTourIds.isNotEmpty) {
      final dataToSave = Map<String, List<Map<String, dynamic>>>.fromEntries(
        _tourSchoolData.entries.where((e) => newTourIds.contains(e.key)),
      );
      final datesToSave = Map<String, String>.fromEntries(
        _tourStartDates.entries.where((e) => newTourIds.contains(e.key)),
      );
      // Save filtered subset for selected tours
      _saveTourDataToLocal(dataToSave, datesToSave);
    }

    _persistTourState();
  }

  bool _setEquals<T>(Set<T> a, Set<T> b) =>
      a.length == b.length && a.containsAll(b);

  // ─────────────────────────────────────────────────────────────────────────
  // TOUR ID PICKER
  // ─────────────────────────────────────────────────────────────────────────

  void _showTourIdPicker() {
    final tempSelected = List<String>.from(_selectedTourIds);
    bool tempIsNA = _isNATour;
    String? pickerError; // ← new

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder:
                (ctx, setModal) => Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 12),
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.outline,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const Icon(
                              Icons.confirmation_number_rounded,
                              color: AppColors.primary,
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Text(
                            'Select Tour IDs',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          if (tempSelected.isNotEmpty || tempIsNA)
                            GestureDetector(
                              onTap:
                                  () => setModal(() {
                                    tempSelected.clear();
                                    tempIsNA = false;
                                    pickerError = null;
                                  }),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.red.withOpacity(0.08),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.red.withOpacity(0.2),
                                  ),
                                ),
                                child: const Text(
                                  'Clear All',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.red,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Container(
                        height: 1,
                        color: AppColors.outline.withOpacity(0.5),
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.of(context).size.height * 0.5,
                        ),
                        child: ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.only(bottom: 4),
                          children: [
                            // ── N/A OPTION ──────────────────────────────────────
                            GestureDetector(
                              onTap:
                                  tempSelected.isNotEmpty
                                      ? null
                                      : () {
                                        HapticFeedback.selectionClick();
                                        setModal(() {
                                          tempIsNA = !tempIsNA;
                                          pickerError = null;
                                        });
                                      },
                              child: Opacity(
                                opacity: tempSelected.isNotEmpty ? 0.38 : 1.0,
                                child: Container(
                                  margin: const EdgeInsets.only(top: 10),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        tempIsNA
                                            ? Colors.orange.withOpacity(0.06)
                                            : AppColors.background,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color:
                                          tempIsNA
                                              ? Colors.orange.withOpacity(0.4)
                                              : AppColors.outline,
                                      width: tempIsNA ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(7),
                                        decoration: BoxDecoration(
                                          color: (tempIsNA
                                                  ? Colors.orange
                                                  : AppColors.textSecondary)
                                              .withOpacity(0.1),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.do_not_disturb_alt_rounded,
                                          color:
                                              tempIsNA
                                                  ? Colors.orange
                                                  : AppColors.textSecondary,
                                          size: 14,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'N/A — Not Applicable',
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    tempIsNA
                                                        ? Colors.orange
                                                        : AppColors.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              tempSelected.isNotEmpty
                                                  ? 'Cannot select N/A when tour IDs are selected'
                                                  : 'Select this if tour is not applicable.',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color:
                                                    tempIsNA
                                                        ? Colors.orange
                                                            .withOpacity(0.8)
                                                        : AppColors
                                                            .textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 200,
                                        ),
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          color:
                                              tempIsNA
                                                  ? Colors.orange
                                                  : Colors.transparent,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color:
                                                tempIsNA
                                                    ? Colors.orange
                                                    : AppColors.outline,
                                            width: 1.5,
                                          ),
                                        ),
                                        child:
                                            tempIsNA
                                                ? const Icon(
                                                  Icons.check_rounded,
                                                  color: Colors.white,
                                                  size: 13,
                                                )
                                                : null,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),

                            // Divider
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      height: 1,
                                      color: AppColors.outline.withOpacity(0.5),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    child: Text(
                                      'OR SELECT TOUR ID',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: AppColors.textSecondary
                                            .withOpacity(0.7),
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Container(
                                      height: 1,
                                      color: AppColors.outline.withOpacity(0.5),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // ── TOUR ID LIST ────────────────────────────────────
                            ..._tourSchoolData.keys.map((tourId) {
                              final isSelected = tempSelected.contains(tourId);
                              final schoolCount =
                                  _tourSchoolData[tourId]?.length ?? 0;
                              final isDisabled = tempIsNA;

                              // ── compute if this tour is future-dated ──────────
                              final startDateStr = _tourStartDates[tourId];
                              bool isFuture = false;
                              String? futureDateFriendly;
                              if (startDateStr != null &&
                                  startDateStr.isNotEmpty) {
                                try {
                                  final startDate = DateTime.parse(
                                    startDateStr,
                                  );
                                  final today = DateTime.now();
                                  final todayDate = DateTime(
                                    today.year,
                                    today.month,
                                    today.day,
                                  );
                                  final startDateOnly = DateTime(
                                    startDate.year,
                                    startDate.month,
                                    startDate.day,
                                  );
                                  if (todayDate.isBefore(startDateOnly)) {
                                    isFuture = true;
                                    const months = [
                                      'Jan',
                                      'Feb',
                                      'Mar',
                                      'Apr',
                                      'May',
                                      'Jun',
                                      'Jul',
                                      'Aug',
                                      'Sep',
                                      'Oct',
                                      'Nov',
                                      'Dec',
                                    ];
                                    futureDateFriendly =
                                        '${startDate.day} ${months[startDate.month - 1]} ${startDate.year}';
                                  }
                                } catch (_) {}
                              }

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  GestureDetector(
                                    onTap:
                                        isDisabled
                                            ? null
                                            : () {
                                              HapticFeedback.selectionClick();
                                              if (isFuture && !isSelected) {
                                                // Show inline error, don't select
                                                setModal(() {
                                                  pickerError =
                                                      'Tour "$tourId" starts on $futureDateFriendly. You cannot select it yet.';
                                                });
                                                return;
                                              }
                                              setModal(() {
                                                pickerError = null;
                                                if (isSelected) {
                                                  tempSelected.remove(tourId);
                                                } else {
                                                  tempSelected.add(tourId);
                                                }
                                              });
                                            },
                                    child: Opacity(
                                      opacity:
                                          (isDisabled || isFuture) ? 0.45 : 1.0,
                                      child: Container(
                                        margin: const EdgeInsets.only(top: 10),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color:
                                              isSelected
                                                  ? AppColors.primary
                                                      .withOpacity(0.06)
                                                  : isFuture
                                                  ? Colors.grey.withOpacity(
                                                    0.04,
                                                  )
                                                  : AppColors.background,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          border: Border.all(
                                            color:
                                                isSelected
                                                    ? AppColors.primary
                                                        .withOpacity(0.35)
                                                    : isFuture
                                                    ? Colors.grey.withOpacity(
                                                      0.3,
                                                    )
                                                    : AppColors.outline,
                                            width: isSelected ? 1.5 : 1,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.all(7),
                                              decoration: BoxDecoration(
                                                color: (isSelected
                                                        ? AppColors.primary
                                                        : isFuture
                                                        ? Colors.grey
                                                        : AppColors
                                                            .textSecondary)
                                                    .withOpacity(0.1),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Icon(
                                                isFuture
                                                    ? Icons.lock_clock_rounded
                                                    : Icons
                                                        .confirmation_number_rounded,
                                                color:
                                                    isSelected
                                                        ? AppColors.primary
                                                        : isFuture
                                                        ? Colors.grey
                                                        : AppColors
                                                            .textSecondary,
                                                size: 14,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    tourId,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color:
                                                          isSelected
                                                              ? AppColors
                                                                  .primary
                                                              : isFuture
                                                              ? AppColors
                                                                  .textSecondary
                                                              : AppColors
                                                                  .textPrimary,
                                                    ),
                                                  ),
                                                  Text(
                                                    isDisabled
                                                        ? 'Cannot select when N/A is chosen'
                                                        : isFuture
                                                        ? 'Available from $futureDateFriendly'
                                                        : '$schoolCount school${schoolCount != 1 ? 's' : ''}',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color:
                                                          isFuture
                                                              ? Colors
                                                                  .orange
                                                                  .shade700
                                                              : AppColors
                                                                  .textSecondary,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (isFuture)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 3,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: Colors.orange
                                                      .withOpacity(0.1),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                  border: Border.all(
                                                    color: Colors.orange
                                                        .withOpacity(0.3),
                                                  ),
                                                ),
                                                child: Text(
                                                  'Upcoming',
                                                  style: TextStyle(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w700,
                                                    color:
                                                        Colors.orange.shade700,
                                                  ),
                                                ),
                                              )
                                            else
                                              AnimatedContainer(
                                                duration: const Duration(
                                                  milliseconds: 200,
                                                ),
                                                width: 22,
                                                height: 22,
                                                decoration: BoxDecoration(
                                                  color:
                                                      isSelected
                                                          ? AppColors.primary
                                                          : Colors.transparent,
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color:
                                                        isSelected
                                                            ? AppColors.primary
                                                            : AppColors.outline,
                                                    width: 1.5,
                                                  ),
                                                ),
                                                child:
                                                    isSelected
                                                        ? const Icon(
                                                          Icons.check_rounded,
                                                          color: Colors.white,
                                                          size: 13,
                                                        )
                                                        : null,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),

                                  // ── inline error below THIS tour id ──────────
                                  if (pickerError != null &&
                                      pickerError!.contains('"$tourId"'))
                                    Container(
                                      margin: const EdgeInsets.only(
                                        top: 6,
                                        left: 4,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.red.withOpacity(0.06),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: Colors.red.withOpacity(0.2),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.error_outline_rounded,
                                            color: Colors.red,
                                            size: 13,
                                          ),
                                          const SizedBox(width: 7),
                                          Expanded(
                                            child: Text(
                                              pickerError!,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: Colors.red,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              );
                            }).toList(),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () {
                            if (!tempIsNA && tempSelected.isEmpty) {
                              setModal(() {
                                pickerError =
                                    'Please select a Tour ID or choose N/A.';
                              });
                              return;
                            }

                            final typeChanged = tempIsNA != _isNATour;
                            final idsChanged =
                                tempIsNA
                                    ? false
                                    : !_setEquals(
                                      tempSelected.toSet(),
                                      _selectedTourIds.toSet(),
                                    );
                            final selectionChanged = typeChanged || idsChanged;

                            if (_tourStartDateTime != null &&
                                selectionChanged) {
                              Navigator.pop(context);
                              showDialog(
                                context: context,
                                builder:
                                    (_) => ConfirmDialog(
                                      icon: Icons.warning_amber_rounded,
                                      iconColor: Colors.orange,
                                      title: 'Change Tour ID?',
                                      message:
                                          'You have already started this tour.\n'
                                          'Changing the Tour ID will reset all progress '
                                          '(start time, schools, check-ins).\n\nAre you sure?',
                                      confirmLabel: 'Yes, Change',
                                      onConfirm:
                                          () => _applyTourIdChange(
                                            tempIsNA,
                                            tempSelected,
                                          ),
                                    ),
                              );
                              return;
                            }

                            HapticFeedback.mediumImpact();
                            _applyTourIdChange(tempIsNA, tempSelected);
                            Navigator.pop(context);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                tempIsNA ? Colors.orange : AppColors.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            elevation: 0,
                          ),
                          child: Text(
                            _buildConfirmButtonLabel(tempIsNA, tempSelected),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: MediaQuery.of(context).viewInsets.bottom + 20,
                      ),
                    ],
                  ),
                ),
          ),
    );
  }

  String _buildConfirmButtonLabel(bool tempIsNA, List<String> tempSelected) {
    if (tempIsNA) return 'Confirm N/A';
    if (tempSelected.isEmpty) return 'Confirm';
    return 'Confirm ${tempSelected.length} Tour${tempSelected.length > 1 ? 's' : ''}';
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SCHOOL PICKER
  // ─────────────────────────────────────────────────────────────────────────

  void _showSchoolPicker() {
    if (!_isTourIdStepComplete) {
      showInfoSnackBar(
        context,
        'Please complete Tour ID step first.',
        AppColors.warning,
      );
      return;
    }
    if (_tourStartDateTime == null) {
      showInfoSnackBar(
        context,
        'Please start the tour first.',
        AppColors.warning,
      );
      return;
    }
    if (!_shouldShowSchoolSection) {
      showInfoSnackBar(
        context,
        'School selection is not available for N/A tours.',
        AppColors.warning,
      );
      return;
    }
    if (_availableSchools.isEmpty) {
      showInfoSnackBar(
        context,
        'No schools are available for the selected tour IDs.',
        AppColors.warning,
      );
      return;
    }

    final tempSelected = List<String>.from(_selectedSchools);
    final available = _availableSchools;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
            builder:
                (ctx, setModal) => Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 12),
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.outline,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.success.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const Icon(
                              Icons.school_rounded,
                              color: AppColors.success,
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Text(
                            'Select Schools',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const Spacer(),
                          if (tempSelected.isNotEmpty)
                            GestureDetector(
                              onTap: () => setModal(() => tempSelected.clear()),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.red.withOpacity(0.08),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.red.withOpacity(0.2),
                                  ),
                                ),
                                child: const Text(
                                  'Clear All',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.red,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Container(
                        height: 1,
                        color: AppColors.outline.withOpacity(0.5),
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.of(context).size.height * 0.45,
                        ),
                        child: ListView(
                          shrinkWrap: true,
                          children:
                              available.map((school) {
                                final isSelected = tempSelected.contains(
                                  school,
                                );
                                final belongsTo = _tourSchoolData.entries
                                    .where(
                                      (e) =>
                                          e.value.any(
                                            (s) => s['name'] == school,
                                          ) &&
                                          _selectedTourIds.contains(e.key),
                                    )
                                    .map((e) => e.key)
                                    .join(', ');
                                return GestureDetector(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setModal(() {
                                      if (isSelected) {
                                        tempSelected.remove(school);
                                      } else {
                                        tempSelected.add(school);
                                      }
                                    });
                                  },
                                  child: Container(
                                    margin: const EdgeInsets.only(top: 10),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          isSelected
                                              ? AppColors.success.withOpacity(
                                                0.06,
                                              )
                                              : AppColors.background,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color:
                                            isSelected
                                                ? AppColors.success.withOpacity(
                                                  0.35,
                                                )
                                                : AppColors.outline,
                                        width: isSelected ? 1.5 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(7),
                                          decoration: BoxDecoration(
                                            color: (isSelected
                                                    ? AppColors.success
                                                    : AppColors.textSecondary)
                                                .withOpacity(0.1),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Icon(
                                            Icons.school_rounded,
                                            color:
                                                isSelected
                                                    ? AppColors.success
                                                    : AppColors.textSecondary,
                                            size: 14,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                school,
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                  color:
                                                      isSelected
                                                          ? AppColors.success
                                                          : AppColors
                                                              .textPrimary,
                                                ),
                                              ),
                                              if (belongsTo.isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  belongsTo,
                                                  style: const TextStyle(
                                                    fontSize: 10.5,
                                                    color:
                                                        AppColors.textSecondary,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 200,
                                          ),
                                          width: 22,
                                          height: 22,
                                          decoration: BoxDecoration(
                                            color:
                                                isSelected
                                                    ? AppColors.success
                                                    : Colors.transparent,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color:
                                                  isSelected
                                                      ? AppColors.success
                                                      : AppColors.outline,
                                              width: 1.5,
                                            ),
                                          ),
                                          child:
                                              isSelected
                                                  ? const Icon(
                                                    Icons.check_rounded,
                                                    color: Colors.white,
                                                    size: 13,
                                                  )
                                                  : null,
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () {
                            HapticFeedback.mediumImpact();
                            setState(() {
                              _selectedSchools
                                ..clear()
                                ..addAll(tempSelected);
                              _schoolSessions.removeWhere(
                                (s) =>
                                    s.schoolName != '__NA_REASON__' &&
                                    !_selectedSchools.contains(s.schoolName),
                              );
                              _updateTourState();
                            });
                            _persistTourState();
                            Navigator.pop(context);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.success,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            elevation: 0,
                          ),
                          child: Text(
                            tempSelected.isEmpty
                                ? 'Confirm (No Schools)'
                                : 'Confirm ${tempSelected.length} School${tempSelected.length > 1 ? 's' : ''}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: MediaQuery.of(context).viewInsets.bottom + 20,
                      ),
                    ],
                  ),
                ),
          ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (_userCtrl.isLoading.value) {
        return Scaffold(
          backgroundColor: AppColors.background,
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                  strokeWidth: 3.5,
                  backgroundColor: AppColors.primary.withOpacity(0.12),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Loading…',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Please wait',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        );
      }

      return Scaffold(
        backgroundColor: AppColors.background,
        drawer: const AppDrawer(),
        appBar: CustomFormAppBar(
          title: 'Tour Attendance',
          backgroundColor: AppColors.primary,
          officeInTime: _userCtrl.officeInTime.value,
          officeOutTime: _userCtrl.officeOutTime.value,
        ),
        body: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _buildHeader()),
            SliverToBoxAdapter(
              child: AttendanceStepper(
                steps: _tourSteps(),
                completedCount: _tourStepsDone(),
              ),
            ),
            SliverToBoxAdapter(child: _buildTourIdCard()),
            if (_isNATour && _tourStartDateTime == null)
              SliverToBoxAdapter(child: _buildNAReasonCard()),
            if (_isTourIdStepComplete)
              SliverToBoxAdapter(child: _buildStartTourCard()),
            if (_tourStartDateTime != null &&
                _tourState != TourState.tourComplete &&
                _shouldShowSchoolSection)
              SliverToBoxAdapter(child: _buildSchoolCard()),

            // ── Selected school session cards ──────────────────────────────
            if (_shouldShowSchoolSection &&
                _tourState == TourState.schoolSelected) ...[
              ..._selectedSchools.map(
                    (school) =>
                    SliverToBoxAdapter(child: _buildSchoolSessionCard(school)),
              ),
              // ── Custom location session cards ────────────────────────────
              ..._customLocations.map(
                    (cl) => SliverToBoxAdapter(
                  child: _buildCustomLocationSessionCard(cl),
                ),
              ),
            ],

            if (_shouldShowNAReasonSessionCard)
              SliverToBoxAdapter(child: _buildNAReasonSessionCard()),
            if (_shouldShowNACustomLocationSection)
              SliverToBoxAdapter(child: _buildNACustomLocationCard()),
            if (_shouldShowNACustomLocationSection && _tourState != TourState.tourComplete) ...[
              ..._customLocations.map(
                    (cl) => SliverToBoxAdapter(
                  child: _buildCustomLocationSessionCard(cl),
                ),
              ),
            ] else if (_isNATour && _tourState == TourState.tourComplete)
              ..._customLocations.map(
                    (cl) => SliverToBoxAdapter(
                  child: _buildCustomLocationSessionCard(cl),
                ),
              ),
            if (_tourStartDateTime != null &&
                _tourState != TourState.tourComplete)
              SliverToBoxAdapter(child: _buildEndTourCard()),
            if (_tourState == TourState.tourComplete)
              SliverToBoxAdapter(child: _buildTourCompleteCard()),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      );
    });
  }

  Widget _buildNACustomLocationCard() {
    return ProCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      accent: Colors.deepPurple,
      icon: Icons.add_location_alt_rounded,
      title: 'Custom Locations',
      subtitle: 'Add locations visited during this N/A tour',
      badgeLabel: _customLocations.isNotEmpty
          ? '${_customLocations.length} added'
          : null,
      badgeColor: Colors.deepPurple,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_customLocations.isNotEmpty) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _customLocations
                  .map((cl) => _TourChip(
                label: cl['name'] as String,
                color: Colors.deepPurple,
                icon: Icons.add_location_alt_rounded,
                onRemove: _tourState == TourState.tourComplete
                    ? null
                    : () => setState(() {
                  final key = '__CUSTOM__${cl['name']}';
                  _customLocations.remove(cl);
                  _schoolSessions.removeWhere(
                          (s) => s.schoolName == key);
                  _persistTourState();
                }),
              ))
                  .toList(),
            ),
            const SizedBox(height: 10),
          ],
          if (_tourState != TourState.tourComplete)
            GestureDetector(
              onTap: _showAddLocationDialog,
              child: Container(
                width: double.infinity,
                padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: Colors.deepPurple.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.deepPurple.withOpacity(0.25),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.deepPurple.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.add_location_alt_rounded,
                          color: Colors.deepPurple, size: 14),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Add Custom Location',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.deepPurple,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded,
                        color: Colors.deepPurple, size: 13),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCustomLocationSessionCard(Map<String, dynamic> cl) {
    final key = '__CUSTOM__${cl['name']}';
    final session = _getSessionFor(key);
    final inKey = '${key}_in';
    final outKey = '${key}_out';
    final isInLoading = _customLocationInLoading[inKey] == true;
    final isOutLoading = _customLocationOutLoading[outKey] == true;
    final hasIn = session?.inTime != null;
    final hasOut = session?.outTime != null;
    final isComplete = hasIn && hasOut;

    final accentColor = isComplete
        ? AppColors.success
        : hasIn
        ? Colors.deepPurple
        : Colors.deepPurple.shade300;

    return ProCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      accent: accentColor,
      icon: Icons.add_location_alt_rounded,
      title: cl['name'] as String,
      subtitle: isComplete
          ? 'Visit complete'
          : hasIn
          ? 'Currently visiting'
          : 'Custom location — not yet visited',
      badgeLabel: isComplete
          ? 'DONE'
          : hasIn
          ? 'ACTIVE'
          : 'CUSTOM',
      badgeColor: isComplete
          ? AppColors.success
          : hasIn
          ? Colors.deepPurple
          : Colors.deepPurple.shade200,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── N/A type badge ─────────────────────────────────────────
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.deepPurple.withOpacity(0.07),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.deepPurple.withOpacity(0.2)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.info_outline_rounded,
                    color: Colors.deepPurple, size: 12),
                SizedBox(width: 6),
                Text(
                  'Submitted as N/A type',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.deepPurple,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          // ── Check-in / check-out chips ──────────────────────────────
          if (hasIn || hasOut) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (hasIn)
                  DateTimeChip(
                    icon: Icons.login_rounded,
                    label: 'Arrived',
                    dateTime: session!.inTime!,
                    color: AppColors.success,
                  ),
                if (hasOut)
                  DateTimeChip(
                    icon: Icons.logout_rounded,
                    label: 'Left',
                    dateTime: session!.outTime!,
                    color: Colors.deepPurple,
                  ),
              ],
            ),
            LatLngRow(
              lat: session!.inLat,
              lng: session.inLng,
              label: 'Arrival location',
              color: AppColors.success,
            ),
            if (hasOut)
              LatLngRow(
                lat: session.outLat,
                lng: session.outLng,
                label: 'Departure location',
                color: Colors.deepPurple,
              ),
            const SizedBox(height: 12),
          ],

          // ── Duration or action buttons ──────────────────────────────
          if (isComplete)
            DurationSummaryRow(
              label: 'Visit Duration:',
              value: _fmtDuration(session!.duration),
              color: AppColors.success,
            )
          else ...[
            Row(
              children: [
                if (!hasIn)
                  Expanded(
                    child: isInLoading
                        ? LocationLoadingBar(color: AppColors.success)
                        : SecondaryActionButton(
                      label: 'Arrive at Location',
                      icon: Icons.login_rounded,
                      color: AppColors.success,
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        setState(() =>
                        _customLocationInLoading[inKey] = true);
                        _getLocationOrShowError(
                          onRetry: () => setState(() {}),
                        ).then((position) {
                          if (position == null) {
                            setState(() =>
                            _customLocationInLoading[inKey] = false);
                            return;
                          }
                          final n = DateTime.now();
                          setState(() {
                            final existing = _schoolSessions
                                .where((s) => s.schoolName == key)
                                .firstOrNull;
                            if (existing != null) {
                              existing.inTime = n;
                              existing.inLat = position.latitude;
                              existing.inLng = position.longitude;
                            } else {
                              final s = SchoolSession(schoolName: key);
                              s.inTime = n;
                              s.inLat = position.latitude;
                              s.inLng = position.longitude;
                              _schoolSessions.add(s);
                            }
                            _customLocationInLoading[inKey] = false;
                          });
                          _persistTourState();
                        });
                      },
                    ),
                  ),
                if (hasIn && !hasOut)
                  Expanded(
                    child: isOutLoading
                        ? LocationLoadingBar(color: Colors.deepPurple)
                        : SecondaryActionButton(
                      label: 'Leave Location',
                      icon: Icons.logout_rounded,
                      color: Colors.deepPurple,
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        setState(() =>
                        _customLocationOutLoading[outKey] = true);
                        _getLocationOrShowError(
                          onRetry: () => setState(() {}),
                        ).then((position) {
                          if (position == null) {
                            setState(() =>
                            _customLocationOutLoading[outKey] = false);
                            return;
                          }
                          final n = DateTime.now();
                          setState(() {
                            _schoolSessions
                                .firstWhere((s) => s.schoolName == key)
                              ..outTime = n
                              ..outLat = position.latitude
                              ..outLng = position.longitude;
                            _customLocationOutLoading[outKey] = false;
                          });
                          _persistTourState();
                        });
                      },
                    ),
                  ),
              ],
            ),
            if (!hasIn && !isInLoading) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.deepPurple.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded,
                        color: Colors.deepPurple, size: 13),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'Tap "Arrive at Location" when you reach ${cl['name']}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.deepPurple,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  List<StepData> _tourSteps() => [
    StepData(
      'Tour ID',
      Icons.confirmation_number_rounded,
      AppColors.primary,
      'Select tour',
    ),
    StepData(
      'Start',
      Icons.play_circle_rounded,
      AppColors.success,
      'Begin tour',
    ),
    StepData('School', Icons.school_rounded, AppColors.warning, 'Pick schools'),
    StepData('End', Icons.stop_circle_rounded, AppColors.secondary, 'End tour'),
  ];

  int _tourStepsDone() {
    int done = 0;
    if (_isTourIdStepComplete) done = 1;
    if (_tourStartDateTime != null) done = 2;
    if ((_selectedSchools.isNotEmpty && _shouldShowSchoolSection) ||
        (_isNATour && _customLocations.isNotEmpty)) done = 3;
    if (_tourEndDateTime != null) done = 4;
    return done;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HEADER
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.primary, AppColors.primary, AppColors.background],
          stops: [0.0, 0.45, 1.0],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withOpacity(0.18),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Obx(
                  () => Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withOpacity(0.25),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: CircleAvatar(
                      radius: 26,
                      backgroundColor: Colors.grey.shade200,

                      // ❌ No image
                      backgroundImage: null,

                      // ✅ Always show initials
                      child: Text(
                        _userCtrl.initials.value,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Obx(
                        () => Text(
                          _userCtrl.userName.value.isNotEmpty
                              ? _userCtrl.userName.value
                              : 'Employee',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Obx(
                        () =>
                            _userCtrl.designation.value.isNotEmpty
                                ? Row(
                                  children: [
                                    Text(
                                      _userCtrl.designation.value,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    const Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 5,
                                      ),
                                      child: Text(
                                        '|',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      _userCtrl.location.value,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                )
                                : const SizedBox.shrink(),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _statusColor().withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _statusColor().withOpacity(0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ScaleTransition(
                              scale: _pulseAnim,
                              child: Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: _statusColor(),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                            const SizedBox(width: 5),
                            Icon(
                              _statusIcon(),
                              color: _statusColor(),
                              size: 13,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _statusLabel(),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: _statusColor(),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.outline),
              ),
              child: Row(
                children: [
                  StatCell(
                    icon: Icons.calendar_today_rounded,
                    label: _dateStr(),
                  ),
                  Container(width: 1, height: 32, color: AppColors.outline),
                  StatCell(
                    icon: Icons.access_time_rounded,
                    label: 'Live',
                    value: _liveTime(),
                  ),
                  Container(width: 1, height: 32, color: AppColors.outline),
                  StatCell(
                    icon: Icons.tour_rounded,
                    label: 'Tours',
                    value:
                        _isNATour
                            ? 'N/A'
                            : _selectedTourIds.isEmpty
                            ? 'None'
                            : '${_selectedTourIds.length} selected',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TOUR ID CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildTourIdCard() {
    final accent = _isNATour ? Colors.orange : AppColors.primary;
    final subtitle =
        _isNATour
            ? 'N/A selected — provide reason below'
            : 'Select your assigned tour(s)';
    String? badgeLabel;
    if (_isNATour) {
      badgeLabel = 'N/A';
    } else if (_selectedTourIds.isNotEmpty) {
      badgeLabel = '${_selectedTourIds.length} selected';
    }

    return ProCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      accent: accent,
      icon:
          _isNATour
              ? Icons.do_not_disturb_alt_rounded
              : Icons.confirmation_number_rounded,
      title: 'Tour ID',
      subtitle: subtitle,
      badgeLabel: badgeLabel,
      badgeColor: accent,
      child: GestureDetector(
        onTap:
            _tourStartDateTime != null
                ? null
                : () async {
                  await _loadTourData(); // ← fetch fresh on every tap
                  if (mounted) _showTourIdPicker();
                },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color:
                  (_isTourIdStepComplete ||
                          _isNATour ||
                          _selectedTourIds.isNotEmpty)
                      ? accent.withOpacity(0.4)
                      : AppColors.outline,
              width:
                  (_isTourIdStepComplete ||
                          _isNATour ||
                          _selectedTourIds.isNotEmpty)
                      ? 1.5
                      : 1,
            ),
          ),
          child: _buildTourIdFieldContent(accent),
        ),
      ),
    );
  }

  Widget _buildTourIdFieldContent(Color accent) {
    if (_isNATour) {
      return Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.orange.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.do_not_disturb_alt_rounded,
              color: Colors.orange,
              size: 15,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'N/A — Not Applicable',
              style: TextStyle(
                fontSize: 13,
                color: Colors.orange,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (_tourStartDateTime == null) ...[
            const Icon(Icons.edit_rounded, color: Colors.orange, size: 14),
            const SizedBox(width: 6),
            const Text(
              'Tap to edit',
              style: TextStyle(fontSize: 11, color: Colors.orange),
            ),
            const SizedBox(width: 6),
          ],
          const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: Colors.orange,
            size: 20,
          ),
        ],
      );
    }
    if (_selectedTourIds.isEmpty) {
      return Row(
        children: [
          if (_isLoadingTourData)
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
              ),
            )
          else
            const Icon(
              Icons.confirmation_number_rounded,
              color: AppColors.textSecondary,
              size: 16,
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _isLoadingTourData ? 'Loading tour IDs...' : 'Choose tour IDs',
              style: TextStyle(
                fontSize: 13,
                color:
                    _isLoadingTourData
                        ? AppColors.primary
                        : AppColors.textSecondary,
              ),
            ),
          ),
          const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AppColors.textSecondary,
            size: 20,
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children:
              _selectedTourIds
                  .map(
                    (id) => _TourChip(
                      label: id,
                      color: AppColors.primary,
                      icon: Icons.confirmation_number_rounded,
                      onRemove:
                          _tourStartDateTime != null
                              ? null
                              : () => setState(() {
                                _selectedTourIds.remove(id);
                                _selectedSchools.removeWhere(
                                  (s) => !_availableSchools.contains(s),
                                );
                                _schoolSessions.removeWhere(
                                  (s) =>
                                      s.schoolName != '__NA_REASON__' &&
                                      !_selectedSchools.contains(s.schoolName),
                                );
                                _updateTourState();
                                _persistTourState();
                              }),
                    ),
                  )
                  .toList(),
        ),
        if (_tourStartDateTime == null) ...[
          const SizedBox(height: 8),
          Row(
            children: const [
              Icon(Icons.edit_rounded, color: AppColors.primary, size: 12),
              SizedBox(width: 5),
              Text(
                'Tap to edit',
                style: TextStyle(fontSize: 11, color: AppColors.primary),
              ),
              Spacer(),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                color: AppColors.primary,
                size: 18,
              ),
            ],
          ),
        ],
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // N/A REASON CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildNAReasonCard() {
    return ProCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      accent: Colors.orange,
      icon: Icons.edit_note_rounded,
      title: 'Reason for N/A',
      subtitle: 'Explain why this tour is marked N/A',
      badgeLabel: _naReasonSubmitted ? 'SAVED' : 'REQUIRED',
      badgeColor: _naReasonSubmitted ? AppColors.success : Colors.orange,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_naReasonSubmitted) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.success.withOpacity(0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.success.withOpacity(0.25)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 2),
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.success.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      color: AppColors.success,
                      size: 13,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Reason Saved',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.success,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _naReason,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textPrimary,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            GestureDetector(
              onTap:
                  () => setState(() {
                    _naReasonSubmitted = false;
                    _updateTourState();
                    _persistTourState();
                  }),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: Colors.orange.withOpacity(0.2)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.edit_rounded, color: Colors.orange, size: 13),
                    SizedBox(width: 6),
                    Text(
                      'Edit Reason',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.orange,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            ReasonField(
              controller: _naReasonController,
              hint: 'Enter reason for N/A…',
              color: Colors.orange,
              maxLines: 3,
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.07),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: Colors.orange,
                    size: 13,
                  ),
                  SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'This reason will be recorded with your tour attendance.',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.orange,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            PrimaryActionButton(
              label: 'Save Reason & Continue',
              color: Colors.orange,
              onTap: () {
                if (_naReasonController.text.trim().isEmpty) return;
                HapticFeedback.mediumImpact();
                FocusScope.of(context).unfocus();
                setState(() {
                  _naReason = _naReasonController.text.trim();
                  _naReasonSubmitted = true;
                  _updateTourState();
                });
                _persistTourState();
              },
            ),
          ],
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // START TOUR CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildStartTourCard() {
    final hasStart = _tourStartDateTime != null;
    return ProCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      accent: AppColors.success,
      icon: Icons.play_circle_rounded,
      title: 'Start Tour',
      subtitle: hasStart ? 'Tour started' : 'Tap to begin your tour',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasStart) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.success.withOpacity(0.1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.success.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.success.withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_circle_rounded,
                      color: AppColors.success,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Tour Started',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.success,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _fmtDateTime(_tourStartDateTime),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_tourEndDateTime == null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.success.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        'ACTIVE',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.success,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // ← ADDED
            LatLngRow(
              lat: _tourStartLat,
              lng: _tourStartLng,
              label: 'Start location',
              color: AppColors.success,
            ),
          ] else ...[
            if (_startTourLoading)
              LocationLoadingBar(color: AppColors.success)
            else ...[
              PrimaryActionButton(
                label: 'Start Tour',
                icon: Icons.play_arrow_rounded,
                color: AppColors.success,
                onTap: _startTour,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.success.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: AppColors.success,
                      size: 14,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _shouldShowSchoolSection
                            ? 'Tap "Start Tour" — school selection will appear next.'
                            : 'Tap "Start Tour" — N/A attendance check-in will appear next.',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.success,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SCHOOL SELECTION CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildSchoolCard() {
    final totalSelected = _selectedSchools.length + _customLocations.length;

    return ProCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      accent: AppColors.success,
      icon: Icons.school_rounded,
      title: 'School',
      subtitle: 'Select schools to visit',
      badgeLabel: totalSelected > 0 ? '$totalSelected selected' : null,
      badgeColor: AppColors.success,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── School picker field ──────────────────────────────────────
          GestureDetector(
            onTap: _showSchoolPicker,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _selectedSchools.isNotEmpty
                      ? AppColors.success.withOpacity(0.4)
                      : AppColors.outline,
                  width: _selectedSchools.isNotEmpty ? 1.5 : 1,
                ),
              ),
              child: _selectedSchools.isEmpty
                  ? Row(
                children: const [
                  Icon(Icons.school_rounded,
                      color: AppColors.textSecondary, size: 16),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Choose schools',
                      style: TextStyle(
                          fontSize: 13, color: AppColors.textSecondary),
                    ),
                  ),
                  Icon(Icons.keyboard_arrow_down_rounded,
                      color: AppColors.textSecondary, size: 20),
                ],
              )
                  : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _selectedSchools
                        .map((school) => _TourChip(
                      label: school,
                      color: AppColors.success,
                      icon: Icons.school_rounded,
                      onRemove: _tourState == TourState.tourComplete
                          ? null
                          : () => setState(() {
                        _selectedSchools.remove(school);
                        _schoolSessions.removeWhere(
                                (s) => s.schoolName == school);
                        _updateTourState();
                        _persistTourState();
                      }),
                    ))
                        .toList(),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: const [
                      Icon(Icons.edit_rounded,
                          color: AppColors.success, size: 12),
                      SizedBox(width: 5),
                      Text('Tap to edit',
                          style: TextStyle(
                              fontSize: 11, color: AppColors.success)),
                      Spacer(),
                      Icon(Icons.keyboard_arrow_down_rounded,
                          color: AppColors.success, size: 18),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // ── Custom location chips (shown even after tour complete) ────
          if (_customLocations.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.deepPurple.withOpacity(0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.deepPurple.withOpacity(0.18)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: const [
                      Icon(Icons.add_location_alt_rounded,
                          color: Colors.deepPurple, size: 13),
                      SizedBox(width: 6),
                      Text(
                        'Custom Locations',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.deepPurple,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _customLocations
                        .map((cl) => _TourChip(
                      label: cl['name'] as String,
                      color: Colors.deepPurple,
                      icon: Icons.add_location_alt_rounded,
                      onRemove: _tourState == TourState.tourComplete
                          ? null
                          : () => setState(() {
                        final key = '__CUSTOM__${cl['name']}';
                        _customLocations.remove(cl);
                        _schoolSessions.removeWhere(
                                (s) => s.schoolName == key);
                        _persistTourState();
                      }),
                    ))
                        .toList(),
                  ),
                ],
              ),
            ),
          ],

          // ── Add Location button (hidden once tour complete) ───────────
          if (_tourState != TourState.tourComplete) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: _showAddLocationDialog,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: Colors.deepPurple.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.deepPurple.withOpacity(0.25),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.deepPurple.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.add_location_alt_rounded,
                          color: Colors.deepPurple, size: 14),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Add Custom Location',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.deepPurple,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded,
                        color: Colors.deepPurple, size: 13),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showAddLocationDialog() {
    final reasonCtrl = TextEditingController();
    String? errorText;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.outline,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.deepPurple.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.add_location_alt_rounded,
                        color: Colors.deepPurple,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'Add Custom Location',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.deepPurple.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: Colors.deepPurple,
                        size: 13,
                      ),
                      SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'This location will be tracked like a school visit and submitted as N/A type.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.deepPurple,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 3,
                  onChanged: (_) {
                    if (errorText != null) setModal(() => errorText = null);
                  },
                  decoration: InputDecoration(
                    hintText: 'Enter location name / reason…',
                    hintStyle: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                    errorText: errorText,
                    filled: true,
                    fillColor: AppColors.background,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.outline),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Colors.deepPurple,
                        width: 1.5,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.outline),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Colors.red),
                    ),
                    focusedErrorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                      const BorderSide(color: Colors.red, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      final reason = reasonCtrl.text.trim();
                      if (reason.isEmpty) {
                        setModal(() =>
                        errorText = 'Please enter a location name.');
                        return;
                      }
                      final alreadyExists =
                      _customLocations.any((cl) => cl['name'] == reason);
                      if (alreadyExists) {
                        setModal(() =>
                        errorText = 'This location is already added.');
                        return;
                      }
                      HapticFeedback.mediumImpact();
                      setState(() {
                        _customLocations
                            .add({'name': reason, 'reason': reason});
                      });
                      _persistTourState();
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      elevation: 0,
                    ),
                    child: const Text(
                      'Add Location',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  // ─────────────────────────────────────────────────────────────────────────
  // SCHOOL SESSION CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildSchoolSessionCard(String schoolName) {
    final session = _getSessionFor(schoolName);
    final inKey = '${schoolName}_in';
    final outKey = '${schoolName}_out';
    final isInLoading = _schoolInLoading[inKey] == true;
    final isOutLoading = _schoolOutLoading[outKey] == true;
    final hasIn = session?.inTime != null;
    final hasOut = session?.outTime != null;
    final isComplete = hasIn && hasOut;

    final accentColor =
        isComplete
            ? AppColors.success
            : hasIn
            ? AppColors.primary
            : AppColors.warning;

    return ProCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      accent: accentColor,
      icon: Icons.school_rounded,
      title: schoolName,
      subtitle:
          isComplete
              ? 'Visit complete'
              : hasIn
              ? 'Currently visiting'
              : 'Not yet visited',
      badgeLabel:
          isComplete
              ? 'DONE'
              : hasIn
              ? 'ACTIVE'
              : null,
      badgeColor: isComplete ? AppColors.success : AppColors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasIn || hasOut) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (hasIn)
                  DateTimeChip(
                    icon: Icons.login_rounded,
                    label: 'Arrived',
                    dateTime: session!.inTime!,
                    color: AppColors.success,
                  ),
                if (hasOut)
                  DateTimeChip(
                    icon: Icons.logout_rounded,
                    label: 'Left',
                    dateTime: session!.outTime!,
                    color: AppColors.primary,
                  ),
              ],
            ),
            // ← ADDED
            LatLngRow(
              lat: session!.inLat,
              lng: session.inLng,
              label: 'Arrival location',
              color: AppColors.success,
            ),
            if (hasOut)
              LatLngRow(
                lat: session.outLat,
                lng: session.outLng,
                label: 'Departure location',
                color: AppColors.primary,
              ),
            const SizedBox(height: 12),
          ],
          if (isComplete)
            DurationSummaryRow(
              label: 'Visit Duration:',
              value: _fmtDuration(session!.duration),
              color: AppColors.success,
            )
          else ...[
            if (hasIn && !hasOut) const SizedBox(height: 4),
            Row(
              children: [
                if (!hasIn)
                  Expanded(
                    child:
                        isInLoading
                            ? LocationLoadingBar(color: AppColors.success)
                            : SecondaryActionButton(
                              label: 'Arrive at School',
                              icon: Icons.login_rounded,
                              color: AppColors.success,
                              onTap: () => _schoolCheckIn(schoolName),
                            ),
                  ),
                if (hasIn && !hasOut)
                  Expanded(
                    child:
                        isOutLoading
                            ? LocationLoadingBar(color: AppColors.primary)
                            : SecondaryActionButton(
                              label: 'Leave School',
                              icon: Icons.logout_rounded,
                              color: AppColors.primary,
                              onTap: () => _schoolCheckOut(schoolName),
                            ),
                  ),
              ],
            ),
            if (!hasIn && !isInLoading) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.warning.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: AppColors.warning,
                      size: 13,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'Tap "Arrive at School" when you reach $schoolName',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.warning,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // N/A REASON SESSION CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildNAReasonSessionCard() {
    const naKey = '__NA_REASON__';
    final session = _getSessionFor(naKey);
    final inKey = '${naKey}_in';
    final outKey = '${naKey}_out';
    final isInLoading = _schoolInLoading[inKey] == true;
    final isOutLoading = _schoolOutLoading[outKey] == true;
    final hasIn = session?.inTime != null;
    final hasOut = session?.outTime != null;
    final isComplete = hasIn && hasOut;

    final accentColor =
        isComplete
            ? AppColors.success
            : hasIn
            ? Colors.deepOrange
            : Colors.orange;

    return ProCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      accent: accentColor,
      icon: Icons.do_not_disturb_alt_rounded,
      title: 'N/A Reason Attendance',
      subtitle:
          isComplete
              ? 'Check-in & check-out recorded'
              : hasIn
              ? 'Checked in — tap to check out'
              : 'Log your arrival & departure for this N/A',
      badgeLabel:
          isComplete
              ? 'DONE'
              : hasIn
              ? 'ACTIVE'
              : null,
      badgeColor: isComplete ? AppColors.success : Colors.deepOrange,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.orange.withOpacity(0.07),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.orange.withOpacity(0.2)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  color: Colors.orange,
                  size: 14,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _naReason.isNotEmpty ? _naReason : '—',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textPrimary,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (hasIn || hasOut) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (hasIn)
                  DateTimeChip(
                    icon: Icons.login_rounded,
                    label: 'Arrived',
                    dateTime: session!.inTime!,
                    color: AppColors.success,
                  ),
                if (hasOut)
                  DateTimeChip(
                    icon: Icons.logout_rounded,
                    label: 'Left',
                    dateTime: session!.outTime!,
                    color: Colors.deepOrange,
                  ),
              ],
            ),
            // ← ADDED
            LatLngRow(
              lat: session!.inLat,
              lng: session.inLng,
              label: 'Check-in location',
              color: AppColors.success,
            ),
            if (hasOut)
              LatLngRow(
                lat: session.outLat,
                lng: session.outLng,
                label: 'Check-out location',
                color: Colors.deepOrange,
              ),
            const SizedBox(height: 12),
          ],
          if (isComplete)
            DurationSummaryRow(
              label: 'Duration:',
              value: _fmtDuration(session!.duration),
              color: AppColors.success,
            )
          else ...[
            if (hasIn && !hasOut) const SizedBox(height: 4),
            Row(
              children: [
                if (!hasIn)
                  Expanded(
                    child:
                        isInLoading
                            ? LocationLoadingBar(color: AppColors.success)
                            : SecondaryActionButton(
                              label: 'Check In (N/A)',
                              icon: Icons.login_rounded,
                              color: AppColors.success,
                              onTap: () {
                                HapticFeedback.mediumImpact();
                                setState(() => _schoolInLoading[inKey] = true);
                                _getLocationOrShowError(
                                  onRetry: () => setState(() {}),
                                ).then((position) {
                                  if (position == null) {
                                    setState(
                                      () => _schoolInLoading[inKey] = false,
                                    );
                                    return;
                                  }
                                  final n = DateTime.now();
                                  setState(() {
                                    final existing =
                                        _schoolSessions
                                            .where((s) => s.schoolName == naKey)
                                            .firstOrNull;
                                    if (existing != null) {
                                      existing.inTime = n;
                                      existing.inLat = position.latitude;
                                      existing.inLng = position.longitude;
                                    } else {
                                      final s = SchoolSession(
                                        schoolName: naKey,
                                      );
                                      s.inTime = n;
                                      s.inLat = position.latitude;
                                      s.inLng = position.longitude;
                                      _schoolSessions.add(s);
                                    }
                                    _schoolInLoading[inKey] = false;
                                  });
                                  _persistTourState();
                                });
                              },
                            ),
                  ),
                if (hasIn && !hasOut)
                  Expanded(
                    child:
                        isOutLoading
                            ? LocationLoadingBar(color: Colors.deepOrange)
                            : SecondaryActionButton(
                              label: 'Check Out (N/A)',
                              icon: Icons.logout_rounded,
                              color: Colors.deepOrange,
                              onTap: () {
                                HapticFeedback.mediumImpact();
                                setState(
                                  () => _schoolOutLoading[outKey] = true,
                                );
                                _getLocationOrShowError(
                                  onRetry: () => setState(() {}),
                                ).then((position) {
                                  if (position == null) {
                                    setState(
                                      () => _schoolOutLoading[outKey] = false,
                                    );
                                    return;
                                  }
                                  final n = DateTime.now();
                                  setState(() {
                                    final s = _schoolSessions.firstWhere(
                                      (s) => s.schoolName == naKey,
                                    );
                                    s.outTime = n;
                                    s.outLat = position.latitude;
                                    s.outLng = position.longitude;
                                    _schoolOutLoading[outKey] = false;
                                  });
                                  _persistTourState();
                                });
                              },
                            ),
                  ),
              ],
            ),
            if (!hasIn && !isInLoading) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.07),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: Colors.orange,
                      size: 13,
                    ),
                    SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'Tap "Check In" when you arrive at the N/A location.',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.orange,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // END TOUR CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildEndTourCard() {
    final hasEnd = _tourEndDateTime != null;
    return ProCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      accent: AppColors.primary,
      icon: Icons.home_rounded,
      title: 'End Tour',
      subtitle: hasEnd ? 'Tour ended' : 'End your tour when done',
      child:
          hasEnd
              ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DateTimeChip(
                    icon: Icons.logout_rounded,
                    label: 'Tour Ended',
                    dateTime: _tourEndDateTime!,
                    color: AppColors.primary,
                  ),
                  // ← ADDED
                  LatLngRow(
                    lat: _tourEndLat,
                    lng: _tourEndLng,
                    label: 'End location',
                    color: AppColors.primary,
                  ),
                ],
              )
              : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_endTourLoading)
                    _buildEndTourLoadingState()
                  else ...[
                    PrimaryActionButton(
                      label: 'End Tour',
                      icon: Icons.logout_rounded,
                      color: AppColors.primary,
                      onTap: _showEndTourDialog,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            color: AppColors.warning,
                            size: 14,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Tour in progress — tap "End Tour" when finished',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.warning,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
    );
  }

  /// Shown inside the End Tour card while GPS is being fetched and
  /// while the API / local-DB save is in progress.
  Widget _buildEndTourLoadingState() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LocationLoadingBar(color: AppColors.primary),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: AppColors.primary.withOpacity(0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.primary.withOpacity(0.18)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Saving your tour attendance — please wait…',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TOUR COMPLETE CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildTourCompleteCard() {
    final completedSchools =
        _schoolSessions
            .where((s) => s.isComplete && s.schoolName != '__NA_REASON__')
            .length;
    final totalSchools = _selectedSchools.length;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.success.withOpacity(0.15),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: AppColors.success.withOpacity(0.2)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              Container(
                height: 4,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.success,
                      AppColors.success.withOpacity(0.5),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.success.withOpacity(0.1),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.success.withOpacity(0.25),
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.success,
                        size: 36,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Tour Complete! 🎉',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Your tour attendance has been\nsuccessfully recorded.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: (_isNATour ? Colors.orange : AppColors.primary)
                            .withOpacity(0.07),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: (_isNATour ? Colors.orange : AppColors.primary)
                              .withOpacity(0.2),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _isNATour
                                ? Icons.do_not_disturb_alt_rounded
                                : Icons.confirmation_number_rounded,
                            color:
                                _isNATour ? Colors.orange : AppColors.primary,
                            size: 15,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _isNATour
                                      ? 'N/A Tour'
                                      : 'Tour IDs: ${_selectedTourIds.join(', ')}',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color:
                                        _isNATour
                                            ? Colors.orange
                                            : AppColors.primary,
                                  ),
                                ),
                                if (_isNATour) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    _naReason,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.outline),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: DaySummaryCell(
                              icon: Icons.play_circle_rounded,
                              label: 'Started',
                              value: _fmtTimeOnly(_tourStartDateTime!),
                              color: AppColors.success,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 36,
                            color: AppColors.outline,
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                          ),
                          Expanded(
                            child: DaySummaryCell(
                              icon: Icons.stop_circle_rounded,
                              label: 'Ended',
                              value: _fmtTimeOnly(_tourEndDateTime!),
                              color: AppColors.primary,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 36,
                            color: AppColors.outline,
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                          ),
                          Expanded(
                            child: DaySummaryCell(
                              icon: Icons.timer_rounded,
                              label: 'Duration',
                              value: _fmtDuration(_getTourDuration()),
                              color: AppColors.warning,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_shouldShowSchoolSection) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.outline),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.school_rounded,
                              color: AppColors.textSecondary,
                              size: 18,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Schools Visited: $completedSchools / $totalSchools',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: (completedSchools < totalSchools
                                        ? AppColors.warning
                                        : AppColors.success)
                                    .withOpacity(0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                completedSchools < totalSchools
                                    ? '${totalSchools - completedSchools} pending'
                                    : 'All done',
                                style: TextStyle(
                                  fontSize: 10,
                                  color:
                                      completedSchools < totalSchools
                                          ? AppColors.warning
                                          : AppColors.success,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    // "Go to New Tour" — the ONLY way to reset; no auto-reset
                    PrimaryActionButton(
                      label: 'Go to New Tour',
                      icon: Icons.add_circle_outline_rounded,
                      color: AppColors.primary,
                      onTap: _showResetDialog,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TOUR-SPECIFIC: CHIP WIDGET
// ─────────────────────────────────────────────────────────────────────────────

class _TourChip extends StatelessWidget {
  final String label;
  final Color color;
  final IconData icon;
  final VoidCallback? onRemove;

  const _TourChip({
    required this.label,
    required this.color,
    required this.icon,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 8,
        top: 5,
        bottom: 5,
        right: onRemove != null ? 4 : 8,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 12),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            GestureDetector(
              onTap: onRemove,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.close_rounded, color: color, size: 10),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
