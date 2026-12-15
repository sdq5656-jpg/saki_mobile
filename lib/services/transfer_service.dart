import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';
import '../models/note_models.dart';
import 'alarm_service.dart';
import 'database_service.dart';
import 'media_service.dart';

class SakiImportResult {
  final int importedCount;
  final int overwrittenCount;

  const SakiImportResult({
    required this.importedCount,
    required this.overwrittenCount,
  });
}

/// Handles cross-OS lossless export/import using the portable `.saki` ZIP format.
/// Works identically across iOS and Android builds of SAKI Mobile.
class TransferService {
  static const int formatVersion = 1;

  final DatabaseService db;
  final MediaService media;
  final AlarmService alarm;
  final Uuid _uuid = const Uuid();

  TransferService({
    required this.db,
    required this.media,
    required this.alarm,
  });

  /// Packages all given notes and their images/audio into a `.saki` ZIP file
  /// and opens the native OS share sheet (Files / AirDrop / etc.).
  Future<File> buildExportArchive(List<NoteItem> notes) async {
    final archive = Archive();

    final manifest = {
      'appName': 'SAKI Mobile',
      'formatVersion': formatVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'platform': Platform.operatingSystem,
      'noteCount': notes.length,
    };
    final manifestBytes = utf8.encode(jsonEncode(manifest));
    archive.addFile(
      ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
    );

    final notesPayload = {
      'notes': notes.map((n) => n.toExportJson()).toList(),
    };
    final notesBytes = utf8.encode(jsonEncode(notesPayload));
    archive.addFile(
      ArchiveFile('notes.json', notesBytes.length, notesBytes),
    );

    for (final note in notes) {
      for (final img in note.images) {
        final f = await media.imageFile(img.fileName);
        if (await f.exists()) {
          final bytes = await f.readAsBytes();
          archive.addFile(
            ArchiveFile('media/images/${img.fileName}', bytes.length, bytes),
          );
        }
      }
      for (final aud in note.audios) {
        final f = await media.audioFile(aud.fileName);
        if (await f.exists()) {
          final bytes = await f.readAsBytes();
          archive.addFile(
            ArchiveFile('media/audio/${aud.fileName}', bytes.length, bytes),
          );
        }
      }
    }

    final zipData = ZipEncoder().encode(archive);
    if (zipData == null) {
      throw StateError('无法生成 .saki 导出包');
    }

    final tempDir = await getTemporaryDirectory();
    final now = DateTime.now();
    final stamp = '${now.year}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}';
    final outFile = File(p.join(tempDir.path, 'SAKI_$stamp.saki'));
    await outFile.writeAsBytes(zipData, flush: true);
    return outFile;
  }

