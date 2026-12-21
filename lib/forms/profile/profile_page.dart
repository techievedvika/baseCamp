import 'dart:io';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../components/color_const.dart';
import '../../components/responsive_helper.dart';
import '../../controller/user_data_controller.dart';


class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with TickerProviderStateMixin {
  late final UserDataController _userCtrl;

  late AnimationController _headerAnimationController;
  late AnimationController _contentAnimationController;
  late Animation<double> _headerFadeAnimation;
  late Animation<Offset> _headerSlideAnimation;
  late Animation<double> _avatarScaleAnimation;

  @override
  void initState() {
    super.initState();
    _userCtrl = Get.find<UserDataController>();
    _setupAnimations();

    // Start animations after the first frame so data is ready
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _headerAnimationController.forward();
      Future.delayed(const Duration(milliseconds: 200), () {
        if (mounted) _contentAnimationController.forward();
      });
    });
  }

  void _setupAnimations() {
    _headerAnimationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _contentAnimationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _headerFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _headerAnimationController,
        curve: Curves.easeOut,
      ),
    );

    _headerSlideAnimation = Tween<Offset>(
      begin: const Offset(0, -0.5),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _headerAnimationController,
        curve: Curves.easeOutCubic,
      ),
    );

    _avatarScaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _contentAnimationController,
        curve: Curves.elasticOut,
      ),
    );
  }

  @override
  void dispose() {
    _headerAnimationController.dispose();
    _contentAnimationController.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final responsive = Responsive(context);

    return Obx(() {
      if (_userCtrl.isLoading.value) {
        return Scaffold(
          backgroundColor: Colors.grey.shade50,
          body: _buildLoader(),
        );
      }

      return Scaffold(
        backgroundColor: Colors.grey.shade50,
        body: _buildProfileView(responsive),
      );
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // LOADER
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildLoader() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 60,
            height: 60,
            child: CircularProgressIndicator(
              color: AppColors.primary,
              strokeWidth: 4,
              backgroundColor: AppColors.primary.withOpacity(0.1),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Loading profile...',
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // MAIN PROFILE VIEW
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildProfileView(Responsive responsive) {
    final fullName = [
      _userCtrl.firstName.value,
      if (_userCtrl.middleName.value.isNotEmpty) _userCtrl.middleName.value,
      if (_userCtrl.lastName.value.isNotEmpty) _userCtrl.lastName.value,
    ].map((e) => e.toTitleCase()).join(' ');

    final photoPath = _userCtrl.localPhotoPath.value;
    final photoUrl = _userCtrl.photoUrl.value;

    ImageProvider? avatarImage;
    if (photoPath.isNotEmpty) {
      avatarImage = FileImage(File(photoPath));
    } else if (photoUrl.isNotEmpty) {
      avatarImage = NetworkImage(photoUrl);
    }

    return CustomScrollView(
      slivers: [
        // ── SliverAppBar ─────────────────────────────────────────────────
        SliverAppBar(
          expandedHeight: 330, // increased from 280 to fit timings row
          pinned: true,
          elevation: 0,
          backgroundColor: AppColors.primary,
          iconTheme: const IconThemeData(color: Colors.white),
          flexibleSpace: FlexibleSpaceBar(
            background: FadeTransition(
              opacity: _headerFadeAnimation,
              child: SlideTransition(
                position: _headerSlideAnimation,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AppColors.primary,
                        AppColors.primary.withOpacity(0.8),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(height: 60),

                      // ── Avatar ─────────────────────────────────────────
                      ScaleTransition(
                        scale: _avatarScaleAnimation,
                        child: Hero(
                          tag: 'profile_avatar',
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 4),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.2),
                                  blurRadius: 20,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: CircleAvatar(
                              radius: 60,
                              backgroundColor: Colors.white,

                              // ❌ Remove image
                              backgroundImage: null,

                              // ✅ Always show initials
                              child: Text(
                                _userCtrl.initials.value,
                                style: TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // ── Name ───────────────────────────────────────────
                      TweenAnimationBuilder<double>(
                        duration: const Duration(milliseconds: 800),
                        tween: Tween(begin: 0.0, end: 1.0),
                        curve: Curves.easeOut,
                        builder:
                            (context, value, child) => Opacity(
                              opacity: value,
                              child: Transform.translate(
                                offset: Offset(0, 20 * (1 - value)),
                                child: child,
                              ),
                            ),
                        child: Text(
                          fullName,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: responsive.responsiveValue(
                              small: 24,
                              medium: 26,
                              large: 28,
                            ),
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),

                      const SizedBox(height: 8),

                      // ── Role / Designation ─────────────────────────────
                      TweenAnimationBuilder<double>(
                        duration: const Duration(milliseconds: 1000),
                        tween: Tween(begin: 0.0, end: 1.0),
                        curve: Curves.easeOut,
                        builder:
                            (context, value, child) => Opacity(
                              opacity: value,
                              child: Transform.translate(
                                offset: Offset(0, 20 * (1 - value)),
                                child: child,
                              ),
                            ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.3),
                              width: 1,
                            ),
                          ),
                          child: Text(
                            _userCtrl.designation.value.toTitleCase(),
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: responsive.responsiveValue(
                                small: 14,
                                medium: 15,
                                large: 16,
                              ),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 14),

                      // ── Office In / Out Timings ────────────────────────
                      TweenAnimationBuilder<double>(
                        duration: const Duration(milliseconds: 1200),
                        tween: Tween(begin: 0.0, end: 1.0),
                        curve: Curves.easeOut,
                        builder:
                            (context, value, child) => Opacity(
                              opacity: value,
                              child: Transform.translate(
                                offset: Offset(0, 20 * (1 - value)),
                                child: child,
                              ),
                            ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _buildTimingChip(
                              icon: Icons.login_rounded,
                              label: 'In',
                              time: _userCtrl.officeInTime.value,
                              accentColor: Colors.greenAccent.shade400,
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: Container(
                                width: 28,
                                height: 1.5,
                                color: Colors.white.withOpacity(0.35),
                              ),
                            ),
                            _buildTimingChip(
                              icon: Icons.logout_rounded,
                              label: 'Out',
                              time: _userCtrl.officeOutTime.value,
                              accentColor: Colors.orangeAccent.shade200,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        // ── Info Cards ────────────────────────────────────────────────────
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSectionHeader(responsive),
                const SizedBox(height: 20),

                _buildAnimatedInfoCard(
                  1,
                  Icons.email_rounded,
                  'Email',
                  _userCtrl.emailId.value,
                  Colors.purple,
                ),
                _buildAnimatedInfoCard(
                  2,
                  Icons.phone_rounded,
                  'Mobile',
                  _userCtrl.mobileNo.value,
                  Colors.teal,
                ),
                _buildAnimatedInfoCard(
                  3,
                  Icons.person_outline_rounded,
                  'Username',
                  _userCtrl.username.value,
                  Colors.orange,
                ),
                _buildAnimatedInfoCard(
                  4,
                  Icons.cake_rounded,
                  'Date of Birth',
                  _userCtrl.dateOfBirth.value,
                  Colors.pink,
                ),
                _buildAnimatedInfoCard(
                  5,
                  Icons.location_on_rounded,
                  'Location',
                  _userCtrl.location.value,
                  Colors.indigo,
                ),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TIMING CHIP  (new)
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildTimingChip({
    required IconData icon,
    required String label,
    required String time,
    required Color accentColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.25), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: accentColor, size: 16),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.7),
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.5,
                ),
              ),
              Text(
                time,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // SECTION HEADER
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildSectionHeader(Responsive responsive) {
    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 600),
      tween: Tween(begin: 0.0, end: 1.0),
      curve: Curves.easeOut,
      builder:
          (context, value, child) => Opacity(
            opacity: value,
            child: Transform.translate(
              offset: Offset(30 * (1 - value), 0),
              child: child,
            ),
          ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 24,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'Personal Information',
            style: TextStyle(
              fontSize: responsive.responsiveValue(
                small: 20,
                medium: 22,
                large: 24,
              ),
              fontWeight: FontWeight.bold,
              color: Colors.grey.shade800,
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // ANIMATED INFO CARD
  // ─────────────────────────────────────────────────────────────────────────

  Widget _buildAnimatedInfoCard(
    int index,
    IconData icon,
    String title,
    String value,
    Color color,
  ) {
    final delay = index * 80;

    return TweenAnimationBuilder<double>(
      duration: Duration(milliseconds: 600 + delay),
      tween: Tween(begin: 0.0, end: 1.0),
      curve: Curves.easeOutBack,
      builder: (context, animValue, child) {
        final opacity = animValue.clamp(0.0, 1.0);
        final translateX = 50 * (1 - animValue);
        return Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: Offset(translateX, 0),
            child: child,
          ),
        );
      },
      child: _infoCard(icon, title, value, color),
    );
  }

  Widget _infoCard(IconData icon, String title, String value, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: 0,
            right: 0,
            child: Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [color.withOpacity(0.08), Colors.transparent],
                ),
                borderRadius: const BorderRadius.only(
                  topRight: Radius.circular(16),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [color.withOpacity(0.2), color.withOpacity(0.1)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 24),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        value.isEmpty ? '-' : value.toTitleCase(),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade800,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: color,
                    size: 14,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TITLE CASE EXTENSION
// ─────────────────────────────────────────────────────────────────────────────

extension TitleCaseExtension on String {
  String toTitleCase() {
    if (trim().isEmpty) return '';
    return split(' ')
        .map(
          (word) =>
              word.isEmpty
                  ? ''
                  : word[0].toUpperCase() + word.substring(1).toLowerCase(),
        )
        .join(' ');
  }
}
