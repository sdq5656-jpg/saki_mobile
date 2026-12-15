import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saki_mobile/theme/saki_theme.dart';
import 'package:saki_mobile/widgets/saki_splash_overlay.dart';

void main() {
  testWidgets('SakiSplashScreen renders tagline text', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SakiTheme.darkTheme,
        home: const SakiSplashScreen(),
      ),
    );

    expect(find.text('我、忘却を恐れるなかれ'), findsOneWidget);
  });
}
