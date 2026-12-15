import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../models/note_models.dart';

/// Persistent local SQLite database stored inside the OS Application Support
/// directory so user data survives overwrite upgrades intact.
class DatabaseService {
  static const int currentSchemaVersion = 2;
  static const String _dbFileName = 'saki_mobile.db';

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _open();
    return _db!;
  }

  Future<String> _dbPath() async {
    final supportDir = await getApplicationSupportDirectory();
    if (!await supportDir.exists()) {
      await supportDir.create(recursive: true);
    }
    return p.join(supportDir.path, _dbFileName);
  }

  Future<Database> _open() async {
    final path = await _dbPath();
    return openDatabase(
      path,
      version: currentSchemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createSchemaV2(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // Safety backup before executing schema migrations.
        final file = File(path);
        if (await file.exists()) {
          await file.copy('$path.v$oldVersion.bak');
        }
        if (oldVersion < 2) {
          await db.execute(
            "ALTER TABLE notes ADD COLUMN alarm_weekdays TEXT NOT NULL DEFAULT ''",
          );
        }
      },
    );
  }

  Future<void> _createSchemaV2(Database db) async {
    await db.execute('''
      CREATE TABLE notes (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        sort_order INTEGER NOT NULL,
        alarm_enabled INTEGER NOT NULL DEFAULT 0,
        alarm_hour INTEGER,
        alarm_minute INTEGER,
        alarm_repeat TEXT NOT NULL DEFAULT 'once',
        alarm_weekdays TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE note_images (
        id TEXT PRIMARY KEY,
        note_id TEXT NOT NULL,
        file_name TEXT NOT NULL,
        thumb_name TEXT NOT NULL,
        sort_order INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (note_id) REFERENCES notes (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE note_audios (
        id TEXT PRIMARY KEY,
        note_id TEXT NOT NULL,
        file_name TEXT NOT NULL,
        duration_ms INTEGER NOT NULL,
        sort_order INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (note_id) REFERENCES notes (id) ON DELETE CASCADE
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_notes_sort ON notes (sort_order ASC, updated_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_note_images_note ON note_images (note_id, sort_order ASC)',
    );
    await db.execute(
      'CREATE INDEX idx_note_audios_note ON note_audios (note_id, sort_order ASC)',
    );
  }

  Future<List<NoteItem>> getAllNotes() async {
    final db = await database;
    final noteRows = await db.query(
      'notes',
      orderBy: 'sort_order ASC, updated_at DESC',
    );
    final imageRows = await db.query(
      'note_images',
      orderBy: 'sort_order ASC, created_at ASC',
    );
    final audioRows = await db.query(
      'note_audios',
      orderBy: 'sort_order ASC, created_at ASC',
    );

    final imagesByNote = <String, List<NoteImage>>{};
    for (final row in imageRows) {
      final img = NoteImage.fromDbMap(row);
      imagesByNote.putIfAbsent(img.noteId, () => []).add(img);
    }

    final audiosByNote = <String, List<NoteAudio>>{};
    for (final row in audioRows) {
      final audio = NoteAudio.fromDbMap(row);
      audiosByNote.putIfAbsent(audio.noteId, () => []).add(audio);
    }

    return noteRows
        .map(
          (row) => NoteItem.fromDbMap(
            row,
            images: imagesByNote[row['id'] as String] ?? const [],
            audios: audiosByNote[row['id'] as String] ?? const [],
          ),
        )
        .toList();
  }

  Future<NoteItem?> getNoteById(String id) async {
    final db = await database;
    final rows = await db.query('notes', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;

    final imageRows = await db.query(
      'note_images',
      where: 'note_id = ?',
      whereArgs: [id],
      orderBy: 'sort_order ASC, created_at ASC',
    );
    final audioRows = await db.query(
      'note_audios',
      where: 'note_id = ?',
      whereArgs: [id],
      orderBy: 'sort_order ASC, created_at ASC',
    );

    return NoteItem.fromDbMap(
      rows.first,
      images: imageRows.map(NoteImage.fromDbMap).toList(),
      audios: audioRows.map(NoteAudio.fromDbMap).toList(),
    );
  }

  Future<void> upsertNote(NoteItem note) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        'notes',
        note.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.delete(
        'note_images',
        where: 'note_id = ?',
        whereArgs: [note.id],
      );
      for (final img in note.images) {
        await txn.insert(
          'note_images',
          img.toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await txn.delete(
        'note_audios',
        where: 'note_id = ?',
        whereArgs: [note.id],
      );
      for (final audio in note.audios) {
        await txn.insert(
          'note_audios',
          audio.toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> deleteNote(String id) async {
    final db = await database;
    await db.delete('notes', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateSortOrders(List<String> orderedIds) async {
    final db = await database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (var i = 0; i < orderedIds.length; i++) {
        batch.update(
          'notes',
          {'sort_order': i},
          where: 'id = ?',
          whereArgs: [orderedIds[i]],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<int> getNextSortOrder() async {
    final db = await database;
    final res =
        await db.rawQuery('SELECT MAX(sort_order) AS max_order FROM notes');
    final maxVal = res.first['max_order'] as int?;
    return maxVal == null ? 0 : maxVal + 1;
  }
}
