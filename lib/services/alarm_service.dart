import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../models/note_models.dart';
import 'settings_service.dart';

/// Cross-platform alarm scheduler:
/// - Android: uses native AlarmManager.setAlarmClock + direct MediaPlayer &
///   Vibrator playback (SakiAlarmPlayer) so continuous ringing & long vibration
///   work reliably even inside HarmonyOS containers that strip notification audio.
/// - iOS: uses native UNUserNotificationCenter with bundled saki_alarm.wav.
class AlarmService {
  static const MethodChannel _androidAlarmChannel =
      MethodChannel('com.saki.mobile/alarm');
  static const String _sysChannelId = 'saki_alarm_channel_v5_sys';
  static const String _customChannelId = 'saki_alarm_channel_v5_custom';

  static final Int64List _alarmVibrationPattern = Int64List.fromList([
    0, 600, 250, 600, 250, 800, 300, 600, 250, 800,
  ]);

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final SettingsService _settings = SettingsService();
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

  NotificationDetails _buildIosDetails({required bool useCustomSound}) {
    final androidDetails = AndroidNotificationDetails(
      useCustomSound ? _customChannelId : _sysChannelId,
      'SAKI 闹钟提醒',
      channelDescription: 'SAKI Mobile 事项独立闹钟响铃提醒',
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      enableVibration: true,
      vibrationPattern: _alarmVibrationPattern,
    );

    final iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: useCustomSound ? 'saki_alarm.wav' : null,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );

