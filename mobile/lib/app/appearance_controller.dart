import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light, dark or system theme, remembered on the device.
class AppearanceController extends ValueNotifier<ThemeMode> {
  AppearanceController() : super(ThemeMode.system);
  static const _key = 'appearance';

  Future<void> load() async {
    try {
      final name = (await SharedPreferences.getInstance()).getString(_key);
      value = ThemeMode.values.firstWhere(
        (mode) => mode.name == name,
        orElse: () => ThemeMode.system,
      );
    } catch (_) {
      /* The system theme until preferences can be read. */
    }
  }

  Future<void> set(ThemeMode mode) async {
    value = mode;
    await (await SharedPreferences.getInstance()).setString(_key, mode.name);
  }
}
