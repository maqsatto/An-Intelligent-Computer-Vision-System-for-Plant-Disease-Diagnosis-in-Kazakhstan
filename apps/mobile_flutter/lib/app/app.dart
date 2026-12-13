import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/presentation/auth_controller.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/diagnosis/domain/diagnosis.dart';
import '../features/diagnosis/presentation/home_screen.dart';
import 'providers.dart';

class AgroVisionApp extends ConsumerWidget {
  const AgroVisionApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authControllerProvider);
    final mode = ref.watch(modeControllerProvider);
    final needsLogin = mode == DiagnosisMode.server && session == null;
    return MaterialApp(
      title: 'AgroVision KZ',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D32)),
        scaffoldBackgroundColor: const Color(0xFFF7F9F4),
        cardTheme: const CardThemeData(
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(16)),
            side: BorderSide(color: Color(0xFFDDE5D8)),
          ),
        ),
      ),
      home: needsLogin ? const LoginScreen() : const HomeScreen(),
    );
  }
}
