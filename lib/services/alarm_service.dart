import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../models/note_models.dart';

/// Cross-platform local notification alarm scheduler.
/// Uses iOS UNUserNotificationCenter (with custom saki_alarm.wav & TimeSensitive)
/// and Android high-priority exact notification channel.
class AlarmService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;

    tz_data.initializeTimeZones();
    try {
      final tzName = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(tzName));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const settings = InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
    );

    await _plugin.initialize(settings);
    _initialized = true;
  }

  Future<bool> requestPermissions() async {
    await init();
    if (Platform.isIOS) {
      final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final granted = await iosPlugin?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    } else if (Platform.isAndroid) {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.requestExactAlarmsPermission();
      return granted ?? true;
    }
    return true;
  }

  Future<void> scheduleNoteAlarm(NoteItem note) async {
    await init();
    if (!note.hasScheduledAlarm) {
      await cancelNoteAlarm(note.notificationId);
      return;
    }

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      note.alarmHour!,
      note.alarmMinute!,
    );
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    const androidDetails = AndroidNotificationDetails(
      'saki_alarm_channel_v1',
      'SAKI 闹钟提醒',
      channelDescription: 'SAKI Mobile 事项独立闹钟响铃提醒',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('saki_alarm'),
      enableVibration: true,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: 'saki_alarm.wav',
      interruptionLevel: InterruptionLevel.timeSensitive,
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final title = note.title.trim().isEmpty ? 'SAKI Mobile 提醒' : note.title.trim();
    final body = note.alarmRepeat == AlarmRepeatMode.daily
        ? '每日闹钟 · ${note.formattedAlarmTime}'
        : '单次闹钟 · ${note.formattedAlarmTime}';

    await _plugin.zonedSchedule(
      note.notificationId,
      title,
      body,
      scheduled,
      details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: note.alarmRepeat == AlarmRepeatMode.daily
          ? DateTimeComponents.time
          : null,
      payload: note.id,
    );
  }

  Future<void> cancelNoteAlarm(int notificationId) async {
    await init();
    await _plugin.cancel(notificationId);
  }

  Future<void> resyncAllAlarms(List<NoteItem> notes) async {
    await init();
    for (final note in notes) {
      if (note.hasScheduledAlarm) {
        await scheduleNoteAlarm(note);
      }
    }
  }
}
