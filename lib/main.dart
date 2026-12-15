import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'providers/notes_provider.dart';
import 'screens/note_list_screen.dart';
import 'theme/saki_theme.dart';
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
/// then switches directly to the NoteListScreen with zero artificial delay.
class _SakiBootstrapGate extends ConsumerWidget {
  const _SakiBootstrapGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notesAsync = ref.watch(notesProvider);
    return notesAsync.when(
      loading: () => const SakiSplashScreen(),
      error: (err, _) => Scaffold(
        backgroundColor: SakiColors.bgCanvas,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'INIT ERROR: $err',
              style: SakiTypography.uiText(fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
      data: (_) => const NoteListScreen(),
    );
  }
}
