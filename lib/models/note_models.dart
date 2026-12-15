const int kMaxImagesPerNote = 63;
const int kMaxAudiosPerNote = 63;

enum AlarmRepeatMode {
  once,
  daily,
  weekly;

  String get dbValue => name;

  static AlarmRepeatMode fromDb(String? value) {
    switch (value) {
      case 'daily':
        return AlarmRepeatMode.daily;
      case 'weekly':
        return AlarmRepeatMode.weekly;
      default:
        return AlarmRepeatMode.once;
    }
  }
}

class NoteImage {
  final String id;
  final String noteId;
  final String fileName;
  final String thumbName;
  final int sortOrder;
  final int createdAt;

  const NoteImage({
    required this.id,
    required this.noteId,
    required this.fileName,
    required this.thumbName,
    required this.sortOrder,
    required this.createdAt,
  });

  Map<String, Object?> toDbMap() => {
        'id': id,
        'note_id': noteId,
        'file_name': fileName,
        'thumb_name': thumbName,
        'sort_order': sortOrder,
        'created_at': createdAt,
      };

  factory NoteImage.fromDbMap(Map<String, Object?> map) => NoteImage(
        id: map['id'] as String,
        noteId: map['note_id'] as String,
        fileName: map['file_name'] as String,
        thumbName: map['thumb_name'] as String,
        sortOrder: (map['sort_order'] as num).toInt(),
        createdAt: (map['created_at'] as num).toInt(),
      );

  Map<String, dynamic> toExportJson() => {
        'id': id,
        'fileName': fileName,
        'sortOrder': sortOrder,
        'createdAt': createdAt,
      };
}

class NoteAudio {
  final String id;
  final String noteId;
  final String fileName;
  final int durationMs;
  final int sortOrder;
  final int createdAt;

  const NoteAudio({
    required this.id,
    required this.noteId,
    required this.fileName,
    required this.durationMs,
    required this.sortOrder,
    required this.createdAt,
  });

  Map<String, Object?> toDbMap() => {
        'id': id,
        'note_id': noteId,
        'file_name': fileName,
        'duration_ms': durationMs,
        'sort_order': sortOrder,
        'created_at': createdAt,
      };

  factory NoteAudio.fromDbMap(Map<String, Object?> map) => NoteAudio(
        id: map['id'] as String,
        noteId: map['note_id'] as String,
        fileName: map['file_name'] as String,
        durationMs: (map['duration_ms'] as num).toInt(),
        sortOrder: (map['sort_order'] as num).toInt(),
        createdAt: (map['created_at'] as num).toInt(),
      );

  Map<String, dynamic> toExportJson() => {
        'id': id,
        'fileName': fileName,
        'durationMs': durationMs,
        'sortOrder': sortOrder,
        'createdAt': createdAt,
      };

  String get formattedDuration {
    final totalSec = (durationMs / 1000).round();
    final min = (totalSec ~/ 60).toString().padLeft(2, '0');
    final sec = (totalSec % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }
}

class NoteItem {
  final String id;
  final String title;
  final String content;
  final int sortOrder;
  final bool alarmEnabled;
  final int? alarmHour;
  final int? alarmMinute;
  final AlarmRepeatMode alarmRepeat;

  /// Selected ISO weekdays (1=Mon .. 7=Sun) when [alarmRepeat] == weekly.
  final List<int> alarmWeekdays;
  final int createdAt;
  final int updatedAt;
  final List<NoteImage> images;
  final List<NoteAudio> audios;

  const NoteItem({
    required this.id,
    required this.title,
    required this.content,
    required this.sortOrder,
    this.alarmEnabled = false,
    this.alarmHour,
    this.alarmMinute,
    this.alarmRepeat = AlarmRepeatMode.once,
    this.alarmWeekdays = const [],
    required this.createdAt,
    required this.updatedAt,
    this.images = const [],
    this.audios = const [],
  });

  bool get hasScheduledAlarm =>
      alarmEnabled &&
      alarmHour != null &&
      alarmMinute != null &&
      (alarmRepeat != AlarmRepeatMode.weekly || alarmWeekdays.isNotEmpty);

