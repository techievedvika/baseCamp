import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../forms/leave_application/tour_sunday_modal.dart';
import '../modals/app_version_modal.dart' show AppVersion;
import '../modals/attendance_history_modal.dart';

class ApiHelper {
  static const String baseUrl = "https://mis.17000ft.org/api/attendance";
  static const String baseUrlLeave = "https://mis.17000ft.org/api/online";

  /// POST with form-data (for PHP $_POST)
  static Future<Map<String, dynamic>> login(Map<String, String> body) async {
    try {
      final url = Uri.parse("$baseUrl/login");

      final response = await http.post(
        url,
        headers: {
          "Accept": "application/json",
          "Content-Type": "application/x-www-form-urlencoded",
        },
        body: body,
      );

      // Try to decode the response
      final decoded = jsonDecode(response.body);

      // Return decoded if it contains a 'message', otherwise fallback
      if (decoded is Map<String, dynamic> && decoded.containsKey('message')) {
        return decoded;
      }

      // fallback if API did not return a proper message
      return {
        "status": 0,
        "message":
            "Error: ${response.statusCode} - ${response.reasonPhrase ?? 'Unknown error'}",
      };
    } on SocketException catch (_) {
      // ✅ rethrow for no internet
      throw SocketException("No internet connection");
    } catch (e) {
      // other errors
      return {"status": 0, "message": "Exception: $e"};
    }
  }

  static Future<Map<String, dynamic>> saveAttendance(
    Map<String, dynamic> data,
  ) async {
    try {
      final url = Uri.parse("$baseUrl/save-attendance");
      final response = await http.post(
        url,
        headers: {
          "Accept": "application/json",
          "Content-Type": "application/json",
        },
        body: jsonEncode(data),
      );
      if (response.body.isEmpty) {
        return {"status": 0, "message": "Empty response from server"};
      }
      final decoded = jsonDecode(response.body);
      print("DECODED RESPONSE:");
      print(const JsonEncoder.withIndent('  ').convert(decoded));
      print("========================================");
      return decoded;
    } catch (e) {
      return {"status": 0, "message": e.toString()};
    }
  }

  static Future<Map<String, dynamic>> getTourData(
    String empId,
    String officeName,
  ) async {
    try {
      final url = Uri.parse("$baseUrl/get-tourId");

      final response = await http.post(
        url,
        headers: {
          "Accept": "application/json",
          "Content-Type": "application/x-www-form-urlencoded",
        },
        body: {"emp_id": empId, "office_name": officeName},
      );

      final decoded = jsonDecode(response.body);

      if (decoded is List) {
        if (decoded.isEmpty) {
          return {"status": 0, "message": "Empty tour list"};
        }
        return {"status": 1, "data": decoded};
      }

      if (decoded is Map<String, dynamic>) {
        return {
          "status": 1,
          "data": [decoded],
        };
      }

      return {"status": 0, "message": "Invalid tour response format"};
    } on SocketException {
      throw SocketException("No internet connection");
    } catch (e) {
      return {"status": 0, "message": "Exception: $e"};
    }
  }

  static Future<List<AttendanceHistoryModel>> getAttendanceHistory(
    String empId,
  ) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/getAttendanceHistory?emp_id=$empId'),
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        if (decoded['status'] == 1) {
          final List data = decoded['data'];

          /// REMOVE TYPE FIELD DATA
          final filteredData =
              data.map((e) {
                final item = Map<String, dynamic>.from(e);

                return AttendanceHistoryModel.fromJson(item);
              }).toList();

          return filteredData;
        }
      }

      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<dynamic> savePlayerId(Map<String, dynamic> body) async {
    try {
      final url = "$baseUrl/store_player_id";

      final response = await http.post(Uri.parse(url), body: body);

      return jsonDecode(response.body);
    } catch (e) {
      return {"status": false, "message": "Something went wrong"};
    }
  }

  static Future<dynamic> insertNotification(Map<String, dynamic> body) async {
    try {
      final response = await http.post(
        Uri.parse("$baseUrl/sendNotificationToSupervisor"),
        body: body,
      );
      return jsonDecode(response.body);
    } catch (e) {}
  }

  Future<Map<String, dynamic>> fetchRemainingLeaves(String empId) async {
    final url = Uri.parse('$baseUrlLeave/get-leave-balance?emp_id=$empId');

    try {
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        return {'CL': (data['CL']), 'EL': (data['EL']), 'SL': (data['SL'])};
      } else {
        throw Exception('Failed to load leave data');
      }
    } catch (e) {
      rethrow;
    }
  }

  static Future<TourSundayModel?> fetchTourSundays(String empId) async {
    try {
      var url = Uri.parse("$baseUrlLeave/get-tourSundays");

      var response = await http.post(url, body: {"emp_id": empId});

      if (response.statusCode == 200) {
        var body = jsonDecode(response.body);
        return TourSundayModel.fromJson(body);
      } else {
        return null;
      }
    } catch (e) {
      return null;
    }
  }

  Future<dynamic> insertLeaveRequest({
    required String half,
    required String leaveType,
    required String compOff,
    required String startDate,
    required String endDate,
    required String numberOfLeaves,
    required String message,
    List<File>? imageFiles,
    required int uid,
  }) async {
    try {
      var uri = Uri.parse("$baseUrlLeave/leave-request");

      var request = http.MultipartRequest("POST", uri);
      request.headers['Accept'] = 'application/json';

      // Add regular fields
      request.fields.addAll({
        "half": half,
        "type": leaveType,
        "compoff": compOff,
        "start_date": startDate,
        "end_date": endDate,
        "Number_of_leaves": numberOfLeaves,
        "message": message,
        "emp_id": uid.toString(),
      });

      // Add image ONLY if it exists
      if (imageFiles != null && imageFiles.isNotEmpty) {
        for (var file in imageFiles) {
          request.files.add(
            await http.MultipartFile.fromPath('upload_prescription', file.path),
          );
        }
      }

      // IMPORTANT: Do NOT send any field for upload_prescription when empty!

      var response = await request.send();
      var responseData = await response.stream.bytesToString();

      if (response.statusCode == 200) {
        return jsonDecode(responseData);
      } else {
        return null;
      }
    } catch (e) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> checkinOfficeLog({
    required String attendanceDate,
    required String empId,
    required String officeId,
    required String isTour,
    required Map<String, dynamic> checkIn,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/checkin_office_log'),
        headers: {'Accept': 'application/json'},
        body: {
          'attendance_date': attendanceDate,
          'emp_id': empId,
          'office_id': officeId,
          'is_tour': isTour,
          'check_in': jsonEncode(checkIn),
        },
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        return {
          'status': 0,
          'message': 'Server Error (${response.statusCode})',
        };
      }
    } catch (e) {
      return {'status': 0, 'message': e.toString()};
    }
  }

  static Future<AppVersion> getAppVersion() async {
    final url = Uri.parse("$baseUrl/get_attendance_version");

    try {
      final response = await http.get(
        url,
        headers: {"Content-Type": "application/json"},
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        if (decoded is Map<String, dynamic>) {
          return AppVersion.fromJson(decoded);
        } else {
          throw Exception("Invalid response format: Expected JSON object");
        }
      } else {
        throw Exception("Request failed with status: ${response.statusCode}");
      }
    } catch (e) {
      throw Exception("Error fetching app version: $e");
    }
  }
}
