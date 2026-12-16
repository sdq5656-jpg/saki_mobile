import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../models/note_models.dart';
import 'settings_service.dart';

/// Cross-platform local notification alarm scheduler.
/// Supports once, daily, and custom weekly alarms, strong multi-pulse
/// insistent vibration, and switchable system/custom ringtone.
class AlarmService {
  static const String _sysChannelId = 'saki_alarm_channel_v5_sys';
  static const String _customChannelId = 'saki_alarm_channel_v5_custom';

  /// Strong 4.5-second multi-pulse alarm vibration pattern (ms: delay, on, off...).
  static final Int64List _alarmVibrationPattern = Int64List.fromList([
    0, 600, 250, 600, 250, 800, 300, 600, 250, 800,
  ]);

  /// Android Notification.FLAG_INSISTENT (4): loops ringtone & vibration
  /// continuously until the user taps or dismisses the alarm notification.
  static final Int32List _insistentFlag = Int32List.fromList([4]);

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

  NotificationDetails _buildDetails({
    required bool useCustomSound,
    required bool insistent,
  }) {
    final androidDetails = AndroidNotificationDetails(
      useCustomSound ? _customChannelId : _sysChannelId,
      useCustomSound ? 'SAKI 闹钟提醒（内置铃声）' : 'SAKI 闹钟提醒（系统铃声）',
      channelDescription: 'SAKI Mobile 事项独立闹钟长震动与响铃提醒',
      importance: Importance.max,
      priority: Priority.max,
      audioAttributesUsage: AudioAttributesUsage.notification,
      playSound: true,
      sound: useCustomSound
          ? const RawResourceAndroidNotificationSound('saki_alarm')
          : null,
      enableVibration: true,
      vibrationPattern: _alarmVibrationPattern,
      additionalFlags: insistent ? _insistentFlag : null,
      autoCancel: true,
    );

    final iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: useCustomSound ? 'saki_alarm.wav' : null,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );

    return NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );
  }

  /// Triggers an immediate test notification with the strong alarm vibration
  /// pattern and currently configured ringtone mode.
  Future<void> showTestAlarm() async {
    await requestPermissions();
    final useSystem = await _settings.getUseSystemRingtone();
    final useCustom = !useSystem;
    try {
      await _plugin.show(
        999991,
        'SAKI Mobile 铃声与长震动测试',
        '当前模式：${useSystem ? "系统默认铃声" : "内置科幻铃声"} · 多段长震动已触发',
        _buildDetails(useCustomSound: useCustom, insistent: false),
      );
    } on PlatformException catch (e) {
      if (useCustom && e.code == 'invalid_sound') {
        await _plugin.show(
          999991,
          'SAKI Mobile 铃声与长震动测试',
          '已自动回退为系统默认铃声 · 多段长震动已触发',
          _buildDetails(useCustomSound: false, insistent: false),
        );
        return;
      }
      rethrow;
    }
  }

  Future<void> scheduleNoteAlarm(NoteItem note) async {
    await init();
    await cancelAllForNote(note);

    if (!note.hasScheduledAlarm) return;

    final useSystem = await _settings.getUseSystemRingtone();
    final useCustom = !useSystem;
    final now = tz.TZDateTime.now(tz.local);
    final title = note.title.trim().isEmpty ? 'SAKI Mobile 提醒' : note.title.trim();

    if (note.alarmRepeat == AlarmRepeatMode.weekly) {
      for (final weekday in note.alarmWeekdays) {
        final next = _nextInstanceOfWeekday(
          now: now,
          weekday: weekday,
          hour: note.alarmHour!,
          minute: note.alarmMinute!,
        );
        await _scheduleWithFallback(
          id: note.notificationIdForWeekday(weekday),
          title: title,
          body: '${note.alarmRepeatLabel} · ${note.formattedAlarmTime}',
          scheduled: next,
          payload: note.id,
          repeatComponents: DateTimeComponents.dayOfWeekAndTime,
          useCustomSound: useCustom,
          exact: true,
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

    final body = '${note.alarmRepeatLabel} · ${note.formattedAlarmTime}';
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
      useCustomSound: useCustom,
      exact: true,
    );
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
    final details = _buildDetails(
      useCustomSound: useCustomSound,
      insistent: true,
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

  Future<void> cancelAllForNote(NoteItem note) async {
    await init();
    for (final id in note.allPossibleNotificationIds) {
      await _plugin.cancel(id);
    }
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

  /// Finds the soonest upcoming alarm among [notes] for the Android Home Widget.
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
