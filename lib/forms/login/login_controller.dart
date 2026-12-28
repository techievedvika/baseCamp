import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'dart:io';

import '../../api_helper/api.dart';
import '../../components/device_service.dart';
import '../../components/location_helper.dart';
import '../../components/notification.dart';
import '../../components/snackbar.dart';
import '../../shared_preferences/shared_preferences.dart';
import '../attendance_screen/attendance_screen.dart';

class LoginController extends GetxController {
  final usernameController = TextEditingController();
  final passwordController = TextEditingController();

  var isLoading = false.obs;
  var passwordVisible = true.obs;

  final GlobalKey<FormState> loginFormKey = GlobalKey<FormState>();

  void togglePassword() {
    passwordVisible.value = !passwordVisible.value;
  }

  // Debug logs only in debug mode
  void log(String message) {
    if (kDebugMode) {
      debugPrint('[LOGIN DEBUG] $message');
    }
  }

  void logError(String step, Object error, StackTrace stackTrace) {
    if (!kDebugMode) return;

    String message = error.toString();

    // Hide login credentials from debug logs
    for (final value in [
      usernameController.text,
      passwordController.text,
    ]) {
      if (value.isNotEmpty) {
        message = message.replaceAll(value, '[REDACTED]');
      }
    }

    log('FAILED STEP: $step');
    log('ERROR TYPE: ${error.runtimeType}');
    log('ERROR: $message');
    log('STACK TRACE: $stackTrace');
  }

