import 'package:clock/clock.dart';
import 'package:expensetracker/core/logging/app_logger.dart';
import 'package:expensetracker/core/platform/planned_reminder.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Local notifications, behind an interface so features can be tested
/// without the platform plugin. Nothing here uses the network.
abstract interface class NotificationGateway {
  /// Asks the OS for permission to post notifications. `true` if granted.
  Future<bool> requestPermission();

  /// Replaces every scheduled reminder with [reminders].
  Future<void> scheduleAll(List<PlannedReminder> reminders);

  /// Shows [reminder] immediately (its `at` is ignored).
  Future<void> showNow(PlannedReminder reminder);

  /// Removes every scheduled and shown reminder.
  Future<void> cancelAll();
}

/// [NotificationGateway] on `flutter_local_notifications`.
///
/// Reminders are scheduled inexactly (no exact-alarm permission) and marked
/// private, so the lock screen only shows that a reminder exists.
class LocalNotificationGateway implements NotificationGateway {
  /// Creates the gateway; the plugin is initialised on first use.
  LocalNotificationGateway([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  Future<void>? _ready;

  static const NotificationDetails _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'reminders',
      'Reminders',
      channelDescription: 'Bills, budget alerts and backup reminders',
      visibility: NotificationVisibility.private,
      category: AndroidNotificationCategory.reminder,
    ),
    iOS: DarwinNotificationDetails(),
  );

  Future<void> _init() => _ready ??= () async {
    tzdata.initializeTimeZones();
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } on Object catch (error) {
      // Unknown zone: fall back to UTC offsets; reminders may drift by an
      // hour around daylight-saving changes, which is acceptable.
      AppLogger.error('Time zone lookup failed: ${error.runtimeType}');
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }();

  @override
  Future<bool> requestPermission() async {
    await _init();
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.requestNotificationsPermission() ?? false;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      return await ios?.requestPermissions(alert: true, sound: true) ?? false;
    }
    return false;
  }

  @override
  Future<void> scheduleAll(List<PlannedReminder> reminders) async {
    await _init();
    await _plugin.cancelAllPendingNotifications();
    final now = clock.now();
    for (final reminder in reminders) {
      if (!reminder.at.isAfter(now)) continue;
      await _plugin.zonedSchedule(
        id: reminder.id,
        scheduledDate: tz.TZDateTime.from(reminder.at, tz.local),
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: reminder.title,
        body: reminder.body,
      );
    }
  }

  @override
  Future<void> showNow(PlannedReminder reminder) async {
    await _init();
    await _plugin.show(
      id: reminder.id,
      title: reminder.title,
      body: reminder.body,
      notificationDetails: _details,
    );
  }

  @override
  Future<void> cancelAll() async {
    await _init();
    await _plugin.cancelAll();
  }
}

/// Local notifications. Overridden with a fake in tests.
final notificationGatewayProvider = Provider<NotificationGateway>(
  (ref) => LocalNotificationGateway(),
);
