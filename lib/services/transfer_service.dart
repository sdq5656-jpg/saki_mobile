import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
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

class SakiPasswordRequiredException implements Exception {
  const SakiPasswordRequiredException();
}

class SakiWrongPasswordException implements Exception {
  const SakiWrongPasswordException();
}

/// Handles cross-OS lossless export/import using the portable `.saki` ZIP format,
/// with optional AES-256 password encryption (backward-compatible with v1.0).
class TransferService {
  static const int formatVersion = 2;
  static const List<int> _encMagic = [83, 65, 75, 73, 69, 78, 67, 49]; // SAKIENC1

  final DatabaseService db;
  final MediaService media;
  final AlarmService alarm;
  final Uuid _uuid = const Uuid();

  TransferService({
    required this.db,
    required this.media,
    required this.alarm,
  });

  static bool isEncryptedBytes(Uint8List bytes) {
    if (bytes.length <= _encMagic.length + 16) return false;
    for (var i = 0; i < _encMagic.length; i++) {
      if (bytes[i] != _encMagic[i]) return false;
    }
    return true;
  }

  static enc.Key _deriveKey(String password) {
    final digest = sha256.convert(utf8.encode(password));
    return enc.Key(Uint8List.fromList(digest.bytes));
  }

  static Uint8List _encryptPayload(Uint8List plainZip, String password) {
    final key = _deriveKey(password);
    final iv = enc.IV.fromSecureRandom(16);
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
    final encrypted = encrypter.encryptBytes(plainZip, iv: iv);

    final out = BytesBuilder(copy: false)
      ..add(_encMagic)
      ..add(iv.bytes)
      ..add(encrypted.bytes);
    return out.toBytes();
  }

  static Uint8List _decryptPayload(Uint8List data, String password) {
    try {
      final ivBytes = data.sublist(_encMagic.length, _encMagic.length + 16);
      final cipherBytes = data.sublist(_encMagic.length + 16);
      final key = _deriveKey(password);
      final iv = enc.IV(ivBytes);
      final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
      final plain = encrypter.decryptBytes(enc.Encrypted(cipherBytes), iv: iv);
      return Uint8List.fromList(plain);
    } catch (_) {
      throw const SakiWrongPasswordException();
    }
  }

  /// Packages one or more notes and their images/audio into a `.saki` file.
  Future<File> buildExportArchive(
    List<NoteItem> notes, {
    String? password,
    String filePrefix = 'SAKI',
  }) async {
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

    final rawBytes = Uint8List.fromList(zipData);
    final finalBytes = (password != null && password.isNotEmpty)
        ? _encryptPayload(rawBytes, password)
        : rawBytes;

    final tempDir = await getTemporaryDirectory();
    final now = DateTime.now();
    final stamp = '${now.year}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}';
    final safePrefix = filePrefix.replaceAll(RegExp(r'[^\w\u4e00-\u9fa5-]'), '_');
    final outFile = File(p.join(tempDir.path, '${safePrefix}_$stamp.saki'));
    await outFile.writeAsBytes(finalBytes, flush: true);
    return outFile;
  }

  Future<void> exportAndShare(
    List<NoteItem> notes, {
    String? password,
    String filePrefix = 'SAKI',
    Rect? sharePositionOrigin,
  }) async {
    final file = await buildExportArchive(
      notes,
      password: password,
      filePrefix: filePrefix,
    );
    final origin = (sharePositionOrigin != null &&
            !sharePositionOrigin.isEmpty &&
            sharePositionOrigin.width > 0 &&
            sharePositionOrigin.height > 0)
        ? sharePositionOrigin
        : const Rect.fromLTWH(16, 80, 100, 44);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'SAKI Mobile 事项导出包',
        sharePositionOrigin: origin,
      ),
    );
  }

  Future<bool> isFileEncrypted(String filePath) async {
    final bytes = await File(filePath).readAsBytes();
    return isEncryptedBytes(bytes);
  }

  Future<SakiImportResult> importFromFile(
    String filePath, {
    bool overwriteExisting = false,
    String? password,
  }) async {
    final bytes = await File(filePath).readAsBytes();
    return importFromBytes(
      bytes,
      overwriteExisting: overwriteExisting,
      password: password,
    );
  }

  Future<SakiImportResult> importFromBytes(
    Uint8List bytes, {
    bool overwriteExisting = false,
    String? password,
  }) async {
    Uint8List zipBytes = bytes;
    if (isEncryptedBytes(bytes)) {
      if (password == null || password.isEmpty) {
        throw const SakiPasswordRequiredException();
      }
      zipBytes = _decryptPayload(bytes, password);
    }

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(zipBytes);
    } catch (_) {
      if (isEncryptedBytes(bytes)) {
        throw const SakiWrongPasswordException();
      }
      throw const FormatException('无效的 .saki 文件');
    }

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
        alarmWeekdays: NoteItem.parseWeekdays(map['alarmWeekdays']),
        createdAt: (map['createdAt'] as num?)?.toInt() ?? nowMs,
        updatedAt: (map['updatedAt'] as num?)?.toInt() ?? nowMs,
        images: restoredImages,
        audios: restoredAudios,
      );

      await db.upsertNote(note);
      try {
        await alarm.scheduleNoteAlarm(note);
      } catch (_) {}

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
