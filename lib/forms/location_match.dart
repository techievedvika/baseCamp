import 'dart:math';

class LocationUtils {
  static double _degToRad(double deg) => deg * (pi / 180);

  static double calculateDistance(
      double lat1,
      double lon1,
      double lat2,
      double lon2,
      ) {
    const earthRadius = 6371;

    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);

    final a =
        sin(dLat / 2) * sin(dLat / 2) +
            cos(_degToRad(lat1)) *
                cos(_degToRad(lat2)) *
                sin(dLon / 2) *
                sin(dLon / 2);

    final c = 2 * atan2(sqrt(a), sqrt(1 - a));

    return earthRadius * c;
  }

  static bool isInsideRadius(
      double? lat1,
      double? lon1,
      double? lat2,
      double? lon2, {
        double radiusKm = 0.1, // 100 meters
      }) {
    if (lat1 == null || lon1 == null || lat2 == null || lon2 == null) {
      return false;
    }

    final distance = calculateDistance(lat1, lon1, lat2, lon2);

    return distance <= radiusKm;
  }
}