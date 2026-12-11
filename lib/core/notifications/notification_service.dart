import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../data/local/app_database.dart';
import 'notification_planner.dart';

/// Singleton local notification service wrapped in a Riverpod provider.
final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

/// Handles local reminder scheduling on Android & iOS (safe no-op on Web).
///
/// - Requests Android 13+ notification & exact-alarm permissions and iOS alerts.
/// - Schedules up to 50 upcoming occurrences per sync so iOS never hits its
///   64-notification pending cap, refreshing whenever reminders change or the
///   app resumes.
class NotificationService {
  NotificationService();

  static const String _channelId = 'pet_care_reminders';
  static const String _channelName = 'Pet care reminders';
  static const String _channelDescription =
      'Upcoming vaccines, medications, vet visits, and daily care reminders.';
  static const String _inviteChannelId = 'pet_home_invites';
  static const String _inviteChannelName = 'Home invitations';
  static const String _inviteChannelDescription =
      'Notifications for home join requests and acceptance updates.';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized || kIsWeb) return;

    tz_data.initializeTimeZones();
    tz.setLocalLocation(_resolveLocalLocation());

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    await _plugin.initialize(settings);
    _initialized = true;
  }

  /// Requests OS notification permissions (Android 13+, exact alarms, and iOS).
  Future<bool> requestPermissions() async {
    if (kIsWeb) return false;
    await initialize();

    var granted = true;

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      final notifGranted = await android.requestNotificationsPermission();
      if (notifGranted != null) {
        granted = granted && notifGranted;
      }
      await android.requestExactAlarmsPermission();
    }

    final ios = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      final iosGranted = await ios.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      if (iosGranted != null) {
        granted = granted && iosGranted;
      }
    }

    return granted;
  }

  /// Replaces pending OS notifications with the next 50 upcoming reminders.
  Future<int> rescheduleUpcoming({
    required List<Reminder> reminders,
    required List<Pet> pets,
  }) async {
    if (kIsWeb) return 0;
    await initialize();

    final petNames = <String, String>{
      for (final p in pets) p.id: p.name,
    };
    final items = buildUpcomingNotifications(
      reminders: reminders,
      petNames: petNames,
      now: DateTime.now(),
      maxCount: 50,
    );

    await _plugin.cancelAll();
    if (items.isEmpty) return 0;

    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final canExact =
        android == null ? true : (await android.canScheduleExactNotifications() ?? false);
    final scheduleMode = canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    var scheduledCount = 0;
    for (final item in items) {
      await _plugin.zonedSchedule(
        item.id,
        item.title,
        item.body,
        tz.TZDateTime.from(item.scheduledAt, tz.local),
        details,
        androidScheduleMode: scheduleMode,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
      scheduledCount++;
    }
    return scheduledCount;
  }

  /// Cancels all scheduled OS notifications.
  Future<void> cancelAll() async {
    if (kIsWeb) return;
    await initialize();
    await _plugin.cancelAll();
  }

  /// Fires an immediate local OS notification (used for home invite alerts).
  Future<void> showInstantNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    if (kIsWeb) return;
    await initialize();
    await _plugin.show(
      id,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _inviteChannelId,
          _inviteChannelName,
          channelDescription: _inviteChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
    );
  }

  /// Fires an immediate test notification to verify permissions and battery-saver behavior.
  Future<void> sendTestNotification({
    required String title,
    required String body,
  }) async {
    if (kIsWeb) return;
    await initialize();
    await _plugin.show(
      999001,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
    );
  }

  tz.Location _resolveLocalLocation() {
    final now = DateTime.now();
    final direct = tz.timeZoneDatabase.locations[now.timeZoneName];
    if (direct != null) return direct;

    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (tz.TZDateTime.now(loc).timeZoneOffset == now.timeZoneOffset) {
        return loc;
      }
    }
    return tz.UTC;
  }
}
