import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../models/class_session.dart';

class NotificationPermissionStatus {
  final bool supported;
  final bool notificationsEnabled;
  final bool exactAlarmsEnabled;

  const NotificationPermissionStatus({
    required this.supported,
    required this.notificationsEnabled,
    required this.exactAlarmsEnabled,
  });
}

class UpcomingReminderInfo {
  final ClassSession session;
  final DateTime reminderTime;

  const UpcomingReminderInfo({
    required this.session,
    required this.reminderTime,
  });
}

/// Handles local notification initialization and automated 10-minute-before
/// weekly class reminders.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _timeZonesInitialized = false;

  static const String _channelId = 'class_reminders';
  static const String _channelName = 'Class Reminders';
  static const String _channelDescription =
      'Automated reminders 10 minutes before each scheduled class.';

  static const Map<String, int> _weekdayMap = {
    'monday': DateTime.monday,
    'tuesday': DateTime.tuesday,
    'wednesday': DateTime.wednesday,
    'thursday': DateTime.thursday,
    'friday': DateTime.friday,
    'saturday': DateTime.saturday,
    'sunday': DateTime.sunday,
  };

  bool get isSupportedPlatform {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  void _ensureTimeZonesInitialized() {
    if (_timeZonesInitialized) return;
    tz.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Asia/Manila'));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }
    _timeZonesInitialized = true;
  }

  Future<void> init() async {
    if (_initialized || !isSupportedPlatform) return;

    try {
      _ensureTimeZonesInitialized();

      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
      );

      await _plugin.initialize(settings: initSettings);

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      // Only request standard notification runtime permission on init; avoid
      // launching Android 14+ system exact-alarm settings unexpectedly at startup.
      await androidImpl?.requestNotificationsPermission();

      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService.init skipped: $e');
    }
  }

  Future<NotificationPermissionStatus> getPermissionStatus() async {
    if (!isSupportedPlatform) {
      return const NotificationPermissionStatus(
        supported: false,
        notificationsEnabled: false,
        exactAlarmsEnabled: false,
      );
    }

    if (!_initialized) {
      await init();
    }

    try {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl != null) {
        final notifEnabled =
            await androidImpl.areNotificationsEnabled() ?? true;
        final exactEnabled =
            await androidImpl.canScheduleExactNotifications() ?? false;
        return NotificationPermissionStatus(
          supported: true,
          notificationsEnabled: notifEnabled,
          exactAlarmsEnabled: exactEnabled,
        );
      }

      return NotificationPermissionStatus(
        supported: true,
        notificationsEnabled: _initialized,
        exactAlarmsEnabled: _initialized,
      );
    } catch (e) {
      debugPrint('NotificationService.getPermissionStatus failed: $e');
      return const NotificationPermissionStatus(
        supported: true,
        notificationsEnabled: false,
        exactAlarmsEnabled: false,
      );
    }
  }

  Future<bool> requestExactAlarmsPermission() async {
    if (!isSupportedPlatform) return false;
    if (!_initialized) {
      await init();
    }
    try {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await androidImpl?.requestExactAlarmsPermission() ?? false;
    } catch (e) {
      debugPrint('NotificationService.requestExactAlarmsPermission skipped: $e');
      return false;
    }
  }

  /// Cancels any previously scheduled reminders and schedules a weekly
  /// recurring notification 10 minutes before each [ClassSession].
  Future<void> scheduleWeeklyClassReminders(List<ClassSession> classes) async {
    if (!isSupportedPlatform) return;
    if (!_initialized) {
      await init();
    }
    if (!_initialized) return;

    try {
      await _plugin.cancelAll();

      const androidDetails = AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      );
      const darwinDetails = DarwinNotificationDetails();
      const details = NotificationDetails(
        android: androidDetails,
        iOS: darwinDetails,
        macOS: darwinDetails,
      );

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final canExact =
          await androidImpl?.canScheduleExactNotifications() ?? false;
      final scheduleMode = canExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;

      for (var i = 0; i < classes.length; i++) {
        final session = classes[i];
        final scheduledDate = _nextReminderTime(session);
        if (scheduledDate == null) continue;

        final body = session.hasStatusNote
            ? '${session.courseTitle} starts in 10 minutes (${session.room}) · ${session.statusNote!.trim()}'
            : '${session.courseTitle} starts in 10 minutes (${session.room})';

        await _plugin.zonedSchedule(
          id: i + 1,
          title: 'Upcoming Class: ${session.courseCode}',
          body: body,
          scheduledDate: scheduledDate,
          notificationDetails: details,
          androidScheduleMode: scheduleMode,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          payload: session.id,
        );
      }
    } catch (e) {
      debugPrint('NotificationService.scheduleWeeklyClassReminders skipped: $e');
    }
  }

  /// Computes the next local [DateTime] 10 minutes before [session] starts.
  static DateTime? computeNextReminderDateTime(
    ClassSession session, {
    DateTime? now,
  }) {
    final targetWeekday = _weekdayMap[session.dayOfWeek.trim().toLowerCase()];
    if (targetWeekday == null) return null;

    final reference = now ?? DateTime.now();
    var classTime = DateTime(
      reference.year,
      reference.month,
      reference.day,
      session.startHour.clamp(0, 23),
      session.startMinute.clamp(0, 59),
    );

    final daysUntilTarget = (targetWeekday - reference.weekday + 7) % 7;
    classTime = classTime.add(Duration(days: daysUntilTarget));

    var reminderTime = classTime.subtract(const Duration(minutes: 10));
    if (!reminderTime.isAfter(reference)) {
      reminderTime = reminderTime.add(const Duration(days: 7));
    }

    return reminderTime;
  }

  /// Returns the earliest upcoming 10-minute reminder from [classes].
  static UpcomingReminderInfo? getNextUpcomingReminder(
    List<ClassSession> classes, {
    DateTime? now,
  }) {
    UpcomingReminderInfo? earliest;
    for (final session in classes) {
      final dt = computeNextReminderDateTime(session, now: now);
      if (dt == null) continue;
      if (earliest == null || dt.isBefore(earliest.reminderTime)) {
        earliest = UpcomingReminderInfo(session: session, reminderTime: dt);
      }
    }
    return earliest;
  }

  /// Computes the next [tz.TZDateTime] 10 minutes before [session] starts.
  tz.TZDateTime? _nextReminderTime(ClassSession session) {
    _ensureTimeZonesInitialized();
    final targetWeekday = _weekdayMap[session.dayOfWeek.trim().toLowerCase()];
    if (targetWeekday == null) return null;

    final now = tz.TZDateTime.now(tz.local);
    var classTime = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      session.startHour.clamp(0, 23),
      session.startMinute.clamp(0, 59),
    );

    final daysUntilTarget = (targetWeekday - now.weekday + 7) % 7;
    classTime = classTime.add(Duration(days: daysUntilTarget));

    var reminderTime = classTime.subtract(const Duration(minutes: 10));
    if (!reminderTime.isAfter(now)) {
      reminderTime = reminderTime.add(const Duration(days: 7));
    }

    return reminderTime;
  }
}
