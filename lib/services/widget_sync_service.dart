import 'dart:io';
import 'package:flutter/services.dart';
import '../models/note_models.dart';
import 'alarm_service.dart';

/// Bridges note & next-alarm summary to the Android Home Screen Widget.
/// Intentionally a no-op on iOS so personal Apple ID Sideloadly signing stays
/// 100% free of App Groups / WidgetKit extension restrictions.
class WidgetSyncService {
  static const MethodChannel _channel = MethodChannel('com.saki.mobile/widget');

  Future<void> syncWidget(List<NoteItem> notes, AlarmService alarm) async {
    if (!Platform.isAndroid) return;
    try {
      final next = alarm.findNextUpcomingAlarm(notes);
      final title = next == null
          ? '暂无已开启闹钟'
          : (next.note.title.trim().isEmpty
              ? '未命名事项'
              : next.note.title.trim());
      final time = next == null
          ? '--:--'
          : '${next.note.formattedAlarmTime} · ${next.note.alarmRepeatLabel}';

      await _channel.invokeMethod<void>('updateWidget', {
        'title': title,
        'time': time,
        'count': notes.length,
      });
    } catch (_) {
      // Widget update is best-effort and must never interrupt app flow.
    }
  }

  Future<String?> consumeLaunchAction() async {
    if (!Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('consumeLaunchAction');
    } catch (_) {
      return null;
    }
  }
}
