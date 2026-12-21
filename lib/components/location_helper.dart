import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

/// 🔥 Error Types (only what you actually use)
enum LocationErrorType {
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
}

/// 🔥 Custom Exception
class LocationException implements Exception {
  final String message;
  final LocationErrorType type;

  LocationException(this.message, this.type);

  @override
  String toString() => message;
}

class LocationHelper {
  /// ✅ Get current location
  static Future<Position> getCurrentLocation() async {
    /// 1️⃣ Check GPS
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw LocationException(
        "Please turn ON location (GPS).",
        LocationErrorType.serviceDisabled,
      );
    }

    /// 2️⃣ Check permission
    LocationPermission permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();

      if (permission == LocationPermission.denied) {
        throw LocationException(
          "Please allow location permission.",
          LocationErrorType.permissionDenied,
        );
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw LocationException(
        "Permission permanently denied. Enable from settings.",
        LocationErrorType.permissionDeniedForever,
      );
    }

    /// 3️⃣ Get location (no accuracy/freshness rejection)
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );

    return position;
  }

  /// 📍 Convert to readable address
  static Future<String> getAddressFromPosition(Position position) async {
    try {
      final placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isEmpty) return 'Unknown location';

      final p = placemarks.first;

      return [
        if (p.name?.isNotEmpty ?? false) p.name,
        if (p.locality?.isNotEmpty ?? false) p.locality,
      ].join(', ');
    } catch (_) {
      return '${position.latitude.toStringAsFixed(5)}, ${position.longitude.toStringAsFixed(5)}';
    }
  }
}