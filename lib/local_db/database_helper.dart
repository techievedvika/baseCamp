import 'dart:async';
import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class LocalDB {
  static final LocalDB instance = LocalDB._init();
  static Database? _database;

  LocalDB._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('attendance.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(path, version: 1, onCreate: _createDB);
  }

  Future _createDB(Database db, int version) async {
    // ✅ ATTENDANCE TABLE
    await db.execute('''
      CREATE TABLE offline_attendance (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        unique_id TEXT,
        emp_id TEXT,
        office_id TEXT,
        attendance_date TEXT,
        device_id TEXT,
        check_in TEXT,
        check_out TEXT,
        lunch TEXT,
        breaks TEXT,
        field_office_visit TEXT,
        duty_duration TEXT,
        lunch_duration TEXT,
        break_duration TEXT,
        field_office_duration TEXT,
        late_flag TEXT,
        early_exit_flag TEXT,
        summary TEXT,
        is_synced INTEGER DEFAULT 0,
        created_at TEXT
      )
    ''');

    // ✅ TOUR MASTER DATA
    await db.execute('''
      CREATE TABLE tour_data (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        emp_id TEXT,
        tour_id TEXT,
        school TEXT,
        lat REAL,
        lng REAL
      )
    ''');

    // ✅ TOUR ATTENDANCE (UPDATED)
    await db.execute('''
    CREATE TABLE tour_attendance (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  unique_id TEXT,
  emp_id TEXT,
  office_id TEXT,
  attendance_date TEXT,
  device_id TEXT,

  -- ✅ MATCH API STRUCTURE
  check_in TEXT,
  check_out TEXT,

  -- ✅ TOUR DATA
  tour_id TEXT,
  field_tour_visit TEXT,



  is_synced INTEGER DEFAULT 0,
  created_at TEXT
)
    ''');
  }

  // ==============================
  // ✅ ATTENDANCE FUNCTIONS
  // ==============================

  Future<void> insert(Map<String, dynamic> data) async {
    final db = await instance.database;
    await db.insert("offline_attendance", data);
  }

  Future<List<Map<String, dynamic>>> getPending() async {
    final db = await instance.database;
    return await db.query(
      "offline_attendance",
      where: "is_synced = ?",
      whereArgs: [0],
    );
  }

  Future<int> getPendingCount() async {
    final db = await instance.database;

    final result = await db.rawQuery(
      "SELECT COUNT(*) as count FROM offline_attendance WHERE is_synced = 0",
    );

    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<void> delete(int id) async {
    final db = await instance.database;

    await db.delete("offline_attendance", where: "id = ?", whereArgs: [id]);
  }

  Future<void> markSynced(int id) async {
    final db = await instance.database;
    await db.update(
      "offline_attendance",
      {"is_synced": 1},
      where: "id = ?",
      whereArgs: [id],
    );
  }

  // ==============================
  // ✅ TOUR ATTENDANCE FUNCTIONS
  // ==============================

  Future<void> insertTourAttendance(Map<String, dynamic> data) async {
    final db = await instance.database;

    await db.insert("tour_attendance", {
      ...data,
      "is_synced": 0,
      "created_at": DateTime.now().toIso8601String(),
    });
  }

  Future<void> saveTourToLocalDB(Map<String, dynamic> payload) async {
    await LocalDB.instance.insertTourAttendance({
      "unique_id": payload["unique_id"],
      "emp_id": payload["emp_id"],
      "office_id": payload["office_id"],
      "attendance_date": payload["attendance_date"],
      "device_id": payload["device_id"],

      // ✅ CHECK-IN / OUT
      "check_in": jsonEncode(payload["check_in"]),
      "check_out": jsonEncode(payload["check_out"]),

      // ✅ FIX 1: correct field name
      "tour_id": jsonEncode(payload["tour_ids"]),

      // ✅ FIX 2: correct key mapping
      "field_tour_visit": jsonEncode(payload["field_tour_visit"]),

      "is_synced": 0,
      "created_at": DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> getPendingTour() async {
    final db = await instance.database;

    return await db.query(
      "tour_attendance",
      where: "is_synced = ?",
      whereArgs: [0],
    );
  }

  Future<void> markTourSynced(int id) async {
    final db = await instance.database;

    await db.update(
      "tour_attendance",
      {"is_synced": 1},
      where: "id = ?",
      whereArgs: [id],
    );
  }

  Future<void> deleteTour(int id) async {
    final db = await instance.database;

    await db.delete("tour_attendance", where: "id = ?", whereArgs: [id]);
  }

  // ==============================
  // ✅ TOUR MASTER DATA
  // ==============================

  Future<void> insertTourApiData({
    required String empId,
    required List<dynamic> tours,
  }) async {
    final db = await instance.database;

    await db.delete("tour_data", where: "emp_id = ?", whereArgs: [empId]);

    Batch batch = db.batch();

    for (var item in tours) {
      final tourId = item["tourId"]?.toString() ?? "";
      final schools = item["AllSchool"];

      if (schools == null || schools.isEmpty) {
        batch.insert("tour_data", {
          "emp_id": empId,
          "tour_id": tourId,
          "school": "",
          "lat": 0,
          "lng": 0,
        });
        continue;
      }

      for (var schoolObj in schools) {
        batch.insert("tour_data", {
          "emp_id": empId,
          "tour_id": tourId,
          "school": schoolObj["name"] ?? "",
          "lat": (schoolObj["lat"] ?? 0).toDouble(),
          "lng": (schoolObj["lng"] ?? 0).toDouble(),
        });
      }
    }

    await batch.commit(noResult: true);

    print("✅ Tours with lat/lng inserted");
  }

  Future<Map<String, List<Map<String, dynamic>>>> getTourSchoolData() async {
    final db = await instance.database;

    final result = await db.query("tour_data");

    Map<String, List<Map<String, dynamic>>> data = {};

    for (var row in result) {
      final tourId = row['tour_id'] as String;

      if (!data.containsKey(tourId)) {
        data[tourId] = [];
      }

      data[tourId]!.add({
        "name": row['school'],
        "lat": row['lat'],
        "lng": row['lng'],
      });
    }

    return data;
  }

  Future<void> clearTourTable() async {
    final db = await instance.database;
    await db.delete("tour_data");
  }
}
