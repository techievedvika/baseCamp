import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:math';

class DeviceService {
  static const _storage = FlutterSecureStorage();
  static const _key = "device_id";

  static Future<String> getDeviceId() async {
    String? id = await _storage.read(key: _key);

    if (id != null) return id;

    final random = Random();
    id =
        DateTime.now().millisecondsSinceEpoch.toString() +
        random.nextInt(999999).toString();

    await _storage.write(key: _key, value: id);
    return id;
  }
}