    return NotificationDetails(android: androidDetails, iOS: iosDetails);
  }

  /// Triggers an immediate test alarm and returns a diagnostic status string on Android.
  Future<String> showTestAlarm() async {
    await requestPermissions();
    final useSystem = await _settings.getUseSystemRingtone();

    if (Platform.isAndroid) {
      final status =
          await _androidAlarmChannel.invokeMethod<String>('triggerTestAlarm', {
        'title': 'SAKI Mobile 响铃与长震动测试',
        'useSystem': useSystem,
      });
      return status ?? 'OK';
    }

    await _plugin.show(
      999991,
      'SAKI Mobile 铃声测试',
      '提示音已触发',
      _buildIosDetails(useCustomSound: !useSystem),
    );
    return 'iOS OK';
  }

  Future<void> stopActiveAlarm() async {
    if (Platform.isAndroid) {
      try {
        await _androidAlarmChannel.invokeMethod<void>('stopAlarm');
      } catch (_) {}
    }
  }

  Future<void> scheduleNoteAlarm(NoteItem note) async {
    await init();
    await cancelAllForNote(note);

    if (!note.hasScheduledAlarm) return;

    final useSystem = await _settings.getUseSystemRingtone();
    final now = tz.TZDateTime.now(tz.local);
    final title = note.title.trim().isEmpty ? 'SAKI Mobile 提醒' : note.title.trim();

    if (Platform.isAndroid) {
      await _scheduleAndroidNative(
        note: note,
        now: now,
        title: title,
        useSystem: useSystem,
      );
      return;
    }

    // iOS native UNUserNotificationCenter scheduling
    if (note.alarmRepeat == AlarmRepeatMode.weekly) {
      for (final weekday in note.alarmWeekdays) {
        final next = _nextInstanceOfWeekday(
          now: now,
          weekday: weekday,
          hour: note.alarmHour!,
          minute: note.alarmMinute!,
        );
        await _plugin.zonedSchedule(
          note.notificationIdForWeekday(weekday),
          title,
          '${note.alarmRepeatLabel} · ${note.formattedAlarmTime}',
          next,
          _buildIosDetails(useCustomSound: !useSystem),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          payload: note.id,
        );
      }
      return;
    }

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

    await _plugin.zonedSchedule(
      note.notificationId,
      title,
      '${note.alarmRepeatLabel} · ${note.formattedAlarmTime}',
      scheduled,
      _buildIosDetails(useCustomSound: !useSystem),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: note.alarmRepeat == AlarmRepeatMode.daily
          ? DateTimeComponents.time
          : null,
      payload: note.id,
    );
  }

  Future<void> _scheduleAndroidNative({
    required NoteItem note,
    required tz.TZDateTime now,
    required String title,
    required bool useSystem,
  }) async {
    const dayMs = 24 * 60 * 60 * 1000;
    const weekMs = 7 * dayMs;
    final body = '${note.alarmRepeatLabel} · ${note.formattedAlarmTime}';

    if (note.alarmRepeat == AlarmRepeatMode.weekly) {
      for (final weekday in note.alarmWeekdays) {
        final next = _nextInstanceOfWeekday(
          now: now,
          weekday: weekday,
          hour: note.alarmHour!,
          minute: note.alarmMinute!,
        );
        await _androidAlarmChannel.invokeMethod<void>('scheduleNativeAlarm', {
          'id': note.notificationIdForWeekday(weekday),
          'triggerAtMillis': next.millisecondsSinceEpoch,
          'title': title,
          'body': body,
          'useSystem': useSystem,
          'repeatIntervalMillis': weekMs,
        });
      }
      return;
    }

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

    await _androidAlarmChannel.invokeMethod<void>('scheduleNativeAlarm', {
      'id': note.notificationId,
      'triggerAtMillis': scheduled.millisecondsSinceEpoch,
      'title': title,
      'body': body,
      'useSystem': useSystem,
      'repeatIntervalMillis':
          note.alarmRepeat == AlarmRepeatMode.daily ? dayMs : 0,
    });
  }

  tz.TZDateTime _nextInstanceOfWeekday({
    required tz.TZDateTime now,
    required int weekday,
    required int hour,
    required int minute,
  }) {
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    var daysUntil = (weekday - scheduled.weekday) % 7;
    if (daysUntil < 0) daysUntil += 7;
    scheduled = scheduled.add(Duration(days: daysUntil));
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 7));
    }
    return scheduled;
  }

  Future<void> cancelAllForNote(NoteItem note) async {
    await init();
    for (final id in note.allPossibleNotificationIds) {
      if (Platform.isAndroid) {
        try {
          await _androidAlarmChannel
              .invokeMethod<void>('cancelNativeAlarm', {'id': id});
        } catch (_) {}
      }
      await _plugin.cancel(id);
    }
  }

  Future<void> resyncAllAlarms(List<NoteItem> notes) async {
    await init();
    for (final note in notes) {
      if (note.hasScheduledAlarm) {
        try {
          await scheduleNoteAlarm(note);
        } catch (_) {}
      }
    }
  }

  ({NoteItem note, DateTime nextFire})? findNextUpcomingAlarm(
    List<NoteItem> notes,
  ) {
    final now = DateTime.now();
    NoteItem? bestNote;
    DateTime? bestTime;

    for (final n in notes) {
      if (!n.hasScheduledAlarm) continue;
      final candidates = <DateTime>[];
      if (n.alarmRepeat == AlarmRepeatMode.weekly) {
        for (final wd in n.alarmWeekdays) {
          var dt =
              DateTime(now.year, now.month, now.day, n.alarmHour!, n.alarmMinute!);
          var diff = (wd - dt.weekday) % 7;
          if (diff < 0) diff += 7;
          dt = dt.add(Duration(days: diff));
          if (!dt.isAfter(now)) dt = dt.add(const Duration(days: 7));
          candidates.add(dt);
        }
      } else {
        var dt =
            DateTime(now.year, now.month, now.day, n.alarmHour!, n.alarmMinute!);
        if (!dt.isAfter(now)) dt = dt.add(const Duration(days: 1));
        candidates.add(dt);
      }

      for (final dt in candidates) {
        if (bestTime == null || dt.isBefore(bestTime)) {
          bestTime = dt;
          bestNote = n;
        }
      }
    }

    if (bestNote == null || bestTime == null) return null;
    return (note: bestNote, nextFire: bestTime);
  }
}
