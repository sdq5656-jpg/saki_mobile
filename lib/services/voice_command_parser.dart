import '../models/note_models.dart';

class ParsedVoiceReminder {
  final String title;
  final String content;
  final bool alarmEnabled;
  final int? alarmHour;
  final int? alarmMinute;
  final AlarmRepeatMode alarmRepeat;
  final List<int> alarmWeekdays;
  final String rawTranscript;

  const ParsedVoiceReminder({
    required this.title,
    required this.content,
    required this.alarmEnabled,
    this.alarmHour,
    this.alarmMinute,
    this.alarmRepeat = AlarmRepeatMode.once,
    this.alarmWeekdays = const [],
    required this.rawTranscript,
  });
}

/// Offline pure-Dart Chinese natural language parser for voice reminders.
/// Extracts title, content, alarm time (hour/minute), and repeat mode without
/// requiring any cloud API key.
class VoiceCommandParser {
  VoiceCommandParser._();

  static const Map<String, int> _cnDigits = {
    '零': 0,
    '〇': 0,
    '一': 1,
    '二': 2,
    '两': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '七': 7,
    '八': 8,
    '九': 9,
  };

  static const Map<String, int> _weekdayMap = {
    '一': 1,
    '二': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '日': 7,
    '天': 7,
    '末': 7,
  };

  static int? _parseCnNumber(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final direct = int.tryParse(trimmed);
    if (direct != null) return direct;

    if (trimmed == '十') return 10;
    if (trimmed.contains('十')) {
      final parts = trimmed.split('十');
      final tens = parts[0].isEmpty ? 1 : (_cnDigits[parts[0]] ?? -1);
      final ones = parts[1].isEmpty ? 0 : (_cnDigits[parts[1]] ?? -1);
      if (tens < 0 || ones < 0) return null;
      return tens * 10 + ones;
    }
    if (trimmed.length == 1) {
      return _cnDigits[trimmed];
    }
    var val = 0;
    for (final ch in trimmed.split('')) {
      final d = _cnDigits[ch];
      if (d == null) return null;
      val = val * 10 + d;
    }
    return val;
  }

