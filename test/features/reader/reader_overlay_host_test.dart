import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'package:hazuki/features/reader/state/reader_runtime_state.dart';
import 'package:hazuki/features/reader/view/reader_bottom_controls.dart';
import 'package:hazuki/features/reader/view/reader_overlay_host.dart';
import 'package:hazuki/features/reader/view/reader_page_indicator_overlay.dart';
import 'package:hazuki/features/reader/view/reader_top_controls.dart';
import 'package:hazuki/l10n/app_localizations.dart';
import 'package:hazuki/l10n/l10n.dart';
import 'package:hazuki/shared/liquid_glass_support.dart';

void main() {
  for (final (platform, glassEnabled) in [
    for (final platform in [TargetPlatform.android, TargetPlatform.windows])
      for (final enabled in [false, true]) (platform, enabled),
  ]) {
    testWidgets('reader transitions isolate repaints and preserve taps, '
        'platform=${platform.name}, glass=$glassEnabled', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await tester.runAsync(
        () => HazukiLiquidGlass.initialize(enabled: glassEnabled),
      );
      final runtimeState = ReaderRuntimeState()
        ..applyImages(['page-1', 'page-2'])
        ..updateSettings(pageIndicator: true)
        ..setControlsVisible(true);
      addTearDown(runtimeState.dispose);
      var pageTaps = 0;
      var backTaps = 0;
      var settingsTaps = 0;
      var contentPaints = 0;
      final contentColor = ValueNotifier<Color>(Colors.blue);
      addTearDown(contentColor.dispose);
      final content = CustomPaint(
        painter: _ReaderContentPainter(() => contentPaints++, contentColor),
        child: GestureDetector(
          key: const ValueKey('comic-page'),
          behavior: HitTestBehavior.opaque,
          onTap: () => pageTaps++,
          child: const SizedBox.expand(),
        ),
      );
      var hostBuilds = 0;

      await tester.pumpWidget(
        HazukiLiquidGlass.wrap(
          child: MaterialApp(
            theme: ThemeData.dark(),
            localizationsDelegates: hazukiLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  hostBuilds++;
                  return ReaderOverlayHost(
                    runtimeState: runtimeState,
                    readerTheme: Theme.of(context),
                    title: 'Comic title',
                    chapterIndex: 0,
                    chapterPanelLoading: false,
                    updateState: setState,
                    goToPage: (_) async {},
                    onBackPressed: () => backTaps++,
                    onOpenSettingsDrawer: () => settingsTaps++,
                    onResetZoom: () {},
                    child: content,
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byType(GlassScaffold),
        glassEnabled ? findsOneWidget : findsNothing,
      );
      final top = find.byType(ReaderTopControls);
      final bottom = find.byType(ReaderBottomControls);
      if (glassEnabled) {
        final group = GlassBackdropGroup.keyOf(tester.element(top));
        expect(group, isNotNull);
        expect(GlassBackdropGroup.keyOf(tester.element(bottom)), same(group));
        expect(
          GlassBackdropGroup.keyOf(
            tester.element(find.byType(ReaderPageIndicatorOverlay)),
          ),
          isNull,
        );
      }
      final shown = tester.getTopLeft(top);
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.tap(find.byIcon(Icons.tune_rounded));
      expect(backTaps, 1);
      expect(settingsTaps, 1);
      expect(pageTaps, 0);

      await tester.tap(find.byKey(const ValueKey('comic-page')));
      expect(pageTaps, 1);
      final buildsBeforeToggle = hostBuilds;
      runtimeState.setControlsVisible(false);
      await tester.pump();
      final paintsAtTransitionStart = contentPaints;
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(contentPaints, paintsAtTransitionStart);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(top).dy, lessThan(shown.dy));
      await tester.tapAt(const Offset(40, 40));
      expect(pageTaps, 2);
      expect(backTaps, 1);
      // Page updates must still paint while the controls are hidden.
      final paintsBeforePageUpdate = contentPaints;
      contentColor.value = Colors.red;
      await tester.pump();
      expect(contentPaints, greaterThan(paintsBeforePageUpdate));
      runtimeState.setControlsVisible(true);
      await tester.pump();
      final paintsAtShowStart = contentPaints;
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(contentPaints, paintsAtShowStart);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(top), shown);
      expect(hostBuilds, buildsBeforeToggle);
      debugDefaultTargetPlatformOverride = null;
      expect(tester.takeException(), isNull);
    });
  }
}

class _ReaderContentPainter extends CustomPainter {
  _ReaderContentPainter(this.onPaint, this.color) : super(repaint: color);

  final VoidCallback onPaint;
  final ValueNotifier<Color> color;

  @override
  void paint(Canvas canvas, Size size) {
    onPaint();
    canvas.drawRect(Offset.zero & size, Paint()..color = color.value);
  }

  @override
  bool shouldRepaint(_ReaderContentPainter oldDelegate) => false;
}
