import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:account_app/core/theme/app_theme.dart';

class ThemeService with ChangeNotifier {
  static const String _themeKey = 'theme';
  static const String _lightValue = 'light';

  final ThemeMode _themeMode = ThemeMode.light;
  String _currentTheme = _lightValue;

  ThemeMode get themeMode => _themeMode;
  String get currentTheme => _currentTheme;
  ThemeData get currentThemeData => AppTheme.lightTheme;

  ThemeService() {
    _loadSavedTheme();
  }

  Future<void> _loadSavedTheme() async {
    final prefs = await SharedPreferences.getInstance();
    _currentTheme = prefs.getString(_themeKey) ?? _lightValue;
    notifyListeners();
  }

  Future<void> changeTheme(String theme) async {
    if (_currentTheme == theme) return;

    _currentTheme = _lightValue;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, _currentTheme);

    notifyListeners();
  }
}