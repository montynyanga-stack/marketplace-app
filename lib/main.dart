import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth.dart';
import 'common.dart';
import 'error_log.dart';
import 'shell.dart';
import 'theme.dart';

const supabaseUrl = 'https://lhamaaptpdevkojpprcz.supabase.co';
const supabaseKey = 'sb_publishable_HoxT808JmfiEg_bSi8QcvQ_-T96dk79';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorHandling();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
  await checkInactivity();
  await loadTheme();
  runApp(const MarketApp());
}

ThemeData buildTheme(Brightness b) {
  const seed = Color(0xFF7A3E12);
  final base = ColorScheme.fromSeed(seedColor: seed, brightness: b);
  final cs = b == Brightness.light
      ? base.copyWith(
          primary: const Color(0xFF7A3E12),
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFFF6DDBF),
          onPrimaryContainer: const Color(0xFF3B1A05),
          secondaryContainer: const Color(0xFFF6DDBF),
          onSecondaryContainer: const Color(0xFF3B1A05),
          surface: const Color(0xFFFFF8F1),
        )
      : base.copyWith(
          primary: const Color(0xFFE0A36B),
          onPrimary: const Color(0xFF3B1A05),
          primaryContainer: const Color(0xFF5A2C0B),
          onPrimaryContainer: const Color(0xFFF6DDBF),
          secondaryContainer: const Color(0xFF5A2C0B),
          onSecondaryContainer: const Color(0xFFF6DDBF),
        );
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    scaffoldBackgroundColor: cs.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: cs.surface,
      foregroundColor: cs.onSurface,
      elevation: 0,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: cs.surface,
      indicatorColor: cs.primaryContainer,
    ),
  );
}

class MarketApp extends StatelessWidget {
  const MarketApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, mode, _) => MaterialApp(
        title: 'Marketplace',
        debugShowCheckedModeBanner: false,
        themeMode: mode,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        home: const AuthGate(),
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = supabase.auth.currentSession;
        return session == null ? const AuthScreen() : const HomeShell();
      },
    );
  }
}
