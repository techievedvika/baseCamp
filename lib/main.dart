import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hr/shared_preferences/shared_preferences.dart';
import 'package:hr/local_db/sync_service.dart';
import 'package:hr/splash/splash_screen.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';

import 'forms/attendance_screen/attendance_screen.dart';
import 'forms/login/login_screen.dart';
import 'forms/tour_attendance_screen/tour_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  OneSignal.Debug.setLogLevel(OSLogLevel.verbose);

  OneSignal.initialize("9ffbbdcc-cd3f-4053-87cf-b75a42f0cca7");

  // Foreground popup notification
  OneSignal.Notifications.addForegroundWillDisplayListener((event) {
    event.preventDefault();

    event.notification.display();
  });

  SyncService.startListening();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      debugShowCheckedModeBanner: false,
      home: const SplashWrapper(),
    );
  }
}

class SplashWrapper extends StatefulWidget {
  const SplashWrapper({super.key});

  @override
  State<SplashWrapper> createState() => _SplashWrapperState();
}

class _SplashWrapperState extends State<SplashWrapper> {
  @override
  void initState() {
    super.initState();
    _navigateAfterDelay();
  }

  Future<void> _navigateAfterDelay() async {
    await Future.delayed(const Duration(seconds: 2));

    bool isLoggedIn = await UserSession.isUserLoggedIn();

    if (!isLoggedIn) {
      Get.off(() => LoginScreen());
      return;
    }

    // ✅ Get saved toggle
    bool isTourMode = await UserSession.getAttendanceMode();

    // ✅ Navigate based on mode
    if (isTourMode) {
      Get.off(() => TourAttendanceScreen());
    } else {
      Get.off(() => AttendanceScreen());
    }
  }

  @override
  Widget build(BuildContext context) {
    return const SplashScreen();
  }
}
