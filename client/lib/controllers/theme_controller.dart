import 'package:flutter/material.dart';

import '../services/app_settings_service.dart';
import '../services/audio_service.dart';

/// Derives the app's seed colour from the cover of the current track, and
/// keeps the user's choice of light, dark or system theme.
class ThemeController extends ChangeNotifier {
  final AudioService _audioService;
  final AppSettingsService? _settings;
  Color _seedColor = _defaultSeedColor;
  ThemeMode _themeMode;

  /// Cover the current colour was computed from (or is being computed from).
  String? _imageUrl;
  bool _disposed = false;

  static const Color _defaultSeedColor = Colors.deepPurple;

  Color get seedColor => _seedColor;
  ThemeMode get themeMode => _themeMode;

  /// [settings] stores the theme choice; [themeMode] is the stored one, read
  /// before the first frame so the app does not flash the wrong theme.
  ThemeController(
    this._audioService, {
    AppSettingsService? settings,
    ThemeMode themeMode = ThemeMode.system,
  }) : _settings = settings,
       _themeMode = themeMode {
    _audioService.addListener(_onTrackChanged);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    await _settings?.setThemeMode(mode);
  }

  void _onTrackChanged() {
    final imageUrl = _audioService.currentTrack?.imageUrl;
    // Nothing playing any more (room left, queue finished): keep the colour
    // of the last track, including one still being computed.
    if (imageUrl == null || imageUrl.isEmpty || imageUrl == _imageUrl) return;
    _imageUrl = imageUrl;
    _extractColorFromImage(imageUrl);
  }

  Future<void> _extractColorFromImage(String imageUrl) async {
    Color color;
    try {
      final colorScheme = await ColorScheme.fromImageProvider(
        provider: NetworkImage(imageUrl),
        brightness: Brightness.dark,
      );
      color = colorScheme.primary;
    } catch (e) {
      color = _defaultSeedColor;
    }

    // The track changed again while this cover was being analysed.
    if (_disposed || imageUrl != _imageUrl) return;
    _updateSeedColor(color);
  }

  void _updateSeedColor(Color color) {
    if (_seedColor != color) {
      _seedColor = color;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _audioService.removeListener(_onTrackChanged);
    super.dispose();
  }
}
