import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/note_models.dart';
import '../services/alarm_service.dart';
import '../services/database_service.dart';
import '../services/media_service.dart';
import '../services/transfer_service.dart';

final databaseServiceProvider = Provider<DatabaseService>((ref) {
  return DatabaseService();
});

final mediaServiceProvider = Provider<MediaService>((ref) {
  return MediaService();
});

final alarmServiceProvider = Provider<AlarmService>((ref) {
  return AlarmService();
});

final transferServiceProvider = Provider<TransferService>((ref) {
  return TransferService(
    db: ref.watch(databaseServiceProvider),
    media: ref.watch(mediaServiceProvider),
    alarm: ref.watch(alarmServiceProvider),
  );
});

class NotesNotifier extends AsyncNotifier<List<NoteItem>> {
  @override
  Future<List<NoteItem>> build() async {
    final db = ref.read(databaseServiceProvider);
    final media = ref.read(mediaServiceProvider);
    final alarm = ref.read(alarmServiceProvider);

    await media.init();
    await alarm.init();
    final notes = await db.getAllNotes();
    await alarm.resyncAllAlarms(notes);
    return notes;
  }

  Future<void> refresh() async {
    final db = ref.read(databaseServiceProvider);
    state = AsyncData(await db.getAllNotes());
  }

  Future<void> saveNote(NoteItem note) async {
    final db = ref.read(databaseServiceProvider);
    final alarm = ref.read(alarmServiceProvider);
    await db.upsertNote(note);
    await alarm.scheduleNoteAlarm(note);
    await refresh();
  }

  Future<void> deleteNote(NoteItem note) async {
    final db = ref.read(databaseServiceProvider);
    final media = ref.read(mediaServiceProvider);
    final alarm = ref.read(alarmServiceProvider);

    await alarm.cancelNoteAlarm(note.notificationId);
    await media.deleteAllMediaForNote(note);
    await db.deleteNote(note.id);
    await refresh();
  }

  Future<void> reorderNotes(int oldIndex, int newIndex) async {
    final current = state.valueOrNull;
    if (current == null) return;

    final updated = List<NoteItem>.from(current);
    var targetIndex = newIndex;
    if (oldIndex < targetIndex) {
      targetIndex -= 1;
    }
    final moved = updated.removeAt(oldIndex);
    updated.insert(targetIndex, moved);

    // Update UI immediately for smooth 60/120fps drag-and-drop.
    final reindexed = <NoteItem>[
      for (var i = 0; i < updated.length; i++)
        updated[i].copyWith(sortOrder: i),
    ];
    state = AsyncData(reindexed);

    final db = ref.read(databaseServiceProvider);
    await db.updateSortOrders(reindexed.map((n) => n.id).toList());
  }
}

final notesProvider = AsyncNotifierProvider<NotesNotifier, List<NoteItem>>(
  NotesNotifier.new,
);
