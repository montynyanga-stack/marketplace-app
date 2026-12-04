import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

final themeNotifier = ValueNotifier<ThemeMode>(ThemeMode.system);

Future<void> loadTheme() async {
  try {
    final p = await SharedPreferences.getInstance();
    final v = p.getString('theme_mode');
    themeNotifier.value = v == 'light'
        ? ThemeMode.light
        : v == 'dark'
            ? ThemeMode.dark
            : ThemeMode.system;
  } catch (_) {}
}

Future<void> setTheme(ThemeMode m) async {
  themeNotifier.value = m;
  try {
    final p = await SharedPreferences.getInstance();
    await p.setString('theme_mode', m.name);
  } catch (_) {}
}
