class AttendanceHistoryModel {
  final String attendanceDate;
  final String? tourId;
  final String? loginLocationName;
  final String? logoutLocationName;
  final int lateFlag;
  final int earlyExitFlag;
  final String visitType;
  final String status;
  final String loginTime;
  final String logoutTime;

  AttendanceHistoryModel({
    required this.attendanceDate,
    this.tourId,
    this.loginLocationName,
    this.logoutLocationName,
    required this.lateFlag,
    required this.earlyExitFlag,
    required this.visitType,
    required this.status,
    required this.loginTime,
    required this.logoutTime,
  });

  factory AttendanceHistoryModel.fromJson(Map<String, dynamic> json) {
    return AttendanceHistoryModel(
      attendanceDate: json['attendance_date']?.toString() ?? '',
      tourId: json['tour_id']?.toString(),
      loginLocationName: json['login_location_name']?.toString(),
      logoutLocationName: json['logout_location_name']?.toString(),
      lateFlag: json['late_flag'] ?? 0,
      earlyExitFlag: json['early_exit_flag'] ?? 0,
      visitType: json['visit_type']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      loginTime: json['login_time']?.toString() ?? '',
      logoutTime: json['logout_time']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'attendance_date': attendanceDate,
      'tour_id': tourId,
      'login_location_name': loginLocationName,
      'logout_location_name': logoutLocationName,
      'late_flag': lateFlag,
      'early_exit_flag': earlyExitFlag,
      'visit_type': visitType,
      'status': status,
      'login_time': loginTime,
      'logout_time': logoutTime,
    };
  }
}