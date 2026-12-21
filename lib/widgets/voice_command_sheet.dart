import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:uuid/uuid.dart';
import '../models/note_models.dart';
import '../providers/notes_provider.dart';
import '../services/voice_command_parser.dart';
import '../theme/saki_theme.dart';
import 'saki_frame.dart';

enum _VoiceSheetPhase { listening, confirm, unsupported }

class VoiceCommandResult {
  final NoteItem note;
  final bool openInEditor;

  const VoiceCommandResult({
    required this.note,
    required this.openInEditor,
  });
}

/// Futuristic SAKI voice command bottom sheet.
/// - iOS: uses native `SFSpeechRecognizer` via `speech_to_text` (no raw audio saved).
/// - Android: isolated cleanly for now with a clear informational message.
class VoiceCommandSheet extends ConsumerStatefulWidget {
  const VoiceCommandSheet({super.key});

  static Future<VoiceCommandResult?> show(BuildContext context) {
    return showModalBottomSheet<VoiceCommandResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const VoiceCommandSheet(),
    );
  }

  @override
  ConsumerState<VoiceCommandSheet> createState() => _VoiceCommandSheetState();
}

class _VoiceCommandSheetState extends ConsumerState<VoiceCommandSheet> {
  final SpeechToText _speech = SpeechToText();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();
  final Uuid _uuid = const Uuid();

  late _VoiceSheetPhase _phase;
  bool _initializing = true;
  bool _isListening = false;
  bool _saving = false;
  double _soundLevel = 0.0;
  String _transcript = '';
  String _statusText = '正在初始化 iOS 语音引擎...';
  String? _localeId;

  // Editable parsed alarm fields
  bool _alarmEnabled = false;
  int _alarmHour = 9;
  int _alarmMinute = 0;
  AlarmRepeatMode _alarmRepeat = AlarmRepeatMode.once;
  List<int> _alarmWeekdays = [];

  @override
  void initState() {
    super.initState();
    if (!Platform.isIOS) {
      _phase = _VoiceSheetPhase.unsupported;
      _initializing = false;
    } else {
      _phase = _VoiceSheetPhase.listening;
      _initAndStartListening();
    }
  }

