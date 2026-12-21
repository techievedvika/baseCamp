import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../components/color_const.dart';
import '../../components/custom_appbar.dart';
import '../../components/drawer.dart';
import '../../controller/sync_controller.dart';
import '../../local_db/database_helper.dart';
import '../../local_db/sync_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// FILTER ENUM
// ─────────────────────────────────────────────────────────────────────────────

enum RecordFilter { all, office, tour }

// ─────────────────────────────────────────────────────────────────────────────
// PENDING SYNC SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class PendingSyncScreen extends StatefulWidget {
  const PendingSyncScreen({super.key});

  @override
  State<PendingSyncScreen> createState() => _PendingSyncScreenState();
}

class _PendingSyncScreenState extends State<PendingSyncScreen>
    with TickerProviderStateMixin {
  List<Map<String, dynamic>> _pendingList = [];
  bool _isLoading = true;
  bool _isSyncing = false;
  int _syncedCount = 0;
  RecordFilter _activeFilter = RecordFilter.all;

  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;

  final syncCtrl = Get.put(SyncController());

  // ─────────────────────────────────────────────────────────────────────────
  // FILTERED LIST
  // ─────────────────────────────────────────────────────────────────────────

  List<Map<String, dynamic>> get _filteredList {
    switch (_activeFilter) {
      case RecordFilter.office:
        return _pendingList.where((e) => e['_isTour'] == false).toList();
      case RecordFilter.tour:
        return _pendingList.where((e) => e['_isTour'] == true).toList();
      case RecordFilter.all:
        return _pendingList;
    }
  }

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(
      begin: 0.85,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
    _loadPending();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DATA
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadPending() async {
    setState(() => _isLoading = true);

    final officeData = await LocalDB.instance.getPending();
    final officeTagged =
    officeData.map((e) => {...e, '_isTour': false}).toList();

    final tourData = await LocalDB.instance.getPendingTour();
    final tourTagged = tourData.map((e) => {...e, '_isTour': true}).toList();

    final combined = [...officeTagged, ...tourTagged];
    combined.sort((a, b) {
      final aDate = a['created_at']?.toString() ?? '';
      final bDate = b['created_at']?.toString() ?? '';
      return bDate.compareTo(aDate);
    });

    setState(() {
      _pendingList = combined;
      _isLoading = false;
    });

    syncCtrl.loadPendingCount();
  }

  Future<void> _deleteSyncedData() async {
    final db = await LocalDB.instance.database;
    await db.delete(
      'offline_attendance',
      where: 'is_synced = ?',
      whereArgs: [1],
    );
    await db.delete('tour_attendance', where: 'is_synced = ?', whereArgs: [1]);
  }

  Future<void> _syncNow() async {
    if (_isSyncing) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSyncing = true);
    try {
      await SyncService.syncOfflineData();
      await _deleteSyncedData();
      final before = _pendingList.length;
      await _loadPending();
      _syncedCount += before - _pendingList.length;
      _showSyncSuccessDialog(before - _pendingList.length);
    } catch (e) {
      _showSyncErrorDialog();
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SQL DOWNLOAD
  // ─────────────────────────────────────────────────────────────────────────

  String _sqlEscape(dynamic value) {
    if (value == null) return 'NULL';
    final str = value.toString().replaceAll("'", "''");
    return "'$str'";
  }

  String _buildOfficeInsertSql(Map<String, dynamic> item) {
    const table = 'offline_attendance';
    final cols = [
      'unique_id', 'emp_id', 'office_id', 'attendance_date', 'device_id',
      'check_in', 'check_out', 'lunch', 'breaks', 'field_office_visit',
      'duty_duration', 'lunch_duration', 'break_duration', 'late_flag',
      'early_exit_flag', 'summary', 'is_synced', 'created_at',
    ];
    final vals = cols.map((c) => _sqlEscape(item[c])).join(', ');
    return 'INSERT INTO $table (${cols.join(', ')}) VALUES ($vals);';
  }

  String _buildTourInsertSql(Map<String, dynamic> item) {
    const table = 'tour_attendance';
    final cols = [
      'unique_id', 'emp_id', 'office_id', 'attendance_date', 'device_id',
      'check_in', 'check_out', 'tour_id', 'field_tour_visit',
      'is_synced', 'created_at',
    ];
    final vals = cols.map((c) => _sqlEscape(item[c])).join(', ');
    return 'INSERT INTO $table (${cols.join(', ')}) VALUES ($vals);';
  }

  Future<void> _downloadRecordAsSql(Map<String, dynamic> item) async {
    HapticFeedback.lightImpact();

    final isTour = item['_isTour'] == true;
    final sqlLine =
    isTour ? _buildTourInsertSql(item) : _buildOfficeInsertSql(item);

    final uniqueId = item['unique_id']?.toString() ?? 'record';
    final date = item['attendance_date']?.toString() ?? 'unknown';
    final type = isTour ? 'tour' : 'office';

    final sqlContent = '''-- Attendance Record Export
-- Type    : ${type.toUpperCase()}
-- Date    : $date
-- Emp ID  : ${item['emp_id'] ?? '--'}
-- UniqueID: $uniqueId
-- Exported: ${DateTime.now().toIso8601String()}

$sqlLine
''';

    try {
      final formattedDate = DateFormat('yyyy-MM-dd_HH-mm').format(DateTime.now());
      final downloadsDir = Directory('/storage/emulated/0/Download');
      final fileName = 'attendance_${type}_${uniqueId}_$formattedDate.sql';
      final file = File('${downloadsDir.path}/$fileName');
      await file.writeAsString(sqlContent);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('SQL file saved!',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      Text('Downloads/$fileName',
                          style: const TextStyle(fontSize: 11, color: Colors.white70),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ],
            ),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error_rounded, color: Colors.white, size: 18),
                const SizedBox(width: 10),
                Expanded(child: Text('Export failed: $e',
                    style: const TextStyle(fontSize: 12))),
              ],
            ),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DIALOGS
  // ─────────────────────────────────────────────────────────────────────────

  void _showSyncSuccessDialog(int count) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.success.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.cloud_done_rounded,
                    color: AppColors.success, size: 32),
              ),
              const SizedBox(height: 16),
              const Text('Sync Complete!',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary)),
              const SizedBox(height: 8),
              Text(
                '$count record${count != 1 ? 's' : ''} synced successfully to the server.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary,
                    fontSize: 13.5, height: 1.55),
              ),
              const SizedBox(height: 22),
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 32),
                  elevation: 0,
                ),
                child: const Text('Great!',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSyncErrorDialog() {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.1), shape: BoxShape.circle),
                child: const Icon(Icons.cloud_off_rounded,
                    color: Colors.red, size: 32),
              ),
              const SizedBox(height: 16),
              const Text('Sync Failed',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary)),
              const SizedBox(height: 8),
              const Text(
                'Unable to sync data. Please check your internet connection and try again.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary,
                    fontSize: 13.5, height: 1.55),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.outline),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text('Cancel',
                          style: TextStyle(color: AppColors.textSecondary)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _syncNow();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        elevation: 0,
                      ),
                      child: const Text('Retry',
                          style: TextStyle(color: kOnPrimary,
                              fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  String _fmtDate(String? iso) {
    if (iso == null) return '--';
    try {
      final dt = DateTime.parse(iso);
      const mo = ['Jan','Feb','Mar','Apr','May','Jun',
        'Jul','Aug','Sep','Oct','Nov','Dec'];
      const dy = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
      return '${dy[dt.weekday - 1]}, ${dt.day} ${mo[dt.month - 1]} ${dt.year}';
    } catch (_) {
      return iso;
    }
  }

  String _fmtJsonTime(dynamic encoded) {
    if (encoded == null) return '--';
    try {
      dynamic obj = encoded is String ? jsonDecode(encoded) : encoded;
      if (obj is String) obj = jsonDecode(obj);
      final timeStr = obj['time'] as String?;
      if (timeStr == null) return '--';
      final parts = timeStr.split(':');
      final h = int.parse(parts[0]);
      final m = parts[1];
      final disp = h > 12 ? h - 12 : (h == 0 ? 12 : h);
      return '$disp:$m ${h >= 12 ? 'PM' : 'AM'}';
    } catch (_) {
      return '--';
    }
  }

  String _statusOf(dynamic encoded) {
    if (encoded == null) return 'on_time';
    try {
      dynamic obj = encoded is String ? jsonDecode(encoded) : encoded;
      if (obj is String) obj = jsonDecode(obj);
      return obj['status'] as String? ?? 'on_time';
    } catch (_) {
      return 'on_time';
    }
  }

  Color _statusColor(String status) =>
      {
        'late': const Color(0xFFE53935),
        'early': const Color(0xFF43A047),
        'overtime': const Color(0xFF7B1FA2),
        'early_exit': const Color(0xFFF57C00),
        'on_time': AppColors.success,
      }[status] ??
          AppColors.success;

  String _statusLabel(String status) =>
      {
        'late': 'LATE',
        'early': 'EARLY LOGIN',
        'overtime': 'OVERTIME',
        'early_exit': 'EARLY EXIT',
        'on_time': 'ON TIME',
      }[status] ??
          'ON TIME';

  int get _officePendingCount =>
      _pendingList.where((e) => e['_isTour'] == false).length;
  int get _tourPendingCount =>
      _pendingList.where((e) => e['_isTour'] == true).length;

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      drawer: const AppDrawer(),
      appBar: CustomFormAppBar(
        title: 'Pending Sync',
        backgroundColor: AppColors.primary,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _buildHeader()),
          SliverToBoxAdapter(child: _buildStatsBar()),
          SliverToBoxAdapter(child: _buildFilterBar()),
          if (_filteredList.isEmpty)
            SliverFillRemaining(
              child: _pendingList.isEmpty
                  ? _buildEmptyState()
                  : _buildFilterEmptyState(),
            )
          else ...[
            SliverToBoxAdapter(child: _buildSectionHeader()),
            SliverList(
              delegate: SliverChildBuilderDelegate(
                    (ctx, i) => _buildRecordCard(_filteredList[i], i),
                childCount: _filteredList.length,
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
      floatingActionButton: _pendingList.isEmpty ? null : _buildSyncFab(),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HEADER
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    final isPending = _pendingList.isNotEmpty;
    final statusColor = isPending ? AppColors.warning : AppColors.success;
    final statusLabel = isPending
        ? '${_pendingList.length} record${_pendingList.length != 1 ? 's' : ''} waiting'
        : 'All synced';
    final statusIcon =
    isPending ? Icons.cloud_upload_rounded : Icons.cloud_done_rounded;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xffFEC10F), Color(0xffFEC10F), AppColors.background],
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
              color: const Color(0xffFEC10F).withOpacity(0.22),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.10),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withOpacity(0.20),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(Icons.sync_rounded,
                  color: AppColors.primary, size: 26),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Offline Records',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary)),
                  const SizedBox(height: 2),
                  const Text('Attendance data saved locally',
                      style: TextStyle(fontSize: 12,
                          color: AppColors.textSecondary)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: statusColor.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: statusColor.withOpacity(0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isPending)
                              ScaleTransition(
                                scale: _pulseAnim,
                                child: Container(
                                  width: 7, height: 7,
                                  decoration: BoxDecoration(
                                      color: statusColor,
                                      shape: BoxShape.circle),
                                ),
                              )
                            else
                              Container(
                                width: 7, height: 7,
                                decoration: BoxDecoration(
                                    color: statusColor,
                                    shape: BoxShape.circle),
                              ),
                            const SizedBox(width: 5),
                            Icon(statusIcon, color: statusColor, size: 13),
                            const SizedBox(width: 4),
                            Text(statusLabel,
                                style: TextStyle(fontSize: 11.5,
                                    color: statusColor,
                                    fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                      if (_officePendingCount > 0)
                        _TypeCountPill(
                          icon: Icons.apartment_rounded,
                          label: '$_officePendingCount Office',
                          color: AppColors.primary,
                        ),
                      if (_tourPendingCount > 0)
                        _TypeCountPill(
                          icon: Icons.card_travel_rounded,
                          label: '$_tourPendingCount Tour',
                          color: const Color(0xFF7B5AF0),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            GestureDetector(
              onTap: _isLoading ? null : _loadPending,
              child: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppColors.outline),
                ),
                child: const Icon(Icons.refresh_rounded,
                    color: AppColors.primary, size: 18),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // STATS BAR
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildStatsBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.outline.withOpacity(0.5)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withOpacity(0.07),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
      child: Row(
        children: [
          _StatCell(
            icon: Icons.pending_actions_rounded,
            label: 'Pending',
            value: '${_pendingList.length}',
            color: AppColors.warning,
          ),
          Container(width: 1, height: 32, color: AppColors.outline),
          _StatCell(
            icon: Icons.apartment_rounded,
            label: 'Office',
            value: '$_officePendingCount',
            color: AppColors.primary,
          ),
          Container(width: 1, height: 32, color: AppColors.outline),
          _StatCell(
            icon: Icons.card_travel_rounded,
            label: 'Tour',
            value: '$_tourPendingCount',
            color: const Color(0xFF7B5AF0),
          ),
          Container(width: 1, height: 32, color: AppColors.outline),
          _StatCell(
            icon: Icons.cloud_done_rounded,
            label: 'Synced',
            value: '$_syncedCount',
            color: AppColors.success,
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // FILTER BAR  ← NEW
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildFilterBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(
        children: [
          _FilterChip(
            label: 'All',
            icon: Icons.list_rounded,
            count: _pendingList.length,
            color: AppColors.warning,
            isActive: _activeFilter == RecordFilter.all,
            onTap: () => setState(() => _activeFilter = RecordFilter.all),
          ),
          const SizedBox(width: 8),
          _FilterChip(
            label: 'Office',
            icon: Icons.apartment_rounded,
            count: _officePendingCount,
            color: AppColors.primary,
            isActive: _activeFilter == RecordFilter.office,
            onTap: () => setState(() => _activeFilter = RecordFilter.office),
          ),
          const SizedBox(width: 8),
          _FilterChip(
            label: 'Tour',
            icon: Icons.card_travel_rounded,
            count: _tourPendingCount,
            color: const Color(0xFF7B5AF0),
            isActive: _activeFilter == RecordFilter.tour,
            onTap: () => setState(() => _activeFilter = RecordFilter.tour),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SECTION HEADER
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildSectionHeader() {
    final label = _activeFilter == RecordFilter.office
        ? 'Office Records'
        : _activeFilter == RecordFilter.tour
        ? 'Tour Records'
        : 'Awaiting Upload';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: AppColors.warning.withOpacity(0.1),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(Icons.cloud_upload_rounded,
                color: AppColors.warning, size: 15),
          ),
          const SizedBox(width: 9),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.warning.withOpacity(0.08),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.warning.withOpacity(0.2)),
            ),
            child: Text(
              '${_filteredList.length} record${_filteredList.length != 1 ? 's' : ''}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.warning,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // RECORD CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildRecordCard(Map<String, dynamic> item, int index) {
    final isTour = item['_isTour'] == true;
    return isTour ? _buildTourCard(item) : _buildOfficeCard(item);
  }

  Widget _buildOfficeCard(Map<String, dynamic> item) {
    final checkIn = item['check_in'];
    final checkOut = item['check_out'];
    final inStatus = _statusOf(checkIn);
    final outStatus = _statusOf(checkOut);
    final inTime = _fmtJsonTime(checkIn);
    final outTime = _fmtJsonTime(checkOut);
    final inColor = _statusColor(inStatus);
    final outColor = _statusColor(outStatus);

    int breakCount = 0, fieldCount = 0;
    try {
      final breaks = item['breaks'];
      if (breaks != null)
        breakCount =
            (jsonDecode(breaks is String ? breaks : '[]') as List).length;
      final fields = item['field_sessions'];
      if (fields != null)
        fieldCount =
            (jsonDecode(fields is String ? fields : '[]') as List).length;
    } catch (_) {}

    String netWorked = '--';
    try {
      final summary = item['summary'];
      if (summary != null)
        netWorked =
            (jsonDecode(summary is String ? summary : '{}')
            as Map<String, dynamic>)['net_worked'] ??
                '--';
    } catch (_) {}

    return _RecordCardShell(
      accentColor: AppColors.warning,
      typeFlag: const _TypeFlag(
        icon: Icons.apartment_rounded,
        label: 'Office',
        color: AppColors.primary,
      ),
      date: _fmtDate(item['attendance_date']?.toString()),
      empId: item['emp_id']?.toString() ?? '--',
      uniqueId: item['unique_id']?.toString() ?? '--',
      onDownload: () => _downloadRecordAsSql(item),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _CompactTimeChip(
                  icon: Icons.login_rounded,
                  label: 'Check in',
                  time: inTime,
                  statusLabel: _statusLabel(inStatus),
                  statusColor: inColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CompactTimeChip(
                  icon: Icons.logout_rounded,
                  label: 'Check out',
                  time: outTime,
                  statusLabel: _statusLabel(outStatus),
                  statusColor: outColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (breakCount > 0) ...[
                _MiniPill(
                  icon: Icons.coffee_rounded,
                  label: '$breakCount break${breakCount > 1 ? 's' : ''}',
                  color: AppColors.secondary,
                ),
                const SizedBox(width: 6),
              ],
              if (fieldCount > 0) ...[
                _MiniPill(
                  icon: Icons.directions_car_rounded,
                  label: '$fieldCount trip${fieldCount > 1 ? 's' : ''}',
                  color: AppColors.tertiary,
                ),
                const SizedBox(width: 6),
              ],
              const Spacer(),
              _NetWorkedBadge(value: netWorked),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTourCard(Map<String, dynamic> item) {
    const Color tourColor = Color(0xFF7B5AF0);

    // ── time fields ──
    final checkIn = item['check_in'];
    final checkOut = item['check_out'];
    final inTime = _fmtJsonTime(checkIn);
    final outTime = _fmtJsonTime(checkOut);
    final inStatus = _statusOf(checkIn);
    final outStatus = _statusOf(checkOut);
    final inColor = _statusColor(inStatus);
    final outColor = _statusColor(outStatus);

    // ── tour ids ──
    List<dynamic> tourIds = [];
    try {
      final raw = item['tour_id'];
      if (raw != null) tourIds = jsonDecode(raw is String ? raw : '[]') as List;
    } catch (_) {}

    // ── visits ──
    List<dynamic> visits = [];
    try {
      final raw = item['field_tour_visit'];
      if (raw != null) visits = jsonDecode(raw is String ? raw : '[]') as List;
    } catch (_) {}

    String _visitName(dynamic v) {
      if (v is Map) {
        return (v['school_name'] ?? v['school'] ?? v['name'] ?? 'Visit')
            .toString();
      }
      return v.toString();
    }

    String _visitTime(dynamic v) {
      if (v is Map) {
        final t = v['time']?.toString() ?? v['check_in']?.toString();
        if (t != null) return _fmtJsonTime(t);
      }
      return '';
    }

    return _RecordCardShell(
      accentColor: tourColor,
      typeFlag: const _TypeFlag(
        icon: Icons.card_travel_rounded,
        label: 'Tour',
        color: Color(0xFF7B5AF0),
      ),
      date: _fmtDate(item['attendance_date']?.toString()),
      empId: item['emp_id']?.toString() ?? '--',
      uniqueId: item['unique_id']?.toString() ?? '--',
      onDownload: () => _downloadRecordAsSql(item),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [

          // ── Check-in / Check-out ──────────────────────────────────────────
          const _SectionLabel(
            icon: Icons.access_time_rounded,
            label: 'Check-in / Check-out',
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _CompactTimeChip(
                  icon: Icons.login_rounded,
                  label: 'Check in',
                  time: inTime,
                  statusLabel: _statusLabel(inStatus),
                  statusColor: inColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CompactTimeChip(
                  icon: Icons.logout_rounded,
                  label: 'Check out',
                  time: outTime,
                  statusLabel: _statusLabel(outStatus),
                  statusColor: outColor,
                ),
              ),
            ],
          ),

          // ── Tour IDs ──────────────────────────────────────────────────────
          if (tourIds.isNotEmpty) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: AppColors.outline.withOpacity(0.5)),
            const SizedBox(height: 10),
            const _SectionLabel(
              icon: Icons.route_rounded,
              label: 'Tour IDs',
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: tourIds
                  .map(
                    (id) => Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: tourColor.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(20),
                    border:
                    Border.all(color: tourColor.withOpacity(0.25)),
                  ),
                  child: Text(
                    id.toString(),
                    style: TextStyle(
                      fontSize: 12,
                      color: tourColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              )
                  .toList(),
            ),
          ],

          // ── Visits ────────────────────────────────────────────────────────
          if (visits.isNotEmpty) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: AppColors.outline.withOpacity(0.5)),
            const SizedBox(height: 10),
            _SectionLabel(
              icon: Icons.location_on_rounded,
              label:
              '${visits.length} Visit${visits.length != 1 ? 's' : ''} recorded',
            ),
            const SizedBox(height: 6),
            Column(
              children: [
                ...visits.take(3).map((v) => Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: _TourVisitRow(
                    name: _visitName(v),
                    time: _visitTime(v),
                    color: tourColor,
                  ),
                )),
                if (visits.length > 3)
                  Container(
                    margin: const EdgeInsets.only(top: 2),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: tourColor.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(8),
                      border:
                      Border.all(color: tourColor.withOpacity(0.18)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.more_horiz_rounded,
                            size: 13, color: tourColor),
                        const SizedBox(width: 5),
                        Text(
                          '+${visits.length - 3} more visit${visits.length - 3 != 1 ? 's' : ''}',
                          style: TextStyle(
                            fontSize: 11,
                            color: tourColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],

          // ── Summary footer pills ──────────────────────────────────────────
          const SizedBox(height: 10),
          Divider(height: 1, color: AppColors.outline.withOpacity(0.5)),
          const SizedBox(height: 8),
          Row(
            children: [
              _MiniPill(
                icon: Icons.location_on_rounded,
                label: '${visits.length} stop${visits.length != 1 ? 's' : ''}',
                color: tourColor,
              ),
              const SizedBox(width: 6),
              _MiniPill(
                icon: Icons.route_rounded,
                label:
                '${tourIds.length} tour${tourIds.length != 1 ? 's' : ''}',
                color: tourColor,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // EMPTY STATES
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.success.withOpacity(0.08),
              shape: BoxShape.circle,
              border: Border.all(
                  color: AppColors.success.withOpacity(0.2), width: 2),
            ),
            child: const Icon(Icons.cloud_done_rounded,
                color: AppColors.success, size: 48),
          ),
          const SizedBox(height: 20),
          const Text('All Synced!',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary)),
          const SizedBox(height: 6),
          const Text(
            'No pending records. All attendance\ndata is up to date on the server.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary,
                height: 1.6),
          ),
          if (_syncedCount > 0) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.success.withOpacity(0.1),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.success.withOpacity(0.3)),
              ),
              child: Text(
                '$_syncedCount record${_syncedCount != 1 ? 's' : ''} synced this session',
                style: const TextStyle(fontSize: 12, color: AppColors.success,
                    fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // Shown when records exist but current filter returns nothing
  Widget _buildFilterEmptyState() {
    final isOffice = _activeFilter == RecordFilter.office;
    final color = isOffice ? AppColors.primary : const Color(0xFF7B5AF0);
    final icon = isOffice ? Icons.apartment_rounded : Icons.card_travel_rounded;
    final label = isOffice ? 'office' : 'tour';

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: color.withOpacity(0.08),
              shape: BoxShape.circle,
              border: Border.all(color: color.withOpacity(0.2), width: 2),
            ),
            child: Icon(icon, color: color, size: 40),
          ),
          const SizedBox(height: 16),
          Text(
            'No $label records',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800,
                color: AppColors.textPrimary),
          ),
          const SizedBox(height: 6),
          Text(
            'There are no pending $label records\nwaiting to be synced.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppColors.textSecondary,
                height: 1.6),
          ),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: () => setState(() => _activeFilter = RecordFilter.all),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.warning.withOpacity(0.1),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.warning.withOpacity(0.3)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.list_rounded, color: AppColors.warning, size: 14),
                  SizedBox(width: 6),
                  Text('Show all records',
                      style: TextStyle(fontSize: 12, color: AppColors.warning,
                          fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SYNC FAB
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildSyncFab() {
    return GestureDetector(
      onTap: _isSyncing ? null : _syncNow,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xffFEC10F), Color(0xffE5A800)],
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: const Color(0xffFEC10F).withOpacity(0.40),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isSyncing)
              const SizedBox(
                width: 18, height: 18,
                child: CircularProgressIndicator(
                    color: kOnPrimary, strokeWidth: 2),
              )
            else
              const Icon(Icons.cloud_upload_rounded, color: kOnPrimary, size: 20),
            const SizedBox(width: 10),
            Text(
              _isSyncing ? 'Syncing…' : 'Sync Now',
              style: const TextStyle(color: kOnPrimary, fontSize: 14,
                  fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FILTER CHIP WIDGET  ← NEW
// ─────────────────────────────────────────────────────────────────────────────

class _FilterChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final int count;
  final Color color;
  final bool isActive;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.icon,
    required this.count,
    required this.color,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
          decoration: BoxDecoration(
            color: isActive ? color : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isActive ? color : AppColors.outline,
              width: isActive ? 1.5 : 1,
            ),
            boxShadow: isActive
                ? [
              BoxShadow(
                color: color.withOpacity(0.25),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ]
                : [],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 13,
                color: isActive ? Colors.white : color,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isActive ? Colors.white : AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isActive
                      ? Colors.white.withOpacity(0.25)
                      : color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: isActive ? Colors.white : color,
                  ),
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
// SHARED CARD SHELL
// ─────────────────────────────────────────────────────────────────────────────

class _RecordCardShell extends StatelessWidget {
  final Color accentColor;
  final _TypeFlag typeFlag;
  final String date;
  final String empId;
  final String uniqueId;
  final Widget content;
  final VoidCallback onDownload;

  const _RecordCardShell({
    required this.accentColor,
    required this.typeFlag,
    required this.date,
    required this.empId,
    required this.uniqueId,
    required this.content,
    required this.onDownload,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: accentColor.withOpacity(0.12),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: accentColor.withOpacity(0.15)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 4,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [accentColor, accentColor.withOpacity(0.4)],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: accentColor.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(Icons.cloud_off_rounded,
                              color: accentColor, size: 18),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(date,
                                  style: const TextStyle(fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary)),
                              Text('Emp ID: $empId',
                                  style: const TextStyle(fontSize: 11.5,
                                      color: AppColors.textSecondary)),
                            ],
                          ),
                        ),
                        typeFlag,
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.warning.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: AppColors.warning.withOpacity(0.25)),
                          ),
                          child: const Text('PENDING',
                              style: TextStyle(fontSize: 11,
                                  color: AppColors.warning,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5)),
                        ),
                      ],
                    ),
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 12),
                      height: 1,
                      color: AppColors.outline.withOpacity(0.6),
                    ),
                    content,
                    const SizedBox(height: 10),
                    Container(height: 1,
                        color: AppColors.outline.withOpacity(0.4)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Icon(Icons.tag_rounded, size: 11,
                                  color: AppColors.textSecondary.withOpacity(0.6)),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(uniqueId,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 10.5,
                                        color: AppColors.textSecondary
                                            .withOpacity(0.75),
                                        fontWeight: FontWeight.w500)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: onDownload,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  accentColor.withOpacity(0.15),
                                  accentColor.withOpacity(0.08),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: accentColor.withOpacity(0.30)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.download_rounded, size: 13,
                                    color: accentColor),
                                const SizedBox(width: 5),
                                Text('Export SQL',
                                    style: TextStyle(fontSize: 11,
                                        color: accentColor,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.3)),
                              ],
                            ),
                          ),
                        ),
                      ],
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
// TYPE FLAG
// ─────────────────────────────────────────────────────────────────────────────

class _TypeFlag extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _TypeFlag({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(label.toUpperCase(),
              style: TextStyle(fontSize: 10, color: color,
                  fontWeight: FontWeight.w800, letterSpacing: 0.5)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// NET WORKED BADGE
// ─────────────────────────────────────────────────────────────────────────────

class _NetWorkedBadge extends StatelessWidget {
  final String value;
  final IconData icon;

  const _NetWorkedBadge({required this.value, this.icon = Icons.timer_rounded});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.primary.withOpacity(0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.primary.withOpacity(0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppColors.primary),
          const SizedBox(width: 4),
          Text(value,
              style: const TextStyle(fontSize: 12, color: AppColors.primary,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TYPE COUNT PILL
// ─────────────────────────────────────────────────────────────────────────────

class _TypeCountPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _TypeCountPill({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(fontSize: 10.5, color: color,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// REUSABLE WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

class _StatCell extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _StatCell({required this.icon, required this.label,
    required this.value, required this.color});

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Icon(icon, color: color, size: 17),
        const SizedBox(height: 3),
        Text(value,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800,
                color: color),
            textAlign: TextAlign.center),
        Text(label,
            style: const TextStyle(fontSize: 10,
                color: AppColors.textSecondary),
            textAlign: TextAlign.center),
      ],
    ),
  );
}

class _TimeChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String time;
  final String statusLabel;
  final Color statusColor;
  final String? dateTime;

  const _TimeChip({
    required this.icon,
    required this.label,
    required this.time,
    required this.statusLabel,
    required this.statusColor,
    this.dateTime,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: statusColor.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: statusColor.withOpacity(0.22)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: statusColor.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: statusColor, size: 16),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(label,
                        style: TextStyle(fontSize: 10, color: statusColor,
                            fontWeight: FontWeight.w700, letterSpacing: 0.3)),
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(statusLabel,
                          style: TextStyle(fontSize: 9, color: statusColor,
                              fontWeight: FontWeight.w800, letterSpacing: 0.4)),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(time,
                    style: const TextStyle(fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary)),
              ],
            ),
          ),
          if (dateTime != null) ...[
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Icon(Icons.calendar_today_rounded, size: 11,
                    color: statusColor.withOpacity(0.6)),
                const SizedBox(height: 3),
                Text(dateTime!,
                    style: TextStyle(fontSize: 10,
                        color: statusColor.withOpacity(0.75),
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _MiniPill({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 11),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(fontSize: 10.5, color: color,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _CompactTimeChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String time;
  final String statusLabel;
  final Color statusColor;

  const _CompactTimeChip({
    required this.icon,
    required this.label,
    required this.time,
    required this.statusLabel,
    required this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: statusColor.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: statusColor.withOpacity(0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: statusColor),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: statusColor,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            time,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Container(
            padding:
            const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: statusColor.withOpacity(0.10),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              statusLabel,
              style: TextStyle(
                fontSize: 9.5,
                color: statusColor,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final IconData icon;
  final String label;

  const _SectionLabel({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 12, color: AppColors.textSecondary),
        const SizedBox(width: 5),
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
            letterSpacing: 0.6,
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _TOUR VISIT ROW  (single visit entry with name + time)
// ─────────────────────────────────────────────────────────────────────────────

class _TourVisitRow extends StatelessWidget {
  final String name;
  final String time;
  final Color color;

  const _TourVisitRow({
    required this.name,
    required this.time,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withOpacity(0.15)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: color.withOpacity(0.10),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(Icons.school_rounded, size: 12, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (time.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              time,
              style: TextStyle(
                fontSize: 11,
                color: color.withOpacity(0.80),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}