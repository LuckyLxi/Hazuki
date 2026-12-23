import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hazuki/features/reader/state/reader_runtime_state.dart';
import 'package:hazuki/features/reader/support/reader_display_session.dart';
import 'package:hazuki/features/reader/support/reader_settings_controller.dart';
import 'package:hazuki/shared/reading/reader_settings_store.dart';
import 'package:hazuki/l10n/app_localizations.dart';
import 'package:hazuki/l10n/l10n.dart';
import 'package:hazuki/shared/reading/reader_background.dart';
import 'package:hazuki/shared/reading/reader_filter_color.dart';
import 'package:hazuki/shared/reading/reader_mode.dart';
import 'package:hazuki/shared/reading/reader_source_image_quality_settings.dart';
import 'package:hazuki/widgets/reader_settings_content.dart';

class _Display extends ReaderDisplayController {
  _Display() : super(const MethodChannel('test/settings-display'));
  final applied = <(bool, bool, bool, double)>[];
  final volume = <(String, bool)>[];
  final restored = <String>[];
  @override
  Future<void> apply({
    required bool immersiveMode,
    required bool keepScreenOn,
    required bool customBrightness,
    required double brightnessValue,
  }) async {
    applied.add((
      immersiveMode,
      keepScreenOn,
      customBrightness,
      brightnessValue,
    ));
  }

  @override
  Future<void> syncVolumeButtonPaging({
    required bool enabled,
    required String sessionId,
  }) async {
    volume.add((sessionId, enabled));
  }

  @override
  Future<void> restore({required String sessionId}) async {
    restored.add(sessionId);
  }
}

