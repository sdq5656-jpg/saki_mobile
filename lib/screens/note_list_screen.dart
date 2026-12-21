import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/note_models.dart';
import '../providers/notes_provider.dart';
import '../services/transfer_service.dart';
import '../theme/saki_theme.dart';
import '../widgets/saki_frame.dart';
import '../widgets/voice_command_sheet.dart';
import 'note_editor_screen.dart';
import 'settings_screen.dart';

class NoteListScreen extends ConsumerWidget {
  const NoteListScreen({super.key});

  void _showSnack(BuildContext context, String text) {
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

  Future<void> _openTransferSheet(
    BuildContext context,
    WidgetRef ref,
    List<NoteItem> notes,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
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
                        'DATA TRANSFER // 导入导出',
                        style: SakiTypography.uiText(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                        ),
                      ),
                      Text(
                        '.SAKI PKG',
                        style: SakiTypography.uiText(
                          fontSize: 11,
                          color: SakiColors.cyanDim,
                          glow: false,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '导出的 .saki 数据包包含文字、图片、录音与闹钟设置，可在 iOS 与 Android 版 SAKI Mobile 间无损导入（支持 AES-256 密码加密）。',
                    style: SakiTypography.uiText(
                      fontSize: 12,
                      color: SakiColors.accentCyan,
                      glow: false,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: SakiButton(
                          enabled: notes.isNotEmpty,
                          onTap: () async {
                            Navigator.of(ctx).pop();
                            await _handleExportAll(context, ref, notes);
                          },
                          child: const Center(child: Text('导出全部事项')),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SakiButton(
                          onTap: () async {
                            Navigator.of(ctx).pop();
                            await _handleImport(context, ref);
                          },
                          child: const Center(child: Text('导入 .saki')),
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
  }

  Future<void> _handleExportAll(
    BuildContext context,
    WidgetRef ref,
    List<NoteItem> notes,
  ) async {
    try {
      String? password;
      final encryptDefault =
          await ref.read(settingsServiceProvider).getEncryptExportDefault();
      if (encryptDefault && context.mounted) {
        final entered = await showSakiPasswordDialog(
          context: context,
          title: 'ENCRYPT // 导出加密',
          message: '请输入 .saki 导出包加密密码（留空则不加密直接导出）：',
          confirmLabel: '导出',
        );
        if (entered == null) return;
        password = entered;
      }

      Rect? shareOrigin;
      if (context.mounted) {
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
            notes,
            password: password,
            sharePositionOrigin: shareOrigin,
          );
    } catch (e) {
      if (context.mounted) {
        _showSnack(context, '导出失败: $e');
      }
    }
  }

  Future<void> _handleImport(BuildContext context, WidgetRef ref) async {
    try {
      final picked = await FilePicker.pickFile(type: FileType.any);
      if (picked == null) return;
      final filePath = picked.path;
      if (filePath == null) return;

      final transfer = ref.read(transferServiceProvider);
      String? password;
      if (await transfer.isFileEncrypted(filePath)) {
        if (!context.mounted) return;
        password = await showSakiPasswordDialog(
          context: context,
          title: 'DECRYPT // 输入解密密码',
          message: '检测到加密的 .saki 数据包，请输入解密密码：',
          confirmLabel: '解密导入',
        );
        if (password == null || password.isEmpty) return;
      }

      final importRes = await transfer.importFromFile(
        filePath,
        overwriteExisting: false,
        password: password,
      );
      await ref.read(notesProvider.notifier).refresh();

      if (context.mounted) {
        _showSnack(
          context,
          '导入完成：新增 ${importRes.importedCount} 条，更新 ${importRes.overwrittenCount} 条',
        );
      }
    } on SakiWrongPasswordException {
      if (context.mounted) {
        _showSnack(context, '密码错误，无法解密该 .saki 文件');
      }
    } catch (_) {
      if (context.mounted) {
        _showSnack(context, '导入失败：请确认选择的是有效的 .saki 文件');
      }
    }
  }

  Future<void> _openEditor(
    BuildContext context, {
    NoteItem? note,
  }) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NoteEditorScreen(initialNote: note),
      ),
    );
  }

  Future<void> _openSettings(BuildContext context) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const SettingsScreen(),
      ),
    );
  }

  Future<void> _openVoiceCommand(BuildContext context) async {
    HapticFeedback.mediumImpact();
    final result = await VoiceCommandSheet.show(context);
    if (result == null || !context.mounted) return;
    if (result.openInEditor) {
      await _openEditor(context, note: result.note);
    } else {
      final msg = result.note.hasScheduledAlarm
          ? '已写入并设定闹钟 ${result.note.formattedAlarmTime}（${result.note.alarmRepeatLabel}）'
          : '已通过语音指令写入事项「${result.note.title}」';
      _showSnack(context, msg);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notesAsync = ref.watch(notesProvider);
    final notes = notesAsync.valueOrNull ?? const <NoteItem>[];

    return Scaffold(
      backgroundColor: SakiColors.bgCanvas,
      body: SafeArea(
        child: Column(
          children: [
            // Top futuristic header bar (Layout 1: dual glowing cyan alignment rails +
            // 3 equal-height original chamfered SakiButtons centered between rails)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    height: 1.5,
                    decoration: const BoxDecoration(
                      color: SakiColors.accentCyan,
                      boxShadow: [
                        BoxShadow(
                          color: SakiColors.glowCyan,
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 58,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 9,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 30,
                                  height: 20,
                                  child: Image.asset(
                                    'assets/icon/skynet.png',
                                    fit: BoxFit.contain,
                                    color: SakiColors.bgCanvas,
                                    colorBlendMode: BlendMode.lighten,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'SAKI MOBILE',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: SakiTypography.uiText(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 2.0,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 38,
                            height: 38,
                            child: SakiButton(
                              padding: EdgeInsets.zero,
                              cut: 7,
                              onTap: () => _openSettings(context),
                              child: const Center(
                                child: Icon(
                                  Icons.settings_outlined,
                                  size: 16,
                                  color: SakiColors.accentCyan,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                          SizedBox(
                            width: 44,
                            height: 38,
                            child: SakiButton(
                              padding: EdgeInsets.zero,
                              cut: 7,
                              onTap: () => _openTransferSheet(context, ref, notes),
                              child: const Center(
                                child: Text(
                                  'I/O',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                          SizedBox(
                            width: 42,
                            height: 38,
                            child: SakiButton(
                              padding: EdgeInsets.zero,
                              cut: 7,
                              onTap: () => _openEditor(context),
                              onLongPress: () => _openVoiceCommand(context),
                              child: const Center(
                                child: Text(
                                  '+',
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w500,
                                    height: 1.0,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    height: 1.5,
                    decoration: const BoxDecoration(
                      color: SakiColors.accentCyan,
                      boxShadow: [
                        BoxShadow(
                          color: SakiColors.glowCyan,
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Notes list (STRICTLY shows ONLY title + whether alarm is scheduled)
            Expanded(
              child: notes.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'NO ENTRIES // 暂无事项',
                            style: SakiTypography.uiText(
                              fontSize: 14,
                              letterSpacing: 1.8,
                              color: SakiColors.cyanDim,
                              glow: false,
                            ),
                          ),
                          const SizedBox(height: 16),
                          SakiButton(
                            onTap: () => _openEditor(context),
                            child: const Text('+ 新建事项'),
                          ),
                        ],
                      ),
                    )
                  : ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                      buildDefaultDragHandles: false,
                      proxyDecorator: (child, index, animation) {
                        return Material(
                          color: Colors.transparent,
                          child: child,
                        );
                      },
                      itemCount: notes.length,
                      onReorder: (oldIndex, newIndex) {
                        ref
                            .read(notesProvider.notifier)
                            .reorderNotes(oldIndex, newIndex);
                      },
                      itemBuilder: (context, index) {
                        final note = notes[index];
                        final displayTitle = note.title.trim().isEmpty
                            ? '未命名事项'
                            : note.title.trim();

                        return Padding(
                          key: ValueKey(note.id),
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Dismissible(
                            key: ValueKey('dismiss_${note.id}'),
                            direction: DismissDirection.endToStart,
                            confirmDismiss: (_) async {
                              return showSakiConfirmDialog(
                                context: context,
                                title: 'DELETE // 删除事项',
                                message: '确定删除「$displayTitle」及其全部图片、录音与闹钟吗？',
                                confirmLabel: '删除',
                              );
                            },
                            onDismissed: (_) {
                              ref.read(notesProvider.notifier).deleteNote(note);
                            },
                            background: Align(
                              alignment: Alignment.centerRight,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: SakiPanel(
                                  highlighted: true,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 14,
                                  ),
                                  child: Text(
                                    '删除',
                                    style: SakiTypography.uiText(
                                      fontSize: 13,
                                      color: SakiColors.highlightBorder,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            child: SakiButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 14,
                              ),
                              cut: 9,
                              onTap: () => _openEditor(context, note: note),
                              child: Row(
                                children: [
                                  ReorderableDragStartListener(
                                    index: index,
                                    child: const Padding(
                                      padding: EdgeInsets.only(right: 10),
                                      child: Icon(
                                        Icons.drag_indicator,
                                        size: 18,
                                        color: SakiColors.cyanDim,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      displayTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: SakiTypography.uiText(
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Icon(
                                    note.hasScheduledAlarm
                                        ? Icons.alarm
                                        : Icons.alarm_off,
                                    size: 19,
                                    color: note.hasScheduledAlarm
                                        ? SakiColors.accentCyan
                                        : SakiColors.cyanDim,
                                    shadows: note.hasScheduledAlarm
                                        ? SakiTypography.subtleTextGlow
                                        : null,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),

            // Minimal status footer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: SakiColors.cyanDim, width: 1),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'TOTAL: ${notes.length.toString().padLeft(2, '0')}',
                    style: SakiTypography.uiText(
                      fontSize: 11,
                      color: SakiColors.cyanDim,
                      glow: false,
                    ),
                  ),
                  Text(
                    'DRAG TO REORDER · SWIPE TO DELETE',
                    style: SakiTypography.uiText(
                      fontSize: 10,
                      color: SakiColors.cyanDim,
                      glow: false,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
