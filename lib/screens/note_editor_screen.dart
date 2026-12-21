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
  List<int> _alarmWeekdays = [];

  bool _isSaving = false;
  bool _isDirty = false;

  // Voice recording state (with slide-up-to-cancel)
  bool _isRecording = false;
  bool _recordWillCancel = false;
  DateTime? _recordStartTime;
  Timer? _recordTimer;
  int _recordElapsedSec = 0;
  String? _currentRecordingPath;
  String? _currentRecordingId;

  // Voice playback state (with interactive seek bar)
  String? _playingAudioId;
  Duration _playPosition = Duration.zero;
  Duration _playDuration = Duration.zero;
  StreamSubscription<void>? _playerCompleteSub;
  StreamSubscription<Duration>? _playerPosSub;
  StreamSubscription<Duration>? _playerDurSub;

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
    _alarmWeekdays = List<int>.from(initial?.alarmWeekdays ?? const []);

    _playerCompleteSub = _player.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _playingAudioId = null;
          _playPosition = Duration.zero;
        });
      }
    });
    _playerPosSub = _player.onPositionChanged.listen((pos) {
      if (mounted && _playingAudioId != null) {
        setState(() => _playPosition = pos);
      }
    });
    _playerDurSub = _player.onDurationChanged.listen((dur) {
      if (mounted && _playingAudioId != null) {
        setState(() => _playDuration = dur);
      }
    });
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _playerCompleteSub?.cancel();
    _playerPosSub?.cancel();
    _playerDurSub?.cancel();
    _player.dispose();
    _recorder.dispose();
    _titleController.dispose();
    _contentController.dispose();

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

  void _markDirty() {
    if (!_isDirty) _isDirty = true;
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

  Future<void> _handleBackNavigation() async {
    if (!_isDirty || _didSave) {
      if (mounted) Navigator.of(context).pop();
      return;
    }

    final action = await showDialog<String>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.78),
      builder: (ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: SakiPanel(
            padding: const EdgeInsets.all(18),
            cut: 12,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'UNSAVED // 未保存改动',
                  style: SakiTypography.uiText(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '当前事项有尚未保存的修改，是否保存后再离开？',
                  style: SakiTypography.uiText(fontSize: 13, glow: false),
                ),
                const SizedBox(height: 18),
                SakiButton(
                  onTap: () => Navigator.of(ctx).pop('save'),
                  child: const Center(child: Text('保存并返回')),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: SakiButton(
                        onTap: () => Navigator.of(ctx).pop('discard'),
                        child: const Center(child: Text('放弃修改')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SakiButton(
                        onTap: () => Navigator.of(ctx).pop('stay'),
                        child: const Center(child: Text('继续编辑')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    if (action == 'save') {
      await _saveNote();
    } else if (action == 'discard' && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _exportSingleNote() async {
    try {
      String? password;
      final encryptDefault =
          await ref.read(settingsServiceProvider).getEncryptExportDefault();
      if (encryptDefault && mounted) {
        final entered = await showSakiPasswordDialog(
          context: context,
          title: 'ENCRYPT // 单条加密导出',
          message: '请输入 .saki 导出包加密密码（留空则不加密）：',
          confirmLabel: '导出',
        );
        if (entered == null) return;
        password = entered;
      }

      final snapshot = _buildCurrentNoteSnapshot(
        sortOrder: widget.initialNote?.sortOrder ?? 0,
      );
      final prefix = snapshot.title.isEmpty ? 'SAKI_NOTE' : snapshot.title;
      Rect? shareOrigin;
      if (mounted) {
        final box = context.findRenderObject() as RenderBox?;
        if (box != null && box.hasSize && box.size.width > 0 && box.size.height > 0) {
          shareOrigin = Rect.fromCenter(
            center: box.localToGlobal(box.size.center(Offset.zero)),
            width: 44,
            height: 44,
          );
        }
      }

      await ref.read(transferServiceProvider).exportAndShare(
            [snapshot],
            password: password,
            filePrefix: prefix,
            sharePositionOrigin: shareOrigin,
          );
    } catch (e) {
      _showMessage('单条导出失败：$e');
    }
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
        _markDirty();
        setState(() {
          _images.addAll(added);
        });
      }
    } catch (_) {
      _showMessage('无法读取相册图片，请检查相册权限');
    }
  }

  Future<void> _removeImage(NoteImage img) async {
    _markDirty();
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
    _recordWillCancel = false;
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

  void _updateRecordingDrag(Offset offsetFromOrigin) {
    if (!_isRecording) return;
    final shouldCancel = offsetFromOrigin.dy < -60;
    if (shouldCancel != _recordWillCancel) {
      setState(() => _recordWillCancel = shouldCancel);
    }
  }

  Future<void> _stopRecording({bool forceCancel = false}) async {
    if (!_isRecording) return;
    _recordTimer?.cancel();
    final start = _recordStartTime;
    final recId = _currentRecordingId;
    final recPath = _currentRecordingPath;
    final cancelled = forceCancel || _recordWillCancel;

    final stoppedPath = await _recorder.stop();
    if (mounted) {
      setState(() {
        _isRecording = false;
        _recordWillCancel = false;
      });
    }

    final actualPath = stoppedPath ?? recPath;
    if (cancelled) {
      if (actualPath != null) {
        final f = File(actualPath);
        if (await f.exists()) await f.delete();
      }
      _showMessage('已取消本次录音');
      return;
    }

    final durationMs = start == null
        ? 0
        : DateTime.now().difference(start).inMilliseconds;

    if (actualPath == null || recId == null || durationMs < 400) {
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
      _markDirty();
      setState(() {
        _audios.add(audio);
      });
    }
  }

  Future<void> _togglePlayAudio(NoteAudio audio) async {
    if (_playingAudioId == audio.id) {
      await _player.stop();
      setState(() {
        _playingAudioId = null;
        _playPosition = Duration.zero;
      });
      return;
    }
    final file = await ref.read(mediaServiceProvider).audioFile(audio.fileName);
    if (!await file.exists()) {
      _showMessage('录音文件不存在');
      return;
    }
    await _player.stop();
    setState(() {
      _playingAudioId = audio.id;
      _playPosition = Duration.zero;
      _playDuration = Duration(milliseconds: audio.durationMs);
    });
    await _player.play(DeviceFileSource(file.path));
  }

  Future<void> _removeAudio(NoteAudio audio) async {
    if (_playingAudioId == audio.id) {
      await _player.stop();
      _playingAudioId = null;
    }
    _markDirty();
    setState(() {
      _audios.removeWhere((e) => e.id == audio.id);
    });
    _pendingDeleteAudios.add(audio);
  }

  String _formatDuration(Duration d) {
    final totalSec = d.inSeconds;
    final min = (totalSec ~/ 60).toString().padLeft(2, '0');
    final sec = (totalSec % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }

  Future<void> _openAlarmModal() async {
    var tempEnabled = _alarmEnabled;
    var tempHour = _alarmHour ?? TimeOfDay.now().hour;
    var tempMinute = _alarmMinute ?? TimeOfDay.now().minute;
    var tempRepeat = _alarmRepeat;
    var tempWeekdays = List<int>.from(
      _alarmWeekdays.isEmpty ? [1, 2, 3, 4, 5] : _alarmWeekdays,
    );

    const dayLabels = {
      1: '一',
      2: '二',
      3: '三',
      4: '四',
      5: '五',
      6: '六',
      7: '日',
    };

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
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 138,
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
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: SakiButton(
                              active: tempRepeat == AlarmRepeatMode.once,
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              onTap: () => setModalState(
                                () => tempRepeat = AlarmRepeatMode.once,
                              ),
                              child: const Center(
                                child: Text('单次', style: TextStyle(fontSize: 12)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SakiButton(
                              active: tempRepeat == AlarmRepeatMode.daily,
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              onTap: () => setModalState(
                                () => tempRepeat = AlarmRepeatMode.daily,
                              ),
                              child: const Center(
                                child: Text('每日', style: TextStyle(fontSize: 12)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SakiButton(
                              active: tempRepeat == AlarmRepeatMode.weekly,
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              onTap: () => setModalState(
                                () => tempRepeat = AlarmRepeatMode.weekly,
                              ),
                              child: const Center(
                                child:
                                    Text('自定义周', style: TextStyle(fontSize: 12)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (tempRepeat == AlarmRepeatMode.weekly) ...[
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (var d = 1; d <= 7; d++)
                              Expanded(
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 2),
                                  child: SakiButton(
                                    active: tempWeekdays.contains(d),
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 7),
                                    cut: 4,
                                    onTap: () {
                                      setModalState(() {
                                        if (tempWeekdays.contains(d)) {
                                          tempWeekdays.remove(d);
                                        } else {
                                          tempWeekdays.add(d);
                                          tempWeekdays.sort();
                                        }
                                      });
                                    },
                                    child: Center(
                                      child: Text(
                                        dayLabels[d]!,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          SakiButton(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            onTap: () async {
                              try {
                                await ref
                                    .read(alarmServiceProvider)
                                    .showTestAlarm();
                              } catch (_) {}
                            },
                            child: const Text(
                              '测试响铃',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SakiButton(
                              onTap: () {
                                _markDirty();
                                setState(() {
                                  _alarmEnabled = tempEnabled;
                                  _alarmHour = tempHour;
                                  _alarmMinute = tempMinute;
                                  _alarmRepeat = tempRepeat;
                                  _alarmWeekdays = List<int>.from(tempWeekdays);
                                });
                                Navigator.of(ctx).pop();
                              },
                              child: const Center(child: Text('确认闹钟配置')),
                            ),
                          ),
                        ],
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

  NoteItem _buildCurrentNoteSnapshot({required int sortOrder}) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    return NoteItem(
      id: _noteId,
      title: _titleController.text.trim(),
      content: _contentController.text,
      sortOrder: sortOrder,
      alarmEnabled: _alarmEnabled,
      alarmHour: _alarmHour,
      alarmMinute: _alarmMinute,
      alarmRepeat: _alarmRepeat,
      alarmWeekdays: _alarmRepeat == AlarmRepeatMode.weekly
          ? List<int>.from(_alarmWeekdays)
          : const [],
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
  }

  Future<void> _saveNote() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      final db = ref.read(databaseServiceProvider);
      final media = ref.read(mediaServiceProvider);

      final sortOrder =
          widget.initialNote?.sortOrder ?? await db.getNextSortOrder();
      final note = _buildCurrentNoteSnapshot(sortOrder: sortOrder);

      await ref.read(notesProvider.notifier).saveNote(note);

      for (final img in _pendingDeleteImages) {
        await media.deleteImageFiles(img.fileName, img.thumbName);
      }
      for (final aud in _pendingDeleteAudios) {
        await media.deleteAudioFile(aud.fileName);
      }

      _didSave = true;
      _isDirty = false;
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
    final mode = _alarmRepeat == AlarmRepeatMode.weekly
        ? NoteItem.formatWeekdaysLabel(_alarmWeekdays)
        : (_alarmRepeat == AlarmRepeatMode.daily ? '每日提醒' : '单次提醒');
    return '闹钟 $h:$m · $mode';
  }

  @override
  Widget build(BuildContext context) {
    final media = ref.read(mediaServiceProvider);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBackNavigation();
        }
      },
      child: Scaffold(
        backgroundColor: SakiColors.bgCanvas,
        body: SafeArea(
          child: Column(
            children: [
              // Top bar
              Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: SakiColors.cyanDim, width: 1),
                  ),
                ),
                child: Row(
                  children: [
                    SakiButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      cut: 6,
                      onTap: _handleBackNavigation,
                      child: const Text('< 返回', style: TextStyle(fontSize: 13)),
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          'ENTRY // EDIT',
                          style: SakiTypography.uiText(
                            fontSize: 13,
                            letterSpacing: 1.8,
                          ),
                        ),
                      ),
                    ),
                    SakiButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      cut: 6,
                      onTap: _exportSingleNote,
                      child: const Text('导出', style: TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(width: 6),
                    SakiButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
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
                      onChanged: (_) => _markDirty(),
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
                      onChanged: (_) => _markDirty(),
                    ),

                    const SizedBox(height: 16),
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
                    for (var i = 0; i < _audios.length; i++) ...[
                      Builder(
                        builder: (context) {
                          final audio = _audios[i];
                          final isPlaying = _playingAudioId == audio.id;
                          final maxMs = _playDuration.inMilliseconds > 0
                              ? _playDuration.inMilliseconds.toDouble()
                              : (audio.durationMs > 0
                                  ? audio.durationMs.toDouble()
                                  : 1.0);
                          final posMs = _playPosition.inMilliseconds
                              .toDouble()
                              .clamp(0.0, maxMs);

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: SakiButton(
                              active: isPlaying,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              cut: 7,
                              onTap: () => _togglePlayAudio(audio),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        isPlaying
                                            ? Icons.stop
                                            : Icons.play_arrow,
                                        size: 18,
                                        color: SakiColors.accentCyan,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'REC_${(i + 1).toString().padLeft(2, '0')}',
                                          style: SakiTypography.uiText(
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        isPlaying
                                            ? '${_formatDuration(_playPosition)} / ${audio.formattedDuration}'
                                            : audio.formattedDuration,
                                        style: SakiTypography.uiText(
                                          fontSize: 12,
                                          glow: false,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      GestureDetector(
                                        onTap: () => _removeAudio(audio),
                                        child: const Icon(
                                          Icons.close,
                                          size: 16,
                                          color: SakiColors.accentCyan,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (isPlaying)
                                    SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        trackHeight: 2.2,
                                        thumbShape: const RoundSliderThumbShape(
                                          enabledThumbRadius: 5,
                                        ),
                                        activeTrackColor:
                                            SakiColors.accentCyan,
                                        inactiveTrackColor: SakiColors.cyanDim,
                                        thumbColor: SakiColors.highlightBorder,
                                        overlayShape:
                                            SliderComponentShape.noOverlay,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Slider(
                                          min: 0,
                                          max: maxMs,
                                          value: posMs,
                                          onChanged: (val) {
                                            _player.seek(
                                              Duration(
                                                milliseconds: val.round(),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),

              // Press-and-hold microphone button with slide-up-to-cancel
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                child: GestureDetector(
                  onLongPressStart: (_) => _startRecording(),
                  onLongPressMoveUpdate: (details) =>
                      _updateRecordingDrag(details.offsetFromOrigin),
                  onLongPressEnd: (_) => _stopRecording(),
                  onLongPressCancel: () => _stopRecording(forceCancel: true),
                  child: SakiPanel(
                    highlighted: _isRecording,
                    dimmed: _audios.length >= kMaxAudiosPerNote,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    cut: 9,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _recordWillCancel
                              ? Icons.delete_outline
                              : (_isRecording ? Icons.graphic_eq : Icons.mic),
                          size: 18,
                          color: _isRecording
                              ? SakiColors.highlightBorder
                              : SakiColors.accentCyan,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _isRecording
                              ? (_recordWillCancel
                                  ? '松手取消录音 (RELEASE TO CANCEL)'
                                  : '正在录音 (${_recordElapsedSec}s) · 上滑取消')
                              : (_audios.length >= kMaxAudiosPerNote
                                  ? '录音已达上限 ($kMaxAudiosPerNote / $kMaxAudiosPerNote)'
                                  : '长按录制语音 · 上滑取消'),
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
      ),
    );
  }
}
