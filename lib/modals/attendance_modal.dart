// ─────────────────────────────────────────────────────────────────────────────
// DATA MODELS
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/cupertino.dart';

class LunchSession {
  final DateTime outTime;
  DateTime? returnTime;

  double? outLat;
  double? outLng;
  double? returnLat;
  double? returnLng;

  LunchSession({
    required this.outTime,
    this.returnTime,
    this.outLat,
    this.outLng,
    this.returnLat,
    this.returnLng,
  });

  Duration? get duration =>
      returnTime != null ? returnTime!.difference(outTime) : null;

  bool get isActive => returnTime == null;

  Map<String, dynamic> toJson() => {
    'outTime': outTime.toIso8601String(),
    'returnTime': returnTime?.toIso8601String(),
    'outLat': outLat,
    'outLng': outLng,
    'returnLat': returnLat,
    'returnLng': returnLng,
  };

  factory LunchSession.fromJson(Map<String, dynamic> j) => LunchSession(
    outTime: DateTime.parse(j['outTime']),
    returnTime:
        j['returnTime'] != null ? DateTime.parse(j['returnTime']) : null,
    outLat: (j['outLat'] as num?)?.toDouble(),
    outLng: (j['outLng'] as num?)?.toDouble(),
    returnLat: (j['returnLat'] as num?)?.toDouble(),
    returnLng: (j['returnLng'] as num?)?.toDouble(),
  );
}

class BreakSession {
  final DateTime startTime;
  DateTime? endTime;
  final String? reason;

  double? startLat;
  double? startLng;
  double? endLat;
  double? endLng;

  BreakSession({
    required this.startTime,
    this.endTime,
    this.reason,
    this.startLat,
    this.startLng,
    this.endLat,
    this.endLng,
  });

  Duration? get duration =>
      endTime != null ? endTime!.difference(startTime) : null;

  bool get isActive => endTime == null;

  Map<String, dynamic> toJson() => {
    'startTime': startTime.toIso8601String(),
    'endTime': endTime?.toIso8601String(),
    'reason': reason,
    'startLat': startLat,
    'startLng': startLng,
    'endLat': endLat,
    'endLng': endLng,
  };

  factory BreakSession.fromJson(Map<String, dynamic> j) => BreakSession(
    startTime: DateTime.parse(j['startTime']),
    endTime: j['endTime'] != null ? DateTime.parse(j['endTime']) : null,
    reason: j['reason'],
    startLat: (j['startLat'] as num?)?.toDouble(),
    startLng: (j['startLng'] as num?)?.toDouble(),
    endLat: (j['endLat'] as num?)?.toDouble(),
    endLng: (j['endLng'] as num?)?.toDouble(),
  );
}

class FieldSession {
  DateTime outTime;
  DateTime? returnTime;
  String? reason;

  double? outLat;
  double? outLng;
  double? returnLat;
  double? returnLng;

  FieldSession({
    required this.outTime,
    this.returnTime,
    this.reason,
    this.outLat,
    this.outLng,
    this.returnLat,
    this.returnLng,
  });

  bool get isActive => returnTime == null;

  Duration? get duration =>
      returnTime != null ? returnTime!.difference(outTime) : null;

  Map<String, dynamic> toJson() => {
    'outTime': outTime.toIso8601String(),
    'returnTime': returnTime?.toIso8601String(),
    'reason': reason,
    'outLat': outLat,
    'outLng': outLng,
    'returnLat': returnLat,
    'returnLng': returnLng,
  };

  factory FieldSession.fromJson(Map<String, dynamic> j) => FieldSession(
    outTime: DateTime.parse(j['outTime']),
    returnTime:
        j['returnTime'] != null ? DateTime.parse(j['returnTime']) : null,
    reason: j['reason'],
    outLat: (j['outLat'] as num?)?.toDouble(),
    outLng: (j['outLng'] as num?)?.toDouble(),
    returnLat: (j['returnLat'] as num?)?.toDouble(),
    returnLng: (j['returnLng'] as num?)?.toDouble(),
  );
}

class TimelineEntry {
  final String label;
  final String? subLabel;
  final DateTime time;
  final String iconKey; // ✅ use key instead of IconData
  final Color color;
  final String? badge;
  final Color? badgeColor;

  TimelineEntry({
    required this.label,
    this.subLabel,
    required this.time,
    required this.iconKey, // ✅ FIXED
    required this.color,
    this.badge,
    this.badgeColor,
  });

  Map<String, dynamic> toJson() => {
    'label': label,
    'subLabel': subLabel,
    'time': time.toIso8601String(),
    'iconKey': iconKey, // ✅ FIXED
    'colorValue': color.value,
    'badge': badge,
    'badgeColorValue': badgeColor?.value,
  };

  factory TimelineEntry.fromJson(Map<String, dynamic> j) => TimelineEntry(
    label: j['label'],
    subLabel: j['subLabel'],
    time: DateTime.parse(j['time']),
    iconKey: j['iconKey'] ?? 'default', // ✅ FIXED
    color: Color(j['colorValue']),
    badge: j['badge'],
    badgeColor:
        j['badgeColorValue'] != null ? Color(j['badgeColorValue']) : null,
  );
}