  @override
  void dispose() {
    _speech.stop();
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _initAndStartListening() async {
    try {
      final available = await _speech.initialize(
        onStatus: _onSpeechStatus,
        onError: _onSpeechError,
      );
      if (!mounted) return;
      if (!available) {
        setState(() {
          _initializing = false;
          _isListening = false;
          _statusText = '无法启用语音识别，请在 iOS 设置中允许「麦克风」与「语音识别」权限。';
        });
        return;
      }

      final locales = await _speech.locales();
      String? picked;
      for (final loc in locales) {
        final id = loc.localeId.toLowerCase();
        if (id == 'zh_cn' || id == 'zh-cn') {
          picked = loc.localeId;
          break;
        }
      }
      picked ??= locales
          .where((l) => l.localeId.toLowerCase().startsWith('zh'))
          .map((l) => l.localeId)
          .firstOrNull;
      _localeId = picked;

      await _startListening();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _isListening = false;
        _statusText = '语音引擎初始化失败：$e';
      });
    }
  }

  Future<void> _startListening() async {
    setState(() {
      _phase = _VoiceSheetPhase.listening;
      _initializing = false;
      _isListening = true;
      _transcript = '';
      _soundLevel = 0.0;
      _statusText = '请说出提醒事项，例如：「明天下午三点半提醒我发编曲 demo」';
    });

    try {
      await _speech.listen(
        onResult: _onSpeechResult,
        onSoundLevelChange: (level) {
          if (!mounted) return;
          setState(() {
            _soundLevel = ((level + 2.0) / 12.0).clamp(0.0, 1.0);
          });
        },
        listenOptions: SpeechListenOptions(
          localeId: _localeId,
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 3),
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.dictation,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isListening = false;
        _statusText = '启动监听失败：$e';
      });
    }
  }

  void _onSpeechResult(SpeechRecognitionResult result) {
    if (!mounted) return;
    setState(() {
      _transcript = result.recognizedWords;
    });
    if (result.finalResult && _phase == _VoiceSheetPhase.listening) {
      _finishAndParse();
    }
  }

  void _onSpeechStatus(String status) {
    if (!mounted) return;
    if (status == 'done' || status == 'notListening') {
      if (_isListening) {
        setState(() => _isListening = false);
      }
      if (_phase == _VoiceSheetPhase.listening &&
          _transcript.trim().isNotEmpty) {
        _finishAndParse();
      }
    }
  }

  void _onSpeechError(SpeechRecognitionError error) {
    if (!mounted) return;
    setState(() {
      _isListening = false;
      if (_transcript.trim().isEmpty) {
        _statusText = '未检测到清晰语音（${error.errorMsg}），请点击「重新说」再试一次。';
      }
    });
  }

  Future<void> _finishAndParse() async {
    await _speech.stop();
    if (!mounted) return;

    final text = _transcript.trim();
    if (text.isEmpty) {
      setState(() {
        _isListening = false;
        _statusText = '未识别到文字内容，请点击「重新说」再试一次。';
      });
      return;
    }

    final parsed = VoiceCommandParser.parse(text);
    final fallbackTime = DateTime.now().add(const Duration(minutes: 30));
    setState(() {
      _isListening = false;
      _phase = _VoiceSheetPhase.confirm;
      _titleController.text = parsed.title;
      _contentController.text = parsed.content;
      _alarmEnabled = parsed.alarmEnabled;
      _alarmHour = parsed.alarmHour ?? fallbackTime.hour;
      _alarmMinute = parsed.alarmMinute ?? fallbackTime.minute;
      _alarmRepeat = parsed.alarmRepeat;
      _alarmWeekdays = List<int>.from(parsed.alarmWeekdays);
    });
  }

  NoteItem _buildDraftNote({required int sortOrder}) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final cleanTitle = _titleController.text.trim();
    return NoteItem(
      id: _uuid.v4(),
      title: cleanTitle.isEmpty ? '语音提醒' : cleanTitle,
      content: _contentController.text.trim(),
      sortOrder: sortOrder,
      alarmEnabled: _alarmEnabled,
      alarmHour: _alarmEnabled ? _alarmHour : null,
      alarmMinute: _alarmEnabled ? _alarmMinute : null,
      alarmRepeat: _alarmEnabled ? _alarmRepeat : AlarmRepeatMode.once,
      alarmWeekdays:
          _alarmEnabled && _alarmRepeat == AlarmRepeatMode.weekly
              ? _alarmWeekdays
              : const [],
      createdAt: nowMs,
      updatedAt: nowMs,
    );
  }

  Future<void> _pickAlarmTime() async {
    var tempTime = DateTime(2026, 1, 1, _alarmHour, _alarmMinute);
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: SakiPanel(
              padding: const EdgeInsets.all(14),
              cut: 10,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SakiButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        onTap: () => Navigator.of(ctx).pop(false),
                        child: const Text('取消'),
                      ),
                      Text(
                        'ADJUST TIME // 微调时间',
                        style: SakiTypography.uiText(fontSize: 13),
                      ),
                      SakiButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        active: true,
                        onTap: () => Navigator.of(ctx).pop(true),
                        child: const Text('确定'),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 180,
                    child: CupertinoTheme(
                      data: const CupertinoThemeData(
                        brightness: Brightness.dark,
                        textTheme: CupertinoTextThemeData(
                          dateTimePickerTextStyle: TextStyle(
                            color: SakiColors.accentCyan,
                            fontSize: 20,
                          ),
                        ),
                      ),
                      child: CupertinoDatePicker(
                        mode: CupertinoDatePickerMode.time,
                        use24hFormat: true,
                        initialDateTime: tempTime,
                        onDateTimeChanged: (dt) => tempTime = dt,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (confirmed == true && mounted) {
      setState(() {
        _alarmEnabled = true;
        _alarmHour = tempTime.hour;
        _alarmMinute = tempTime.minute;
      });
    }
  }

  Future<void> _saveDirectly() async {
    if (_saving) return;
    if (_alarmEnabled &&
        _alarmRepeat == AlarmRepeatMode.weekly &&
        _alarmWeekdays.isEmpty) {
      setState(() => _alarmRepeat = AlarmRepeatMode.once);
    }

    setState(() => _saving = true);
    try {
      final existingCount =
          ref.read(notesProvider).valueOrNull?.length ?? 0;
      final note = _buildDraftNote(sortOrder: existingCount);
      await ref.read(notesProvider.notifier).saveNote(note);
      if (!mounted) return;
      Navigator.of(context).pop(
        VoiceCommandResult(note: note, openInEditor: false),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _openInEditor() {
    final existingCount = ref.read(notesProvider).valueOrNull?.length ?? 0;
    final draft = _buildDraftNote(sortOrder: existingCount);
    Navigator.of(context).pop(
      VoiceCommandResult(note: draft, openInEditor: true),
    );
  }

  String _formattedTime() {
    final h = _alarmHour.toString().padLeft(2, '0');
    final m = _alarmMinute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + bottomInset),
        child: SakiPanel(
          padding: const EdgeInsets.all(16),
          cut: 12,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'VOICE CMD // 语音指令',
                      style: SakiTypography.uiText(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.4,
                      ),
                    ),
                    Text(
                      Platform.isIOS ? 'IOS NATIVE STT' : 'IOS ONLY',
                      style: SakiTypography.uiText(
                        fontSize: 11,
                        color: SakiColors.cyanDim,
                        glow: false,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                if (_phase == _VoiceSheetPhase.unsupported) ...[
                  Text(
                    '当前优先开放 iOS 端原生语音识别（SFSpeechRecognizer）。Android 端语音引擎兼容将在后续版本接入。',
                    style: SakiTypography.uiText(
                      fontSize: 13,
                      color: SakiColors.accentCyan,
                      glow: false,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SakiButton(
                    onTap: () => Navigator.of(context).pop(),
                    child: const Center(child: Text('关闭')),
                  ),
                ] else if (_phase == _VoiceSheetPhase.listening) ...[
                  _buildListeningBody(),
                ] else ...[
                  _buildConfirmBody(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildListeningBody() {
    final pulse = 54.0 + (_isListening ? _soundLevel * 18.0 : 0.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: SizedBox(
            height: 82,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 90),
                width: pulse,
                height: pulse,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _isListening
                      ? SakiColors.highlightFill
                      : SakiColors.bgSurface,
                  border: Border.all(
                    color: _isListening
                        ? SakiColors.highlightBorder
                        : SakiColors.accentCyan,
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: SakiColors.glowCyan,
                      blurRadius: _isListening ? 12 + _soundLevel * 10 : 5,
                    ),
                  ],
                ),
                child: Icon(
                  _isListening ? Icons.mic : Icons.mic_none,
                  color: _isListening
                      ? SakiColors.highlightBorder
                      : SakiColors.accentCyan,
                  size: 26,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _initializing
              ? 'INITIALIZING...'
              : (_isListening ? 'LISTENING // 正在聆听' : 'STANDBY // 已暂停'),
          textAlign: TextAlign.center,
          style: SakiTypography.uiText(
            fontSize: 12,
            letterSpacing: 1.6,
            color: SakiColors.accentCyan,
          ),
        ),
        const SizedBox(height: 12),
        SakiPanel(
          padding: const EdgeInsets.all(12),
          cut: 8,
          dimmed: _transcript.isEmpty,
          child: Text(
            _transcript.isEmpty ? _statusText : _transcript,
            style: SakiTypography.uiText(
              fontSize: _transcript.isEmpty ? 12 : 15,
              color: _transcript.isEmpty
                  ? SakiColors.cyanDim
                  : SakiColors.textInput,
              glow: false,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: SakiButton(
                onTap: () => Navigator.of(context).pop(),
                child: const Center(child: Text('取消')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _isListening
                  ? SakiButton(
                      active: true,
                      onTap: _finishAndParse,
                      child: const Center(child: Text('停止并解析')),
                    )
                  : SakiButton(
                      active: true,
                      onTap: _startListening,
                      child: const Center(child: Text('重新说')),
                    ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildConfirmBody() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'TITLE // 标题',
          style: SakiTypography.uiText(
            fontSize: 11,
            color: SakiColors.cyanDim,
            glow: false,
          ),
        ),
        const SizedBox(height: 6),
        SakiInputField(
          controller: _titleController,
          hintText: '提醒标题',
          maxLines: 1,
        ),
        const SizedBox(height: 12),
        Text(
          'CONTENT // 内容',
          style: SakiTypography.uiText(
            fontSize: 11,
            color: SakiColors.cyanDim,
            glow: false,
          ),
        ),
        const SizedBox(height: 6),
        SakiInputField(
          controller: _contentController,
          hintText: '提醒详情',
          minLines: 2,
          maxLines: 4,
        ),
        const SizedBox(height: 12),

        // Alarm preview & quick tweak
        SakiPanel(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          cut: 8,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    _alarmEnabled ? Icons.alarm_on : Icons.alarm_off,
                    size: 18,
                    color: _alarmEnabled
                        ? SakiColors.accentCyan
                        : SakiColors.cyanDim,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      onTap: _pickAlarmTime,
                      child: Text(
                        _alarmEnabled
                            ? '${_formattedTime()} · ${_alarmRepeat == AlarmRepeatMode.weekly ? NoteItem.formatWeekdaysLabel(_alarmWeekdays) : (_alarmRepeat == AlarmRepeatMode.daily ? "每日提醒" : "单次提醒")}'
                            : '未检测到时间（点此手动设置）',
                        style: SakiTypography.uiText(
                          fontSize: 13,
                          color: _alarmEnabled
                              ? SakiColors.textInput
                              : SakiColors.cyanDim,
                          glow: false,
                        ),
                      ),
                    ),
                  ),
                  Switch(
                    value: _alarmEnabled,
                    activeThumbColor: SakiColors.highlightBorder,
                    activeTrackColor: SakiColors.highlightFill,
                    inactiveThumbColor: SakiColors.cyanDim,
                    inactiveTrackColor: SakiColors.bgCanvas,
                    onChanged: (val) => setState(() => _alarmEnabled = val),
                  ),
                ],
              ),
              if (_alarmEnabled) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    _repeatChip('单次', AlarmRepeatMode.once),
                    const SizedBox(width: 6),
                    _repeatChip('每日', AlarmRepeatMode.daily),
                    const SizedBox(width: 6),
                    _repeatChip('工作日', AlarmRepeatMode.weekly,
                        presetWeekdays: const [1, 2, 3, 4, 5]),
                    const Spacer(),
                    GestureDetector(
                      onTap: _pickAlarmTime,
                      child: Text(
                        '改时间',
                        style: SakiTypography.uiText(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        Row(
          children: [
            SakiButton(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              onTap: _startListening,
              child: const Text('重说'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SakiButton(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                onTap: _openInEditor,
                child: const Center(child: Text('进编辑器')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: SakiButton(
                active: true,
                enabled: !_saving,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                onTap: _saveDirectly,
                child: Center(
                  child: Text(
                    _saving
                        ? '写入中...'
                        : (_alarmEnabled ? '确认写入并设闹钟' : '确认写入'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _repeatChip(
    String label,
    AlarmRepeatMode mode, {
    List<int>? presetWeekdays,
  }) {
    final isSelected = mode == AlarmRepeatMode.weekly
        ? (_alarmRepeat == AlarmRepeatMode.weekly &&
            _alarmWeekdays.length == 5 &&
            _alarmWeekdays.first == 1 &&
            _alarmWeekdays.last == 5)
        : _alarmRepeat == mode;

    return GestureDetector(
      onTap: () {
        setState(() {
          _alarmRepeat = mode;
          if (presetWeekdays != null) {
            _alarmWeekdays = List<int>.from(presetWeekdays);
          }
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color:
              isSelected ? SakiColors.highlightFill : SakiColors.bgCanvas,
          border: Border.all(
            color: isSelected
                ? SakiColors.highlightBorder
                : SakiColors.cyanDim,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: SakiTypography.uiText(
            fontSize: 11,
            color: isSelected
                ? SakiColors.highlightBorder
                : SakiColors.accentCyan,
            glow: false,
          ),
        ),
      ),
    );
  }
}
