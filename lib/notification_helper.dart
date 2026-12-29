import 'package:flutter_local_notifications/flutter_local_notifications.dart';
class NotificationHelper {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static int _id = 1;
  static Future<void> init() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(const InitializationSettings(android: android));
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }
  static Future<void> showReturnReminder(String title, String plan) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'rent_channel',
        'Rental Reminders',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );
    await _plugin.show(
      _id++,
      'Rental Return Reminder',
      '$title ($plan) — Return on time for full deposit refund!',
      details,
    );
  }
  static Future<void> showDueAlert(String title, String dueDate) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'rent_due_channel',
        'Rental Due Alerts',
        importance: Importance.max,
        priority: Priority.high,
      ),
    );
    await _plugin.show(
      _id++,
      '⚠️ Rental Return Due!',
      '$title ki due date ($dueDate) aa gayi hai. Return karke deposit refund lein!',
      details,
    );
  }
}