  String get formattedAlarmTime {
    if (alarmHour == null || alarmMinute == null) return '--:--';
    final h = alarmHour!.toString().padLeft(2, '0');
    final m = alarmMinute!.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String get alarmRepeatLabel {
    switch (alarmRepeat) {
      case AlarmRepeatMode.once:
        return '单次提醒';
      case AlarmRepeatMode.daily:
        return '每日提醒';
      case AlarmRepeatMode.weekly:
        return formatWeekdaysLabel(alarmWeekdays);
    }
  }

  static String formatWeekdaysLabel(List<int> days) {
    final sorted = days.toSet().toList()..sort();
    if (sorted.isEmpty) return '未选星期';
    if (sorted.length == 7) return '每日提醒';
    if (sorted.length == 5 &&
        sorted.first == 1 &&
        sorted.last == 5) {
      return '工作日';
    }
    if (sorted.length == 2 && sorted.contains(6) && sorted.contains(7)) {
      return '周末';
    }
    const names = {1: '一', 2: '二', 3: '三', 4: '四', 5: '五', 6: '六', 7: '日'};
    return '每周${sorted.map((d) => names[d] ?? '').join('、')}';
  }

  static List<int> parseWeekdays(Object? raw) {
    if (raw == null) return const [];
    if (raw is List) {
      return raw
          .map((e) => (e as num).toInt())
          .where((d) => d >= 1 && d <= 7)
          .toSet()
          .toList()
        ..sort();
    }
    if (raw is String && raw.trim().isNotEmpty) {
      return raw
          .split(',')
          .map((s) => int.tryParse(s.trim()))
          .whereType<int>()
          .where((d) => d >= 1 && d <= 7)
          .toSet()
          .toList()
        ..sort();
    }
    return const [];
  }

  /// Deterministic positive 31-bit notification ID derived from note UUID.
  int get notificationId => id.hashCode & 0x7FFFFFFF;

  int notificationIdForWeekday(int weekday) =>
      (id.hashCode ^ (weekday * 2654435761)) & 0x7FFFFFFF;

  List<int> get allPossibleNotificationIds => [
        notificationId,
        for (var d = 1; d <= 7; d++) notificationIdForWeekday(d),
      ];

  NoteItem copyWith({
    String? id,
    String? title,
    String? content,
    int? sortOrder,
    bool? alarmEnabled,
    int? alarmHour,
    int? alarmMinute,
    bool clearAlarmTime = false,
    AlarmRepeatMode? alarmRepeat,
    List<int>? alarmWeekdays,
    int? createdAt,
    int? updatedAt,
    List<NoteImage>? images,
    List<NoteAudio>? audios,
  }) {
    return NoteItem(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      sortOrder: sortOrder ?? this.sortOrder,
      alarmEnabled: alarmEnabled ?? this.alarmEnabled,
      alarmHour: clearAlarmTime ? null : (alarmHour ?? this.alarmHour),
      alarmMinute: clearAlarmTime ? null : (alarmMinute ?? this.alarmMinute),
      alarmRepeat: alarmRepeat ?? this.alarmRepeat,
      alarmWeekdays: alarmWeekdays ?? this.alarmWeekdays,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      images: images ?? this.images,
      audios: audios ?? this.audios,
    );
  }

  Map<String, Object?> toDbMap() => {
        'id': id,
        'title': title,
        'content': content,
        'sort_order': sortOrder,
        'alarm_enabled': alarmEnabled ? 1 : 0,
        'alarm_hour': alarmHour,
        'alarm_minute': alarmMinute,
        'alarm_repeat': alarmRepeat.dbValue,
        'alarm_weekdays': alarmWeekdays.join(','),
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory NoteItem.fromDbMap(
    Map<String, Object?> map, {
    List<NoteImage> images = const [],
    List<NoteAudio> audios = const [],
  }) {
    return NoteItem(
      id: map['id'] as String,
      title: (map['title'] as String?) ?? '',
      content: (map['content'] as String?) ?? '',
      sortOrder: (map['sort_order'] as num).toInt(),
      alarmEnabled: ((map['alarm_enabled'] as num?)?.toInt() ?? 0) == 1,
      alarmHour: (map['alarm_hour'] as num?)?.toInt(),
      alarmMinute: (map['alarm_minute'] as num?)?.toInt(),
      alarmRepeat: AlarmRepeatMode.fromDb(map['alarm_repeat'] as String?),
      alarmWeekdays: parseWeekdays(map['alarm_weekdays']),
      createdAt: (map['created_at'] as num).toInt(),
      updatedAt: (map['updated_at'] as num).toInt(),
      images: images,
      audios: audios,
    );
  }

  Map<String, dynamic> toExportJson() => {
        'id': id,
        'title': title,
        'content': content,
        'sortOrder': sortOrder,
        'alarmEnabled': alarmEnabled,
        'alarmHour': alarmHour,
        'alarmMinute': alarmMinute,
        'alarmRepeat': alarmRepeat.dbValue,
        'alarmWeekdays': alarmWeekdays,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'images': images.map((e) => e.toExportJson()).toList(),
        'audios': audios.map((e) => e.toExportJson()).toList(),
      };
}
