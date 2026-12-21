import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hr/api_helper/api.dart';
import 'package:intl/intl.dart';

import '../../components/color_const.dart';
import '../../components/custom_appbar.dart';
import '../../components/drawer.dart';
import '../../modals/attendance_history_modal.dart' show AttendanceHistoryModel;

// ─────────────────────────────────────────────────────────────────────────────
// ATTENDANCE HISTORY SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class AttendanceHistoryScreen extends StatefulWidget {
  final String empId;

  const AttendanceHistoryScreen({super.key, required this.empId});

  @override
  State<AttendanceHistoryScreen> createState() =>
      _AttendanceHistoryScreenState();
}

class _AttendanceHistoryScreenState extends State<AttendanceHistoryScreen>
    with TickerProviderStateMixin {
  // ── Data ──────────────────────────────────────────────────────────────────
  List<AttendanceHistoryModel> _allRecords = [];
  bool _isLoading = true;
  bool _isNoInternet = false;
  String? _errorMessage;

  // ── Toggle: 'office' | 'tour' ─────────────────────────────────────────────
  String _selectedType = 'office';

  // ── Date filter ───────────────────────────────────────────────────────────
  DateTime? _selectedDate;

  // ── Animation ─────────────────────────────────────────────────────────────
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;
  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;

  // ─────────────────────────────────────────────────────────────────────────
  // LIFECYCLE
  // ─────────────────────────────────────────────────────────────────────────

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

    _fadeCtrl = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);

    _loadHistory();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _fadeCtrl.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // INTERNET CHECK
  // ─────────────────────────────────────────────────────────────────────────

  Future<bool> _hasInternet() async {
    final results = await Connectivity().checkConnectivity();
    return results.isNotEmpty && !results.contains(ConnectivityResult.none);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // DATA
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _loadHistory() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _isNoInternet = false;
    });

    final connected = await _hasInternet();
    if (!connected) {
      setState(() {
        _isNoInternet = true;
        _isLoading = false;
      });
      return;
    }

    try {
      final records = await ApiHelper.getAttendanceHistory(widget.empId);
      setState(() {
        _allRecords = records;
        _isLoading = false;
      });
      _fadeCtrl.forward(from: 0);
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // FILTERS
  // ─────────────────────────────────────────────────────────────────────────

  List<AttendanceHistoryModel> get _filtered {
    return _allRecords.where((r) {
      // Type filter: 'office' shows all non-tour (visit_type != 'tour'),
      // 'tour' shows tour records. Adjust the visit_type string as per API.
      final matchType =
          _selectedType == 'tour'
              ? r.visitType.toLowerCase() == 'tour'
              : r.visitType.toLowerCase() != 'tour';

      // Date filter
      bool matchDate = true;
      if (_selectedDate != null) {
        try {
          final recDate = DateTime.parse(r.attendanceDate);
          matchDate =
              recDate.year == _selectedDate!.year &&
              recDate.month == _selectedDate!.month &&
              recDate.day == _selectedDate!.day;
        } catch (_) {
          matchDate = false;
        }
      }

      return matchType && matchDate;
    }).toList();
  }

  int get _officeCount =>
      _allRecords.where((r) => r.visitType.toLowerCase() != 'tour').length;
  int get _tourCount =>
      _allRecords.where((r) => r.visitType.toLowerCase() == 'tour').length;

  // ─────────────────────────────────────────────────────────────────────────
  // DATE PICKER
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _pickDate() async {
    HapticFeedback.lightImpact();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder:
          (ctx, child) => Theme(
            data: Theme.of(ctx).copyWith(
              colorScheme: ColorScheme.light(
                primary: AppColors.primary,
                onPrimary: Colors.white,
                surface: Colors.white,
              ),
              textButtonTheme: TextButtonThemeData(
                style: TextButton.styleFrom(foregroundColor: AppColors.primary),
              ),
              dialogBackgroundColor: Colors.white,
              dialogTheme: const DialogTheme(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(20)),
                ),
              ),
            ),
            child: child!,
          ),
    );

    if (picked != null) {
      HapticFeedback.selectionClick();
      setState(() => _selectedDate = picked);
      _fadeCtrl.forward(from: 0);
    }
  }

  void _clearDate() {
    HapticFeedback.lightImpact();
    setState(() => _selectedDate = null);
    _fadeCtrl.forward(from: 0);
  }

  void _switchType(String type) {
    if (_selectedType == type) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedType = type);
    _fadeCtrl.forward(from: 0);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ─────────────────────────────────────────────────────────────────────────

  String _fmtDate(String? iso) {
    if (iso == null || iso.isEmpty) return '--';
    try {
      final dt = DateTime.parse(iso);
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
      return '${dy[dt.weekday - 1]}, ${dt.day} ${mo[dt.month - 1]} ${dt.year}';
    } catch (_) {
      return iso;
    }
  }

  String _fmtTime(String? raw) {
    if (raw == null || raw.isEmpty) return '--';
    try {
      // Handle HH:mm:ss or HH:mm
      final parts = raw.trim().split(':');
      final h = int.parse(parts[0]);
      final m = parts[1].padLeft(2, '0');
      final disp = h > 12 ? h - 12 : (h == 0 ? 12 : h);
      return '$disp:$m ${h >= 12 ? 'PM' : 'AM'}';
    } catch (_) {
      return raw;
    }
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'present':
        return AppColors.success;
      case 'absent':
        return const Color(0xFFE53935);
      case 'late':
        return const Color(0xFFF57C00);
      case 'half day':
      case 'half_day':
        return const Color(0xFF7B5AF0);
      case 'on leave':
      case 'leave':
        return const Color(0xFF0288D1);
      default:
        return AppColors.primary;
    }
  }

  IconData _statusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'present':
        return Icons.check_circle_rounded;
      case 'absent':
        return Icons.cancel_rounded;
      case 'late':
        return Icons.watch_later_rounded;
      case 'half day':
      case 'half_day':
        return Icons.timelapse_rounded;
      case 'on leave':
      case 'leave':
        return Icons.beach_access_rounded;
      default:
        return Icons.info_rounded;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;

    return Scaffold(
      backgroundColor: AppColors.background,
      drawer: const AppDrawer(),
      appBar: CustomFormAppBar(
        title: 'Attendance History',
        backgroundColor: AppColors.primary,
      ),
      body:
          _isLoading
              ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.primary,
                      ),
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
              )
              : _isNoInternet
              ? _buildNoInternetState()
              : _errorMessage != null
              ? _buildErrorState()
              : CustomScrollView(
                physics: const BouncingScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: _buildHeader()),
                  SliverToBoxAdapter(child: _buildStatsBar()),
                  SliverToBoxAdapter(child: _buildToggleAndFilter()),
                  if (filtered.isEmpty)
                    SliverFillRemaining(child: _buildEmptyState())
                  else ...[
                    SliverToBoxAdapter(
                      child: _buildSectionHeader(filtered.length),
                    ),
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (ctx, i) => FadeTransition(
                          opacity: _fadeAnim,
                          child: _buildHistoryCard(filtered[i], i),
                        ),
                        childCount: filtered.length,
                      ),
                    ),
                  ],
                  const SliverToBoxAdapter(child: SizedBox(height: 32)),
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
              child: const Icon(
                Icons.history_rounded,
                color: AppColors.primary,
                size: 26,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Attendance Records',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Your complete attendance history',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppColors.primary.withOpacity(0.3),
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
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Icon(
                          Icons.bar_chart_rounded,
                          color: AppColors.primary,
                          size: 13,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${_allRecords.length} total record${_allRecords.length != 1 ? 's' : ''}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            GestureDetector(
              onTap: _isLoading ? null : _loadHistory,
              child: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppColors.outline),
                ),
                child: const Icon(
                  Icons.refresh_rounded,
                  color: AppColors.primary,
                  size: 18,
                ),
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
    final presentCount =
        _allRecords.where((r) => r.status.toLowerCase() == 'present').length;
    final absentCount =
        _allRecords.where((r) => r.status.toLowerCase() == 'absent').length;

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
            icon: Icons.list_alt_rounded,
            label: 'Total',
            value: '${_allRecords.length}',
            color: AppColors.primary,
          ),
          Container(width: 1, height: 32, color: AppColors.outline),
          _StatCell(
            icon: Icons.apartment_rounded,
            label: 'Office',
            value: '$_officeCount',
            color: AppColors.primary,
          ),
          Container(width: 1, height: 32, color: AppColors.outline),
          _StatCell(
            icon: Icons.card_travel_rounded,
            label: 'Tour',
            value: '$_tourCount',
            color: const Color(0xFF7B5AF0),
          ),
          Container(width: 1, height: 32, color: AppColors.outline),
          _StatCell(
            icon: Icons.check_circle_rounded,
            label: 'Present',
            value: '$presentCount',
            color: AppColors.success,
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TOGGLE + DATE FILTER
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildToggleAndFilter() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Type Toggle ──────────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.outline.withOpacity(0.5)),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withOpacity(0.07),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                _ToggleTab(
                  icon: Icons.apartment_rounded,
                  label: 'Office',
                  count: _officeCount,
                  isSelected: _selectedType == 'office',
                  selectedColor: AppColors.primary,
                  onTap: () => _switchType('office'),
                ),
                const SizedBox(width: 4),
                _ToggleTab(
                  icon: Icons.card_travel_rounded,
                  label: 'Tour',
                  count: _tourCount,
                  isSelected: _selectedType == 'tour',
                  selectedColor: const Color(0xFF7B5AF0),
                  onTap: () => _switchType('tour'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // ── Date Filter ──────────────────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: _pickDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color:
                            _selectedDate != null
                                ? AppColors.primary.withOpacity(0.4)
                                : AppColors.outline.withOpacity(0.6),
                        width: _selectedDate != null ? 1.5 : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withOpacity(0.06),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withOpacity(0.09),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.calendar_month_rounded,
                            color: AppColors.primary,
                            size: 15,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _selectedDate != null
                                ? DateFormat(
                                  'EEE, dd MMM yyyy',
                                ).format(_selectedDate!)
                                : 'Filter by date',
                            style: TextStyle(
                              fontSize: 13,
                              color:
                                  _selectedDate != null
                                      ? AppColors.textPrimary
                                      : AppColors.textSecondary,
                              fontWeight:
                                  _selectedDate != null
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: AppColors.textSecondary,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_selectedDate != null) ...[
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: _clearDate,
                  child: Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.red.withOpacity(0.25)),
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      color: Colors.red,
                      size: 18,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SECTION HEADER
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildSectionHeader(int count) {
    final isTour = _selectedType == 'tour';
    final color = isTour ? const Color(0xFF7B5AF0) : AppColors.primary;
    final icon = isTour ? Icons.card_travel_rounded : Icons.apartment_rounded;
    final label = isTour ? 'Tour Records' : 'Office Records';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: color, size: 15),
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
          if (_selectedDate != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                DateFormat('dd MMM').format(_selectedDate!),
                style: TextStyle(
                  fontSize: 10.5,
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: color.withOpacity(0.08),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: color.withOpacity(0.2)),
            ),
            child: Text(
              '$count record${count != 1 ? 's' : ''}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HISTORY CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildHistoryCard(AttendanceHistoryModel item, int index) {
    final isTour = item.visitType.toLowerCase() == 'tour';
    final accentColor = isTour ? const Color(0xFF7B5AF0) : AppColors.primary;
    final statusColor = _statusColor(item.status);
    final statusIcon = _statusIcon(item.status);

    final isLate = item.lateFlag == 1;
    final isEarlyExit = item.earlyExitFlag == 1;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: accentColor.withOpacity(0.10),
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
                    // ── Card Header ─────────────────────────────────────
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: accentColor.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            isTour
                                ? Icons.card_travel_rounded
                                : Icons.apartment_rounded,
                            color: accentColor,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _fmtDate(item.attendanceDate),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                isTour ? 'Tour Visit' : 'Office Attendance',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: statusColor.withOpacity(0.3),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(statusIcon, size: 12, color: statusColor),
                              const SizedBox(width: 4),
                              Text(
                                item.status.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: statusColor,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 12),
                      height: 1,
                      color: AppColors.outline.withOpacity(0.6),
                    ),

                    // ── Time chips ─────────────────────────────────────
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _HistoryTimeChip(
                          icon: Icons.login_rounded,
                          label: 'Login',
                          time: _fmtTime(item.loginTime),
                          color: isLate ? const Color(0xFFE53935) : AppColors.success,
                          date: _fmtDate(item.attendanceDate),
                        ),
                        _HistoryTimeChip(
                          icon: Icons.logout_rounded,
                          label: 'Logout',
                          time: _fmtTime(item.logoutTime),
                          color: isEarlyExit ? const Color(0xFFE53935) : AppColors.success,
                          date: _fmtDate(item.attendanceDate),
                        ),
                      ],
                    ),

                    // ── Late / Early Exit flags ─────────────────────────
                    if (isLate || isEarlyExit) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (isLate)
                            _FlagBadge(
                              icon: Icons.watch_later_rounded,
                              label: 'Late Login',
                            ),
                          if (isEarlyExit)
                            _FlagBadge(
                              icon: Icons.exit_to_app_rounded,
                              label: 'Early Exit',
                            ),
                        ],
                      ),
                    ],

                    // ── Location details ────────────────────────────────
                    if ((item.loginLocationName != null &&
                        item.loginLocationName!.isNotEmpty) ||
                        (item.logoutLocationName != null &&
                            item.logoutLocationName!.isNotEmpty)) ...[
                      const SizedBox(height: 12),
                      if (item.loginLocationName != null &&
                          item.loginLocationName!.isNotEmpty)
                        _LocationRow(
                          icon: Icons.my_location_rounded,
                          label: 'Login Location',
                          value: item.loginLocationName!,
                          color: AppColors.success,
                        ),
                      if (item.logoutLocationName != null &&
                          item.logoutLocationName!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _LocationRow(
                          icon: Icons.location_on_rounded,
                          label: 'Logout Location',
                          value: item.logoutLocationName!,
                          color: const Color(0xFFF57C00),
                        ),
                      ],
                    ],

                    // ── Tour IDs (if tour) ─────────────────────────────
                    if (isTour &&
                        item.tourId != null &&
                        item.tourId!.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(
                            Icons.route_rounded,
                            size: 13,
                            color: accentColor.withOpacity(0.75),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Tour ID:',
                            style: TextStyle(
                              fontSize: 11,
                              color: accentColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 6),
                          _buildTourIdChips(item.tourId!, accentColor),
                        ],
                      ),
                    ],

                    // ── Visit type tag ─────────────────────────────────
                    const SizedBox(height: 10),
                    Container(
                      height: 1,
                      color: AppColors.outline.withOpacity(0.4),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          Icons.category_rounded,
                          size: 11,
                          color: AppColors.textSecondary.withOpacity(0.6),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          item.visitType.isEmpty ? '--' : item.visitType,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: AppColors.textSecondary.withOpacity(0.75),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: accentColor.withOpacity(0.09),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: accentColor.withOpacity(0.25),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isTour
                                    ? Icons.card_travel_rounded
                                    : Icons.apartment_rounded,
                                size: 11,
                                color: accentColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isTour ? 'TOUR' : 'OFFICE',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: accentColor,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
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

  Widget _buildTourIdChips(String tourIdRaw, Color color) {
    List<dynamic> ids = [];
    try {
      ids = jsonDecode(tourIdRaw) as List;
    } catch (_) {
      ids = [tourIdRaw];
    }

    return Expanded(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children:
              ids
                  .map(
                    (id) => Container(
                      margin: const EdgeInsets.only(right: 5),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: color.withOpacity(0.22)),
                      ),
                      child: Text(
                        id.toString(),
                        style: TextStyle(
                          fontSize: 11,
                          color: color,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                  .toList(),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // EMPTY STATE
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildEmptyState() {
    final hasDateFilter = _selectedDate != null;
    final isTour = _selectedType == 'tour';
    final accentColor = isTour ? const Color(0xFF7B5AF0) : AppColors.primary;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: accentColor.withOpacity(0.08),
                shape: BoxShape.circle,
                border: Border.all(
                  color: accentColor.withOpacity(0.2),
                  width: 2,
                ),
              ),
              child: Icon(
                hasDateFilter
                    ? Icons.event_busy_rounded
                    : isTour
                    ? Icons.card_travel_rounded
                    : Icons.apartment_rounded,
                color: accentColor,
                size: 48,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              hasDateFilter
                  ? 'No Records Found'
                  : 'No ${isTour ? 'Tour' : 'Office'} Records',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasDateFilter
                  ? 'No ${isTour ? 'tour' : 'office'} attendance data found for\n${DateFormat('EEEE, dd MMMM yyyy').format(_selectedDate!)}.'
                  : 'No ${isTour ? 'tour' : 'office'} attendance records are\navailable for your account yet.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                color: AppColors.textSecondary,
                height: 1.6,
              ),
            ),
            if (hasDateFilter) ...[
              const SizedBox(height: 20),
              GestureDetector(
                onTap: _clearDate,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: accentColor.withOpacity(0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.clear_rounded, color: accentColor, size: 15),
                      const SizedBox(width: 6),
                      Text(
                        'Clear Date Filter',
                        style: TextStyle(
                          fontSize: 13,
                          color: accentColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // NO INTERNET STATE
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildNoInternetState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: const Color(0xFF0288D1).withOpacity(0.08),
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFF0288D1).withOpacity(0.2),
                  width: 2,
                ),
              ),
              child: const Icon(
                Icons.wifi_off_rounded,
                color: Color(0xFF0288D1),
                size: 52,
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'No Internet Connection',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Looks like you\'re offline.\nPlease check your Wi-Fi or mobile data\nand try again.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: AppColors.textSecondary,
                height: 1.65,
              ),
            ),
            const SizedBox(height: 28),
            GestureDetector(
              onTap: _loadHistory,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xffFEC10F), Color(0xffE5A800)],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xffFEC10F).withOpacity(0.38),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, color: Colors.white, size: 18),
                    SizedBox(width: 8),
                    Text(
                      'Try Again',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ERROR STATE
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.08),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.red.withOpacity(0.2),
                  width: 2,
                ),
              ),
              child: const Icon(
                Icons.cloud_off_rounded,
                color: Colors.red,
                size: 48,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Failed to Load',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Unable to fetch attendance history.\nPlease check your connection and retry.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                color: AppColors.textSecondary,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: _loadHistory,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xffFEC10F), Color(0xffE5A800)],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xffFEC10F).withOpacity(0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded, color: Colors.white, size: 17),
                    SizedBox(width: 8),
                    Text(
                      'Retry',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TOGGLE TAB WIDGET
// ─────────────────────────────────────────────────────────────────────────────

class _ToggleTab extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final bool isSelected;
  final Color selectedColor;
  final VoidCallback onTap;

  const _ToggleTab({
    required this.icon,
    required this.label,
    required this.count,
    required this.isSelected,
    required this.selectedColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: isSelected ? selectedColor : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow:
                isSelected
                    ? [
                      BoxShadow(
                        color: selectedColor.withOpacity(0.30),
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
                size: 15,
                color: isSelected ? Colors.white : AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 6),
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color:
                      isSelected
                          ? Colors.white.withOpacity(0.25)
                          : AppColors.outline.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: isSelected ? Colors.white : AppColors.textSecondary,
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
// HISTORY TIME CHIP
// ─────────────────────────────────────────────────────────────────────────────

class _HistoryTimeChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String time;
  final Color color;
  final String? date; // NEW

  const _HistoryTimeChip({
    required this.icon,
    required this.label,
    required this.time,
    required this.color,
    this.date, // NEW
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 13),
          ),
          const SizedBox(width: 9),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: color,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                time,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              // NEW: show day below time
              if (date != null && date!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  date!,
                  style: TextStyle(
                    fontSize: 10,
                    color: color.withOpacity(0.75),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// FLAG BADGE (Late / Early Exit)
// ─────────────────────────────────────────────────────────────────────────────

class _FlagBadge extends StatelessWidget {
  final IconData icon;
  final String label;

  const _FlagBadge({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFFE53935);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// LOCATION ROW
// ─────────────────────────────────────────────────────────────────────────────

class _LocationRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _LocationRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 11, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: color,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
// ─────────────────────────────────────────────────────────────────────────────
// STAT CELL (reused from PendingSyncScreen pattern)
// ─────────────────────────────────────────────────────────────────────────────

class _StatCell extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _StatCell({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Icon(icon, color: color, size: 17),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: color,
          ),
          textAlign: TextAlign.center,
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}
