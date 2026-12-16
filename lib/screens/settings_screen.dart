import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/notes_provider.dart';
import '../theme/saki_theme.dart';
import '../widgets/saki_frame.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _loading = true;
  bool _biometricSupported = false;
  bool _biometricEnabled = false;
  bool _encryptDefault = false;
  bool _useSystemRingtone = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = ref.read(settingsServiceProvider);
    final supported = await settings.isBiometricSupported();
    final bioEnabled = await settings.getBiometricLockEnabled();
    final encDefault = await settings.getEncryptExportDefault();
    final useSysRing = await settings.getUseSystemRingtone();
    if (!mounted) return;
    setState(() {
      _biometricSupported = supported;
      _biometricEnabled = bioEnabled;
      _encryptDefault = encDefault;
      _useSystemRingtone = useSysRing;
      _loading = false;
    });
  }

  void _showSnack(String text) {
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

  Future<void> _toggleBiometric() async {
    final settings = ref.read(settingsServiceProvider);
    if (!_biometricEnabled) {
      if (!_biometricSupported) {
        _showSnack('当前设备未开启生物识别或锁屏密码');
        return;
      }
      final ok = await settings.authenticate(
        reason: '请验证身份以开启 SAKI Mobile 终端锁',
      );
      if (!ok) {
        _showSnack('身份验证未通过，未开启终端锁');
        return;
      }
      await settings.setBiometricLockEnabled(true);
      setState(() => _biometricEnabled = true);
      _showSnack('已开启生物识别终端锁');
    } else {
      final ok = await settings.authenticate(
        reason: '请验证身份以关闭 SAKI Mobile 终端锁',
      );
      if (!ok) return;
      await settings.setBiometricLockEnabled(false);
      setState(() => _biometricEnabled = false);
      _showSnack('已关闭生物识别终端锁');
    }
  }

  Future<void> _toggleEncryptDefault() async {
    final next = !_encryptDefault;
    await ref.read(settingsServiceProvider).setEncryptExportDefault(next);
    setState(() => _encryptDefault = next);
  }

  Future<void> _toggleRingtoneMode() async {
    final next = !_useSystemRingtone;
    await ref.read(settingsServiceProvider).setUseSystemRingtone(next);
    setState(() => _useSystemRingtone = next);
    final notes = ref.read(notesProvider).valueOrNull ?? const [];
    await ref.read(alarmServiceProvider).resyncAllAlarms(notes);
    _showSnack(next ? '已切换为系统默认铃声（兼容模式）' : '已切换为内置科幻铃声');
  }

  Future<void> _testAlarmRing() async {
    try {
      final status = await ref.read(alarmServiceProvider).showTestAlarm();
      _showSnack('已触发测试 [$status]');
    } catch (e) {
      _showSnack('测试提醒发送失败：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SakiColors.bgCanvas,
      body: SafeArea(
        child: Column(
          children: [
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
                    'SYSTEM // 设置',
                    style: SakiTypography.uiText(
                      fontSize: 14,
                      letterSpacing: 2.0,
                    ),
                  ),
                  const SizedBox(width: 60),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(
                      child: Text(
                        'LOADING...',
                        style: TextStyle(color: SakiColors.accentCyan),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        Text(
                          'SECURITY / 隐私与安全',
                          style: SakiTypography.uiText(
                            fontSize: 11,
                            letterSpacing: 1.5,
                            color: SakiColors.cyanDim,
                            glow: false,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SakiButton(
                          onTap: _toggleBiometric,
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.fingerprint,
                                size: 22,
                                color: SakiColors.accentCyan,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '生物识别终端锁',
                                      style: SakiTypography.uiText(fontSize: 14),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '启动应用时使用 Face ID / 指纹验证解锁',
                                      style: SakiTypography.uiText(
                                        fontSize: 11,
                                        color: SakiColors.cyanDim,
                                        glow: false,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: _biometricEnabled
                                        ? SakiColors.accentCyan
                                        : SakiColors.cyanDim,
                                  ),
                                ),
                                child: Text(
                                  _biometricEnabled ? 'ON' : 'OFF',
                                  style: SakiTypography.uiText(
                                    fontSize: 11,
                                    color: _biometricEnabled
                                        ? SakiColors.accentCyan
                                        : SakiColors.cyanDim,
                                    glow: _biometricEnabled,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        SakiButton(
                          onTap: _toggleEncryptDefault,
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.enhanced_encryption_outlined,
                                size: 22,
                                color: SakiColors.accentCyan,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '.saki 导出启用密码加密',
                                      style: SakiTypography.uiText(fontSize: 14),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '开启后导出 .saki 时使用 AES-256 密码保护',
                                      style: SakiTypography.uiText(
                                        fontSize: 11,
                                        color: SakiColors.cyanDim,
                                        glow: false,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: _encryptDefault
                                        ? SakiColors.accentCyan
                                        : SakiColors.cyanDim,
                                  ),
                                ),
                                child: Text(
                                  _encryptDefault ? 'ON' : 'OFF',
                                  style: SakiTypography.uiText(
                                    fontSize: 11,
                                    color: _encryptDefault
                                        ? SakiColors.accentCyan
                                        : SakiColors.cyanDim,
                                    glow: _encryptDefault,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 22),
                        Text(
                          'ALARM / 提醒自检',
                          style: SakiTypography.uiText(
                            fontSize: 11,
                            letterSpacing: 1.5,
                            color: SakiColors.cyanDim,
                            glow: false,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SakiButton(
                          onTap: _toggleRingtoneMode,
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.music_note_outlined,
                                size: 21,
                                color: SakiColors.accentCyan,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '闹钟铃声模式',
                                      style: SakiTypography.uiText(fontSize: 14),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      _useSystemRingtone
                                          ? '当前：系统默认铃声（鸿蒙/安卓高兼容）'
                                          : '当前：内置科幻提示音 (saki_alarm)',
                                      style: SakiTypography.uiText(
                                        fontSize: 11,
                                        color: SakiColors.cyanDim,
                                        glow: false,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                _useSystemRingtone ? '系统' : '科幻',
                                style: SakiTypography.uiText(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        SakiButton(
                          onTap: _testAlarmRing,
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.notifications_active_outlined,
                                size: 21,
                                color: SakiColors.accentCyan,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  '立即测试强响铃与持续震动',
                                  style: SakiTypography.uiText(fontSize: 14),
                                ),
                              ),
                              Text(
                                'TEST >',
                                style: SakiTypography.uiText(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        SakiButton(
                          onTap: () async {
                            await ref
                                .read(alarmServiceProvider)
                                .stopActiveAlarm();
                            _showSnack('已停止响铃与震动');
                          },
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.volume_off_outlined,
                                size: 21,
                                color: SakiColors.accentCyan,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  '停止当前响铃与震动',
                                  style: SakiTypography.uiText(fontSize: 14),
                                ),
                              ),
                              Text(
                                'STOP',
                                style: SakiTypography.uiText(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 28),
                        SakiPanel(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'SAKI MOBILE // OS v1.1.4',
                                style: SakiTypography.uiText(
                                  fontSize: 13,
                                  letterSpacing: 1.4,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'DB SCHEMA v2 · 覆盖升级与跨端 .saki 导入均完整保留数据',
                                style: SakiTypography.uiText(
                                  fontSize: 11,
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
          ],
        ),
      ),
    );
  }
}
