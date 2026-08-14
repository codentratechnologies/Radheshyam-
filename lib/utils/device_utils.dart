import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';

class DeviceUtils {
  static Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    String? deviceId = prefs.getString('device_id');
    if (deviceId == null) {
      deviceId = '${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(1000000)}';
      await prefs.setString('device_id', deviceId);
    }
    return deviceId;
  }
}