Widget _buildReaderSettings({
  required ReaderSettingsSurface surface,
  required ReaderBackground background,
  required ValueChanged<ReaderBackground> onBackgroundChanged,
}) {
  return MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: hazukiLocalizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: ReaderSettingsContent(
        surface: surface,
        readerMode: ReaderMode.topToBottom,
        background: background,
        doublePageMode: false,
        tapToTurnPage: false,
        volumeButtonTurnPage: false,
        pinchToZoom: false,
        immersiveMode: true,
        keepScreenOn: true,
        pageIndicator: false,
        customBrightness: false,
        brightnessValue: 0.5,
        filterEnabled: false,
        filterColor: ReaderFilterColor.yellow,
        filterStrength: 0.3,
        sourceImageQuality: ReaderSourceImageQualitySnapshot.defaults,
        onReaderModeChanged: (_) {},
        onDoublePageModeChanged: (_) {},
        onTapToTurnPageChanged: (_) {},
        onVolumeButtonTurnPageChanged: (_) {},
        onPinchToZoomChanged: (_) {},
        onImmersiveModeChanged: (_) {},
        onKeepScreenOnChanged: (_) {},
        onPageIndicatorChanged: (_) {},
        onCustomBrightnessChanged: (_) {},
        onBrightnessChanged: (_) {},
        onBackgroundChanged: onBackgroundChanged,
        onFilterEnabledChanged: (_) {},
        onFilterColorChanged: (_) {},
        onFilterStrengthChanged: (_) {},
        onSourceImageQualityChanged: (_) {},
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ReaderRuntimeState runtime;
  late _Display display;
  late ReaderDisplaySession session;
  late ReaderSettingsController settings;
  var viewportChanges = 0;
  setUp(() {
    viewportChanges = 0;
    SharedPreferences.setMockInitialValues({});
    runtime = ReaderRuntimeState();
    display = _Display();
    session = ReaderDisplaySession(
      controller: display,
      sessionId: 'reader-settings',
      readSettings: () => runtime.settings,
    );
    settings = ReaderSettingsController(
      runtimeState: runtime,
      settingsStore: const ReaderSettingsStore(),
      syncPositionToImageIndex: (_, {required trigger}) {},
      syncPositionAfterPinchToggle: (_) async {},
      resetZoomImmediately: ({reason = 'unspecified'}) {},
      displaySession: session,
      updateState: (update) => update(),
      logEvent: (_, {level = 'info', source = 'reader_ui', content}) {},
      logPayload: ([extra]) => extra ?? {},
      onViewportChanged: () => viewportChanges++,
    );
  });
  tearDown(() {
    session.close();
    runtime.dispose();
  });

  test(
    'display settings persist and apply the updated runtime snapshot',
    () async {
      await settings.toggleImmersiveMode(false);
      await settings.toggleKeepScreenOn(true);
      await settings.toggleCustomBrightness(true);
      await settings.updateBrightness(0.7);
      expect(display.applied.length, 4);
      expect(display.applied.last, (false, true, true, 0.7));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(ReaderSettingsStore.immersiveModeKey), isFalse);
      expect(prefs.getBool(ReaderSettingsStore.keepScreenOnKey), isTrue);
      expect(prefs.getBool(ReaderSettingsStore.customBrightnessKey), isTrue);
      expect(prefs.getDouble(ReaderSettingsStore.brightnessValueKey), 0.7);
    },
  );

  test('volume paging uses the same display session identity', () async {
    await settings.toggleVolumeButtonTurnPage(true);
    await settings.toggleVolumeButtonTurnPage(false);
    expect(display.volume, [
      ('reader-settings', true),
      ('reader-settings', false),
    ]);
    expect(runtime.volumeButtonTurnPage, isFalse);
    expect(display.applied, isEmpty);
  });

  test('only layout settings request a new viewport measurement', () async {
    await settings.updateReaderMode(ReaderMode.rightToLeft);
    expect(viewportChanges, 1);
    await settings.toggleDoublePageMode(true);
    expect(viewportChanges, 2);
    await settings.togglePinchToZoom(true);
    await Future<void>.delayed(Duration.zero);
    expect(viewportChanges, 3);
    await settings.toggleImmersiveMode(false);
    expect(viewportChanges, 4);
    await settings.updateBrightness(0.7);
    await settings.toggleFilter(true);
    await settings.toggleVolumeButtonTurnPage(true);
    expect(viewportChanges, 4);
  });

  test(
    'closing the shared session prevents late settings from changing display',
    () async {
      // Persistence yields; closing the session must suppress the later effect.
      final pending = settings.toggleImmersiveMode(true);
      session.close();
      await session.restore();
      await pending;
      await settings.toggleVolumeButtonTurnPage(true);
      expect(display.applied, isEmpty);
      expect(display.volume, isEmpty);
      expect(display.restored, ['reader-settings']);
    },
  );

  for (final surface in ReaderSettingsSurface.values) {
    testWidgets(
      'background picker lists five presets and applies immediately on ${surface.name}',
      (tester) async {
        var current = ReaderBackground.theme;
        final selected = <ReaderBackground>[];
        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) => _buildReaderSettings(
              surface: surface,
              background: current,
              onBackgroundChanged: (value) {
                selected.add(value);
                setState(() => current = value);
              },
            ),
          ),
        );

        final tile = find.byKey(
          const ValueKey<String>('reader-background-setting'),
        );
        expect(tile, findsOneWidget);
        expect(find.text('跟随主题'), findsOneWidget);

        await tester.tap(tile);
        await tester.pumpAndSettle();

        final dialog = find.byType(SimpleDialog);
        expect(dialog, findsOneWidget);
        expect(
          find.descendant(
            of: dialog,
            matching: find.byType(SimpleDialogOption),
          ),
          findsNWidgets(ReaderBackground.values.length),
        );
        for (final option in ReaderBackground.values) {
          expect(
            find.byKey(
              ValueKey<String>('reader-background-option-${option.name}'),
            ),
            findsOneWidget,
          );
        }
        expect(
          find.descendant(of: dialog, matching: find.byType(Slider)),
          findsNothing,
        );
        expect(
          find.descendant(of: dialog, matching: find.byType(TextField)),
          findsNothing,
        );

        await tester.tap(
          find.byKey(const ValueKey<String>('reader-background-option-sepia')),
        );
        await tester.pumpAndSettle();

        expect(selected, [ReaderBackground.sepia]);
        expect(find.byType(SimpleDialog), findsNothing);
        expect(find.text('护眼色'), findsOneWidget);
      },
    );
  }
}
