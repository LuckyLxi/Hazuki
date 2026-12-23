import 'dart:io';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/preferences/hazuki_preference_keys.dart';
import 'reader_background.dart';
import 'reader_filter_color.dart';
import 'reader_mode.dart';

class ReaderSettingsSnapshot {
  const ReaderSettingsSnapshot({
    required this.readerMode,
    required this.doublePageMode,
    required this.tapToTurnPage,
    required this.volumeButtonTurnPage,
    required this.immersiveMode,
    required this.keepScreenOn,
    required this.customBrightness,
    required this.brightnessValue,
    required this.filterEnabled,
    required this.filterColor,
    required this.filterStrength,
    required this.background,
    required this.pageIndicator,
    required this.pinchToZoom,
  });

  final ReaderMode readerMode;
  final bool doublePageMode;
  final bool tapToTurnPage;
  final bool volumeButtonTurnPage;
  final bool immersiveMode;
  final bool keepScreenOn;
  final bool customBrightness;
  final double brightnessValue;
  final bool filterEnabled;
  final ReaderFilterColor filterColor;
  final double filterStrength;
  final ReaderBackground background;
  final bool pageIndicator;
  final bool pinchToZoom;
}

class ReaderSettingsStore {
  const ReaderSettingsStore();

  static const String readingModeKey = hazukiReaderReadingModePreferenceKey;
  static const String doublePageModeKey =
      hazukiReaderDoublePageModePreferenceKey;
  static const String tapToTurnPageKey = 'reader_tap_to_turn_page';
  static const String volumeButtonTurnPageKey =
      'reader_volume_button_turn_page';
  static const String immersiveModeKey = 'reader_immersive_mode';
  static const String keepScreenOnKey = 'reader_keep_screen_on';
  static const String customBrightnessKey = 'reader_custom_brightness';
  static const String brightnessValueKey = 'reader_brightness_value';
  static const String filterEnabledKey = hazukiReaderFilterEnabledPreferenceKey;
  static const String filterColorKey = hazukiReaderFilterColorPreferenceKey;
  static const String filterStrengthKey =
      hazukiReaderFilterStrengthPreferenceKey;
  static const String backgroundKey = hazukiReaderBackgroundPreferenceKey;
  static const String pageIndicatorKey = 'reader_page_indicator';
  static const String pinchToZoomKey = 'reader_pinch_to_zoom';
  static const String restorePagePositionKey = 'reader_restore_page_position';
  static const String windowsShortcutsGuideSeenKey =
      'reader_windows_shortcuts_guide_seen';

  static const ReaderMode defaultReaderMode = ReaderMode.topToBottom;
  static const bool defaultDoublePageMode = false;
  static const bool defaultTapToTurnPage = false;
  static const bool defaultVolumeButtonTurnPage = false;
  static const bool defaultImmersiveMode = true;
  static const bool defaultKeepScreenOn = true;
  static const bool defaultCustomBrightness = false;
  static const double defaultBrightnessValue = 0.5;
  static const bool defaultFilterEnabled = false;
  static const ReaderFilterColor defaultFilterColor = ReaderFilterColor.yellow;
  static const double defaultFilterStrength = 0.3;
  static const ReaderBackground defaultBackground = ReaderBackground.theme;
  static const bool defaultPageIndicator = false;
  static const bool defaultPinchToZoom = false;
  static const bool defaultRestorePagePosition = false;

