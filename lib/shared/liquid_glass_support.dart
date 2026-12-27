import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

class _HazukiLiquidGlassEnabledNotifier extends ValueNotifier<bool> {
  _HazukiLiquidGlassEnabledNotifier(super.value);

  void notifyAvailabilityChanged() => notifyListeners();
}

/// Keeps the experimental liquid-glass integration optional and recoverable.
abstract final class HazukiLiquidGlass {
  static const double navigationControlHeight = 58;

  static bool _rendererReady = false;
  static final _enabled = _HazukiLiquidGlassEnabledNotifier(true);

  static final bool _isFlutterTest = Platform.environment.containsKey(
    'FLUTTER_TEST',
  );

  static bool get isAvailable => _rendererReady && _enabled.value;
  static Listenable get changes => _enabled;

  /// A stable Windows scope; toggling glass never remounts the page content.
  static Widget backdropScope({required Widget child}) =>
      Platform.isWindows ? GlassBackdropScope(child: child) : child;

  /// Capture content separately from floating controls to avoid feedback.
  static Widget backdropSource({required Widget child}) =>
      Platform.isWindows ? GlassBackdropSource(child: child) : child;

  /// Host-app tests cannot resolve the package's premium shader asset paths.
  /// Production uses premium where shader filters are supported. Tests and
  /// other renderers use standard so the same controls remain usable.
  static GlassQuality get navigationQuality =>
      !_isFlutterTest &&
          !Platform.isWindows &&
          !Platform.isLinux &&
          ui.ImageFilter.isShaderFilterSupported
      ? GlassQuality.premium
      : GlassQuality.standard;

  static LiquidGlassSettings navigationSettings(BuildContext context) =>
      LiquidGlassSettings.ios27(context);

  // Keep tall controls on the navigation material instead of the darker,
  // fully frosted card profile. Smaller shapes still adapt to their own size.
  static LiquidGlassSettings controlSettings(BuildContext context) =>
      navigationSettings(
        context,
      ).copyWith(maxOpticalSize: navigationControlHeight);

  // The morph draws its own outline and shadow at the visible size. A shader
  // rim would shrink with the dialog texture and snap back on the 22px pill.
  static LiquidGlassSettings sourceSwitchSettings(BuildContext context) =>
      controlSettings(context).copyWith(
        blur: 0,
        frost: 0,
        rimShade: 0,
        rimLight: 0.22,
        edgeAbsorption: 0,
        shadow: const [],
      );

  static LiquidGlassSettings popoverSettings(
    BuildContext context, {
    double visibility = 1,
  }) {
    // Soften only the backdrop inside the card, without a full-screen filter.
    return sourceSwitchSettings(
      context,
    ).copyWith(blur: 1.5, visibility: visibility);
  }

  static Future<void> initialize({bool enabled = true}) async {
    _enabled.value = enabled;
    if (!enabled) {
      return;
    }
    await _initializeRenderer();
  }

  static Future<void> setEnabled(bool enabled) async {
    if (_enabled.value != enabled) {
      _enabled.value = enabled;
    }
    if (!enabled || _rendererReady) {
      return;
    }
    await _initializeRenderer();
  }

  static Future<void> _initializeRenderer() async {
    if (_rendererReady) {
      return;
    }
    try {
      if (_isFlutterTest) {
        await LightweightLiquidGlass.preWarm();
      } else {
        await LiquidGlassWidgets.initialize(enablePerformanceMonitor: false);
      }
      _rendererReady = true;
      _enabled.notifyAvailabilityChanged();
    } catch (error, stackTrace) {
      debugPrint('Liquid glass initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      _rendererReady = false;
    }
  }

  static Widget wrap({required Widget child}) {
    return ValueListenableBuilder<bool>(
      valueListenable: _enabled,
      child: child,
      builder: (context, _, child) {
        // Keep the theme wrapper mounted when glass is disabled or not ready.
        // Removing it remounts the app and discards its navigation/state. The
        // wrapper only provides configuration; surfaces use isAvailable to
        // decide whether to render glass.
        return LiquidGlassWidgets.wrap(
          brightnessResolver: Theme.maybeBrightnessOf,
          respectSystemAccessibility: true,
          // Keep the supported renderer stable for the session. The adaptive
          // benchmark counts unrelated image decoding/scroll frames and can
          // replace the lens with shader-free frosted glass during reading.
          // Accessibility fallbacks still apply independently of this setting.
          adaptiveQuality: false,
          theme: GlassThemeData.simple(quality: GlassQuality.standard),
          child: child!,
        );
      },
    );
  }
}
