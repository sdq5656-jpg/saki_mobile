const int kMaxImagesPerNote = 63;
const int kMaxAudiosPerNote = 63;

enum AlarmRepeatMode {
  once,
  daily;

  String get dbValue => name;

  static AlarmRepeatMode fromDb(String? value) {
    return value == 'daily' ? AlarmRepeatMode.daily : AlarmRepeatMode.once;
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
    required this.createdAt,
    required this.updatedAt,
    this.images = const [],
    this.audios = const [],
  });

  bool get hasScheduledAlarm =>
      alarmEnabled && alarmHour != null && alarmMinute != null;

  String get formattedAlarmTime {
    if (alarmHour == null || alarmMinute == null) return '--:--';
    final h = alarmHour!.toString().padLeft(2, '0');
    final m = alarmMinute!.toString().padLeft(2, '0');
    return '$h:$m';
  }

  /// Deterministic positive 31-bit notification ID derived from note UUID.
  int get notificationId => id.hashCode & 0x7FFFFFFF;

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
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'images': images.map((e) => e.toExportJson()).toList(),
        'audios': audios.map((e) => e.toExportJson()).toList(),
      };
}