  Future<void> login() async {
    log('======================================');
    log('LOGIN STARTED');
    log('Platform: ${Platform.operatingSystem}');

    if (isLoading.value) return;

    if (loginFormKey.currentState?.validate() != true) {
      log('Form validation failed');

      customSnackbarPremium(
        "Error",
        "Please fill all fields",
        "error",
      );
      return;
    }

    isLoading.value = true;

    String currentStep = 'Initialization';

    try {
      // =====================================
      // STEP 1: GET DEVICE ID
      // =====================================

      currentStep = 'Getting Device ID';

      log('STEP 1: Getting Device ID');

      final deviceId = await DeviceService.getDeviceId();

      log('STEP 1 SUCCESS: Device ID received');

      // =====================================
      // STEP 2: GET LOCATION
      // =====================================

      currentStep = 'Getting Location';

      log('STEP 2: Getting Current Location');

      final isLocationEnabled =
      await Geolocator.isLocationServiceEnabled();

      final permission = await Geolocator.checkPermission();

      log('Location service enabled: $isLocationEnabled');
      log('Location permission: $permission');

      final position = await LocationHelper.getCurrentLocation();

      final latitude = position.latitude;
      final longitude = position.longitude;

      log('STEP 2 SUCCESS: Location received');

      // =====================================
      // STEP 3: LOGIN API
      // =====================================

      currentStep = 'Login API';

      log('STEP 3: Calling Login API');

      final response = await ApiHelper.login({
        "username": usernameController.text,
        "password": passwordController.text,
        "device_id": deviceId,
        "latitude": latitude.toString(),
        "longitude": longitude.toString(),
      });

      log('STEP 3: API response received');
      log('Response type: ${response.runtimeType}');

      if (response is! Map) {
        throw const FormatException(
          'Invalid login API response format',
        );
      }

      log('API response status: ${response["status"]}');
      log('Status type: ${response["status"].runtimeType}');
      log('User data available: ${response["user"] != null}');

      // Support integer, string and boolean status
      final status = response["status"];

      final isSuccess =
          status == 1 || status == "1" || status == true;

      if (isSuccess) {
        log('STEP 3 SUCCESS: Login successful');

        final user = response["user"];

        if (user == null || user is! Map) {
          throw const FormatException(
            'User data missing from login response',
          );
        }

        // =====================================
        // STEP 4: SAVE USER SESSION
        // =====================================

        currentStep = 'Saving User Session';

        log('STEP 4: Saving user session');

        await UserSession.setUserData(response["user"]);
        await UserSession.setUserLoggedIn(true);

        log('STEP 4 SUCCESS: Session saved');

        final empId = user["emp_id"]?.toString() ?? '';

        // =====================================
        // STEP 5: ONESIGNAL NOTIFICATION
        // =====================================

        try {
          log('STEP 5: Requesting notification permission');

          final accepted =
          await OneSignal.Notifications.requestPermission(
            true,
          );

          log('Notification permission accepted: $accepted');

          final playerId = OneSignal.User.pushSubscription.id;

          log(
            'OneSignal Player ID available: '
                '${playerId != null && playerId.isNotEmpty}',
          );

          if (playerId != null &&
              playerId.isNotEmpty &&
              empId.isNotEmpty) {
            log('Saving OneSignal Player ID');

            final saveResponse = await ApiHelper.savePlayerId({
              "emp_id": empId,
              "player_id": playerId,
              "device_id": deviceId,

              // Dynamic platform for Android and iOS
              "platform": Platform.isIOS ? "ios" : "android",
            });

            log(
              'Player ID API response status: '
                  '${saveResponse?["status"]}',
            );
          } else {
            log('Player ID or employee ID unavailable');
          }

          log('STEP 5 COMPLETED');
        } catch (e, stackTrace) {
          logError('OneSignal Notification', e, stackTrace);

          // Notification failure will not stop login
        }

        // =====================================
        // STEP 6: NAVIGATION
        // =====================================

        currentStep = 'Navigation';

        log('STEP 6: Navigating to Attendance Screen');

        customSnackbarPremium(
          "Success",
          response["message"] ?? "Login successful",
          "success",
        );

        Get.offAll(() => AttendanceScreen());

        log('LOGIN COMPLETED SUCCESSFULLY');
      } else {
        log('LOGIN REJECTED BY SERVER');
        log('Server returned status: $status');

        customSnackbarPremium(
          "Error",
          response["message"] ?? "Login failed",
          "error",
        );
      }
    } on LocationException catch (e, stackTrace) {
      logError(currentStep, e, stackTrace);

      switch (e.type) {
        case LocationErrorType.serviceDisabled:
          showCustomAlertDialog(
            context: Get.context!,
            icon: Icons.location_off_rounded,
            iconColor: Colors.red,
            title: "Location Turned Off",
            message: e.message,
            badgeLabel: "GPS OFF",
            badgeColor: Colors.red,
            buttonText: "Turn On Location",
            onPressed: () async {
              Navigator.pop(Get.context!);
              await Geolocator.openLocationSettings();
            },
          );
          break;

        case LocationErrorType.permissionDenied:
          showCustomAlertDialog(
            context: Get.context!,
            icon: Icons.location_disabled,
            iconColor: Colors.orange,
            title: "Permission Required",
            message: e.message,
            badgeLabel: "ALLOW LOCATION",
            badgeColor: Colors.orange,
            buttonText: "Allow Now",
            onPressed: () async {
              Navigator.pop(Get.context!);

              await Geolocator.requestPermission();

              await Future.delayed(
                const Duration(milliseconds: 800),
              );

              await login();
            },
          );
          break;

        case LocationErrorType.permissionDeniedForever:
          showCustomAlertDialog(
            context: Get.context!,
            icon: Icons.settings,
            iconColor: Colors.blue,
            title: "Permission Permanently Denied",
            message: e.message,
            badgeLabel: "OPEN SETTINGS",
            badgeColor: Colors.blue,
            buttonText: "Go to Settings",
            onPressed: () async {
              Navigator.pop(Get.context!);
              await Geolocator.openAppSettings();
            },
          );
          break;
      }
    } on SocketException catch (e, stackTrace) {
      logError(currentStep, e, stackTrace);

      customSnackbarPremium(
        "Error",
        "Unable to connect to the server",
        "error",
      );
    } catch (e, stackTrace) {
      logError(currentStep, e, stackTrace);

      customSnackbarPremium(
        "Error",
        kDebugMode
            ? "Login failed at: $currentStep. Check console."
            : "Something went wrong",
        "error",
      );
    } finally {
      isLoading.value = false;

      log('Loading stopped');
      log('======================================');
    }
  }

  @override
  void onClose() {
    usernameController.dispose();
    passwordController.dispose();
    super.onClose();
  }
}