import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'providers/notes_provider.dart';
import 'screens/note_editor_screen.dart';
import 'screens/note_list_screen.dart';
import 'theme/saki_theme.dart';
import 'widgets/saki_frame.dart';
import 'widgets/saki_splash_overlay.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: SakiColors.bgCanvas,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const ProviderScope(child: SakiMobileApp()));
}

class SakiMobileApp extends StatelessWidget {
  const SakiMobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SAKI Mobile',
      debugShowCheckedModeBanner: false,
      theme: SakiTheme.darkTheme,
      home: const _SakiBootstrapGate(),
    );
  }
}

/// Shows the SAKI splash screen only while local DB / services initialize,
/// optionally guards entry with biometric lock if enabled in Settings,
/// and supports direct "new note" launch from the Android Home Widget.
class _SakiBootstrapGate extends ConsumerStatefulWidget {
  const _SakiBootstrapGate();

  @override
  ConsumerState<_SakiBootstrapGate> createState() => _SakiBootstrapGateState();
}

class _SakiBootstrapGateState extends ConsumerState<_SakiBootstrapGate> {
  bool _authChecked = false;
  bool _unlocked = true;
  bool _authenticating = false;
  bool _launchActionHandled = false;

  @override
  void initState() {
    super.initState();
    _checkBiometricLock();
  }

  Future<void> _checkBiometricLock() async {
    final settings = ref.read(settingsServiceProvider);
    final enabled = await settings.getBiometricLockEnabled();
    if (!mounted) return;
    if (!enabled) {
      setState(() {
        _authChecked = true;
        _unlocked = true;
      });
      _handleWidgetLaunchAction();
      return;
    }

    setState(() {
      _authChecked = true;
      _unlocked = false;
    });
    await _runBiometricUnlock();
  }

  Future<void> _runBiometricUnlock() async {
    if (_authenticating) return;
    setState(() => _authenticating = true);
    final ok = await ref
        .read(settingsServiceProvider)
        .authenticate(reason: '请验证身份以解锁 SAKI Mobile');
    if (!mounted) return;
    setState(() {
      _authenticating = false;
      _unlocked = ok;
    });
    if (ok) {
      _handleWidgetLaunchAction();
    }
  }

  Future<void> _handleWidgetLaunchAction() async {
    if (_launchActionHandled) return;
    _launchActionHandled = true;
    final action =
        await ref.read(widgetSyncServiceProvider).consumeLaunchAction();
    if (action == 'new_note' && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => const NoteEditorScreen(),
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final notesAsync = ref.watch(notesProvider);
    if (!_authChecked || notesAsync.isLoading) {
      return const SakiSplashScreen();
    }

    if (notesAsync.hasError) {
      return Scaffold(
        backgroundColor: SakiColors.bgCanvas,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'INIT ERROR: ${notesAsync.error}',
              style: SakiTypography.uiText(fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    if (!_unlocked) {
      return Scaffold(
        backgroundColor: SakiColors.bgCanvas,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 180,
                  height: 112,
                  child: Image.asset(
                    'assets/icon/skynet.png',
                    fit: BoxFit.contain,
                    color: SakiColors.bgCanvas,
                    colorBlendMode: BlendMode.lighten,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'TERMINAL LOCKED // 终端已锁定',
                  style: SakiTypography.uiText(
                    fontSize: 14,
                    letterSpacing: 1.8,
                  ),
                ),
                const SizedBox(height: 24),
                SakiButton(
                  enabled: !_authenticating,
                  onTap: _runBiometricUnlock,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  child: Text(
                    _authenticating ? '验证中...' : '生物识别解锁',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return const NoteListScreen();
  }
}
