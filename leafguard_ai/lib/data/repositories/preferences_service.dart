import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppPreferences {
  final ThemeMode themeMode;
  final bool notificationsEnabled;
  final bool hapticsEnabled;
  final String profileName;

  const AppPreferences({
    required this.themeMode,
    required this.notificationsEnabled,
    required this.hapticsEnabled,
    required this.profileName,
  });

  AppPreferences copyWith({
    ThemeMode? themeMode,
    bool? notificationsEnabled,
    bool? hapticsEnabled,
    String? profileName,
  }) {
    return AppPreferences(
      themeMode: themeMode ?? this.themeMode,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      profileName: profileName ?? this.profileName,
    );
  }
}

class PreferencesService {
  static const String _keyTheme = 'theme_mode';
  static const String _keyNotifications = 'notifications_enabled';
  static const String _keyHaptics = 'haptics_enabled';
  static const String _keyName = 'profile_name';

  Future<AppPreferences> load() async {
    final prefs = await SharedPreferences.getInstance();
    final themeStr = prefs.getString(_keyTheme) ?? 'system';
    final themeMode = switch (themeStr) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    return AppPreferences(
      themeMode: themeMode,
      notificationsEnabled: prefs.getBool(_keyNotifications) ?? true,
      hapticsEnabled: prefs.getBool(_keyHaptics) ?? true,
      profileName: prefs.getString(_keyName) ?? 'Grower',
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    final val = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString(_keyTheme, val);
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyNotifications, enabled);
  }

  Future<void> setHapticsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyHaptics, enabled);
  }

  Future<void> setProfileName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyName, name.trim().isEmpty ? 'Grower' : name.trim());
  }
}
