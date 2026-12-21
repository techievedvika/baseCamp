import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart' show placemarkFromCoordinates;
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:hr/forms/attendance_screen/update_dilog.dart';

import '../../api_helper/api.dart';
import '../../components/app_version.dart';
import '../../components/color_const.dart';
import '../../components/custom_appbar.dart';
import '../../components/device_service.dart';
import '../../components/drawer.dart';
import '../../components/location_helper.dart';
import '../../components/notification.dart';
import '../../controller/user_data_controller.dart';
import '../../local_db/database_helper.dart';
import '../../modals/attendance_modal.dart';
import '../../shared_preferences/shared_preferences.dart';
import '../../local_db/sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../attendance_widgets.dart';
import '../location_match.dart';

// ─────────────────────────────────────────────────────────────────────────────
// STATE ENUM
// ─────────────────────────────────────────────────────────────────────────────

enum WorkState {
  notStarted,
  working,
  onLunch,
  onBreak,
  onFieldWork,
  checkedOut,
}

WorkState _workStateFromString(String s) => WorkState.values.firstWhere(
  (e) => e.name == s,
  orElse: () => WorkState.notStarted,
);

// ─────────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen>
    with TickerProviderStateMixin {
  late final UserDataController _userCtrl;
  String? _lateCheckInType;
  String? _earlyExitType;
  WorkState _workState = WorkState.notStarted;
  DateTime? _checkInTime;
  DateTime? _checkOutTime;

  double? _checkInLat, _checkInLng;
  double? _checkOutLat, _checkOutLng;

  bool _locationLoading = false;
  bool _checkOutLocationLoading = false;
  bool _lunchOutLocationLoading = false;
  bool _lunchReturnLocationLoading = false;
  bool _breakStartLocationLoading = false;
  bool _breakEndLocationLoading = false;
  bool _fieldOutLocationLoading = false;
  bool _fieldReturnLocationLoading = false;

  LunchSession? _lunchSession;
  final List<BreakSession> _breakSessions = [];
  final List<FieldSession> _fieldSessions = [];
  Map<String, dynamic> _tour = {};

  final TextEditingController _breakReasonCtrl = TextEditingController();
  final TextEditingController _fieldReasonCtrl = TextEditingController();
  final TextEditingController _checkInReasonCtrl = TextEditingController();
  final TextEditingController _checkOutReasonCtrl = TextEditingController();

  String? _checkInReasonError;
  String? _checkOutReasonError;

  final List<TimelineEntry> _timeline = [];
  DateTime _now = DateTime.now();
  late Timer _clockTimer;
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;

  bool _timelineExpanded = false;

  /// Jo section abhi khula hai ('checkin', 'tour', 'lunch', 'field', 'checkout').
  /// Ek time par sirf ek section khulta hai. null = sab band.
  String? _openSection = 'checkin';

  /// Tour section screen par dikh raha hai ya nahi (TourSection report karta hai).
  bool _tourAvailable = false;

  /// Daily Progress me tap karne par us section tak scroll karne ke liye.
  final ScrollController _scrollCtrl = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {
    'checkin': GlobalKey(),
    'tour': GlobalKey(),
    'lunch': GlobalKey(),
    'field': GlobalKey(),
    'checkout': GlobalKey(),
  };

  // ─────────────────────────────────────────────────────────────────────────
  // LIFECYCLE
  // ─────────────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _userCtrl = Get.put(UserDataController());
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
    _loadAttendance();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAppVersion();
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // VERSION CHECK
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _checkAppVersion() async {
    try {
      final apiVersionRes = await ApiHelper.getAppVersion();
      final apiVersion = apiVersionRes.version;
      final currentVersion = AppVersion.getCurrentVersion();

      if (apiVersion != currentVersion) {
        if (!mounted) return;

        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => const UpdateDialog(),
        );
      }
    } catch (e) {
      print("Version check failed: $e");
    }
  }

  @override
  void dispose() {
    _clockTimer.cancel();
    _pulseCtrl.dispose();
    _breakReasonCtrl.dispose();
    _fieldReasonCtrl.dispose();
    _checkInReasonCtrl.dispose();
    _checkOutReasonCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SECTION OPEN / CLOSE
  // ─────────────────────────────────────────────────────────────────────────

  void _toggleSection(String key) {
    HapticFeedback.selectionClick();
    setState(() => _openSection = _openSection == key ? null : key);
  }

  /// Daily Progress step par tap: section kholo aur screen us section tak scroll karo.
  Future<void> _openAndScrollTo(String key) async {
    if (_workState == WorkState.checkedOut) return;
    if (key != 'checkin' && _checkInTime == null) {
      showInfoSnackBar(context, 'Please check in first.', AppColors.warning);
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _openSection = key);

    // Section ke khulne ka animation khatam hone do
    await Future.delayed(const Duration(milliseconds: 260));
    if (!mounted) return;

    var ctx = _sectionKeys[key]?.currentContext;
    if (ctx == null && _scrollCtrl.hasClients) {
      // Section abhi build nahi hua (door hai) — neeche tak scroll karke dobara try
      await _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      if (!mounted) return;
      ctx = _sectionKeys[key]?.currentContext;
    }
    if (ctx != null) {
      await Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        alignment: 0.05,
      );
    }
  }

  /// Tour select hai ya nahi (NA ko ginti me nahi lete).
  bool get _tourSelected => TourSection.currentTourId(_tour) != null;

  /// Lunch section tabhi dikhta hai jab tour select na ho.
  /// (Agar lunch abhi chal raha hai to Return button ke liye dikhta rahega.)
  bool get _showLunchSection =>
      !_tourSelected || (_lunchSession?.isActive ?? false);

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
  // LOAD / SAVE
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadAttendance() async {
    // ✅ 1. LOAD LOCAL DATA FIRST (instant UI)
    final data = await UserSession.getAttendanceData();

    if (data != null) {
      final storedDate = data['sessionDate'] as String?;

      if (storedDate != null && storedDate != _todayStr()) {
        // 🔥 Submit stale data first, THEN clear — never lose data
        await _submitStaleAndClear(data);
      } else if (mounted) {
        setState(() {
          _workState = _workStateFromString(data['workState'] ?? 'notStarted');
          _lateCheckInType = data['lateCheckInType'] as String?;
          _earlyExitType = data['earlyExitType'] as String?;
          _checkInReasonCtrl.text = data['checkInReason'] ?? '';
          _checkOutReasonCtrl.text = data['checkOutReason'] ?? '';

          _checkInTime =
              data['checkInTime'] != null
                  ? DateTime.parse(data['checkInTime'])
                  : null;

          _checkOutTime =
              data['checkOutTime'] != null
                  ? DateTime.parse(data['checkOutTime'])
                  : null;

          _checkInLat = (data['checkInLat'] as num?)?.toDouble();
          _checkInLng = (data['checkInLng'] as num?)?.toDouble();
          _checkOutLat = (data['checkOutLat'] as num?)?.toDouble();
          _checkOutLng = (data['checkOutLng'] as num?)?.toDouble();

          _fieldSessions
            ..clear()
            ..addAll(
              (data['fieldSessions'] as List? ?? []).map(
                (e) => FieldSession.fromJson(e as Map<String, dynamic>),
              ),
            );

          _lunchSession =
              data['lunchSession'] != null
                  ? LunchSession.fromJson(data['lunchSession'])
                  : null;

          _breakSessions
            ..clear()
            ..addAll(
              (data['breakSessions'] as List? ?? []).map(
                (e) => BreakSession.fromJson(e as Map<String, dynamic>),
              ),
            );

          _timeline
            ..clear()
            ..addAll(
              (data['timeline'] as List? ?? []).map(
                (e) => TimelineEntry.fromJson(e as Map<String, dynamic>),
              ),
            );

          _timelineExpanded = data['timelineExpanded'] ?? false;
          _tour = Map<String, dynamic>.from(data['tour'] ?? {});

          // Check-in ho chuka hai to sab section band, warna check-in khula
          _openSection = _checkInTime == null ? 'checkin' : null;
        });
      }
    }

    // ✅ 2. RUN SYNC IN BACKGROUND (DON'T BLOCK UI)
    _syncStaleAttendance();
  }

  Future<void> _submitStaleAndClear(Map<String, dynamic> data) async {
    try {
      final deviceId = await DeviceService.getDeviceId();
      final payload = await _buildCommonPayload(
        data: data,
        empId: _userCtrl.empId.value,
        officeId: _userCtrl.officeId.value,
        deviceId: deviceId,
        summary: {"type": "auto_checkout", "net_worked": "--"},
        includeStatus: true,
      );

      bool isSaved = false;
      try {
        final res = await ApiHelper.saveAttendance(payload);
        isSaved = res["status"] == 1;
        if (!isSaved) {
          await _saveToLocalDB(payload);
          isSaved = true;
        }
      } catch (_) {
        await _saveToLocalDB(payload);
        isSaved = true;
      }

      if (isSaved) {
        print("✅ Stale attendance submitted (previous day without checkout)");
      }
    } catch (e) {
      // Save to local DB as last resort so data is never lost
      try {
        final deviceId = await DeviceService.getDeviceId();
        final payload = await _buildCommonPayload(
          data: data,
          empId: _userCtrl.empId.value,
          officeId: _userCtrl.officeId.value,
          deviceId: deviceId,
          summary: {"type": "auto_checkout", "net_worked": "--"},
          includeStatus: true,
        );
        await _saveToLocalDB(payload);
        print("✅ Stale attendance saved to local DB (fallback)");
      } catch (e2) {
        print("❌ Failed to save stale attendance even to local DB: $e2");
      }
    }

    // Always clear after attempting to save — whether it succeeded or not
    await UserSession.clearAttendanceData();
  }

  void _syncStaleAttendance() async {
    try {
      final staleData = await UserSession.getStaleAttendanceIfAny(
        officeInHour: _userCtrl.expectedInHour.value,
        officeInMin: _userCtrl.expectedInMin.value,
      );

      if (staleData == null) return;

      final payload = await _buildPayloadFromData(staleData);

      bool isSaved = false;

      try {
        final res = await ApiHelper.saveAttendance(payload);
        isSaved = res["status"] == 1;

        if (!isSaved) {
          await _saveToLocalDB(payload);
          isSaved = true;
        }
      } catch (_) {
        await _saveToLocalDB(payload);
        isSaved = true;
      }

      if (isSaved) {
        await UserSession.clearAttendanceData();
      }
    } catch (_) {
      // silently fail (important for UX)
    }
  }

  Future<void> _saveAttendance() async {
    final existing = await UserSession.getAttendanceData();
    final uniqueId =
        existing?['unique_id'] ??
        DateTime.now().millisecondsSinceEpoch.toString();

    await UserSession.saveAttendanceData({
      'unique_id': uniqueId,
      'sessionDate': _todayStr(),
      'workState': _workState.name,
      'checkInTime': _checkInTime?.toIso8601String(),
      'checkOutTime': _checkOutTime?.toIso8601String(),
      'lateCheckInType': _lateCheckInType,
      'earlyExitType': _earlyExitType,
      'checkInReason': _checkInReasonCtrl.text.trim(),
      'checkOutReason': _checkOutReasonCtrl.text.trim(),
      'checkInLat': _checkInLat,
      'checkInLng': _checkInLng,
      'checkOutLat': _checkOutLat,
      'checkOutLng': _checkOutLng,
      'fieldSessions': _fieldSessions.map((s) => s.toJson()).toList(),
      'lunchSession': _lunchSession?.toJson(),
      'breakSessions': _breakSessions.map((s) => s.toJson()).toList(),
      'timeline': _timeline.map((e) => e.toJson()).toList(),
      'timelineExpanded': _timelineExpanded,
      'tour': _tour,
    });
  }

  Future<void> _saveToLocalDB(Map<String, dynamic> payload) async {
    final attendance =
        Map<String, dynamic>.from(payload)
          ..remove('tour_id')
          ..remove('field_tour_visit');
    final createdAt = DateTime.now().toIso8601String();

    await LocalDB.instance.insert({
      ...attendance,
      "is_synced": 0,
      "created_at": createdAt,
    });

    if (payload.containsKey('field_tour_visit')) {
      await LocalDB.instance.insertTourAttendance({
        for (final k in [
          'unique_id',
          'emp_id',
          'office_id',
          'attendance_date',
          'device_id',
          'check_in',
          'check_out',
          'tour_id',
          'field_tour_visit',
        ])
          k: payload[k],
        "is_synced": 0,
        "created_at": createdAt,
      });
    }
  }

  String _todayStr() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  // ─────────────────────────────────────────────────────────────────────────
  // RESET FOR NEW DAY
  // ─────────────────────────────────────────────────────────────────────────

  void _resetForNewDay() async {
    HapticFeedback.mediumImpact();
    await UserSession.clearAttendanceData();
    if (mounted) {
      setState(() {
        _workState = WorkState.notStarted;
        _checkInTime = _checkOutTime = null;
        _checkInLat = _checkInLng = _checkOutLat = _checkOutLng = null;
        _lunchSession = null;
        _breakSessions.clear();
        _fieldSessions.clear();
        _timeline.clear();
        _tour = {};
        _checkInReasonCtrl.clear();
        _checkOutReasonCtrl.clear();
        _checkInReasonError = _checkOutReasonError = null;
        _timelineExpanded = false;
        _lateCheckInType = null;
        _earlyExitType = null;
        _openSection = 'checkin';
      });
    }
  }

  void _showNewDayDialog() {
    showDialog(
      context: context,
      builder:
          (_) => ConfirmDialog(
            icon: Icons.refresh_rounded,
            iconColor: AppColors.primary,
            title: 'Start New Day?',
            message:
                'This will clear today\'s attendance and\nlet you fill a fresh record.',
            confirmLabel: 'Yes, Reset',
            onConfirm: _resetForNewDay,
          ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  int _charCountNoSpaces(String t) => t.replaceAll(' ', '').length;

  String _fmtTime(DateTime? dt) {
    if (dt == null) return '--:-- --';
    final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m ${dt.hour >= 12 ? 'PM' : 'AM'}';
  }

  String _fmtDateTime(DateTime? dt) {
    if (dt == null) return '-- --- • --:-- --';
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
    return '${dy[dt.weekday - 1]}, ${dt.day} ${mo[dt.month - 1]} • $h:$m ${dt.hour >= 12 ? 'PM' : 'AM'}';
  }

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

  String _fmtDur(Duration? d) {
    if (d == null || d.isNegative) return '0h 00m';
    return '${d.inHours}h ${d.inMinutes.remainder(60).toString().padLeft(2, '0')}m';
  }

  // Jo session abhi open hai wo ab tak (ya checkout time tak) count hoga
  DateTime get _endTime => _checkOutTime ?? _now;

  Duration _span(DateTime start, DateTime? end) {
    final d = (end ?? _endTime).difference(start);
    return d.isNegative ? Duration.zero : d;
  }

  Duration _totalLunch() =>
      _lunchSession == null
          ? Duration.zero
          : _span(_lunchSession!.outTime, _lunchSession!.returnTime);
  Duration _totalBreaks() => _breakSessions.fold(
    Duration.zero,
    (a, s) => a + _span(s.startTime, s.endTime),
  );
  Duration _fieldDur() => _fieldSessions.fold(
    Duration.zero,
    (a, s) => a + _span(s.outTime, s.returnTime),
  );

  // ── Tour / school visits ──
  List<Map<String, dynamic>> get _startedVisits =>
      TourSection.visitsOf(_tour).where((v) => v['inTime'] != null).toList();

  /// Saved timeline + school visits, latest sabse upar
  List<TimelineEntry> _fullTimeline() {
    final entries = <TimelineEntry>[..._timeline];
    for (final v in _startedVisits) {
      final inT = DateTime.tryParse('${v['inTime']}');
      final outT = DateTime.tryParse('${v['outTime'] ?? ''}');
      if (inT == null) continue;
      entries.add(
        TimelineEntry(
          label: 'Arrived at ${v['name']}',
          subLabel: 'Tour ${v['tourId']}',
          time: inT,
          iconKey: 'field_out',
          color: AppColors.success,
        ),
      );
      if (outT != null) {
        entries.add(
          TimelineEntry(
            label: 'Left ${v['name']}',
            subLabel: 'Tour ${v['tourId']} • ${_fmtDur(outT.difference(inT))}',
            time: outT,
            iconKey: 'field_return',
            color: AppColors.primary,
          ),
        );
      }
    }
    entries.sort((a, b) => b.time.compareTo(a.time));
    return entries;
  }

  Duration _workingHours() {
    if (_checkInTime == null) return Duration.zero;
    final t =
        (_checkOutTime ?? _now).difference(_checkInTime!) -
        _totalLunch() -
        _totalBreaks() -
        _fieldDur();
    return t.isNegative ? Duration.zero : t;
  }

  String _statusLabel() =>
      {
        WorkState.notStarted: 'Not Started',
        WorkState.working: 'Working',
        WorkState.onLunch: 'On Lunch Break',
        WorkState.onBreak: 'On Break',
        WorkState.onFieldWork: 'Out – Field Work',
        WorkState.checkedOut: 'Day Complete',
      }[_workState]!;

  Color _statusColor() =>
      {
        WorkState.notStarted: AppColors.textSecondary,
        WorkState.working: AppColors.success,
        WorkState.onLunch: AppColors.warning,
        WorkState.onBreak: AppColors.secondary,
        WorkState.onFieldWork: AppColors.tertiary,
        WorkState.checkedOut: AppColors.primary,
      }[_workState]!;

  IconData _statusIcon() =>
      {
        WorkState.notStarted: Icons.radio_button_unchecked,
        WorkState.working: Icons.work_rounded,
        WorkState.onLunch: Icons.lunch_dining_rounded,
        WorkState.onBreak: Icons.coffee_rounded,
        WorkState.onFieldWork: Icons.directions_car_rounded,
        WorkState.checkedOut: Icons.check_circle_rounded,
      }[_workState]!;

  void _log(
    String label,
    DateTime t,
    String iconKey,
    Color color, {
    String? sub,
    String? badge,
    Color? badgeColor,
  }) {
    _timeline.insert(
      0,
      TimelineEntry(
        label: label,
        subLabel: sub,
        time: t,
        iconKey: iconKey,
        color: color,
        badge: badge,
        badgeColor: badgeColor,
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TIME EVALUATION
  // ─────────────────────────────────────────────────────────────────────────

  String? _evaluateCheckIn(DateTime t) {
    final current = t.hour * 60 + t.minute;
    final officeIn =
        _userCtrl.expectedInHour.value * 60 + _userCtrl.expectedInMin.value;
    final graceIn =
        _userCtrl.graceInHour.value * 60 + _userCtrl.graceInMin.value;
    if (current < officeIn) return 'early';
    if (current > graceIn) return 'late';
    return null;
  }

  String? _evaluateCheckOut(DateTime t) {
    final current = t.hour * 60 + t.minute;
    final officeOut =
        _userCtrl.expectedOutHour.value * 60 + _userCtrl.expectedOutMin.value;
    final graceOut =
        _userCtrl.graceOutHour.value * 60 + _userCtrl.graceOutMin.value;
    if (current >= graceOut) return 'overtime';
    if (current < officeOut) return 'earlyexit';
    return null;
  }

  String? get _pendingCheckInEval => _evaluateCheckIn(DateTime.now());
  String? get _pendingCheckOutEval => _evaluateCheckOut(DateTime.now());

  String _statusLabelForPrint(String status) {
    switch (status) {
      case 'late':
        return 'Late Arrival';
      case 'early':
        return 'Early Login';
      case 'overtime':
        return 'Overtime';
      case 'early_exit':
        return 'Early Exit';
      default:
        return 'On Time';
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // POPUPS
  // ─────────────────────────────────────────────────────────────────────────

  void _showLatePopup() => showCustomAlertDialog(
    context: context,
    icon: Icons.schedule_rounded,
    iconColor: const Color(0xFFE53935),
    title: 'Late Arrival Noted',
    message:
        'You have checked in after the scheduled office hours (${_userCtrl.officeInTime.value}). Your attendance has been marked accordingly. Please ensure timely arrival to maintain punctuality records.',
    badgeLabel: 'LATE',
    badgeColor: const Color(0xFFE53935),
  );

  void _showEarlyLoginPopup() => showCustomAlertDialog(
    context: context,
    icon: Icons.wb_sunny_rounded,
    iconColor: const Color(0xFF43A047),
    title: 'Early Check-In Recorded',
    message:
        'You have arrived before the official office start time (${_userCtrl.officeInTime.value}). Your early login has been recorded. Thank you for your dedication and commitment.',
    badgeLabel: 'EARLY LOGIN',
    badgeColor: const Color(0xFF43A047),
  );

  void _showOvertimePopup() => showCustomAlertDialog(
    context: context,
    icon: Icons.nightlight_round,
    iconColor: const Color(0xFF7B1FA2),
    title: 'Overtime Recorded',
    message:
        'You are checking out after ${_userCtrl.officeOutTime.value}. Your extended working hours have been logged as overtime. We appreciate your extra effort and dedication to the organisation.',
    badgeLabel: 'OVERTIME',
    badgeColor: const Color(0xFF7B1FA2),
  );

  void _showEarlyExitPopup() => showCustomAlertDialog(
    context: context,
    icon: Icons.exit_to_app_rounded,
    iconColor: const Color(0xFFF57C00),
    title: 'Early Departure Noted',
    message:
        'You are checking out before the scheduled office hours (${_userCtrl.officeOutTime.value}). Your early departure has been recorded.',
    badgeLabel: 'EARLY EXIT',
    badgeColor: const Color(0xFFF57C00),
  );

  // ─────────────────────────────────────────────────────────────────────────
  // VALIDATION
  // ─────────────────────────────────────────────────────────────────────────

  /// Late check-in: reason type chuno AUR reason likho (official + personal
  /// dono ke liye min. 20 characters, spaces ginti me nahi).
  bool _validateCheckInReason() {
    if (_pendingCheckInEval != 'late') return true;

    if (_lateCheckInType == null) {
      showInfoSnackBar(
        context,
        'Please select a reason type for late arrival.',
        const Color(0xFFE53935),
      );
      return false;
    }

    final chars = _charCountNoSpaces(_checkInReasonCtrl.text);
    if (chars < 20) {
      setState(
        () =>
            _checkInReasonError =
                'Reason must be at least 20 characters (spaces not counted). Current: $chars',
      );
      return false;
    }

    return true;
  }

  /// Early exit: reason type chuno AUR reason likho (official + personal
  /// dono ke liye min. 20 characters, spaces ginti me nahi).
  bool _validateCheckOutReason() {
    if (_pendingCheckOutEval != 'earlyexit') return true;

    if (_earlyExitType == null) {
      showInfoSnackBar(
        context,
        'Please select a reason type for early exit.',
        const Color(0xFFF57C00),
      );
      return false;
    }

    final chars = _charCountNoSpaces(_checkOutReasonCtrl.text);
    if (chars < 20) {
      setState(
        () =>
            _checkOutReasonError =
                'Reason must be at least 20 characters (spaces not counted). Current: $chars',
      );
      return false;
    }

    return true;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ACTIONS
  // ─────────────────────────────────────────────────────────────────────────

  void _checkIn() async {
    if (!_validateCheckInReason() || _locationLoading) return;
    HapticFeedback.mediumImpact();
    setState(() => _locationLoading = true);

    final position = await _getLocationOrShowError(onRetry: _checkIn);
    if (position == null) {
      setState(() => _locationLoading = false);
      return;
    }

    final n = DateTime.now();
    final eval = _evaluateCheckIn(n);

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
          "reason": _checkInReasonCtrl.text.trim(),
          "checkin_type": _lateCheckInType,
          "status": eval ?? "on_time",
          "office_lat": _userCtrl.officeLat.value,
          "office_lng": _userCtrl.officeLng.value,
        },
      );
    } catch (_) {}

    /// ✅ CHECK IF USER IS INSIDE OFFICE
    final officeLat = _userCtrl.officeLat.value;
    final officeLng = _userCtrl.officeLng.value;

    final bool isInsideOffice = _isInsideOffice(
      position.latitude,
      position.longitude,
      officeLat,
      officeLng,
    );

    ///  LATE ARRIVAL API
    if (eval == 'late') {
      try {
        await ApiHelper.insertNotification({
          "late_arrival": "1",
          "late_reason_type": _lateCheckInType ?? "personal",
          "emp_id": _userCtrl.empId.value.toString(),
          "office_id": _userCtrl.officeId.value.toString(),
          "attendance_date": _todayStr(),
        });
      } catch (e) {
        print("Late arrival API Error: $e");
      }
    }

    /// ✅ OUTSIDE OFFICE CHECK-IN API
    if (!isInsideOffice) {
      try {
        await ApiHelper.insertNotification({
          "outside_checkin": "1",
          "emp_id": _userCtrl.empId.value.toString(),
          "office_id": _userCtrl.officeId.value.toString(),
          "attendance_date": _todayStr(),
        });

        print("Outside office check-in notification sent");
      } catch (e) {
        print("Outside check-in API Error: $e");
      }
    }

    setState(() {
      _checkInTime = n;
      _checkInLat = position.latitude;
      _checkInLng = position.longitude;
      _workState = WorkState.working;
      _locationLoading = false;
      _checkInReasonError = null;
      _openSection = null; // check-in ke baad sab sections band
    });
    _log(
      'Checked In',
      n,
      'check_in',
      AppColors.success,
      sub:
          eval == 'late'
              ? 'Late arrival — after ${_userCtrl.officeInTime.value}'
              : eval == 'early'
              ? 'Early login — before ${_userCtrl.officeInTime.value}'
              : null,
      badge:
          eval == 'late'
              ? 'LATE'
              : eval == 'early'
              ? 'EARLY LOGIN'
              : null,
      badgeColor:
          eval == 'late'
              ? const Color(0xFFE53935)
              : eval == 'early'
              ? const Color(0xFF43A047)
              : null,
    );
    _saveAttendance();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (eval == 'late') _showLatePopup();
    });
  }

  void _goLunch() async {
    if (_lunchOutLocationLoading) return;
    HapticFeedback.mediumImpact();
    setState(() => _lunchOutLocationLoading = true);
    final position = await _getLocationOrShowError(onRetry: _goLunch);
    if (position == null) {
      setState(() => _lunchOutLocationLoading = false);
      return;
    }
    final n = DateTime.now();
    setState(() {
      _lunchSession = LunchSession(
        outTime: n,
        outLat: position.latitude,
        outLng: position.longitude,
      );
      _workState = WorkState.onLunch;
      _lunchOutLocationLoading = false;
    });
    _log('Went for Lunch', n, 'lunch', AppColors.warning);
    _saveAttendance();
  }

  void _returnLunch() async {
    if (_lunchReturnLocationLoading) return;
    HapticFeedback.mediumImpact();
    setState(() => _lunchReturnLocationLoading = true);
    final position = await _getLocationOrShowError(onRetry: _returnLunch);
    if (position == null) {
      setState(() => _lunchReturnLocationLoading = false);
      return;
    }
    final n = DateTime.now();

    /// ✅ CALCULATE LUNCH DURATION
    final lunchDuration = n.difference(_lunchSession!.outTime);

    final int totalMinutes = lunchDuration.inMinutes;

    /// ✅ CALL LUNCH BREAK API
    try {
      await ApiHelper.insertNotification({
        "lunch_duration": "$totalMinutes",
        "emp_id": _userCtrl.empId.value.toString(),
        "office_id": _userCtrl.officeId.value.toString(),
        "attendance_date": _todayStr(),
      });

      print(totalMinutes);

      print("Lunch break duration notification sent");
    } catch (e) {
      print("Lunch break API Error: $e");
    }
    setState(() {
      _lunchSession!.returnTime = n;
      _lunchSession!.returnLat = position.latitude;
      _lunchSession!.returnLng = position.longitude;
      _workState = WorkState.working;
      _lunchReturnLocationLoading = false;
    });
    _log(
      'Returned from Lunch',
      n,
      'lunch_return',
      AppColors.warning,
      sub: _fmtDur(_lunchSession!.duration),
    );
    _saveAttendance();
  }

  void _startBreak() async {
    final r = _breakReasonCtrl.text.trim();
    if (r.isEmpty) {
      showInfoSnackBar(
        context,
        'Please enter a reason for the break.',
        AppColors.secondary,
      );
      return;
    }
    if (_breakStartLocationLoading) return;
    HapticFeedback.mediumImpact();
    setState(() => _breakStartLocationLoading = true);
    final position = await _getLocationOrShowError(onRetry: _startBreak);
    if (position == null) {
      setState(() => _breakStartLocationLoading = false);
      return;
    }
    final n = DateTime.now();
    setState(() {
      _breakSessions.add(
        BreakSession(
          startTime: n,
          reason: r,
          startLat: position.latitude,
          startLng: position.longitude,
        ),
      );
      _workState = WorkState.onBreak;
      _breakReasonCtrl.clear();
      _breakStartLocationLoading = false;
    });
    _log('Break Started', n, 'break_start', AppColors.secondary, sub: r);
    _saveAttendance();
  }

  void _endBreak() async {
    if (_breakEndLocationLoading) return;

    HapticFeedback.mediumImpact();

    setState(() => _breakEndLocationLoading = true);

    final position = await _getLocationOrShowError(onRetry: _endBreak);

    if (position == null) {
      setState(() => _breakEndLocationLoading = false);
      return;
    }

    final n = DateTime.now();

    /// ✅ CURRENT BREAK
    final currentBreak = _breakSessions.last;

    /// ✅ CALCULATE BREAK DURATION
    final breakDuration = n.difference(currentBreak.startTime);

    final int totalMinutes = breakDuration.inMinutes;

    /// ✅ SEND PERSONAL BREAK API
    try {
      await ApiHelper.insertNotification({
        "break_duration": "$totalMinutes",
        "emp_id": _userCtrl.empId.value.toString(),
        "office_id": _userCtrl.officeId.value.toString(),
        "attendance_date": _todayStr(),
      });

      print("Personal break duration notification sent");
    } catch (e) {
      print("Personal break API Error: $e");
    }

    setState(() {
      currentBreak.endTime = n;
      currentBreak.endLat = position.latitude;
      currentBreak.endLng = position.longitude;

      _workState = WorkState.working;
      _breakEndLocationLoading = false;
    });

    _log(
      'Break Ended',
      n,
      'break_end',
      AppColors.secondary,
      sub: _fmtDur(currentBreak.duration),
    );

    _saveAttendance();
  }

  void _goField() async {
    final r = _fieldReasonCtrl.text.trim();
    if (r.isEmpty) {
      showInfoSnackBar(
        context,
        'Please enter a reason / location',
        AppColors.tertiary,
      );
      return;
    }
    if (_fieldOutLocationLoading) return;
    HapticFeedback.mediumImpact();
    setState(() => _fieldOutLocationLoading = true);
    final position = await _getLocationOrShowError(onRetry: _goField);
    if (position == null) {
      setState(() => _fieldOutLocationLoading = false);
      return;
    }
    final n = DateTime.now();
    setState(() {
      _fieldSessions.add(
        FieldSession(
          outTime: n,
          reason: r,
          outLat: position.latitude,
          outLng: position.longitude,
        ),
      );
      _workState = WorkState.onFieldWork;
      _fieldReasonCtrl.clear();
      _fieldOutLocationLoading = false;
    });
    _log(
      'Left for Outside Office Work',
      n,
      'field_out',
      AppColors.tertiary,
      sub: r,
    );
    _saveAttendance();
  }

  void _returnField() async {
    if (_fieldReturnLocationLoading) return;
    HapticFeedback.mediumImpact();
    setState(() => _fieldReturnLocationLoading = true);
    final position = await _getLocationOrShowError(onRetry: _returnField);
    if (position == null) {
      setState(() => _fieldReturnLocationLoading = false);
      return;
    }
    final n = DateTime.now();
    setState(() {
      _fieldSessions.last.returnTime = n;
      _fieldSessions.last.returnLat = position.latitude;
      _fieldSessions.last.returnLng = position.longitude;
      _workState = WorkState.working;
      _fieldReturnLocationLoading = false;
    });
    _log(
      'Returned from Outside Office Work',
      n,
      'field_return',
      AppColors.tertiary,
      sub: _fmtDur(_fieldSessions.last.duration),
    );
    _saveAttendance();
  }

  bool _blockedByOpenVisit() {
    final open = TourSection.openVisit(_tour);
    if (open == null) return false;
    showInfoSnackBar(
      context,
      'Pehle "$open" se Leave karo, fir checkout karo.',
      AppColors.warning,
    );
    return true;
  }

  void _checkOut() async {
    if (_blockedByOpenVisit()) return;
    if (!_validateCheckOutReason() || _checkOutLocationLoading) return;
    HapticFeedback.mediumImpact();
    setState(() => _checkOutLocationLoading = true);
    final position = await _getLocationOrShowError(onRetry: _checkOut);
    if (position == null) {
      setState(() => _checkOutLocationLoading = false);
      return;
    }
    final n = DateTime.now();

    ///  CALCULATE DUTY DURATION
    final dutyDuration = n.difference(_checkInTime!);

    final int totalMinutes = dutyDuration.inMinutes;

    ///  SEND DUTY DURATION API
    try {
      await ApiHelper.insertNotification({
        "duty_duration": "$totalMinutes",
        "emp_id": _userCtrl.empId.value.toString(),
        "office_id": _userCtrl.officeId.value.toString(),
        "attendance_date": _todayStr(),
      });

      print("Duty duration notification sent");
    } catch (e) {
      print("Duty duration API Error: $e");
    }

    final eval = _evaluateCheckOut(n);

    ///  EARLY CHECKOUT API
    if (eval == 'earlyexit') {
      try {
        await ApiHelper.insertNotification({
          "early_exit_flag": "1",
          "early_reason_type": _earlyExitType ?? "personal",
          "emp_id": _userCtrl.empId.value.toString(),
          "office_id": _userCtrl.officeId.value.toString(),
          "attendance_date": _todayStr(),
        });

        print("Early checkout notification sent");
      } catch (e) {
        print("Early checkout API Error: $e");
      }
    }

    setState(() {
      _checkOutTime = n;
      _checkOutLat = position.latitude;
      _checkOutLng = position.longitude;
      _workState = WorkState.checkedOut;
      _checkOutLocationLoading = false;
      _checkOutReasonError = null;
    });
    _log('Checked Out', n, 'check_out', AppColors.primary);
    await _saveAttendance();

    final payload = await _buildPayload();
    _printJson('CHECKOUT PAYLOAD', payload);

    bool isSaved = false;
    try {
      final res = await ApiHelper.saveAttendance(payload);
      _printJson('CHECKOUT RESPONSE', res);
      isSaved = res["status"] == 1;
      if (!isSaved) {
        await _saveToLocalDB(payload);
        isSaved = true;
        debugPrint('Server ne save nahi kiya, local DB me save hua');
      }
    } catch (e, st) {
      debugPrint('CHECKOUT API ERROR: $e\n$st');
      await _saveToLocalDB(payload);
      isSaved = true;
      debugPrint('Local DB me save hua');
    }
    if (isSaved) await UserSession.clearAttendanceData();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (eval == 'earlyexit') {
        _showEarlyExitPopup();
      }
    });
  }

  /// JSON ko readable format me print karta hai (nested JSON strings bhi)
  void _printJson(String title, dynamic data) {
    dynamic expand(dynamic v) {
      if (v is Map) return v.map((k, val) => MapEntry('$k', expand(val)));
      if (v is List) return v.map(expand).toList();
      if (v is String && (v.startsWith('{') || v.startsWith('['))) {
        try {
          return expand(jsonDecode(v));
        } catch (_) {}
      }
      return v;
    }

    debugPrint('════════ $title ════════');
    try {
      const encoder = JsonEncoder.withIndent('  ');
      // line by line print, taaki logcat me output cut na ho
      encoder.convert(expand(data)).split('\n').forEach(debugPrint);
    } catch (_) {
      debugPrint('$data');
    }
    debugPrint('════════ END $title ════════');
  }

  void _showCheckoutDialog() {
    if (_blockedByOpenVisit()) return;
    if (!_validateCheckOutReason()) return;
    showDialog(
      context: context,
      builder:
          (_) => ConfirmDialog(
            icon: Icons.logout_rounded,
            iconColor: AppColors.primary,
            title: 'Leave Office?',
            message:
                'You\'ve worked ${_fmtDur(_workingHours())} today.\nAre you sure you want to check out?',
            confirmLabel: 'Check Out',
            onConfirm: _checkOut,
          ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // PAYLOAD BUILDERS
  // ─────────────────────────────────────────────────────────────────────────

  double _calculateDistance(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double earthRadius = 6371; // KM

    double dLat = _degToRad(lat2 - lat1);
    double dLon = _degToRad(lon2 - lon1);

    double a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_degToRad(lat1)) *
            cos(_degToRad(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);

    double c = 2 * atan2(sqrt(a), sqrt(1 - a));

    return earthRadius * c;
  }

  double _degToRad(double deg) {
    return deg * (pi / 180);
  }

  bool _isInsideOffice(
    double? userLat,
    double? userLng,
    double? officeLat,
    double? officeLng,
  ) {
    if (userLat == null ||
        userLng == null ||
        officeLat == null ||
        officeLng == null) {
      return false;
    }

    final distance = _calculateDistance(userLat, userLng, officeLat, officeLng);

    return distance <= 0.05; // 50 meters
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

  Future<Map<String, dynamic>> _buildCommonPayload({
    required Map<String, dynamic> data,
    required String empId,
    required String officeId,
    required String deviceId,
    Map<String, dynamic>? summary,
    bool includeStatus = false,
  }) async {
    String checkInStatus = "on_time", checkOutStatus = "on_time";

    if (includeStatus) {
      if (data['checkInTime'] != null) {
        final eval = _evaluateCheckIn(DateTime.parse(data['checkInTime']));
        if (eval == 'late') checkInStatus = "late";
        if (eval == 'early') checkInStatus = "early";
      }
      if (data['checkOutTime'] != null) {
        final eval = _evaluateCheckOut(DateTime.parse(data['checkOutTime']));
        if (eval == 'overtime') checkOutStatus = "overtime";
        if (eval == 'earlyexit') checkOutStatus = "early_exit";
      }
    }

    /// ✅ SAFETY WRAPPER
    String safe(dynamic v) {
      if (v == null) return "";
      if (v is String && v.trim().isEmpty) return "";
      return v.toString();
    }

    /// ✅ SAFE SPLIT
    Map<String, String>? safeSplit(dynamic iso) {
      if (iso == null) return null;
      try {
        final dt = DateTime.parse(iso);
        return {
          "date":
              "${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}",
          "time":
              "${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}",
        };
      } catch (_) {
        return null;
      }
    }

    final officeLat = _userCtrl.officeLat.value;
    final officeLng = _userCtrl.officeLng.value;

    bool isInsideCheckIn = _isInsideOffice(
      data['checkInLat'],
      data['checkInLng'],
      officeLat,
      officeLng,
    );

    bool isInsideCheckOut = _isInsideOffice(
      data['checkOutLat'],
      data['checkOutLng'],
      officeLat,
      officeLng,
    );

    /// ✅ CHECK-IN
    final checkInTimeMap = safeSplit(data['checkInTime']);
    final checkInLocationName = await _resolveLocation(
      (data['checkInLat'] as num?)?.toDouble(),
      (data['checkInLng'] as num?)?.toDouble(),
    );

    final checkIn = {
      "time": safe(checkInTimeMap?['time']),
      "type": "login",
      "lat": safe(data['checkInLat']),
      "lng": safe(data['checkInLng']),
      "location": isInsideCheckIn ? "Office" : "Outside",
      "login_lat_lng_location_name": checkInLocationName,
      "reason": safe(data['checkInReason']),
      "checkin_type": safe(data['lateCheckInType']),
      if (includeStatus) "status": checkInStatus,
      if (includeStatus) "status_label": _statusLabelForPrint(checkInStatus),
    };

    /// ✅ CHECK-OUT
    final checkOutTimeMap = safeSplit(data['checkOutTime']);
    final checkOutLocationName = await _resolveLocation(
      (data['checkOutLat'] as num?)?.toDouble(),
      (data['checkOutLng'] as num?)?.toDouble(),
    );

    final checkOut = {
      "time": safe(checkOutTimeMap?['time']),
      "type": "logout",
      "lat": safe(data['checkOutLat']),
      "lng": safe(data['checkOutLng']),
      "location": isInsideCheckOut ? "Office" : "Outside",
      "logout_lat_lng_location_name": checkOutLocationName,
      if (TourSection.idsOf(data['tour']).isNotEmpty)
        "tour_end_date": safe(checkOutTimeMap?['date']),
      "checkout_type": safe(data['earlyExitType']),
      "reason": safe(data['checkOutReason']),
      if (includeStatus) "status": checkOutStatus,
      if (includeStatus) "status_label": _statusLabelForPrint(checkOutStatus),
    };

    /// ✅ LUNCH
    String lunchInLocationName = "";
    String lunchOutLocationName = "";

    if (data['lunchSession'] != null) {
      final session = data['lunchSession'];
      lunchInLocationName = await _resolveLocation(
        (session['outLat'] as num?)?.toDouble(),
        (session['outLng'] as num?)?.toDouble(),
      );
      lunchOutLocationName = await _resolveLocation(
        (session['returnLat'] as num?)?.toDouble(),
        (session['returnLng'] as num?)?.toDouble(),
      );
    }

    final lunchList =
        data['lunchSession'] != null
            ? [
              () {
                final session = data['lunchSession'];
                final inMap = safeSplit(session['outTime']);
                final outMap = safeSplit(session['returnTime']);
                final lunchInside = _isInsideOffice(
                  (session['outLat'] as num?)?.toDouble(),
                  (session['outLng'] as num?)?.toDouble(),
                  officeLat,
                  officeLng,
                );
                final lunchReturnInside = _isInsideOffice(
                  (session['returnLat'] as num?)?.toDouble(),
                  (session['returnLng'] as num?)?.toDouble(),
                  officeLat,
                  officeLng,
                );
                return {
                  "in_time": safe(inMap?['time']),
                  "out_time": safe(outMap?['time']),
                  "in_lat": safe(session['outLat']),
                  "in_lng": safe(session['outLng']),
                  "out_lat": safe(session['returnLat']),
                  "out_lng": safe(session['returnLng']),
                  "lunch_in_location": lunchInside ? "Office" : "Outside",
                  "lunch_out_location":
                      lunchReturnInside ? "Office" : "Outside",
                  "lunch_in_lat_lng_location_name": lunchInLocationName,
                  "lunch_out_lat_lng_location_name": lunchOutLocationName,
                  "reason": "Lunch Session",
                  "lunch_type": "personal",
                };
              }(),
            ]
            : [];

    /// ✅ BREAKS
    final rawBreaks = (data['breakSessions'] as List? ?? []);

    final breakStartNames = await Future.wait(
      rawBreaks.map(
        (b) => _resolveLocation(
          (b['startLat'] as num?)?.toDouble(),
          (b['startLng'] as num?)?.toDouble(),
        ),
      ),
    );

    final breakEndNames = await Future.wait(
      rawBreaks.map(
        (b) => _resolveLocation(
          (b['endLat'] as num?)?.toDouble(),
          (b['endLng'] as num?)?.toDouble(),
        ),
      ),
    );

    final breakList =
        rawBreaks.asMap().entries.map((entry) {
          final i = entry.key;
          final b = entry.value;
          final inMap = safeSplit(b['startTime']);
          final outMap = safeSplit(b['endTime']);
          final breakStartInside = _isInsideOffice(
            (b['startLat'] as num?)?.toDouble(),
            (b['startLng'] as num?)?.toDouble(),
            officeLat,
            officeLng,
          );
          final breakEndInside = _isInsideOffice(
            (b['endLat'] as num?)?.toDouble(),
            (b['endLng'] as num?)?.toDouble(),
            officeLat,
            officeLng,
          );
          return {
            "in_time": safe(inMap?['time']),
            "out_time": safe(outMap?['time']),
            "in_lat": safe(b['startLat']),
            "in_lng": safe(b['startLng']),
            "out_lat": safe(b['endLat']),
            "out_lng": safe(b['endLng']),
            "break_in_location": breakStartInside ? "Office" : "Outside",
            "break_out_location": breakEndInside ? "Office" : "Outside",
            "break_in_lat_lng_location_name": breakStartNames[i],
            "break_out_lat_lng_location_name": breakEndNames[i],
            "reason": safe(b['reason']),
          };
        }).toList();

    /// ✅ FIELD
    final rawField = (data['fieldSessions'] as List? ?? []);

    final fieldOutNames = await Future.wait(
      rawField.map(
        (f) => _resolveLocation(
          (f['outLat'] as num?)?.toDouble(),
          (f['outLng'] as num?)?.toDouble(),
        ),
      ),
    );
    final fieldReturnNames = await Future.wait(
      rawField.map(
        (f) => _resolveLocation(
          (f['returnLat'] as num?)?.toDouble(),
          (f['returnLng'] as num?)?.toDouble(),
        ),
      ),
    );

    final fieldList =
        rawField.asMap().entries.map((entry) {
          final i = entry.key;
          final f = entry.value;
          final inMap = safeSplit(f['outTime']);
          final outMap = safeSplit(f['returnTime']);
          final fieldOutInside = _isInsideOffice(
            (f['outLat'] as num?)?.toDouble(),
            (f['outLng'] as num?)?.toDouble(),
            officeLat,
            officeLng,
          );
          final fieldReturnInside = _isInsideOffice(
            (f['returnLat'] as num?)?.toDouble(),
            (f['returnLng'] as num?)?.toDouble(),
            officeLat,
            officeLng,
          );
          return {
            "office_name": safe(f['officeName']),
            "office_in_time": safe(inMap?['time']),
            "office_out_time": safe(outMap?['time']),
            "office_in_lat": f['outLat'],
            "office_in_lng": f['outLng'],
            "office_out_lat": f['returnLat'],
            "office_out_lng": f['returnLng'],
            "office_in_location": fieldOutInside ? "Office" : "Outside",
            "office_out_location": fieldReturnInside ? "Office" : "Outside",
            "office_in_lat_lng_location_name": fieldOutNames[i],
            "office_out_lat_lng_location_name": fieldReturnNames[i],
            "reason": safe(f['reason']),
          };
        }).toList();

    /// ✅ SAFE DURATIONS
    Duration duty = Duration.zero;
    if (data['checkInTime'] != null && data['checkOutTime'] != null) {
      try {
        duty = DateTime.parse(
          data['checkOutTime'],
        ).difference(DateTime.parse(data['checkInTime']));
      } catch (_) {}
    }

    Duration lunchDur = Duration.zero;
    if (data['lunchSession'] != null &&
        data['lunchSession']['outTime'] != null) {
      try {
        lunchDur = DateTime.parse(
          data['lunchSession']['returnTime'] ?? data['checkOutTime'],
        ).difference(DateTime.parse(data['lunchSession']['outTime']));
      } catch (_) {}
    }

    Duration breakDur = Duration.zero;
    for (var b in (data['breakSessions'] ?? [])) {
      if (b['startTime'] != null) {
        try {
          breakDur += DateTime.parse(
            b['endTime'] ?? data['checkOutTime'],
          ).difference(DateTime.parse(b['startTime']));
        } catch (_) {}
      }
    }

    Duration fieldDur = Duration.zero;
    for (var f in (data['fieldSessions'] ?? [])) {
      if (f['outTime'] != null) {
        try {
          fieldDur += DateTime.parse(
            f['returnTime'] ?? data['checkOutTime'],
          ).difference(DateTime.parse(f['outTime']));
        } catch (_) {}
      }
    }

    String formatDuration(Duration d) {
      String two(int n) => n.toString().padLeft(2, '0');
      return "${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}";
    }

    return {
      "unique_id": safe(data['unique_id']),
      "emp_id": safe(empId),
      "office_id": safe(officeId),
      "attendance_date": safe(data['sessionDate']),
      "device_id": safe(deviceId),
      "check_in": jsonEncode(checkIn),
      "check_out": jsonEncode(checkOut),
      "lunch": jsonEncode(lunchList),
      "breaks": jsonEncode(breakList),
      "field_office_visit": jsonEncode(fieldList),
      "summary": jsonEncode(summary ?? {}),
      "duty_duration": formatDuration(duty),
      "lunch_duration": formatDuration(lunchDur),
      "break_duration": formatDuration(breakDur),
      "field_office_duration": formatDuration(fieldDur),
      "late_flag": checkInStatus == "late" ? 1 : 0,
      "early_exit_flag": checkOutStatus == "early_exit" ? 1 : 0,
      ...await TourSection.payloadFields(data['tour'], _resolveLocation),
    };
  }

  Future<Map<String, dynamic>> _buildPayloadFromData(
    Map<String, dynamic> data,
  ) async {
    final empId = _userCtrl.empId.value;
    final officeId = _userCtrl.officeId.value;
    final deviceId = await DeviceService.getDeviceId();

    return _buildCommonPayload(
      data: data,
      empId: empId,
      officeId: officeId,
      deviceId: deviceId,
      summary: {"type": "stale_sync"},
      includeStatus: false,
    );
  }

  Future<Map<String, dynamic>> _buildPayload() async {
    final empId = _userCtrl.empId.value;
    final officeId = _userCtrl.officeId.value;
    final deviceId = await DeviceService.getDeviceId();
    final data = await UserSession.getAttendanceData();

    if (data == null) throw Exception("No attendance data found");

    return _buildCommonPayload(
      data: data,
      empId: empId,
      officeId: officeId,
      deviceId: deviceId,
      summary: {"net_worked": _fmtDur(_workingHours())},
      includeStatus: true,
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
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Please wait',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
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
          title: 'Submit Attendance',
          backgroundColor: AppColors.primary,
          officeInTime: _userCtrl.officeInTime.value,
          officeOutTime: _userCtrl.officeOutTime.value,
        ),
        body: CustomScrollView(
          controller: _scrollCtrl,
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _buildHeader()),
            SliverToBoxAdapter(child: _buildProgress()),
            if (_workState != WorkState.checkedOut)
              SliverToBoxAdapter(
                child: KeyedSubtree(
                  key: _sectionKeys['checkin'],
                  child: _buildCheckinCard(),
                ),
              ),
            if (_checkInTime != null && _workState != WorkState.checkedOut) ...[
              SliverToBoxAdapter(child: _buildSectionHint()),
              SliverToBoxAdapter(
                key: const ValueKey('tour-section'),
                child: KeyedSubtree(
                  key: _sectionKeys['tour'],
                  child: TourSection(
                    value: _tour,
                    expanded: _openSection == 'tour',
                    onToggle: () => _toggleSection('tour'),
                    onAvailabilityChanged: (v) {
                      if (v != _tourAvailable && mounted) {
                        setState(() => _tourAvailable = v);
                      }
                    },
                    onChanged: (v) {
                      setState(() => _tour = v);
                      _saveAttendance();
                    },
                  ),
                ),
              ),
              // Tour select hone par Lunch section nahi dikhta
              if (_showLunchSection)
                SliverToBoxAdapter(
                  child: KeyedSubtree(
                    key: _sectionKeys['lunch'],
                    child: _buildLunchCard(),
                  ),
                ),
              SliverToBoxAdapter(
                child: KeyedSubtree(
                  key: _sectionKeys['field'],
                  child: _buildFieldCard(),
                ),
              ),
              SliverToBoxAdapter(
                child: KeyedSubtree(
                  key: _sectionKeys['checkout'],
                  child: _buildCheckoutCard(),
                ),
              ),
            ],
            if (_workState == WorkState.checkedOut)
              SliverToBoxAdapter(
                child: DayCompleteCard(
                  checkInTime: _fmtTime(_checkInTime),
                  checkOutTime: _fmtTime(_checkOutTime),
                  netWorked: _fmtDur(_workingHours()),
                  onNewDay: _showNewDayDialog,
                ),
              ),
            if (_checkInTime != null) ...[
              if (_fullTimeline().isNotEmpty)
                SliverToBoxAdapter(
                  child: ActivityTimeline(
                    entries: _fullTimeline(),
                    expanded: _timelineExpanded,
                    fmtDateTime: _fmtDateTime,
                    onToggle: () {
                      setState(() => _timelineExpanded = !_timelineExpanded);
                      if (_workState != WorkState.checkedOut) _saveAttendance();
                    },
                  ),
                ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      );
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DAILY PROGRESS (names = section names)
  // ─────────────────────────────────────────────────────────────────────────

  /// Har step ka naam bilkul section ke title jaisa hai.
  /// Jitne section neeche dikhte hain, utne hi steps yahan dikhte hain.
  ///  • done   = section sach me complete hua
  ///  • active = section chal raha hai (lunch / outside trip / tour in progress)
  List<
    ({
      String key,
      String title,
      IconData icon,
      Color color,
      bool done,
      bool active,
    })
  >
  _stepDefs() {
    final curTour = TourSection.currentTourId(_tour);
    final showTourStep = _tourAvailable || curTour != null;
    final lunchActive = _lunchSession?.isActive ?? false;
    final fieldActive =
        _fieldSessions.isNotEmpty && _fieldSessions.last.isActive;

    return [
      (
        key: 'checkin',
        title: 'Office Entry',
        icon: Icons.login_rounded,
        color: AppColors.success,
        done: _checkInTime != null,
        active: false,
      ),
      if (showTourStep)
        (
          key: 'tour',
          title: 'Tour',
          icon: Icons.confirmation_number_rounded,
          color: AppColors.primary,
          done: curTour != null && TourSection.isTourDone(_tour, curTour),
          active: curTour != null && TourSection.isLocked(_tour),
        ),
      if (_showLunchSection)
        (
          key: 'lunch',
          title: 'Lunch Break',
          icon: Icons.lunch_dining_rounded,
          color: AppColors.warning,
          done: _lunchSession != null && !lunchActive,
          active: lunchActive,
        ),
      (
        key: 'field',
        title: 'Outside Office Work',
        icon: Icons.directions_car_rounded,
        color: AppColors.tertiary,
        done: _fieldSessions.isNotEmpty && !fieldActive,
        active: fieldActive,
      ),
      (
        key: 'checkout',
        title: 'Go Home',
        icon: Icons.logout_rounded,
        color: AppColors.primary,
        done: _checkOutTime != null,
        active: false,
      ),
    ];
  }

  /// Chhota aur simple Daily Progress (har step apni asli state dikhata hai):
  ///  ✔ green      = section complete
  ///  ● NOW        = user ne ye section khola hua hai (ya abhi yahin hai)
  ///  ● ACTIVE     = chal raha hai (lunch / outside trip / tour)
  ///  ○ grey       = abhi baaki hai
  Widget _buildProgress() {
    final defs = _stepDefs();
    final doneCount = defs.where((d) => d.done).length;

    // NOW = jo section khula hai; warna jo chal raha hai; warna pehla pending
    String? nowKey;
    if (_openSection != null && defs.any((d) => d.key == _openSection)) {
      nowKey = _openSection;
    }
    if (nowKey == null) {
      for (final d in defs) {
        if (d.active) {
          nowKey = d.key;
          break;
        }
      }
    }
    if (nowKey == null) {
      for (final d in defs) {
        if (!d.done) {
          nowKey = d.key;
          break;
        }
      }
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                const Text(
                  'Daily Progress',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                Text(
                  '$doneCount/${defs.length} done',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < defs.length; i++)
                Expanded(
                  child: _progressStep(
                    defs[i],
                    isNow: defs[i].key == nowKey,
                    isFirst: i == 0,
                    isLast: i == defs.length - 1,
                    leftLit: i > 0 && defs[i - 1].done,
                    rightLit: defs[i].done,
                    onTap: () => _openAndScrollTo(defs[i].key),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _progressStep(
    ({
      String key,
      String title,
      IconData icon,
      Color color,
      bool done,
      bool active,
    })
    step, {
    required bool isNow,
    required bool isFirst,
    required bool isLast,
    required bool leftLit,
    required bool rightLit,
    required VoidCallback onTap,
  }) {
    final lit = AppColors.success;
    final grey = AppColors.outline;
    final isDone = step.done;
    final isActive = step.active;

    Widget circle;
    if (isDone) {
      circle = Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: lit,
          shape: BoxShape.circle,
          boxShadow:
              isNow
                  ? [
                    BoxShadow(
                      color: lit.withOpacity(0.3),
                      spreadRadius: 3,
                      blurRadius: 0,
                    ),
                  ]
                  : null,
        ),
        child: const Icon(Icons.check_rounded, color: Colors.white, size: 16),
      );
    } else if (isNow || isActive) {
      circle = ScaleTransition(
        scale: _pulseAnim,
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: step.color.withOpacity(0.15),
            shape: BoxShape.circle,
            border: Border.all(color: step.color, width: 2),
          ),
          child: Icon(step.icon, color: step.color, size: 14),
        ),
      );
    } else {
      circle = Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: grey, width: 1.6),
        ),
        child: Icon(step.icon, color: AppColors.textSecondary, size: 13),
      );
    }

    Widget line(bool show, bool on) => Expanded(
      child: Container(
        height: 2,
        color: !show ? Colors.transparent : (on ? lit : grey),
      ),
    );

    final tag = isNow ? 'NOW' : (isActive ? 'ACTIVE' : null);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        children: [
          Row(
            children: [
              line(!isFirst, leftLit),
              circle,
              line(!isLast, rightLit),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              step.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                height: 1.2,
                fontWeight:
                    isDone || isNow || isActive
                        ? FontWeight.w700
                        : FontWeight.w500,
                color:
                    isNow || isActive
                        ? step.color
                        : isDone
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
              ),
            ),
          ),
          if (tag != null) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: step.color,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                tag,
                style: const TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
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
                      backgroundImage: null,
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
                                        "|",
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
                    icon: Icons.timer_outlined,
                    label: 'Worked',
                    value: _fmtDur(_workingHours()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Chhota hint taaki user ko pata chale ki sections tap karke khulte hain.
  Widget _buildSectionHint() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Row(
        children: [
          const Icon(
            Icons.touch_app_rounded,
            size: 15,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: 6),
          const Expanded(
            child: Text(
              'Tap a step above or a section below to open it',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // CHECK-IN CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildCheckinCard() {
    final eval = _pendingCheckInEval;
    final needsLateReason = eval == 'late' && _checkInTime == null;
    final isOfficial = _lateCheckInType == 'official';

    return _AccordionCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      accent: AppColors.success,
      icon: Icons.business_rounded,
      title: 'Office Entry',
      subtitle:
          _checkInTime == null
              ? 'Start your work day'
              : 'Checked in at ${_fmtTime(_checkInTime)}',
      badgeLabel: _checkInTime != null ? 'DONE' : null,
      badgeColor: AppColors.success,
      expanded: _openSection == 'checkin',
      onToggle: () => _toggleSection('checkin'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_locationLoading)
            LocationLoadingBar(color: AppColors.success)
          else if (_checkInTime == null) ...[
            if (needsLateReason) ...[
              StatusAlertBanner(
                icon: Icons.schedule_rounded,
                color: const Color(0xFFE53935),
                label:
                    'You are arriving late (after ${_userCtrl.officeInTime.value})',
                subLabel:
                    'Please select a reason type and explain the reason before checking in',
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE53935).withOpacity(0.05),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFE53935).withOpacity(0.2),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Reason type',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _LateReasonRadio(
                      value: 'official',
                      groupValue: _lateCheckInType,
                      icon: Icons.business_center_rounded,
                      label: 'Official reason',
                      color: const Color(0xFF1565C0),
                      onChanged:
                          (v) => setState(() {
                            _lateCheckInType = v;
                            _checkInReasonError = null;
                          }),
                    ),
                    const SizedBox(height: 6),
                    _LateReasonRadio(
                      value: 'personal',
                      groupValue: _lateCheckInType,
                      icon: Icons.person_rounded,
                      label: 'Personal reason',
                      color: const Color(0xFFE53935),
                      onChanged:
                          (v) => setState(() {
                            _lateCheckInType = v;
                            _checkInReasonError = null;
                          }),
                    ),
                  ],
                ),
              ),
              // Reason field: official AUR personal dono ke liye
              if (_lateCheckInType != null) ...[
                const SizedBox(height: 10),
                ReasonFieldWithCounter(
                  controller: _checkInReasonCtrl,
                  hint:
                      isOfficial
                          ? 'Explain the official reason (min. 20 characters)'
                          : 'Explain the personal reason (min. 20 characters)',
                  color:
                      isOfficial
                          ? const Color(0xFF1565C0)
                          : const Color(0xFFE53935),
                  errorText: _checkInReasonError,
                  onChanged: (_) {
                    if (_checkInReasonError != null) {
                      setState(() => _checkInReasonError = null);
                    }
                  },
                ),
              ],
              const SizedBox(height: 12),
            ],
            PrimaryActionButton(
              label: 'Enter Office',
              icon: Icons.login_rounded,
              color: AppColors.success,
              onTap: _checkIn,
            ),
          ] else ...[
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
                      Icons.login_rounded,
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
                          'Checked In',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.success,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _fmtDateTime(_checkInTime),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            LatLngRow(
              lat: _checkInLat,
              lng: _checkInLng,
              label: 'Check-in location',
              color: AppColors.success,
            ),
          ],
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // LUNCH CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildLunchCard() {
    final isActive = _lunchSession != null && _lunchSession!.isActive;
    final isDone = _lunchSession != null && !_lunchSession!.isActive;

    return _AccordionCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      accent: AppColors.warning,
      icon: Icons.lunch_dining_rounded,
      title: 'Lunch Break',
      subtitle:
          isActive
              ? 'Currently on lunch'
              : isDone
              ? 'Lunch complete'
              : 'One-time lunch session',
      badgeLabel:
          isActive
              ? 'ACTIVE'
              : isDone
              ? 'DONE'
              : null,
      badgeColor: isActive ? AppColors.warning : AppColors.success,
      expanded: _openSection == 'lunch',
      onToggle: () => _toggleSection('lunch'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_lunchSession != null) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                DateTimeChip(
                  icon: Icons.lunch_dining_rounded,
                  label: 'Out',
                  dateTime: _lunchSession!.outTime,
                  color: AppColors.warning,
                ),
                if (_lunchSession!.returnTime != null)
                  DateTimeChip(
                    icon: Icons.keyboard_return_rounded,
                    label: 'Returned',
                    dateTime: _lunchSession!.returnTime!,
                    color: AppColors.success,
                  ),
              ],
            ),
            LatLngRow(
              lat: _lunchSession!.outLat,
              lng: _lunchSession!.outLng,
              label: 'Lunch out location',
              color: AppColors.warning,
            ),
            if (_lunchSession!.returnTime != null)
              LatLngRow(
                lat: _lunchSession!.returnLat,
                lng: _lunchSession!.returnLng,
                label: 'Return location',
                color: AppColors.success,
              ),
            const SizedBox(height: 12),
          ],
          if (_lunchSession == null && _workState == WorkState.working)
            _lunchOutLocationLoading
                ? LocationLoadingBar(color: AppColors.warning)
                : SecondaryActionButton(
                  label: 'Go to Lunch',
                  icon: Icons.restaurant_rounded,
                  color: AppColors.warning,
                  onTap: _goLunch,
                ),
          if (isActive)
            _lunchReturnLocationLoading
                ? LocationLoadingBar(color: AppColors.success)
                : SecondaryActionButton(
                  label: 'Return from Lunch',
                  icon: Icons.keyboard_return_rounded,
                  color: AppColors.success,
                  onTap: _returnLunch,
                ),
          if (isDone) ...[
            const SizedBox(height: 4),
            DurationSummaryRow(
              label: 'Lunch Duration:',
              value: _fmtDur(_lunchSession!.duration),
              color: AppColors.warning,
            ),
          ],
        ],
      ),
    );
  }

  // (Break card was commented out in the original; left out here.)

  // ─────────────────────────────────────────────────────────────────────────
  // FIELD WORK CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildFieldCard() {
    final activeSession =
        _fieldSessions.isNotEmpty && _fieldSessions.last.isActive
            ? _fieldSessions.last
            : null;

    return _AccordionCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      accent: AppColors.tertiary,
      icon: Icons.work_outline_rounded,
      title: 'Outside Office Work',
      subtitle:
          activeSession != null
              ? 'Currently outside office'
              : 'Outside office assignments',
      badgeLabel:
          _fieldSessions.isNotEmpty
              ? '${_fieldSessions.length} trip${_fieldSessions.length > 1 ? 's' : ''}'
              : null,
      badgeColor: AppColors.tertiary,
      expanded: _openSection == 'field',
      onToggle: () => _toggleSection('field'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_fieldSessions.isNotEmpty) ...[
            ..._fieldSessions.asMap().entries.map((entry) {
              final f = entry.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_fieldSessions.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text(
                          'Trip ${entry.key + 1}${f.reason!.isNotEmpty ? ' — ${f.reason}' : ''}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        DateTimeChip(
                          icon: Icons.directions_car_rounded,
                          label: 'Out',
                          dateTime: f.outTime,
                          color: AppColors.tertiary,
                        ),
                        if (f.returnTime != null)
                          DateTimeChip(
                            icon: Icons.keyboard_return_rounded,
                            label: 'Returned',
                            dateTime: f.returnTime!,
                            color: AppColors.success,
                          ),
                      ],
                    ),
                    LatLngRow(
                      lat: f.outLat,
                      lng: f.outLng,
                      label: 'Departure location',
                      color: AppColors.tertiary,
                    ),
                    if (f.returnTime != null)
                      LatLngRow(
                        lat: f.returnLat,
                        lng: f.returnLng,
                        label: 'Return location',
                        color: AppColors.success,
                      ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 4),
          ],
          if (_workState == WorkState.working) ...[
            ReasonField(
              controller: _fieldReasonCtrl,
              hint: 'Enter reason / destination',
              color: AppColors.tertiary,
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              if (_workState == WorkState.working)
                Expanded(
                  child:
                      _fieldOutLocationLoading
                          ? LocationLoadingBar(color: AppColors.tertiary)
                          : SecondaryActionButton(
                            label: 'Go for Outside Work',
                            icon: Icons.directions_car_rounded,
                            color: AppColors.tertiary,
                            onTap: _goField,
                          ),
                ),
              if (_workState == WorkState.working && activeSession != null)
                const SizedBox(width: 10),
              if (activeSession != null)
                Expanded(
                  child:
                      _fieldReturnLocationLoading
                          ? LocationLoadingBar(color: AppColors.success)
                          : SecondaryActionButton(
                            label: 'Returned to Office',
                            icon: Icons.keyboard_return_rounded,
                            color: AppColors.success,
                            onTap: _returnField,
                          ),
                ),
            ],
          ),
          if (_fieldSessions.isNotEmpty) ...[
            const SizedBox(height: 10),
            DurationSummaryRow(
              label: 'Total Outside Work:',
              value: _fmtDur(_fieldDur()),
              color: AppColors.tertiary,
            ),
          ],
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // CHECK-OUT CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildCheckoutCard() {
    final eval = _pendingCheckOutEval;
    final needsEarlyExitReason = eval == 'earlyexit';
    final isOfficial = _earlyExitType == 'official';

    return _AccordionCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      accent: AppColors.primary,
      icon: Icons.home_rounded,
      title: 'Go Home',
      subtitle: 'End your work day',
      expanded: _openSection == 'checkout',
      onToggle: () => _toggleSection('checkout'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_checkOutLocationLoading)
            LocationLoadingBar(color: AppColors.primary)
          else ...[
            if (needsEarlyExitReason) ...[
              StatusAlertBanner(
                icon: Icons.exit_to_app_rounded,
                color: const Color(0xFFF57C00),
                label:
                    'You are leaving early (before ${_userCtrl.officeOutTime.value})',
                subLabel:
                    'Please select a reason type and explain the reason for early departure',
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF57C00).withOpacity(0.05),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFF57C00).withOpacity(0.2),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Reason type',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _LateReasonRadio(
                      value: 'official',
                      groupValue: _earlyExitType,
                      icon: Icons.business_center_rounded,
                      label: 'Official reason',
                      color: const Color(0xFF1565C0),
                      onChanged:
                          (v) => setState(() {
                            _earlyExitType = v;
                            _checkOutReasonError = null;
                            _saveAttendance();
                          }),
                    ),
                    const SizedBox(height: 6),
                    _LateReasonRadio(
                      value: 'personal',
                      groupValue: _earlyExitType,
                      icon: Icons.person_rounded,
                      label: 'Personal reason',
                      color: const Color(0xFFF57C00),
                      onChanged:
                          (v) => setState(() {
                            _earlyExitType = v;
                            _checkOutReasonError = null;
                            _saveAttendance();
                          }),
                    ),
                  ],
                ),
              ),
              // Reason field: official AUR personal dono ke liye
              if (_earlyExitType != null) ...[
                const SizedBox(height: 10),
                ReasonFieldWithCounter(
                  controller: _checkOutReasonCtrl,
                  hint:
                      isOfficial
                          ? 'Explain the official reason for early exit (min. 20 characters)'
                          : 'Explain the personal reason for early exit (min. 20 characters)',
                  color:
                      isOfficial
                          ? const Color(0xFF1565C0)
                          : const Color(0xFFF57C00),
                  errorText: _checkOutReasonError,
                  onChanged: (_) {
                    if (_checkOutReasonError != null) {
                      setState(() => _checkOutReasonError = null);
                    }
                  },
                ),
              ],
              const SizedBox(height: 12),
            ],
            PrimaryActionButton(
              label: 'Leave Office',
              icon: Icons.logout_rounded,
              color: AppColors.primary,
              onTap: _showCheckoutDialog,
            ),
          ],
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// TAPPABLE (ACCORDION) SECTION CARD
// ═════════════════════════════════════════════════════════════════════════════

