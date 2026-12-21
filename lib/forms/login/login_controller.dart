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

  Future<void> login() async {
    if (!loginFormKey.currentState!.validate()) {
      customSnackbarPremium("Error", "Please fill all fields", "error");
      return;
    }

    isLoading.value = true;

    try {
      //  STEP 1: Get Device ID
      final deviceId = await DeviceService.getDeviceId();

      //  STEP 2: Get Location FIRST
      final position = await LocationHelper.getCurrentLocation();

      final latitude = position.latitude;
      final longitude = position.longitude;

      //  STEP 3: LOGIN API
      final response = await ApiHelper.login({
        "username": usernameController.text,
        "password": passwordController.text,
        "device_id": deviceId,
        "latitude": latitude.toString(),
        "longitude": longitude.toString(),
      });

      if (response["status"] == 1) {
        customSnackbarPremium(
          "Success",
          response["message"] ?? "Login successful",
          "success",
        );

        await UserSession.setUserLoggedIn(true);
        await UserSession.setUserData(response["user"]);

        final empId = response["user"]["emp_id"].toString();

        //  Ask Notification Permission AFTER login
        try {
          final accepted = await OneSignal.Notifications.requestPermission(
            true,
          );

          //  Get Player ID
          final playerId = OneSignal.User.pushSubscription.id;

          //  Save Player ID
          if (playerId != null && playerId.isNotEmpty) {
            final saveResponse = await ApiHelper.savePlayerId({
              "emp_id": empId,
              "player_id": playerId,
              "device_id": deviceId,
              "platform": "android",
            });
            if (saveResponse != null && saveResponse["status"] == true) {
            } else {}
          }
        } catch (e) {}

        //  Navigate
        Get.offAll(() => AttendanceScreen());
      } else {
        customSnackbarPremium(
          "Error",
          response["message"] ?? "Login failed",
          "error",
        );
        print(response["message"]);
      }
    } on LocationException catch (e) {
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
              await Future.delayed(const Duration(milliseconds: 800));
              login();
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
    } on SocketException {
      customSnackbarPremium("Error", "No internet connection", "error");
    } catch (e) {
      customSnackbarPremium("Error", "Something went wrong", "error");
    } finally {
      isLoading.value = false;
    }
  }
}