  Future<ReaderSettingsSnapshot> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ReaderSettingsSnapshot(
      readerMode: readerModeFromRaw(prefs.getString(readingModeKey)),
      doublePageMode: prefs.getBool(doublePageModeKey) ?? defaultDoublePageMode,
      tapToTurnPage: prefs.getBool(tapToTurnPageKey) ?? defaultTapToTurnPage,
      volumeButtonTurnPage:
          prefs.getBool(volumeButtonTurnPageKey) ?? defaultVolumeButtonTurnPage,
      immersiveMode: prefs.getBool(immersiveModeKey) ?? defaultImmersiveMode,
      keepScreenOn: prefs.getBool(keepScreenOnKey) ?? defaultKeepScreenOn,
      customBrightness:
          prefs.getBool(customBrightnessKey) ?? defaultCustomBrightness,
      brightnessValue: normalizeBrightnessValue(
        prefs.getDouble(brightnessValueKey) ?? defaultBrightnessValue,
      ),
      filterEnabled: prefs.getBool(filterEnabledKey) ?? defaultFilterEnabled,
      filterColor: readerFilterColorFromRaw(prefs.getString(filterColorKey)),
      filterStrength: normalizeFilterStrength(
        prefs.getDouble(filterStrengthKey) ?? defaultFilterStrength,
      ),
      background: readerBackgroundFromRaw(prefs.getString(backgroundKey)),
      pageIndicator: prefs.getBool(pageIndicatorKey) ?? defaultPageIndicator,
      pinchToZoom: prefs.getBool(pinchToZoomKey) ?? defaultPinchToZoom,
    );
  }

  Future<void> saveReaderMode(ReaderMode value) {
    return _saveString(readingModeKey, value.prefsValue);
  }

  Future<void> saveDoublePageMode(bool value) {
    return _saveBool(doublePageModeKey, value);
  }

  Future<void> saveTapToTurnPage(bool value) {
    return _saveBool(tapToTurnPageKey, value);
  }

  Future<void> saveVolumeButtonTurnPage(bool value) {
    return _saveBool(volumeButtonTurnPageKey, value);
  }

  Future<void> saveImmersiveMode(bool value) {
    return _saveBool(immersiveModeKey, value);
  }

  Future<void> saveKeepScreenOn(bool value) {
    return _saveBool(keepScreenOnKey, value);
  }

  Future<void> saveCustomBrightness(bool value) {
    return _saveBool(customBrightnessKey, value);
  }

  Future<void> saveBrightnessValue(double value) {
    return _saveDouble(brightnessValueKey, normalizeBrightnessValue(value));
  }

  Future<void> saveFilterEnabled(bool value) {
    return _saveBool(filterEnabledKey, value);
  }

  Future<void> saveFilterColor(ReaderFilterColor value) {
    return _saveString(filterColorKey, value.prefsValue);
  }

  Future<void> saveFilterStrength(double value) {
    return _saveDouble(filterStrengthKey, normalizeFilterStrength(value));
  }

  Future<void> saveBackground(ReaderBackground value) {
    return _saveString(backgroundKey, value.prefsValue);
  }

  Future<void> savePageIndicator(bool value) {
    return _saveBool(pageIndicatorKey, value);
  }

  Future<void> savePinchToZoom(bool value) {
    return _saveBool(pinchToZoomKey, value);
  }

  /// 仅在进入阅读器时读取一次，不放入快照，避免影响阅读器内设置抽屉。
  Future<bool> loadRestorePagePosition() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(restorePagePositionKey) ?? defaultRestorePagePosition;
  }

  Future<void> saveRestorePagePosition(bool value) {
    return _saveBool(restorePagePositionKey, value);
  }

  Future<bool> hasSeenWindowsShortcutsGuide() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(windowsShortcutsGuideSeenKey) ?? false;
  }

  Future<void> markWindowsShortcutsGuideSeen() {
    return _saveBool(windowsShortcutsGuideSeenKey, true);
  }

  static double normalizeBrightnessValue(double value) {
    return value.clamp(0.0, 1.0).toDouble();
  }

  static double normalizeFilterStrength(double value) {
    return value.clamp(0.0, 1.0).toDouble();
  }

  Future<void> _saveBool(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  Future<void> _saveDouble(String key, double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(key, value);
  }

  Future<void> _saveString(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }
}

class ReaderDisplayController {
  const ReaderDisplayController(this._channel);

  final MethodChannel _channel;

  Future<void> apply({
    required bool immersiveMode,
    required bool keepScreenOn,
    required bool customBrightness,
    required double brightnessValue,
  }) async {
    if (immersiveMode) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      );
    }

    if (!Platform.isAndroid) {
      return;
    }

    try {
      await _channel.invokeMethod<void>('setKeepScreenOn', {
        'enabled': keepScreenOn,
      });
      await _channel.invokeMethod<bool>('setReaderBrightness', {
        'value': customBrightness
            ? ReaderSettingsStore.normalizeBrightnessValue(brightnessValue)
            : null,
      });
    } catch (_) {}
  }

  Future<void> syncVolumeButtonPaging({
    required bool enabled,
    required String sessionId,
  }) async {
    if (!Platform.isAndroid) {
      return;
    }

    try {
      await _channel.invokeMethod<bool>('setVolumeButtonPaging', {
        'enabled': enabled,
        'sessionId': sessionId,
      });
    } catch (_) {}
  }

  Future<void> restore({required String sessionId}) async {
    await SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    await syncVolumeButtonPaging(enabled: false, sessionId: sessionId);

    if (!Platform.isAndroid) {
      return;
    }

    try {
      await _channel.invokeMethod<void>('setKeepScreenOn', {'enabled': false});
      await _channel.invokeMethod<bool>('setReaderBrightness', {'value': null});
    } catch (_) {}
  }
}
