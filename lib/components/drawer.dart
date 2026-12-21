import 'dart:io';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hr/components/responsive_helper.dart';
import 'package:hr/components/snackbar.dart';
import 'package:hr/forms/attendance_screen/attendance_screen.dart';
import 'package:hr/forms/tour_attendance_screen/tour_screen.dart';

import '../controller/user_data_controller.dart';
import '../forms/attendance_history/attendace_history.dart';
import '../forms/leave_application/leave_application.dart';
import '../forms/login/login_screen.dart';
import '../forms/pending_sync/pending_sync_screen.dart';
import '../forms/profile/profile_page.dart';
import '../splash/mode_splash.dart';
import 'app_version.dart';
import 'color_const.dart';
import '../shared_preferences/shared_preferences.dart';

// ── Yellow-primary color helpers ─────────────────────────────────────────────
// Use these for any text / icon rendered ON TOP of the yellow background.
const Color kOnPrimary = Color(0xFF1A1200); // near-black warm tone
const Color kPrimaryDark = Color(0xFFE5A800); // darker amber for gradient end
// ─────────────────────────────────────────────────────────────────────────────

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final responsive = Responsive(context);
    final userCtrl = Get.find<UserDataController>();

    // ── Reactive toggle: false = Office, true = Tour ──────────────────────
    final RxBool isTourMode = false.obs;

    // Load saved value
    UserSession.getAttendanceMode().then((value) {
      isTourMode.value = value;
    });

    final double screenWidth = MediaQuery.of(context).size.width;
    final double drawerWidth = screenWidth < 600 ? 0.80 : 0.60;

    Future<void> logout() async {
      await UserSession.logout();
      customSnackbarPremium("Success", "Logged out successfully", "success");
      Get.offAll(() => LoginScreen());
    }

    final String version =
        AppVersion.getCurrentVersion() != null
            ? AppVersion.getCurrentVersion()!.toUpperCase()
            : "VERSION";

    return FractionallySizedBox(
      widthFactor: drawerWidth,
      child: Drawer(
        child: Container(
          color: AppColors.background,
          child: Column(
            children: [
              // ── HEADER ──────────────────────────────────────────────────
              Obx(() {
                final name =
                    userCtrl.userName.value.isNotEmpty
                        ? userCtrl.userName.value.toUpperCase()
                        : 'EMPLOYEE';
                final designation =
                    userCtrl.designation.value.isNotEmpty
                        ? userCtrl.designation.value
                        : '';
                final initials = userCtrl.initials.value;

                return Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      // Yellow → darker amber — both are opaque & readable
                      colors: [Color(0xffFEC10F), kPrimaryDark],
                    ),
                  ),
                  padding: EdgeInsets.fromLTRB(
                    24,
                    MediaQuery.of(context).padding.top + 28,
                    24,
                    32,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          // Avatar
                          Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.black.withOpacity(0.20),
                                width: 2.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.18),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: CircleAvatar(
                              radius: responsive.responsiveValue(
                                small: 34,
                                medium: 38,
                                large: 42,
                              ),
                              backgroundColor: Colors.black.withOpacity(0.08),

                              // ❌ Remove image
                              backgroundImage: null,

                              // ✅ Always show initials
                              child: Text(
                                initials,
                                style: const TextStyle(
                                  color: kOnPrimary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          // Name + Designation
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: TextStyle(
                                    // Dark text ON yellow header
                                    color: kOnPrimary,
                                    fontSize: responsive.responsiveValue(
                                      small: 15,
                                      medium: 16,
                                      large: 17,
                                    ),
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (designation.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    designation,
                                    style: TextStyle(
                                      // Slightly muted dark text on yellow
                                      color: kOnPrimary.withOpacity(0.72),
                                      fontSize: responsive.responsiveValue(
                                        small: 11,
                                        medium: 12,
                                        large: 12.5,
                                      ),
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      // Divider
                      Container(
                        height: 1,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.black.withOpacity(0.0),
                              Colors.black.withOpacity(0.20),
                              Colors.black.withOpacity(0.0),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Version pill
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.10),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: Colors.black.withOpacity(0.18),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  color: kOnPrimary.withOpacity(0.65),
                                  size: 11,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  version,
                                  style: TextStyle(
                                    color: kOnPrimary.withOpacity(0.85),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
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
                );
              }),

              // ── MENU ITEMS + ATTENDANCE MODE PILL ───────────────────────
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                  children: [
                    _SectionLabel(label: 'NAVIGATION'),
                    const SizedBox(height: 10),
                    _MenuItem(
                      icon: Icons.dashboard_rounded,
                      title: 'Home',
                      subtitle: 'Back to dashboard',
                      iconColor: AppColors.primary,
                      onTap: () async {
                        final isTourMode =
                            await UserSession.getAttendanceMode();
                        Get.close(1);
                        if (isTourMode) {
                          Get.to(() => TourAttendanceScreen());
                        } else {
                          Get.to(() => AttendanceScreen());
                        }
                      },
                    ),
                    _MenuItem(
                      icon: Icons.person_rounded,
                      title: 'Profile',
                      subtitle: 'View your profile',
                      iconColor: AppColors.secondary,
                      onTap: () => Get.to(() => ProfileScreen()),
                    ),
                    const SizedBox(height: 20),
                    _SectionLabel(label: 'ACCOUNT'),
                    const SizedBox(height: 10),
                    _MenuItem(
                      icon: Icons.event_note_rounded,
                      title: 'Apply Leave',
                      subtitle: 'Submit a new leave application',
                      iconColor: const Color(0xFF1E88E5), // blue
                      // onTap: () => {}
                      onTap: () => Get.to(() => const LeaveApplication()),
                    ),

                    const SizedBox(height: 10),
                    _MenuItem(
                      icon: Icons.history_rounded,
                      title: 'Attendance History',
                      subtitle: 'View your past attendance records',
                      iconColor: AppColors.primary,
                      onTap:
                          () => Get.to(
                            () => AttendanceHistoryScreen(
                          empId: userCtrl.empId.value,
                        ),
                      ),
                      isDestructive: false,
                    ),
                    _MenuItem(
                      icon: Icons.sync_problem_rounded,
                      title: 'Pending Attendance',
                      subtitle: 'Check your pending attendance',
                      iconColor: const Color(0xFFE53935),
                      onTap: () => Get.to(() => const PendingSyncScreen()),
                      isDestructive: true,
                    ),

                    _MenuItem(
                      icon: Icons.logout_rounded,
                      title: 'Logout',
                      subtitle: 'Sign out of your account',
                      iconColor: const Color(0xFFE53935),
                      onTap: logout,
                      isDestructive: true,
                    ),
                    // $2y$12$MiAmyNE56PI3X5gRq5SmDuwbiTvfic7QNU.SygDW3tNEm3LiSiC.i
                    // // ── ATTENDANCE MODE PILL (between Logout & footer) ────
                    // const SizedBox(height: 8),
                    // Obx(
                    //   () => _AttendanceModePill(
                    //     isTourMode: isTourMode.value,
                    //     onChanged: (value) async {
                    //       isTourMode.value = value;
                    //       await UserSession.setAttendanceMode(value);
                    //       Get.close(1);
                    //       Get.to(
                    //         () => AttendanceSplashScreen(isTourMode: value),
                    //         transition: Transition.fade,
                    //         duration: const Duration(milliseconds: 400),
                    //       );
                    //     },
                    //   ),
                    // ),
                  ],
                ),
              ),

              // ── FOOTER ───────────────────────────────────────────────────
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    top: BorderSide(color: AppColors.outline, width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.business_rounded,
                        color: AppColors.primary,
                        size: 14,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Attendance Management System',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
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
// ATTENDANCE MODE PILL
// ─────────────────────────────────────────────────────────────────────────────

class _AttendanceModePill extends StatelessWidget {
  final bool isTourMode;
  final ValueChanged<bool> onChanged;

  const _AttendanceModePill({
    required this.isTourMode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    const Color activeColor = AppColors.primary; // 0xffFEC10F yellow

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: activeColor.withOpacity(0.30)),
        boxShadow: [
          BoxShadow(
            color: activeColor.withOpacity(0.07),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          // ── Left: label + current mode ─────────────────────────────────
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Attendance Mode',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(
                      isTourMode
                          ? Icons.card_travel_rounded
                          : Icons.apartment_rounded,
                      size: 12,
                      // Yellow icon on white bg — fine for contrast
                      color: activeColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isTourMode ? 'Tour' : 'Office',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        // Yellow text on white bg — fine for contrast
                        color: activeColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ── Right: animated pill toggle ────────────────────────────────
          GestureDetector(
            onTap: () => onChanged(!isTourMode),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeInOut,
              width: 120,
              height: 34,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: activeColor.withOpacity(0.10),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: activeColor.withOpacity(0.35),
                  width: 1,
                ),
              ),
              child: Stack(
                children: [
                  // Sliding yellow thumb
                  AnimatedAlign(
                    alignment:
                        isTourMode
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeInOut,
                    child: Container(
                      width: 57,
                      decoration: BoxDecoration(
                        // Yellow thumb background
                        color: activeColor,
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                  ),

                  // Labels row
                  Row(
                    children: [
                      // Office tab
                      Expanded(
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.apartment_rounded,
                                size: 11,
                                // Active (on yellow thumb) → dark; inactive → muted yellow
                                color:
                                    !isTourMode
                                        ? kOnPrimary
                                        : activeColor.withOpacity(0.55),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'Office',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color:
                                      !isTourMode
                                          ? kOnPrimary
                                          : activeColor.withOpacity(0.55),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Tour tab
                      Expanded(
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.card_travel_rounded,
                                size: 11,
                                color:
                                    isTourMode
                                        ? kOnPrimary
                                        : activeColor.withOpacity(0.55),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'Tour',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color:
                                      isTourMode
                                          ? kOnPrimary
                                          : activeColor.withOpacity(0.55),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SECTION LABEL
// ─────────────────────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w700,
        color: AppColors.textSecondary.withOpacity(0.6),
        letterSpacing: 1.2,
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// MENU ITEM
// ─────────────────────────────────────────────────────────────────────────────

class _MenuItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color iconColor;
  final VoidCallback onTap;
  final bool isDestructive;

  const _MenuItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.iconColor,
    required this.onTap,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color:
                  isDestructive
                      ? iconColor.withOpacity(0.15)
                      : AppColors.outline.withOpacity(0.6),
            ),
            boxShadow: [
              BoxShadow(
                color: iconColor.withOpacity(0.06),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              // Icon badge
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: iconColor, size: 18),
              ),
              const SizedBox(width: 13),
              // Title + subtitle
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color:
                            isDestructive ? iconColor : AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              // Arrow chevron
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.outline),
                ),
                child: Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
