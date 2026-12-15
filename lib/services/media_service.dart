import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/note_models.dart';

/// Background isolate function to create a 300x300 JPEG thumbnail.
Uint8List? _buildThumbnailBytes(Uint8List sourceBytes) {
  final decoded = img.decodeImage(sourceBytes);
  if (decoded == null) return null;
  final thumb = img.copyResizeCropSquare(decoded, size: 300);
  return Uint8List.fromList(img.encodeJpg(thumb, quality: 78));
}

/// Manages persistent attachment files (images, thumbnails, AAC audio clips)
/// inside Application Support so overwrite upgrades preserve all user media.
class MediaService {
  Directory? _imagesDir;
  Directory? _thumbsDir;
  Directory? _audioDir;

  Future<void> init() async {
    final supportDir = await getApplicationSupportDirectory();
    _imagesDir = Directory(p.join(supportDir.path, 'media', 'images'));
    _thumbsDir = Directory(p.join(supportDir.path, 'media', 'thumbs'));
    _audioDir = Directory(p.join(supportDir.path, 'media', 'audio'));

    for (final dir in [_imagesDir!, _thumbsDir!, _audioDir!]) {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
    }
  }

  Future<Directory> get imagesDir async {
    if (_imagesDir == null) await init();
    return _imagesDir!;
  }

  Future<Directory> get thumbsDir async {
    if (_thumbsDir == null) await init();
    return _thumbsDir!;
  }

  Future<Directory> get audioDir async {
    if (_audioDir == null) await init();
    return _audioDir!;
  }

  Future<File> imageFile(String fileName) async {
    final dir = await imagesDir;
    return File(p.join(dir.path, fileName));
  }

  Future<File> thumbFile(String thumbName) async {
    final dir = await thumbsDir;
    return File(p.join(dir.path, thumbName));
  }

  Future<File> audioFile(String fileName) async {
    final dir = await audioDir;
    return File(p.join(dir.path, fileName));
  }

  /// Copies an image from the local photo gallery into persistent storage
  /// and generates a lightweight thumbnail in a background isolate.
  Future<({String fileName, String thumbName})> saveImageFromPath({
    required String sourcePath,
    required String id,
  }) async {
    final ext = p.extension(sourcePath).toLowerCase();
    final safeExt = (ext == '.png' || ext == '.jpg' || ext == '.jpeg' || ext == '.webp')
        ? ext
        : '.jpg';
    final fileName = '$id$safeExt';
    final thumbName = 'thumb_$id.jpg';

    final srcFile = File(sourcePath);
    final bytes = await srcFile.readAsBytes();
    final targetImage = await imageFile(fileName);
    await targetImage.writeAsBytes(bytes, flush: true);

    await generateThumbnailFromBytes(bytes, thumbName);
    return (fileName: fileName, thumbName: thumbName);
  }

  Future<void> saveImageBytes({
    required Uint8List bytes,
    required String fileName,
    required String thumbName,
  }) async {
    final targetImage = await imageFile(fileName);
    await targetImage.writeAsBytes(bytes, flush: true);
    await generateThumbnailFromBytes(bytes, thumbName);
  }

  Future<void> generateThumbnailFromBytes(
    Uint8List sourceBytes,
    String thumbName,
  ) async {
    final thumbBytes = await compute(_buildThumbnailBytes, sourceBytes);
    final targetThumb = await thumbFile(thumbName);
    if (thumbBytes != null) {
      await targetThumb.writeAsBytes(thumbBytes, flush: true);
    } else {
      await targetThumb.writeAsBytes(sourceBytes, flush: true);
    }
  }

  Future<String> allocateAudioPath(String id) async {
    final dir = await audioDir;
    return p.join(dir.path, '$id.m4a');
  }

  Future<void> saveAudioBytes({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final target = await audioFile(fileName);
    await target.writeAsBytes(bytes, flush: true);
  }

  Future<void> deleteImageFiles(String fileName, String thumbName) async {
    final imgF = await imageFile(fileName);
    final thumbF = await thumbFile(thumbName);
    if (await imgF.exists()) await imgF.delete();
    if (await thumbF.exists()) await thumbF.delete();
  }

  Future<void> deleteAudioFile(String fileName) async {
    final audF = await audioFile(fileName);
    if (await audF.exists()) await audF.delete();
  }

  Future<void> deleteAllMediaForNote(NoteItem note) async {
    for (final img in note.images) {
      await deleteImageFiles(img.fileName, img.thumbName);
    }
    for (final aud in note.audios) {
      await deleteAudioFile(aud.fileName);
    }
  }
}
