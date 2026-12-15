import 'package:flutter/material.dart';
import '../theme/saki_theme.dart';

/// App launch / loading screen.
/// Strictly renders the unmodified skynet.png image on the near-black UI canvas
/// with faint-glow sky-blue text "我、忘却を恐れるなかれ" beneath it.
/// Dismisses immediately once initialization finishes (no artificial delay).
class SakiSplashScreen extends StatelessWidget {
  const SakiSplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SakiColors.bgCanvas,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 240,
              height: 150,
              child: Image.asset(
                'assets/icon/skynet.png',
                fit: BoxFit.contain,
                color: SakiColors.bgCanvas,
                colorBlendMode: BlendMode.lighten,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              '我、忘却を恐れるなかれ',
              textAlign: TextAlign.center,
              style: SakiTypography.uiText(
                fontSize: 16,
                letterSpacing: 3.0,
                color: SakiColors.accentCyan,
                glow: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
