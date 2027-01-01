import 'package:flutter/material.dart';
import 'design.dart';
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
  const seed = Color(0xFF7D1020);
  final base = ColorScheme.fromSeed(seedColor: seed, brightness: b);
  final dark = b == Brightness.dark;
  final sv = dark ? SvColors.dark : SvColors.light;
  final cs = dark
      ? base.copyWith(
          primary: sv.brandPrimary,
          onPrimary: const Color(0xFF4A0711),
          primaryContainer: const Color(0xFF5C0D19),
          onPrimaryContainer: const Color(0xFFF9DADD),
          secondaryContainer: const Color(0xFF5C0D19),
          onSecondaryContainer: const Color(0xFFF9DADD),
          surface: sv.surface,
          onSurface: sv.textPrimary,
          onSurfaceVariant: sv.textSecondary,
          surfaceContainerHigh: sv.surfaceRaised,
          outlineVariant: sv.borderSubtle,
        )
      : base.copyWith(
          primary: sv.brandPrimary,
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFFF5F5F5),
          onPrimaryContainer: sv.brandDeep,
          secondaryContainer: const Color(0xFFF5F5F5),
          onSecondaryContainer: sv.brandDeep,
          surface: sv.surface,
          onSurface: sv.textPrimary,
          onSurfaceVariant: sv.textSecondary,
          outlineVariant: sv.borderSubtle,
          surfaceTint: Colors.transparent,
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: Colors.white,
          surfaceContainer: Colors.white,
          surfaceContainerHigh: Colors.white,
          surfaceContainerHighest: const Color(0xFFF5F5F5),
        );

  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(Rd.field),
        borderSide: BorderSide(color: c, width: w),
      );
  final buttonShape =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(Rd.field));

  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    scaffoldBackgroundColor: cs.surface,
    extensions: <ThemeExtension<dynamic>>[sv],
    appBarTheme: AppBarTheme(
      backgroundColor: cs.surface,
      foregroundColor: cs.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
          fontSize: 21, fontWeight: FontWeight.w700, color: cs.onSurface),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: cs.surface,
      indicatorColor: cs.primaryContainer,
    ),
    dividerTheme: DividerThemeData(color: sv.divider, thickness: 1, space: 1),
    cardTheme: CardThemeData(
      color: sv.surfaceRaised,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Rd.card),
        side: BorderSide(color: sv.borderSubtle),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: border(sv.borderSubtle),
      enabledBorder: border(sv.borderSubtle),
      focusedBorder: border(sv.brandPrimary, 1.5),
      errorBorder: border(sv.error),
      focusedErrorBorder: border(sv.error, 1.5),
      hintStyle: TextStyle(color: sv.textMuted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: buttonShape,
        textStyle: SvText.button,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: buttonShape,
        side: BorderSide(color: sv.borderSubtle),
        textStyle: SvText.button,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Rd.chip)),
        textStyle: SvText.button,
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Rd.chip),
        side: BorderSide(color: sv.borderSubtle),
      ),
      backgroundColor: sv.surfaceRaised,
      selectedColor: cs.primaryContainer,
      labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: sv.surfaceRaised,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Rd.sheet)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: sv.surfaceRaised,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: sv.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Rd.field),
        side: BorderSide(color: sv.borderSubtle),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