  Future<void> exportAndShare(List<NoteItem> notes) async {
    final file = await buildExportArchive(notes);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'SAKI Mobile 事项导出包',
      ),
    );
  }

  /// Imports notes + media from a `.saki` archive file.
  Future<SakiImportResult> importFromFile(
    String filePath, {
    bool overwriteExisting = false,
  }) async {
    final bytes = await File(filePath).readAsBytes();
    return importFromBytes(bytes, overwriteExisting: overwriteExisting);
  }

  Future<SakiImportResult> importFromBytes(
    Uint8List bytes, {
    bool overwriteExisting = false,
  }) async {
    final archive = ZipDecoder().decodeBytes(bytes);

    final fileMap = <String, Uint8List>{};
    for (final entry in archive.files) {
      if (entry.isFile) {
        final content = entry.content;
        if (content is List<int>) {
          fileMap[entry.name] = Uint8List.fromList(content);
        }
      }
    }

    final notesRaw = fileMap['notes.json'];
    if (notesRaw == null) {
      throw const FormatException('无效的 .saki 文件：缺少 notes.json');
    }

    final decoded = jsonDecode(utf8.decode(notesRaw)) as Map<String, dynamic>;
    final rawList = (decoded['notes'] as List<dynamic>? ?? const []);

    var nextSort = await db.getNextSortOrder();
    var imported = 0;
    var overwritten = 0;

    for (final item in rawList) {
      final map = item as Map<String, dynamic>;
      final originalId = (map['id'] as String?) ?? _uuid.v4();
      final existing = await db.getNoteById(originalId);

      final bool isOverwrite = existing != null && overwriteExisting;
      final String targetNoteId =
          (existing != null && !overwriteExisting) ? _uuid.v4() : originalId;

      if (existing != null && overwriteExisting) {
        await media.deleteAllMediaForNote(existing);
      }

      // Restore images (capped at kMaxImagesPerNote)
      final rawImages = (map['images'] as List<dynamic>? ?? const [])
          .take(kMaxImagesPerNote)
          .toList();
      final restoredImages = <NoteImage>[];
      for (var i = 0; i < rawImages.length; i++) {
        final im = rawImages[i] as Map<String, dynamic>;
        final srcName = im['fileName'] as String?;
        if (srcName == null) continue;
        final imgBytes = fileMap['media/images/$srcName'];
        if (imgBytes == null) continue;

        final newImgId = isOverwrite
            ? ((im['id'] as String?) ?? _uuid.v4())
            : _uuid.v4();
        final ext = p.extension(srcName).isEmpty ? '.jpg' : p.extension(srcName);
        final destFileName = '$newImgId$ext';
        final destThumbName = 'thumb_$newImgId.jpg';

        await media.saveImageBytes(
          bytes: imgBytes,
          fileName: destFileName,
          thumbName: destThumbName,
        );
        restoredImages.add(
          NoteImage(
            id: newImgId,
            noteId: targetNoteId,
            fileName: destFileName,
            thumbName: destThumbName,
            sortOrder: (im['sortOrder'] as num?)?.toInt() ?? i,
            createdAt: (im['createdAt'] as num?)?.toInt() ??
                DateTime.now().millisecondsSinceEpoch,
          ),
        );
      }

      // Restore audios (capped at kMaxAudiosPerNote)
      final rawAudios = (map['audios'] as List<dynamic>? ?? const [])
          .take(kMaxAudiosPerNote)
          .toList();
      final restoredAudios = <NoteAudio>[];
      for (var i = 0; i < rawAudios.length; i++) {
        final au = rawAudios[i] as Map<String, dynamic>;
        final srcName = au['fileName'] as String?;
        if (srcName == null) continue;
        final audBytes = fileMap['media/audio/$srcName'];
        if (audBytes == null) continue;

        final newAudId = isOverwrite
            ? ((au['id'] as String?) ?? _uuid.v4())
            : _uuid.v4();
        final ext = p.extension(srcName).isEmpty ? '.m4a' : p.extension(srcName);
        final destFileName = '$newAudId$ext';

        await media.saveAudioBytes(
          bytes: audBytes,
          fileName: destFileName,
        );
        restoredAudios.add(
          NoteAudio(
            id: newAudId,
            noteId: targetNoteId,
            fileName: destFileName,
            durationMs: (au['durationMs'] as num?)?.toInt() ?? 0,
            sortOrder: (au['sortOrder'] as num?)?.toInt() ?? i,
            createdAt: (au['createdAt'] as num?)?.toInt() ??
                DateTime.now().millisecondsSinceEpoch,
          ),
        );
      }

      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final note = NoteItem(
        id: targetNoteId,
        title: (map['title'] as String?) ?? '',
        content: (map['content'] as String?) ?? '',
        sortOrder: (existing != null && overwriteExisting)
            ? existing.sortOrder
            : nextSort++,
        alarmEnabled: (map['alarmEnabled'] as bool?) ?? false,
        alarmHour: (map['alarmHour'] as num?)?.toInt(),
        alarmMinute: (map['alarmMinute'] as num?)?.toInt(),
        alarmRepeat: AlarmRepeatMode.fromDb(map['alarmRepeat'] as String?),
        createdAt: (map['createdAt'] as num?)?.toInt() ?? nowMs,
        updatedAt: (map['updatedAt'] as num?)?.toInt() ?? nowMs,
        images: restoredImages,
        audios: restoredAudios,
      );

      await db.upsertNote(note);
      await alarm.scheduleNoteAlarm(note);

      if (isOverwrite) {
        overwritten++;
      } else {
        imported++;
      }
    }

    return SakiImportResult(
      importedCount: imported,
      overwrittenCount: overwritten,
    );
  }
}
