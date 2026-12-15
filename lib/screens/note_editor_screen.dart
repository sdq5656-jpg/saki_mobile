import 'dart:async';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';
import '../models/note_models.dart';
import '../providers/notes_provider.dart';
import '../theme/saki_theme.dart';
import '../widgets/saki_frame.dart';

class NoteEditorScreen extends ConsumerStatefulWidget {
  final NoteItem? initialNote;

  const NoteEditorScreen({super.key, this.initialNote});

  @override
  ConsumerState<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends ConsumerState<NoteEditorScreen> {
  final _uuid = const Uuid();
  final _imagePicker = ImagePicker();
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();

  late final String _noteId;
  late final int _createdAt;
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;

  late List<NoteImage> _images;
  late List<NoteAudio> _audios;

  bool _alarmEnabled = false;
  int? _alarmHour;
  int? _alarmMinute;
  AlarmRepeatMode _alarmRepeat = AlarmRepeatMode.once;

  bool _isSaving = false;
  bool _isRecording = false;
  DateTime? _recordStartTime;
  Timer? _recordTimer;
  int _recordElapsedSec = 0;
  String? _currentRecordingPath;
  String? _currentRecordingId;

  String? _playingAudioId;
  StreamSubscription<void>? _playerCompleteSub;

  // Track newly added media files during this editing session so we can clean
  // them up if user backs out of a brand-new unsaved note.
  final List<NoteImage> _sessionAddedImages = [];
  final List<NoteAudio> _sessionAddedAudios = [];
  final List<NoteImage> _pendingDeleteImages = [];
  final List<NoteAudio> _pendingDeleteAudios = [];
  bool _didSave = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialNote;
    _noteId = initial?.id ?? _uuid.v4();
    _createdAt = initial?.createdAt ?? DateTime.now().millisecondsSinceEpoch;
    _titleController = TextEditingController(text: initial?.title ?? '');
    _contentController = TextEditingController(text: initial?.content ?? '');
    _images = List<NoteImage>.from(initial?.images ?? const []);
    _audios = List<NoteAudio>.from(initial?.audios ?? const []);

    _alarmEnabled = initial?.alarmEnabled ?? false;
    _alarmHour = initial?.alarmHour;
    _alarmMinute = initial?.alarmMinute;
    _alarmRepeat = initial?.alarmRepeat ?? AlarmRepeatMode.once;

    _playerCompleteSub = _player.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() => _playingAudioId = null);
      }
    });
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _playerCompleteSub?.cancel();
    _player.dispose();
    _recorder.dispose();
    _titleController.dispose();
    _contentController.dispose();

    // Clean up orphaned media if the user exited without saving.
    if (!_didSave) {
      final media = ref.read(mediaServiceProvider);
      for (final img in _sessionAddedImages) {
        media.deleteImageFiles(img.fileName, img.thumbName);
      }
      for (final aud in _sessionAddedAudios) {
        media.deleteAudioFile(aud.fileName);
      }
    }
    super.dispose();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: SakiColors.bgSurface,
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(
          side: BorderSide(color: SakiColors.accentCyan, width: 1.2),
        ),
        content: Text(text, style: SakiTypography.uiText(fontSize: 13)),
      ),
    );
  }

  Future<void> _pickImages() async {
    final remaining = kMaxImagesPerNote - _images.length;
    if (remaining <= 0) {
      _showMessage('每个条目最多附带 $kMaxImagesPerNote 张图片');
      return;
    }

    try {
      final List<XFile> picked;
      if (remaining == 1) {
        final single =
            await _imagePicker.pickImage(source: ImageSource.gallery);
        picked = single == null ? const [] : [single];
      } else {
        picked = await _imagePicker.pickMultiImage(limit: remaining);
      }
      if (picked.isEmpty) return;

      final media = ref.read(mediaServiceProvider);
      final toImport = picked.take(remaining).toList();
      final added = <NoteImage>[];

      for (final xf in toImport) {
        final id = _uuid.v4();
        final saved = await media.saveImageFromPath(
          sourcePath: xf.path,
          id: id,
        );
        final item = NoteImage(
          id: id,
          noteId: _noteId,
          fileName: saved.fileName,
          thumbName: saved.thumbName,
          sortOrder: _images.length + added.length,
          createdAt: DateTime.now().millisecondsSinceEpoch,
        );
        added.add(item);
        _sessionAddedImages.add(item);
      }

      if (mounted) {
        setState(() {
          _images.addAll(added);
        });
      }
    } catch (e) {
      _showMessage('无法读取相册图片，请检查相册权限');
    }
  }

  Future<void> _removeImage(NoteImage img) async {
    setState(() {
      _images.removeWhere((e) => e.id == img.id);
    });
    _pendingDeleteImages.add(img);
  }

  Future<void> _previewImage(NoteImage img) async {
    final file = await ref.read(mediaServiceProvider).imageFile(img.fileName);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SakiPanel(
                  padding: const EdgeInsets.all(4),
                  cut: 10,
                  child: InteractiveViewer(
                    child: Image.file(file, fit: BoxFit.contain),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SakiButton(
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _removeImage(img);
                    },
                    child: const Text('删除图片'),
                  ),
                  const SizedBox(width: 14),
                  SakiButton(
                    onTap: () => Navigator.of(ctx).pop(),
                    child: const Text('关闭'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _startRecording() async {
    if (_isRecording) return;
    if (_audios.length >= kMaxAudiosPerNote) {
      _showMessage('每个条目最多附带 $kMaxAudiosPerNote 段录音');
      return;
    }

    final hasPerm = await _recorder.hasPermission();
    if (!hasPerm) {
      _showMessage('请在系统设置中允许 SAKI Mobile 访问麦克风');
      return;
    }

    // Stop any playing audio before recording.
    if (_playingAudioId != null) {
      await _player.stop();
      if (mounted) setState(() => _playingAudioId = null);
    }

    final id = _uuid.v4();
    final path = await ref.read(mediaServiceProvider).allocateAudioPath(id);
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 64000,
        sampleRate: 44100,
        numChannels: 1,
      ),
      path: path,
    );

    _currentRecordingId = id;
    _currentRecordingPath = path;
    _recordStartTime = DateTime.now();
    _recordElapsedSec = 0;
    _recordTimer?.cancel();
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _recordElapsedSec += 1);
      }
    });

    if (mounted) {
      setState(() => _isRecording = true);
    }
  }

  Future<void> _stopRecording() async {
    if (!_isRecording) return;
    _recordTimer?.cancel();
    final start = _recordStartTime;
    final recId = _currentRecordingId;
    final recPath = _currentRecordingPath;

    final stoppedPath = await _recorder.stop();
    if (mounted) {
      setState(() => _isRecording = false);
    }

    final durationMs = start == null
        ? 0
        : DateTime.now().difference(start).inMilliseconds;

    final actualPath = stoppedPath ?? recPath;
    if (actualPath == null || recId == null || durationMs < 400) {
      // Discard accidental ultra-short taps (< 0.4s).
      if (actualPath != null) {
        final f = File(actualPath);
        if (await f.exists()) await f.delete();
      }
      _showMessage('录音时间过短，已取消');
      return;
    }

    final audio = NoteAudio(
      id: recId,
      noteId: _noteId,
      fileName: '$recId.m4a',
      durationMs: durationMs,
      sortOrder: _audios.length,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    _sessionAddedAudios.add(audio);

    if (mounted) {
      setState(() {
        _audios.add(audio);
      });
    }
  }

  Future<void> _togglePlayAudio(NoteAudio audio) async {
    if (_playingAudioId == audio.id) {
      await _player.stop();
      setState(() => _playingAudioId = null);
      return;
    }
    final file = await ref.read(mediaServiceProvider).audioFile(audio.fileName);
    if (!await file.exists()) {
      _showMessage('录音文件不存在');
      return;
    }
    await _player.stop();
    await _player.play(DeviceFileSource(file.path));
    if (mounted) {
      setState(() => _playingAudioId = audio.id);
    }
  }

  Future<void> _removeAudio(NoteAudio audio) async {
    if (_playingAudioId == audio.id) {
      await _player.stop();
      _playingAudioId = null;
    }
    setState(() {
      _audios.removeWhere((e) => e.id == audio.id);
    });
    _pendingDeleteAudios.add(audio);
  }

  Future<void> _openAlarmModal() async {
    var tempEnabled = _alarmEnabled;
    var tempHour = _alarmHour ?? TimeOfDay.now().hour;
    var tempMinute = _alarmMinute ?? TimeOfDay.now().minute;
    var tempRepeat = _alarmRepeat;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: SakiPanel(
                  padding: const EdgeInsets.all(18),
                  cut: 12,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'ALARM // 独立闹钟设置',
                            style: SakiTypography.uiText(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.2,
                            ),
                          ),
                          SakiButton(
                            active: tempEnabled,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            cut: 6,
                            onTap: () async {
                              if (!tempEnabled) {
                                await ref
                                    .read(alarmServiceProvider)
                                    .requestPermissions();
                              }
                              setModalState(() => tempEnabled = !tempEnabled);
                            },
                            child: Text(
                              tempEnabled ? '已开启 ON' : '已关闭 OFF',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 150,
                        child: CupertinoTheme(
                          data: const CupertinoThemeData(
                            brightness: Brightness.dark,
                            textTheme: CupertinoTextThemeData(
                              dateTimePickerTextStyle: TextStyle(
                                color: SakiColors.accentCyan,
                                fontSize: 22,
                                fontFamily: SakiTypography.primaryFont,
                              ),
                            ),
                          ),
                          child: CupertinoDatePicker(
                            mode: CupertinoDatePickerMode.time,
                            use24hFormat: true,
                            initialDateTime: DateTime(
                              2026,
                              1,
                              1,
                              tempHour,
                              tempMinute,
                            ),
                            onDateTimeChanged: (dt) {
                              setModalState(() {
                                tempHour = dt.hour;
                                tempMinute = dt.minute;
                              });
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: SakiButton(
                              active: tempRepeat == AlarmRepeatMode.once,
                              onTap: () => setModalState(
                                () => tempRepeat = AlarmRepeatMode.once,
                              ),
                              child: const Center(child: Text('单次提醒')),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SakiButton(
                              active: tempRepeat == AlarmRepeatMode.daily,
                              onTap: () => setModalState(
                                () => tempRepeat = AlarmRepeatMode.daily,
                              ),
                              child: const Center(child: Text('每日提醒')),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SakiButton(
                        onTap: () {
                          setState(() {
                            _alarmEnabled = tempEnabled;
                            _alarmHour = tempHour;
                            _alarmMinute = tempMinute;
                            _alarmRepeat = tempRepeat;
                          });
                          Navigator.of(ctx).pop();
                        },
                        child: const Center(child: Text('确认闹钟配置')),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _saveNote() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      final db = ref.read(databaseServiceProvider);
      final media = ref.read(mediaServiceProvider);

      final sortOrder =
          widget.initialNote?.sortOrder ?? await db.getNextSortOrder();
      final nowMs = DateTime.now().millisecondsSinceEpoch;

      final note = NoteItem(
        id: _noteId,
        title: _titleController.text.trim(),
        content: _contentController.text,
        sortOrder: sortOrder,
        alarmEnabled: _alarmEnabled,
        alarmHour: _alarmHour,
        alarmMinute: _alarmMinute,
        alarmRepeat: _alarmRepeat,
        createdAt: _createdAt,
        updatedAt: nowMs,
        images: [
          for (var i = 0; i < _images.length; i++)
            NoteImage(
              id: _images[i].id,
              noteId: _noteId,
              fileName: _images[i].fileName,
              thumbName: _images[i].thumbName,
              sortOrder: i,
              createdAt: _images[i].createdAt,
            ),
        ],
        audios: [
          for (var i = 0; i < _audios.length; i++)
            NoteAudio(
              id: _audios[i].id,
              noteId: _noteId,
              fileName: _audios[i].fileName,
              durationMs: _audios[i].durationMs,
              sortOrder: i,
              createdAt: _audios[i].createdAt,
            ),
        ],
      );

      await ref.read(notesProvider.notifier).saveNote(note);

      // Delete removed attachments from disk only after DB save succeeds.
      for (final img in _pendingDeleteImages) {
        await media.deleteImageFiles(img.fileName, img.thumbName);
      }
      for (final aud in _pendingDeleteAudios) {
        await media.deleteAudioFile(aud.fileName);
      }

      _didSave = true;
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      _showMessage('保存失败：$e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String _alarmSummaryText() {
    if (!_alarmEnabled || _alarmHour == null || _alarmMinute == null) {
      return '未开启闹钟提醒';
    }
    final h = _alarmHour!.toString().padLeft(2, '0');
    final m = _alarmMinute!.toString().padLeft(2, '0');
    final mode = _alarmRepeat == AlarmRepeatMode.daily ? '每日提醒' : '单次提醒';
    return '闹钟 $h:$m · $mode';
  }

  @override
  Widget build(BuildContext context) {
    final media = ref.read(mediaServiceProvider);

    return Scaffold(
      backgroundColor: SakiColors.bgCanvas,
      body: SafeArea(
        child: Column(
          children: [
            // Top bar
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: SakiColors.cyanDim, width: 1),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SakiButton(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    cut: 6,
                    onTap: () => Navigator.of(context).pop(),
                    child: const Text('< 返回', style: TextStyle(fontSize: 13)),
                  ),
                  Text(
                    'ENTRY // EDIT',
                    style: SakiTypography.uiText(
                      fontSize: 13,
                      letterSpacing: 2.0,
                    ),
                  ),
                  SakiButton(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    cut: 6,
                    enabled: !_isSaving,
                    onTap: _saveNote,
                    child: Text(
                      _isSaving ? '保存中' : '保存',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),

            // Scrollable editor content
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                children: [
                  Text(
                    'TITLE / 标题',
                    style: SakiTypography.uiText(
                      fontSize: 11,
                      letterSpacing: 1.5,
                      color: SakiColors.cyanDim,
                      glow: false,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SakiInputField(
                    controller: _titleController,
                    hintText: '输入事项标题...',
                    maxLines: 1,
                    textInputAction: TextInputAction.next,
                  ),

                  const SizedBox(height: 16),
                  Text(
                    'CONTENT / 正文内容',
                    style: SakiTypography.uiText(
                      fontSize: 11,
                      letterSpacing: 1.5,
                      color: SakiColors.cyanDim,
                      glow: false,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SakiInputField(
                    controller: _contentController,
                    hintText: '输入事项内容...',
                    minLines: 5,
                    maxLines: 12,
                  ),

                  const SizedBox(height: 16),
                  // Alarm bar
                  SakiButton(
                    onTap: _openAlarmModal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _alarmEnabled ? Icons.alarm : Icons.alarm_off,
                          size: 19,
                          color: _alarmEnabled
                              ? SakiColors.accentCyan
                              : SakiColors.cyanDim,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _alarmSummaryText(),
                            style: SakiTypography.uiText(fontSize: 13),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: _alarmEnabled
                                  ? SakiColors.accentCyan
                                  : SakiColors.cyanDim,
                            ),
                          ),
                          child: Text(
                            _alarmEnabled ? 'ON' : 'OFF',
                            style: SakiTypography.uiText(
                              fontSize: 11,
                              color: _alarmEnabled
                                  ? SakiColors.accentCyan
                                  : SakiColors.cyanDim,
                              glow: _alarmEnabled,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),
                  // Images section (up to 63)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'IMAGES / 图片附件',
                        style: SakiTypography.uiText(
                          fontSize: 12,
                          letterSpacing: 1.4,
                        ),
                      ),
                      Text(
                        '${_images.length.toString().padLeft(2, '0')} / $kMaxImagesPerNote',
                        style: SakiTypography.uiText(
                          fontSize: 12,
                          color: SakiColors.cyanDim,
                          glow: false,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                    ),
                    itemCount: _images.length < kMaxImagesPerNote
                        ? _images.length + 1
                        : _images.length,
                    itemBuilder: (context, index) {
                      if (index == _images.length) {
                        return SakiButton(
                          padding: EdgeInsets.zero,
                          cut: 6,
                          onTap: _pickImages,
                          child: const Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('+', style: TextStyle(fontSize: 20)),
                                Text('相册', style: TextStyle(fontSize: 11)),
                              ],
                            ),
                          ),
                        );
                      }

                      final img = _images[index];
                      return FutureBuilder<File>(
                        future: media.thumbFile(img.thumbName),
                        builder: (context, snap) {
                          final file = snap.data;
                          return SakiButton(
                            padding: const EdgeInsets.all(2),
                            cut: 6,
                            onTap: () => _previewImage(img),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (file != null)
                                  Image.file(file, fit: BoxFit.cover)
                                else
                                  const Center(
                                    child: Text(
                                      'IMG',
                                      style: TextStyle(fontSize: 10),
                                    ),
                                  ),
                                Positioned(
                                  top: 2,
                                  right: 2,
                                  child: GestureDetector(
                                    onTap: () => _removeImage(img),
                                    child: Container(
                                      width: 20,
                                      height: 20,
                                      color: SakiColors.bgCanvas
                                          .withValues(alpha: 0.8),
                                      alignment: Alignment.center,
                                      child: const Text(
                                        '×',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: SakiColors.accentCyan,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),

                  const SizedBox(height: 20),
                  // Audio section (up to 63)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'VOICE / 录音附件',
                        style: SakiTypography.uiText(
                          fontSize: 12,
                          letterSpacing: 1.4,
                        ),
                      ),
                      Text(
                        '${_audios.length.toString().padLeft(2, '0')} / $kMaxAudiosPerNote',
                        style: SakiTypography.uiText(
                          fontSize: 12,
                          color: SakiColors.cyanDim,
                          glow: false,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _audios.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SakiButton(
                        active: _playingAudioId == _audios[i].id,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        cut: 7,
                        onTap: () => _togglePlayAudio(_audios[i]),
                        child: Row(
                          children: [
                            Icon(
                              _playingAudioId == _audios[i].id
                                  ? Icons.stop
                                  : Icons.play_arrow,
                              size: 18,
                              color: SakiColors.accentCyan,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'REC_${(i + 1).toString().padLeft(2, '0')}',
                                style: SakiTypography.uiText(fontSize: 13),
                              ),
                            ),
                            Text(
                              _audios[i].formattedDuration,
                              style: SakiTypography.uiText(
                                fontSize: 12,
                                glow: false,
                              ),
                            ),
                            const SizedBox(width: 12),
                            GestureDetector(
                              onTap: () => _removeAudio(_audios[i]),
                              child: const Icon(
                                Icons.close,
                                size: 16,
                                color: SakiColors.accentCyan,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Press-and-hold microphone button fixed at bottom
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
              child: GestureDetector(
                onLongPressStart: (_) => _startRecording(),
                onLongPressEnd: (_) => _stopRecording(),
                onLongPressCancel: () => _stopRecording(),
                child: SakiPanel(
                  highlighted: _isRecording,
                  dimmed: _audios.length >= kMaxAudiosPerNote,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  cut: 9,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _isRecording ? Icons.graphic_eq : Icons.mic,
                        size: 18,
                        color: _isRecording
                            ? SakiColors.highlightBorder
                            : SakiColors.accentCyan,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _isRecording
                            ? '正在录音 (${_recordElapsedSec}s) · 松手保存'
                            : (_audios.length >= kMaxAudiosPerNote
                                ? '录音已达上限 ($kMaxAudiosPerNote / $kMaxAudiosPerNote)'
                                : '长按录制语音 (HOLD TO RECORD)'),
                        style: SakiTypography.uiText(
                          fontSize: 13,
                          letterSpacing: 1.0,
                          color: _isRecording
                              ? SakiColors.highlightBorder
                              : SakiColors.accentCyan,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
