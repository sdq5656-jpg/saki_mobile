import 'package:flutter_test/flutter_test.dart';
import 'package:saki_mobile/models/note_models.dart';

void main() {
  group('NoteItem model v1.1', () {
    test('serializes and restores weekly alarm fields accurately', () {
      const note = NoteItem(
        id: 'note-1',
        title: 'SAKI Test',
        content: 'Content body',
        sortOrder: 3,
        alarmEnabled: true,
        alarmHour: 9,
        alarmMinute: 5,
        alarmRepeat: AlarmRepeatMode.weekly,
        alarmWeekdays: [1, 2, 3, 4, 5],
        createdAt: 1700000000000,
        updatedAt: 1700000001000,
      );

      final dbMap = note.toDbMap();
      final restored = NoteItem.fromDbMap(dbMap);

      expect(restored.id, 'note-1');
      expect(restored.title, 'SAKI Test');
      expect(restored.hasScheduledAlarm, isTrue);
      expect(restored.formattedAlarmTime, '09:05');
      expect(restored.alarmRepeat, AlarmRepeatMode.weekly);
      expect(restored.alarmWeekdays, [1, 2, 3, 4, 5]);
      expect(restored.alarmRepeatLabel, '工作日');
      expect(restored.allPossibleNotificationIds.length, 8);
    });

    test('enforces 63 attachment limits constants', () {
      expect(kMaxImagesPerNote, 63);
      expect(kMaxAudiosPerNote, 63);
    });
  });
}