  static ParsedVoiceReminder parse(String transcript, {DateTime? now}) {
    final refNow = now ?? DateTime.now();
    final raw = transcript.trim();
    if (raw.isEmpty) {
      return const ParsedVoiceReminder(
        title: '',
        content: '',
        alarmEnabled: false,
        rawTranscript: '',
      );
    }

    var working = raw;
    bool alarmEnabled = false;
    int? alarmHour;
    int? alarmMinute;
    AlarmRepeatMode repeatMode = AlarmRepeatMode.once;
    List<int> weekdays = const [];

    // 1. Parse repeat rule
    if (RegExp(r'每[天日]|天天').hasMatch(working)) {
      repeatMode = AlarmRepeatMode.daily;
      working = working.replaceAll(RegExp(r'每[天日]|天天'), ' ');
    } else if (RegExp(r'每?工作日').hasMatch(working)) {
      repeatMode = AlarmRepeatMode.weekly;
      weekdays = const [1, 2, 3, 4, 5];
      working = working.replaceAll(RegExp(r'每?工作日'), ' ');
    } else if (RegExp(r'每?周末').hasMatch(working)) {
      repeatMode = AlarmRepeatMode.weekly;
      weekdays = const [6, 7];
      working = working.replaceAll(RegExp(r'每?周末'), ' ');
    } else {
      final weeklyRegex = RegExp(
        r'(?:每周|每逢?周|星期|礼拜|周)([一二三四五六日天、，,和及\s]*(?:(?:周|星期|礼拜)?[一二三四五六日天]))',
      );
      final match = weeklyRegex.firstMatch(working);
      if (match != null && match.group(0)!.contains(RegExp(r'每|星期|礼拜|周'))) {
        final full = match.group(0)!;
        final isExplicitWeekly = full.contains('每') ||
            match.group(1)!.contains(RegExp(r'[、，,和及]'));
        if (isExplicitWeekly) {
          final parsedDays = <int>{};
          for (final ch in match.group(1)!.split('')) {
            final d = _weekdayMap[ch];
            if (d != null) parsedDays.add(d);
          }
          if (parsedDays.isNotEmpty) {
            repeatMode = AlarmRepeatMode.weekly;
            weekdays = parsedDays.toList()..sort();
            working = working.replaceFirst(full, ' ');
          }
        }
      }
    }

    // 2. Parse relative time (e.g., 半小时后, 20分钟后, 两小时后, 1小时30分钟后)
    final relCombined = RegExp(
      r'([0-9零〇一二两三四五六七八九十]+)\s*个?\s*(?:小时|钟头)\s*([0-9零〇一二两三四五六七八九十]+)\s*分(?:钟)?\s*(?:后|以后|之后)',
    ).firstMatch(working);
    if (relCombined != null) {
      final hrs = _parseCnNumber(relCombined.group(1)!) ?? 0;
      final mins = _parseCnNumber(relCombined.group(2)!) ?? 0;
      final target = refNow.add(Duration(hours: hrs, minutes: mins));
      alarmEnabled = true;
      alarmHour = target.hour;
      alarmMinute = target.minute;
      working = working.replaceFirst(relCombined.group(0)!, ' ');
    }

    if (!alarmEnabled) {
      final halfHour = RegExp(r'半(?:个)?(?:小时|钟头)(?:后|以后|之后)').firstMatch(working);
      if (halfHour != null) {
        final target = refNow.add(const Duration(minutes: 30));
        alarmEnabled = true;
        alarmHour = target.hour;
        alarmMinute = target.minute;
        working = working.replaceFirst(halfHour.group(0)!, ' ');
      }
    }

    if (!alarmEnabled) {
      final quarterHour = RegExp(r'一刻钟(?:后|以后|之后)').firstMatch(working);
      if (quarterHour != null) {
        final target = refNow.add(const Duration(minutes: 15));
        alarmEnabled = true;
        alarmHour = target.hour;
        alarmMinute = target.minute;
        working = working.replaceFirst(quarterHour.group(0)!, ' ');
      }
    }

    if (!alarmEnabled) {
      final relHour = RegExp(
        r'([0-9零〇一二两三四五六七八九十]+)\s*个?\s*(?:小时|钟头)(?:半)?\s*(?:后|以后|之后)',
      ).firstMatch(working);
      if (relHour != null) {
        final hrs = _parseCnNumber(relHour.group(1)!) ?? 0;
        final extraMin = relHour.group(0)!.contains('半') ? 30 : 0;
        final target = refNow.add(Duration(hours: hrs, minutes: extraMin));
        alarmEnabled = true;
        alarmHour = target.hour;
        alarmMinute = target.minute;
        working = working.replaceFirst(relHour.group(0)!, ' ');
      }
    }

    if (!alarmEnabled) {
      final relMin = RegExp(
        r'([0-9零〇一二两三四五六七八九十]+)\s*分(?:钟)?\s*(?:后|以后|之后)',
      ).firstMatch(working);
      if (relMin != null) {
        final mins = _parseCnNumber(relMin.group(1)!) ?? 0;
        final target = refNow.add(Duration(minutes: mins));
        alarmEnabled = true;
        alarmHour = target.hour;
        alarmMinute = target.minute;
        working = working.replaceFirst(relMin.group(0)!, ' ');
      }
    }

    // 3. Parse absolute time (e.g., 19:30, 下午三点半, 早上8点15分, 晚上九点)
    if (!alarmEnabled) {
      final colonMatch = RegExp(
        r'(凌晨|早上|早晨|今早|明早|上午|中午|下午|傍晚|晚上|今晚|明晚|夜里|夜间)?\s*([01]?\d|2[0-3])\s*[:：]\s*([0-5]?\d)',
      ).firstMatch(working);
      if (colonMatch != null) {
        final period = colonMatch.group(1) ?? '';
        var h = int.parse(colonMatch.group(2)!);
        final m = int.parse(colonMatch.group(3)!);
        h = _applyPeriod(h, period);
        alarmEnabled = true;
        alarmHour = h;
        alarmMinute = m;
        working = working.replaceFirst(colonMatch.group(0)!, ' ');
      }
    }

    if (!alarmEnabled) {
      final cnTimeMatch = RegExp(
        r'(凌晨|早上|早晨|今早|明早|上午|中午|下午|傍晚|晚上|今晚|明晚|夜里|夜间)?\s*([0-9零〇一二两三四五六七八九十]{1,3})\s*(?:点|时)\s*(半|三刻|一刻|整|([0-9零〇一二两三四五六七八九十]{1,3})\s*分?)?',
      ).firstMatch(working);
      if (cnTimeMatch != null) {
        final period = cnTimeMatch.group(1) ?? '';
        final rawH = _parseCnNumber(cnTimeMatch.group(2)!);
        if (rawH != null && rawH >= 0 && rawH <= 23) {
          var m = 0;
          final tail = cnTimeMatch.group(3);
          final minGroup = cnTimeMatch.group(4);
          if (tail == '半') {
            m = 30;
          } else if (tail == '一刻') {
            m = 15;
          } else if (tail == '三刻') {
            m = 45;
          } else if (minGroup != null) {
            final parsedM = _parseCnNumber(minGroup);
            if (parsedM != null && parsedM >= 0 && parsedM <= 59) {
              m = parsedM;
            }
          }
          alarmEnabled = true;
          alarmHour = _applyPeriod(rawH, period);
          alarmMinute = m;
          working = working.replaceFirst(cnTimeMatch.group(0)!, ' ');
        }
      }
    }

    // Remove standalone day words from title while preserving them in full content.
    working = working.replaceAll(
      RegExp(r'(?:今天|今日|明天|明日|后天|大后天|今晚|今早|明早|明晚|早上|早晨|上午|中午|下午|傍晚|晚上|夜里|凌晨)'),
      ' ',
    );

    // 4. Clean up common reminder command phrases to isolate a crisp title.
    working = working
        .replaceAll(
          RegExp(r'(?:请|麻烦|帮我|给我)?(?:设置|设定|定|设)?(?:一个|个)?闹钟'),
          ' ',
        )
        .replaceAll(
          RegExp(r'(?:请|麻烦|帮我|给我)?(?:提醒我|提醒一下我|提醒一下|记得要?|别忘了|不要忘了|记住|记一下|新建提醒|创建提醒|添加提醒)'),
          ' ',
        )
        .replaceAll(RegExp(r'^[，,。！？!?\s、:：;；的了把]+'), '')
        .replaceAll(RegExp(r'[，,。！？!?\s、:：;；]+$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final title = working.isEmpty
        ? (raw.length > 20 ? raw.substring(0, 20) : raw)
        : (working.length > 28 ? working.substring(0, 28) : working);

    return ParsedVoiceReminder(
      title: title,
      content: raw,
      alarmEnabled: alarmEnabled,
      alarmHour: alarmEnabled ? alarmHour : null,
      alarmMinute: alarmEnabled ? alarmMinute : null,
      alarmRepeat: alarmEnabled ? repeatMode : AlarmRepeatMode.once,
      alarmWeekdays: alarmEnabled && repeatMode == AlarmRepeatMode.weekly
          ? weekdays
          : const [],
      rawTranscript: raw,
    );
  }

  static int _applyPeriod(int hour, String period) {
    if (hour >= 13 && hour <= 23) return hour;
    if (period.contains('下午') ||
        period.contains('傍晚') ||
        period.contains('晚上') ||
        period.contains('今晚') ||
        period.contains('明晚') ||
        period.contains('夜')) {
      if (hour >= 1 && hour <= 11) return hour + 12;
    } else if (period.contains('中午')) {
      if (hour >= 1 && hour <= 10) return hour + 12;
    } else if (period.contains('凌晨') ||
        period.contains('早上') ||
        period.contains('早晨') ||
        period.contains('今早') ||
        period.contains('明早') ||
        period.contains('上午')) {
      if (hour == 12) return 0;
    }
    return hour;
  }
}
