import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../models/note_models.dart';

/// Cross-platform local notification alarm scheduler.
/// Uses iOS UNUserNotificationCenter (with custom saki_alarm.wav & TimeSensitive)
/// and Android high-priority notification channel with automatic fallback.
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

    final title = note.title.trim().isEmpty ? 'SAKI Mobile 提醒' : note.title.trim();
    final body = note.alarmRepeat == AlarmRepeatMode.daily
        ? '每日闹钟 · ${note.formattedAlarmTime}'
        : '单次闹钟 · ${note.formattedAlarmTime}';

    final repeatComponents = note.alarmRepeat == AlarmRepeatMode.daily
        ? DateTimeComponents.time
        : null;

    await _scheduleWithFallback(
      id: note.notificationId,
      title: title,
      body: body,
      scheduled: scheduled,
      payload: note.id,
      repeatComponents: repeatComponents,
      useCustomSound: true,
      exact: true,
    );
  }

  Future<void> _scheduleWithFallback({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduled,
    required String payload,
    required DateTimeComponents? repeatComponents,
    required bool useCustomSound,
    required bool exact,
  }) async {
    final androidDetails = AndroidNotificationDetails(
      useCustomSound ? 'saki_alarm_channel_v3' : 'saki_alarm_channel_default',
      'SAKI 闹钟提醒',
      channelDescription: 'SAKI Mobile 事项独立闹钟响铃提醒',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      playSound: true,
      sound: useCustomSound
          ? const RawResourceAndroidNotificationSound('saki_alarm')
          : null,
      enableVibration: true,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: 'saki_alarm.wav',
      interruptionLevel: InterruptionLevel.timeSensitive,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        scheduled,
        details,
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: repeatComponents,
        payload: payload,
      );
    } on PlatformException catch (e) {
      // Fallback 1: exact alarm permission not granted on Android 14+
      if (exact && e.code == 'exact_alarms_not_permitted') {
        await _scheduleWithFallback(
          id: id,
          title: title,
          body: body,
          scheduled: scheduled,
          payload: payload,
          repeatComponents: repeatComponents,
          useCustomSound: useCustomSound,
          exact: false,
        );
        return;
      }
      // Fallback 2: custom raw sound unavailable -> use system default ringtone
      if (useCustomSound && e.code == 'invalid_sound') {
        await _scheduleWithFallback(
          id: id,
          title: title,
          body: body,
          scheduled: scheduled,
          payload: payload,
          repeatComponents: repeatComponents,
          useCustomSound: false,
          exact: exact,
        );
        return;
      }
      rethrow;
    }
  }

  Future<void> cancelNoteAlarm(int notificationId) async {
    await init();
    await _plugin.cancel(notificationId);
  }

  /// Resyncs all active alarms safely without ever blocking app startup.
  Future<void> resyncAllAlarms(List<NoteItem> notes) async {
    await init();
    for (final note in notes) {
      if (note.hasScheduledAlarm) {
        try {
          await scheduleNoteAlarm(note);
        } catch (_) {
          // Never crash app initialization if OS notification scheduling fails.
        }
      }
    }
  }
}
