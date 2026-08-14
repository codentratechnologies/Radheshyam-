import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SubscriptionManager {
  static const String _keyIsSubscribed = 'isSubscribed';

  // Check subscription status from local storage first (very fast, sync-friendly check)
  static Future<bool> isSubscribedLocal() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyIsSubscribed) ?? false;
  }

  // Fetch subscription status from Firebase Database and update local storage cache
  static Future<bool> checkSubscriptionRemote() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('user_uid');
      if (uid == null || uid.isEmpty) return false;

      final snapshot = await FirebaseDatabase.instance.ref('users/$uid/isSubscribed').get();
      if (snapshot.exists && snapshot.value != null) {
        final isSub = snapshot.value as bool;
        await setSubscribedLocal(isSub);
        return isSub;
      } else {
        // If not set in remote database, update local storage cache to false
        await setSubscribedLocal(false);
        return false;
      }
    } catch (e) {
      // Fallback to local storage if network fails
      return await isSubscribedLocal();
    }
  }

  // Save subscription status locally
  static Future<void> setSubscribedLocal(bool isSubscribed) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyIsSubscribed, isSubscribed);
  }

  // Mark the user as subscribed both locally and remotely
  static Future<void> subscribe() async {
    await setSubscribedLocal(true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('user_uid');
      if (uid != null && uid.isNotEmpty) {
        await FirebaseDatabase.instance.ref('users/$uid').update({
          'isSubscribed': true,
          'subscribedAt': ServerValue.timestamp,
        });
      }
    } catch (e) {
      // Just catch error, at least local status is set
    }
  }
}
