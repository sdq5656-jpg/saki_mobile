import 'package:flutter_test/flutter_test.dart';
import 'package:saki_mobile/models/note_models.dart';
import 'package:saki_mobile/services/voice_command_parser.dart';

void main() {
  group('VoiceCommandParser', () {
    final fixedNow = DateTime(2026, 12, 22, 14, 10);

    test('parses absolute Chinese time and extracts crisp title', () {
      final res = VoiceCommandParser.parse(
        '明天下午三点半提醒我发编曲demo',
        now: fixedNow,
      );
      expect(res.alarmEnabled, isTrue);
      expect(res.alarmHour, 15);
      expect(res.alarmMinute, 30);
      expect(res.alarmRepeat, AlarmRepeatMode.once);
      expect(res.title, '发编曲demo');
      expect(res.content, '明天下午三点半提醒我发编曲demo');
    });

    test('parses relative half hour', () {
      final res = VoiceCommandParser.parse('半小时后提醒我关火', now: fixedNow);
      expect(res.alarmEnabled, isTrue);
      expect(res.alarmHour, 14);
      expect(res.alarmMinute, 40);
      expect(res.title, '关火');
    });

    test('parses daily repeat rule', () {
      final res = VoiceCommandParser.parse('每天早上8点吃药', now: fixedNow);
      expect(res.alarmEnabled, isTrue);
      expect(res.alarmHour, 8);
      expect(res.alarmMinute, 0);
      expect(res.alarmRepeat, AlarmRepeatMode.daily);
      expect(res.title, '吃药');
    });

    test('parses weekly weekdays rule', () {
      final res = VoiceCommandParser.parse(
        '每周一三五晚上九点15排练',
        now: fixedNow,
      );
      expect(res.alarmEnabled, isTrue);
      expect(res.alarmHour, 21);
      expect(res.alarmMinute, 15);
      expect(res.alarmRepeat, AlarmRepeatMode.weekly);
      expect(res.alarmWeekdays, [1, 3, 5]);
      expect(res.title, '排练');
    });

    test('leaves alarm disabled when no time is mentioned', () {
      final res = VoiceCommandParser.parse('提醒我联系冯工', now: fixedNow);
      expect(res.alarmEnabled, isFalse);
      expect(res.title, '联系冯工');
    });
  });
}