/// Tap karne par khulne / band hone wala section card.
/// Header hamesha dikhta hai (icon + naam + status + arrow),
/// body sirf tab dikhti hai jab expanded ho.
class _AccordionCard extends StatelessWidget {
  final EdgeInsetsGeometry margin;
  final Color accent;
  final IconData icon;
  final String title;
  final String subtitle;
  final String? badgeLabel;
  final Color? badgeColor;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;

  const _AccordionCard({
    required this.margin,
    required this.accent,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.expanded,
    required this.onToggle,
    required this.child,
    this.badgeLabel,
    this.badgeColor,
  });

  @override
  Widget build(BuildContext context) {
    final bc = badgeColor ?? accent;

    return Padding(
      padding: margin,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: expanded ? accent.withOpacity(0.55) : AppColors.outline,
            width: expanded ? 1.4 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withOpacity(expanded ? 0.16 : 0.06),
              blurRadius: expanded ? 18 : 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── HEADER (tappable) ──
              Material(
                color: expanded ? accent.withOpacity(0.06) : Colors.white,
                child: InkWell(
                  onTap: onToggle,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: accent.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(icon, color: accent, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (badgeLabel != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: bc.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              badgeLabel!,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: bc,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 6),
                        AnimatedRotation(
                          turns: expanded ? 0.5 : 0,
                          duration: const Duration(milliseconds: 220),
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: expanded ? accent : AppColors.textSecondary,
                            size: 26,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // ── BODY ──
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeInOut,
                alignment: Alignment.topCenter,
                child:
                    expanded
                        ? Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide(color: accent.withOpacity(0.15)),
                            ),
                          ),
                          child: child,
                        )
                        : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LateReasonRadio extends StatelessWidget {
  final String value;
  final String? groupValue;
  final IconData icon;
  final String label;
  final Color color;
  final ValueChanged<String?> onChanged;

  const _LateReasonRadio({
    required this.value,
    required this.groupValue,
    required this.icon,
    required this.label,
    required this.color,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final selected = groupValue == value;
    return InkWell(
      onTap: () => onChanged(value),
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.08) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? color.withOpacity(0.5) : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Radio<String>(
              value: value,
              groupValue: groupValue,
              onChanged: onChanged,
              activeColor: color,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 8),
            Icon(
              icon,
              size: 17,
              color: selected ? color : AppColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? color : AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// TOUR + SCHOOL SECTION
// ═════════════════════════════════════════════════════════════════════════════

typedef LocationResolver = Future<String> Function(double? lat, double? lng);

/// Tour + school section jo AttendanceScreen ke andar chalta hai.
/// Check In = tour start, Check Out = tour end.
///
/// RULES:
///  • Ek time par sirf ek tour select hota hai (list ka last non-'NA' id).
///  • Jab tak current tour ke selected schools me Arrive + Leave complete
///    nahi hota, doosra tour select nahi ho sakta.
///  • Complete ho chuka tour dobara select nahi ho sakta.
///  • Agar tour select kiya par koi visit start nahi hua, to tour badal sakte hain.
///
/// value: {
///   'tourIds': ['T1', 'T2'],   // last = current tour
///   'visits': [{tourId, name, schoolLat, schoolLng,
///               inTime, inLat, inLng, outTime, outLat, outLng}]
/// }
class TourSection extends StatefulWidget {
  final Map<String, dynamic> value;
  final ValueChanged<Map<String, dynamic>> onChanged;

  /// Tap karke khulne / band hone ke liye (parent control karta hai).
  final bool expanded;
  final VoidCallback? onToggle;

  /// Tour section dikh raha hai (true) ya hidden (false) — parent ke progress
  /// steps ko sync rakhne ke liye.
  final ValueChanged<bool>? onAvailabilityChanged;

  const TourSection({
    super.key,
    required this.value,
    required this.onChanged,
    this.expanded = true,
    this.onToggle,
    this.onAvailabilityChanged,
  });

  /// School ke aas-paas ka radius (meter). Is radius ke andar = "In School".
  static const double schoolRadiusMeters = 50;

  /// Do lat/lng ke beech distance meter me (Haversine). Koi value null to null.
  static double? distanceMeters(
    double? lat1,
    double? lng1,
    double? lat2,
    double? lng2,
  ) {
    if (lat1 == null || lng1 == null || lat2 == null || lng2 == null) {
      return null;
    }
    const r = 6371000.0; // earth radius in meters
    double rad(double d) => d * pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLng = rad(lng2 - lng1);
    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(rad(lat1)) * cos(rad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
    return r * 2 * atan2(sqrt(a), sqrt(1 - a));
  }

  /// User selected school ke 50 meter radius ke andar hai ya nahi.
  static bool isInsideSchool(
    double? lat,
    double? lng,
    double? schoolLat,
    double? schoolLng,
  ) {
    final d = distanceMeters(lat, lng, schoolLat, schoolLng);
    return d != null && d <= schoolRadiusMeters;
  }

  static List<String> idsOf(dynamic tour) =>
      tour is Map ? List<String>.from(tour['tourIds'] ?? []) : [];

  static List<Map<String, dynamic>> visitsOf(dynamic tour) =>
      tour is Map
          ? (tour['visits'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList()
          : [];

  /// Jis school/location se abhi Leave nahi kiya, uska naam. Warna null.
  static String? openVisit(Map<String, dynamic> tour) {
    for (final v in visitsOf(tour)) {
      if (v['inTime'] != null && v['outTime'] == null) return '${v['name']}';
    }
    return null;
  }

  /// Abhi select kiya hua (current) tour id. Koi nahi to null.
  static String? currentTourId(dynamic tour) {
    final ids = idsOf(tour).where((e) => e != 'NA').toList();
    return ids.isEmpty ? null : ids.last;
  }

  /// Kisi tour ke selected visits.
  static List<Map<String, dynamic>> visitsOfTour(dynamic tour, String id) =>
      visitsOf(tour).where((v) => v['tourId'] == id).toList();

  /// Tour complete: kam se kam ek visit aur har visit me Arrive + Leave ho chuka.
  static bool isTourDone(dynamic tour, String id) {
    final vs = visitsOfTour(tour, id);
    return vs.isNotEmpty && vs.every((v) => v['outTime'] != null);
  }

  /// Current tour locked hai (visit start ho chuka par sab complete nahi) —
  /// is case me naya tour select nahi ho sakta.
  static bool isLocked(dynamic tour) {
    final cur = currentTourId(tour);
    if (cur == null) return false;
    final vs = visitsOfTour(tour, cur);
    final anyStarted = vs.any((v) => v['inTime'] != null);
    final anyPending = vs.any((v) => v['outTime'] == null);
    return anyStarted && anyPending;
  }

  /// Attendance payload me add hone wale fields. Tour nahi hai to {}.
  static Future<Map<String, dynamic>> payloadFields(
    dynamic tour,
    LocationResolver resolve,
  ) async {
    final ids = idsOf(tour);
    if (ids.isEmpty) return {};

    String two(int n) => n.toString().padLeft(2, '0');
    DateTime? parse(dynamic v) =>
        v == null ? null : DateTime.tryParse(v.toString());
    String date(DateTime? d) =>
        d == null ? '' : '${d.year}-${two(d.month)}-${two(d.day)}';
    String time(DateTime? d) =>
        d == null ? '' : '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
    double? num_(dynamic v) => (v as num?)?.toDouble();

    final rows = await Future.wait(
      visitsOf(tour).map((v) async {
        final inT = parse(v['inTime']);
        final outT = parse(v['outTime']);
        final inLat = num_(v['inLat']), inLng = num_(v['inLng']);
        final outLat = num_(v['outLat']), outLng = num_(v['outLng']);
        final sLat = num_(v['schoolLat']), sLng = num_(v['schoolLng']);

        final inInside = isInsideSchool(inLat, inLng, sLat, sLng);
        final outInside = isInsideSchool(outLat, outLng, sLat, sLng);

        String? duration;
        if (inT != null && outT != null) {
          final d = outT.difference(inT);
          duration =
              '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
        }

        return {
          'tour_id': v['tourId'] ?? '',
          'school_name': v['name'] ?? '',
          'school_lat': sLat?.toString() ?? '',
          'school_lng': sLng?.toString() ?? '',
          'school_in_date': date(inT),
          'school_out_date': date(outT),
          'school_in_time': time(inT),
          'school_in_lat': inLat?.toString() ?? '',
          'school_in_lng': inLng?.toString() ?? '',
          'field_in_lat_lng_location_name': await resolve(inLat, inLng),
          'school_out_time': time(outT),
          'school_out_lat': outLat?.toString() ?? '',
          'school_out_lng': outLng?.toString() ?? '',
          'field_out_lat_lng_location_name': await resolve(outLat, outLng),
          // Check-in / check-out ke "location" jaisa: School ya Outside
          'field_in_location':
              inLat != null ? (inInside ? 'School' : 'Outside') : '',
          'field_out_location':
              outLat != null ? (outInside ? 'School' : 'Outside') : '',
          'is_inside_in': inLat != null && inInside ? 1 : 0,
          'is_inside_out': outLat != null && outInside ? 1 : 0,
          'duration': duration,
        };
      }),
    );

    return {
      'tour_id': jsonEncode(
        ids.any((e) => e != 'NA')
            ? ids.where((e) => e != 'NA').toList()
            : ['NA'],
      ),
      'field_tour_visit': jsonEncode(rows),
    };
  }

  @override
  State<TourSection> createState() => _TourSectionState();
}

class _TourSectionState extends State<TourSection> {
  Map<String, List<Map<String, dynamic>>> _schoolData = {};
  Map<String, String> _startDates = {};
  String? _busy;
  bool? _lastAvailable;

  String get _cacheKey =>
      'attendance_tour_cache_${Get.find<UserDataController>().empId.value}';

  List<String> get _ids => TourSection.idsOf(widget.value);
  List<Map<String, dynamic>> get _visits => TourSection.visitsOf(widget.value);
  String? get _currentTour => TourSection.currentTourId(widget.value);
  bool get _locked => TourSection.isLocked(widget.value);

  bool _isFuture(String id) {
    final d = DateTime.tryParse(_startDates[id] ?? '');
    if (d == null) return false;
    final n = DateTime.now();
    return DateTime(
      d.year,
      d.month,
      d.day,
    ).isAfter(DateTime(n.year, n.month, n.day));
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final ctrl = Get.find<UserDataController>();
      final res = await ApiHelper.getTourData(
        ctrl.empId.value.toString(),
        ctrl.location.value.toString(),
      );
      final data = <String, List<Map<String, dynamic>>>{};
      final dates = <String, String>{};
      if (res['status'] == 1) {
        for (final t in res['data'] as List? ?? []) {
          final id = t['tourId']?.toString() ?? '';
          if (id.isEmpty) continue;
          dates[id] = t['tour_start']?.toString() ?? '';
          data[id] =
              (t['AllSchool'] as List? ?? [])
                  .map<Map<String, dynamic>>(
                    (s) => {
                      'name': s['name']?.toString() ?? '',
                      'lat': double.tryParse('${s['lat']}'),
                      'lng': double.tryParse('${s['lng']}'),
                    },
                  )
                  .toList();
        }
      }
      if (!mounted) return;
      setState(() {
        _schoolData = data;
        _startDates = dates;
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey,
        jsonEncode({'tourSchoolData': data, 'tourStartDates': dates}),
      );
    } catch (e) {
      debugPrint('Tour load failed, cache use hoga: $e');
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString(_cacheKey);
        if (raw == null || !mounted) return;
        final cache = jsonDecode(raw) as Map<String, dynamic>;
        setState(() {
          _schoolData = (cache['tourSchoolData'] as Map? ?? {}).map(
            (k, v) => MapEntry(
              k.toString(),
              (v as List)
                  .map((s) => Map<String, dynamic>.from(s as Map))
                  .toList(),
            ),
          );
          _startDates = (cache['tourStartDates'] as Map? ?? {}).map(
            (k, v) => MapEntry(k.toString(), v.toString()),
          );
        });
      } catch (e2) {
        debugPrint('Tour cache failed: $e2');
      }
    }
  }

  void _emit(List<String> ids, List<Map<String, dynamic>> visits) =>
      widget.onChanged({'tourIds': ids, 'visits': visits});

  void _msg(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  bool _same(Map a, Map b) =>
      a['tourId'] == b['tourId'] && a['name'] == b['name'];

  // ── Arrive / Leave ──────────────────────────────────────────────────────
  Future<void> _mark(Map<String, dynamic> visit, {required bool arrive}) async {
    if (_busy != null) return;
    if (arrive) {
      final open = TourSection.openVisit(widget.value);
      if (open != null) return _msg('Pehle "$open" se Leave karo.');
    }
    HapticFeedback.mediumImpact();
    setState(() => _busy = '${visit['tourId']}|${visit['name']}');
    try {
      final Position? p = await LocationHelper.getCurrentLocation();
      if (p == null || !mounted) return;
      final visits = _visits;
      final i = visits.indexWhere((v) => _same(v, visit));
      if (i < 0) return;
      final k = arrive ? 'in' : 'out';
      visits[i]['${k}Time'] = DateTime.now().toIso8601String();
      visits[i]['${k}Lat'] = p.latitude;
      visits[i]['${k}Lng'] = p.longitude;
      _emit(_ids, visits);
    } on LocationException catch (e) {
      if (!mounted) return;
      _msg(e.message);
      if (e.type == LocationErrorType.serviceDisabled) {
        await Geolocator.openLocationSettings();
      } else if (e.type == LocationErrorType.permissionDeniedForever) {
        await Geolocator.openAppSettings();
      } else {
        await Geolocator.requestPermission();
      }
    } catch (_) {
      if (mounted) _msg('Location nahi mili, dobara try karo.');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  // ── Multi select sheet (schools ke liye) ────────────────────────────────
  Future<Set<int>?> _pick(
    String title,
    List<({String label, String sub, bool selected, bool enabled})> items,
  ) {
    return showModalBottomSheet<Set<int>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder:
          (_) => _SearchSheet(
            title: title,
            hint: 'Search school',
            items: items,
            multi: true,
          ),
    );
  }

  // ── Single select sheet (sirf EK tour) ──────────────────────────────────
  Future<String?> _pickOne(
    String title,
    List<({String id, String sub, bool selected, bool enabled})> items,
  ) async {
    final res = await showModalBottomSheet<Set<int>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder:
          (_) => _SearchSheet(
            title: title,
            hint: 'Search tour ID',
            multi: false,
            items: [
              for (final it in items)
                (
                  label: it.id,
                  sub: it.sub,
                  selected: it.selected,
                  enabled: it.enabled,
                ),
            ],
          ),
    );
    if (res == null || res.isEmpty) return null;
    return items[res.first].id;
  }

  Future<void> _pickTours() async {
    // Jab tak current tour ke visits complete nahi, naya tour nahi.
    if (_locked) {
      return _msg(
        'Pehle Tour ${_currentTour ?? ''} ke selected schools me Arrive aur Leave complete karo.',
      );
    }

    final cur = _currentTour;
    final all = {..._schoolData.keys, ..._ids.where((e) => e != 'NA')}.toList();

    final res = await _pickOne('Select Tour ID', [
      for (final id in all)
        (
          id: id,
          sub:
              TourSection.isTourDone(widget.value, id)
                  ? 'Completed'
                  : _isFuture(id)
                  ? 'Available from ${_startDates[id]}'
                  : '${_schoolData[id]?.length ?? 0} schools',
          selected: id == cur,
          enabled:
              !TourSection.isTourDone(widget.value, id) &&
              !_isFuture(id) &&
              id != cur,
        ),
    ]);
    if (res == null || !mounted || res == cur) return;

    final ids = _ids;
    var visits = _visits;

    // Current tour me koi visit start nahi hua to usse hata do (replace).
    if (cur != null &&
        !visits.any((v) => v['tourId'] == cur && v['inTime'] != null)) {
      ids.remove(cur);
      visits = visits.where((v) => v['tourId'] != cur).toList();
    }

    ids.remove(res);
    ids.add(res); // last = current tour
    _emit(ids, visits);
  }

  Future<void> _pickSchools() async {
    final cur = _currentTour;
    if (cur == null) return;

    final options = <Map<String, dynamic>>[
      for (final s in _schoolData[cur] ?? <Map<String, dynamic>>[])
        {
          'tourId': cur,
          'name': s['name'],
          'schoolLat': s['lat'],
          'schoolLng': s['lng'],
        },
    ];
    if (options.isEmpty) return _msg('Is tour me koi school nahi mila.');

    final current = _visits;
    final res = await _pick('Select Schools (Tour $cur)', [
      for (final o in options)
        (
          label: '${o['name']}',
          sub: '${o['tourId']}',
          selected: current.any((v) => _same(v, o)),
          enabled: !current.any((v) => _same(v, o) && v['inTime'] != null),
        ),
    ]);
    if (res == null || !mounted) return;
    final picked = [for (final i in res) options[i]];

    final visits = [
      // Doosre tours ke visits, started visits aur custom locations hamesha rahenge
      ...current.where(
        (v) =>
            v['tourId'] != cur ||
            v['inTime'] != null ||
            v['tourId'] == 'NA' ||
            picked.any((p) => _same(v, p)),
      ),
      ...picked.where((p) => !current.any((v) => _same(v, p))),
    ];
    _emit(_ids, visits);
  }

  void _remove(Map<String, dynamic> visit) {
    final visits = _visits..removeWhere((v) => _same(v, visit));
    final ids = _ids;
    if (!visits.any((v) => v['tourId'] == 'NA')) ids.remove('NA');
    _emit(ids, visits);
  }

  // ── UI ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final hasTour = _schoolData.keys.any((id) => !_isFuture(id));
    final available = hasTour || _ids.isNotEmpty;

    // Parent ko batao ki Tour section dikh raha hai ya nahi
    if (_lastAvailable != available) {
      _lastAvailable = available;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onAvailabilityChanged?.call(available);
      });
    }

    if (!available) return const SizedBox.shrink();

    final cur = _currentTour;
    final locked = _locked;
    final curDone = cur != null && TourSection.isTourDone(widget.value, cur);

    return Column(
      children: [
        _AccordionCard(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          accent: AppColors.primary,
          icon: Icons.confirmation_number_rounded,
          title: 'Tour',
          subtitle:
              cur == null
                  ? 'Select a tour'
                  : curDone
                  ? 'Tour complete'
                  : 'Visit all selected schools',
          badgeLabel: cur != null ? 'Tour $cur' : null,
          badgeColor: AppColors.primary,
          expanded: widget.expanded,
          onToggle: widget.onToggle ?? () {},
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (curDone) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.success.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.success.withOpacity(0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 20,
                        color: AppColors.success,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Tour $cur is complete.\nYou can now select another tour.',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (locked)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.warning.withOpacity(0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.lock_rounded,
                        size: 18,
                        color: AppColors.warning,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Tour $cur is in progress. You can select a new tour only after marking Arrive and Leave at all selected schools.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                SecondaryActionButton(
                  label: cur == null ? 'Choose Tour' : 'Select Another Tour',
                  icon: Icons.confirmation_number_rounded,
                  color: AppColors.primary,
                  onTap: _pickTours,
                ),
              if (cur != null) ...[
                const SizedBox(height: 10),
                SecondaryActionButton(
                  label: 'Choose Schools (Tour $cur)',
                  icon: Icons.school_rounded,
                  color: AppColors.success,
                  onTap: _pickSchools,
                ),
              ],
            ],
          ),
        ),
        // School visit cards Tour section ke khulne par dikhte hain
        if (widget.expanded)
          for (final v in _visits) _visitCard(v),
      ],
    );
  }

  Widget _visitCard(Map<String, dynamic> v) {
    final inT = DateTime.tryParse('${v['inTime'] ?? ''}');
    final outT = DateTime.tryParse('${v['outTime'] ?? ''}');
    final custom = v['tourId'] == 'NA';
    final done = inT != null && outT != null;
    final color =
        done
            ? AppColors.success
            : custom
            ? Colors.deepPurple
            : AppColors.warning;
    final d = done ? outT.difference(inT) : Duration.zero;
    final tourLabel = custom ? '' : 'Tour ${v['tourId']} • ';
    return ProCard(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      accent: color,
      icon: custom ? Icons.add_location_alt_rounded : Icons.school_rounded,
      title: '${v['name']}',
      subtitle:
          done
              ? '${tourLabel}Visit complete'
              : inT != null
              ? '${tourLabel}Currently visiting'
              : '${tourLabel}Not yet visited',
      badgeLabel:
          done
              ? 'DONE'
              : inT != null
              ? 'ACTIVE'
              : null,
      badgeColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (inT != null) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                DateTimeChip(
                  icon: Icons.login_rounded,
                  label: 'Arrived',
                  dateTime: inT,
                  color: AppColors.success,
                ),
                if (outT != null)
                  DateTimeChip(
                    icon: Icons.logout_rounded,
                    label: 'Left',
                    dateTime: outT,
                    color: AppColors.primary,
                  ),
              ],
            ),
            LatLngRow(
              lat: (v['inLat'] as num?)?.toDouble(),
              lng: (v['inLng'] as num?)?.toDouble(),
              label: 'Arrival location',
              color: AppColors.success,
            ),
            if (outT != null)
              LatLngRow(
                lat: (v['outLat'] as num?)?.toDouble(),
                lng: (v['outLng'] as num?)?.toDouble(),
                label: 'Departure location',
                color: AppColors.primary,
              ),
            const SizedBox(height: 12),
          ],
          if (done)
            DurationSummaryRow(
              label: 'Visit Duration:',
              value:
                  '${d.inHours}h ${d.inMinutes.remainder(60).toString().padLeft(2, '0')}m',
              color: AppColors.success,
            )
          else if (_busy == '${v['tourId']}|${v['name']}')
            LocationLoadingBar(color: color)
          else ...[
            SecondaryActionButton(
              label:
                  inT == null
                      ? (custom ? 'Arrive at Location' : 'Arrive at School')
                      : (custom ? 'Leave Location' : 'Leave School'),
              icon: inT == null ? Icons.login_rounded : Icons.logout_rounded,
              color: inT == null ? AppColors.success : AppColors.primary,
              onTap: () => _mark(v, arrive: inT == null),
            ),
            if (inT == null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _busy == null ? () => _remove(v) : null,
                  child: const Text(
                    'Remove',
                    style: TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// SEARCHABLE BOTTOM SHEET (70% height)
// ═════════════════════════════════════════════════════════════════════════════

class _SearchSheet extends StatefulWidget {
  final String title;
  final String hint;
  final bool multi;
  final List<({String label, String sub, bool selected, bool enabled})> items;

  const _SearchSheet({
    required this.title,
    required this.hint,
    required this.items,
    required this.multi,
  });

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  late final Set<int> _chosen;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _chosen = {
      for (var i = 0; i < widget.items.length; i++)
        if (widget.items[i].selected) i,
    };
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    // 70% height, keyboard khulne par screen se bahar na jaye
    final height = min(
      media.size.height * 0.7,
      media.size.height - keyboard - media.padding.top,
    );

    final q = _query.trim().toLowerCase();
    // Original index rakhte hain taaki search ke baad bhi selection sahi rahe
    final visible = <int>[
      for (var i = 0; i < widget.items.length; i++)
        if (widget.items[i].label.toLowerCase().contains(q) ||
            widget.items[i].sub.toLowerCase().contains(q))
          i,
    ];

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SizedBox(
        height: height,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    isDense: true,
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon:
                        _query.isEmpty
                            ? null
                            : IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _query = '');
                              },
                            ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child:
                      visible.isEmpty
                          ? const Center(child: Text('Koi result nahi mila'))
                          : ListView.builder(
                            itemCount: visible.length,
                            itemBuilder: (_, n) => _row(visible[n]),
                          ),
                ),
                if (widget.multi) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                      ),
                      onPressed: () => Navigator.pop(context, _chosen),
                      child: Text('Confirm (${_chosen.length})'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(int i) {
    final it = widget.items[i];
    final title = Text(
      it.label,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    );
    final sub = Text(it.sub, style: const TextStyle(fontSize: 11));

    if (widget.multi) {
      return CheckboxListTile(
        value: _chosen.contains(i),
        enabled: it.enabled,
        activeColor: AppColors.primary,
        title: title,
        subtitle: sub,
        onChanged:
            (on) => setState(() {
              on == true ? _chosen.add(i) : _chosen.remove(i);
            }),
      );
    }

    return ListTile(
      enabled: it.enabled,
      leading: Icon(
        it.selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        color: it.enabled || it.selected ? AppColors.primary : Colors.grey,
      ),
      title: title,
      subtitle: sub,
      onTap: it.enabled ? () => Navigator.pop(context, <int>{i}) : null,
    );
  }
}
