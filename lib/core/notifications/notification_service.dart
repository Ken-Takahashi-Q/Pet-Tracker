import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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
  static const MethodChannel _systemSettingsChannel = MethodChannel(
    'work.highbridge.pettracker/system_settings',
  );

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _rescheduleInFlight = false;
  String? _lastScheduledSignature;
  List<Reminder>? _pendingReminders;
  List<Pet>? _pendingPets;

  Future<void> initialize() async {
    if (_initialized || kIsWeb) return;

    tz_data.initializeTimeZones();
    tz.setLocalLocation(_resolveLocalLocation());

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    try {
      await _plugin.initialize(settings);
      await _ensureAndroidChannels();
      _initialized = true;
    } catch (e) {
      debugPrint('Notification plugin initialization skipped: $e');
    }
  }

  Future<void> _ensureAndroidChannels() async {
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android == null) return;
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDescription,
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        ),
      );
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          _inviteChannelId,
          _inviteChannelName,
          description: _inviteChannelDescription,
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );
    } catch (e) {
      debugPrint('Android notification channel creation skipped: $e');
    }
  }

  /// Requests standard OS notification permissions (without launching exact
  /// alarm settings on cold startup). Safe in headless tests.
  Future<bool> ensureBasicPermissions() async {
    if (kIsWeb) return false;
    await initialize();

    var granted = true;

    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        final notifGranted = await android.requestNotificationsPermission();
        if (notifGranted != null) {
          granted = granted && notifGranted;
        }
      }
    } catch (e) {
      debugPrint('Android notification permission check skipped: $e');
    }

    try {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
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
    } catch (e) {
      debugPrint('iOS notification permission check skipped: $e');
    }

    return granted;
  }

  /// Checks whether notifications are currently allowed in device OS settings.
  Future<bool> areOsNotificationsEnabled() async {
    if (kIsWeb) return false;
    await initialize();

    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        final enabled = await android.areNotificationsEnabled();
        if (enabled != null) return enabled;
      }
    } catch (e) {
      debugPrint('Android notification status check skipped: $e');
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final nativeEnabled = await _systemSettingsChannel.invokeMethod<bool>(
          'areNotificationsEnabled',
        );
        if (nativeEnabled != null) return nativeEnabled;
      } catch (e) {
        debugPrint('Native notification status check skipped: $e');
      }
    }

    try {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      if (ios != null) {
        final perms = await ios.checkPermissions();
        if (perms != null) return perms.isEnabled;
      }
    } catch (e) {
      debugPrint('iOS notification status check skipped: $e');
    }

    return true;
  }

  /// Opens the app's notification settings page in the device OS settings.
  Future<bool> openSystemNotificationSettings() async {
    if (kIsWeb) return false;
    try {
      final opened = await _systemSettingsChannel.invokeMethod<bool>(
        'openNotificationSettings',
      );
      return opened ?? false;
    } catch (e) {
      debugPrint('Open system notification settings skipped: $e');
      return false;
    }
  }

  /// Requests OS notification permissions (Android 13+, exact alarms, and iOS).
  Future<bool> requestPermissions() async {
    if (kIsWeb) return false;
    await initialize();

    var granted = await ensureBasicPermissions();

    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android != null) {
        final canExact = await android.canScheduleExactNotifications() ?? true;
        if (!canExact) {
          await android.requestExactAlarmsPermission();
        }
      }
    } catch (e) {
      debugPrint('Android exact alarm permission request skipped: $e');
    }

    return granted;
  }

  /// Replaces pending OS notifications with the next 50 upcoming reminders.
  /// Serialized so concurrent callers coalesce instead of wiping each other.
  Future<int> rescheduleUpcoming({
    required List<Reminder> reminders,
    required List<Pet> pets,
  }) async {
    if (kIsWeb) return 0;
    if (_rescheduleInFlight) {
      _pendingReminders = reminders;
      _pendingPets = pets;
      return 0;
    }

    _rescheduleInFlight = true;
    var scheduledCount = 0;
    try {
      var currentReminders = reminders;
      var currentPets = pets;
      while (true) {
        _pendingReminders = null;
        _pendingPets = null;
        scheduledCount = await _performReschedule(
          reminders: currentReminders,
          pets: currentPets,
        );
        final nextReminders = _pendingReminders;
        final nextPets = _pendingPets;
        if (nextReminders == null || nextPets == null) break;
        currentReminders = nextReminders;
        currentPets = nextPets;
      }
    } finally {
      _rescheduleInFlight = false;
    }
    return scheduledCount;
  }

  Future<int> _performReschedule({
    required List<Reminder> reminders,
    required List<Pet> pets,
  }) async {
    await initialize();

    final petNames = <String, String>{for (final p in pets) p.id: p.name};
    final now = DateTime.now();
    final items = buildUpcomingNotifications(
      reminders: reminders,
      petNames: petNames,
      now: now,
      maxCount: 50,
    );

    final signature = items
        .map(
          (i) =>
              '${i.id}|${i.scheduledAt.millisecondsSinceEpoch}|${i.title}|${i.body}',
        )
        .join('\n');
    if (items.isNotEmpty &&
        items.first.scheduledAt.isAfter(now) &&
        signature == _lastScheduledSignature) {
      return items.length;
    }

    try {
      await _plugin.cancelAll();
    } catch (e) {
      debugPrint('Notification cancelAll skipped: $e');
      return 0;
    }
    if (items.isEmpty) {
      _lastScheduledSignature = '';
      return 0;
    }

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    var canExact = true;
    if (android != null) {
      try {
        canExact = await android.canScheduleExactNotifications() ?? false;
      } catch (_) {
        canExact = false;
      }
    }
    final scheduleMode = canExact
        ? AndroidScheduleMode.alarmClock
        : AndroidScheduleMode.inexactAllowWhileIdle;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.max,
        priority: Priority.max,
        visibility: NotificationVisibility.public,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentList: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    var scheduledCount = 0;
    for (final item in items) {
      var scheduledTz = tz.TZDateTime.from(item.scheduledAt, tz.local);
      final nowTz = tz.TZDateTime.now(tz.local);
      if (!scheduledTz.isAfter(nowTz)) {
        if (nowTz.difference(scheduledTz).inSeconds <= 5) {
          scheduledTz = nowTz.add(const Duration(seconds: 2));
        } else {
          continue;
        }
      }

      try {
        await _plugin.zonedSchedule(
          item.id,
          item.title,
          item.body,
          scheduledTz,
          details,
          androidScheduleMode: scheduleMode,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
        scheduledCount++;
      } catch (e) {
        if (scheduleMode == AndroidScheduleMode.alarmClock ||
            scheduleMode == AndroidScheduleMode.exactAllowWhileIdle) {
          try {
            await _plugin.zonedSchedule(
              item.id,
              item.title,
              item.body,
              scheduledTz,
              details,
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
            );
            scheduledCount++;
            continue;
          } catch (fallbackError) {
            debugPrint(
              'Fallback reminder schedule failed (${item.id}): $fallbackError',
            );
          }
        }
        debugPrint('Reminder schedule failed (${item.id}): $e');
      }
    }
    if (scheduledCount == items.length) {
      _lastScheduledSignature = signature;
    } else {
      _lastScheduledSignature = null;
    }
    return scheduledCount;
  }

  /// Cancels all scheduled OS notifications.
  Future<void> cancelAll() async {
    if (kIsWeb) return;
    await initialize();
    try {
      await _plugin.cancelAll();
      _lastScheduledSignature = null;
    } catch (e) {
      debugPrint('Notification cancelAll skipped: $e');
    }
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
          presentBanner: true,
          presentList: true,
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
          importance: Importance.max,
          priority: Priority.max,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBanner: true,
          presentList: true,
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

    if (now.timeZoneOffset == const Duration(hours: 7)) {
      final bangkok = tz.timeZoneDatabase.locations['Asia/Bangkok'];
      if (bangkok != null &&
          tz.TZDateTime.now(bangkok).timeZoneOffset == now.timeZoneOffset) {
        return bangkok;
      }
    }

    for (final loc in tz.timeZoneDatabase.locations.values) {
      final zoned = tz.TZDateTime.now(loc);
      if (zoned.timeZoneOffset == now.timeZoneOffset &&
          zoned.timeZone.abbreviation == now.timeZoneName) {
        return loc;
      }
    }

    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (tz.TZDateTime.now(loc).timeZoneOffset == now.timeZoneOffset) {
        return loc;
      }
    }
    return tz.UTC;
  }
}
