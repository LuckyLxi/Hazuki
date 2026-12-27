import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'package:hazuki/features/reader/state/reader_runtime_state.dart';
import 'package:hazuki/features/reader/view/reader_control_motion.dart';
import 'package:hazuki/features/reader/view/reader_overlay_builders.dart';
import 'package:hazuki/features/reader/view/reader_page_indicator_overlay.dart';
import 'package:hazuki/features/reader/view/reader_top_controls.dart';
import 'package:hazuki/l10n/l10n.dart';
import 'package:hazuki/shared/liquid_glass_support.dart';

class ReaderOverlayHost extends StatelessWidget {
  const ReaderOverlayHost({
    super.key,
    required this.child,
    required this.runtimeState,
    required this.readerTheme,
    required this.title,
    required this.chapterIndex,
    required this.chapterPanelLoading,
    required this.updateState,
    required this.goToPage,
    required this.onBackPressed,
    required this.onOpenSettingsDrawer,
    this.onOpenChaptersPanel,
    this.onPreviousChapter,
    this.onFavorite,
    this.onComments,
    this.onTranslation,
    this.onTranslationLongPress,
    this.translationSelected = false,
    this.onNextChapter,
    required this.onResetZoom,
  });

  final Widget child;
  final ReaderRuntimeState runtimeState;
  final ThemeData readerTheme;
  final String title;
  final int chapterIndex;
  final bool chapterPanelLoading;
  final void Function(VoidCallback update) updateState;
  final Future<void> Function(int target) goToPage;
  final VoidCallback onBackPressed;
  final VoidCallback onOpenSettingsDrawer;
  final Future<void> Function()? onOpenChaptersPanel;
  final VoidCallback? onPreviousChapter;
  final VoidCallback? onFavorite;
  final VoidCallback? onComments;
  final VoidCallback? onTranslation;
  final VoidCallback? onTranslationLongPress;
  final bool translationSelected;
  final VoidCallback? onNextChapter;
  final VoidCallback onResetZoom;

  @override
  Widget build(BuildContext context) {
    final content = RepaintBoundary(child: child);
    final controls = Positioned.fill(
      child: RepaintBoundary(
        child: ListenableBuilder(
          listenable: runtimeState.controlsVisibility,
          builder: (context, _) => _buildControls(context),
        ),
      ),
    );
    final canvasColor = runtimeState.background.resolve(
      readerTheme.colorScheme.surface,
    );
    if (!HazukiLiquidGlass.isAvailable) {
      return ColoredBox(
        color: canvasColor,
        child: Stack(children: [content, controls]),
      );
    }
    // Keep reading content below all control surfaces. The outer Material
    // scaffold continues to own the settings drawer and keyboard focus.
    return GlassScaffold(
      backgroundColor: canvasColor,
      enableBackgroundSampling: false,
      enableBackdropRefraction: true,
      resizeToAvoidBottomInset: false,
      edgeFade: false,
      body: content,
      bodyOverlays: [controls],
    );
  }

  Widget _buildControls(BuildContext context) {
    final indicator = runtimeState.pageIndicator
        ? Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ReaderControlSlide(
              offset: runtimeState.controlsVisible
                  ? const Offset(0, 1)
                  : Offset.zero,
              duration: const Duration(milliseconds: 360),
              curve: Curves.easeOutBack,
              child: ReaderPageIndicatorOverlay(
                readerTheme: readerTheme,
                pageIndexNotifier: runtimeState.pageIndexNotifier,
                chapterIndex: chapterIndex,
                imageCount: runtimeState.readerSpreadCount,
              ),
            ),
          )
        : null;
    final top = Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !runtimeState.controlsVisible,
        child: ReaderControlSlide(
          offset: runtimeState.controlsVisible
              ? Offset.zero
              : const Offset(0, -1),
          duration: const Duration(milliseconds: 360),
          curve: Curves.easeOutBack,
          child: ReaderTopControls(
            readerTheme: readerTheme,
            title: title,
            settingsTooltip: l10n(context).readingSettingsTitle,
            onBackPressed: onBackPressed,
            onOpenSettingsDrawer: onOpenSettingsDrawer,
          ),
        ),
      ),
    );
    final bottom = Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: buildReaderBottomControls(
        context: context,
        runtimeState: runtimeState,
        readerTheme: readerTheme,
        chapterPanelLoading: chapterPanelLoading,
        maybeTriggerSliderHaptic: (value, {force = false}) {
          maybeTriggerReaderSliderHaptic(
            runtimeState: runtimeState,
            value: value,
            force: force,
          );
        },
        updateState: updateState,
        goToPage: goToPage,
        onOpenChaptersPanel: onOpenChaptersPanel,
        onPreviousChapter: onPreviousChapter,
        onFavorite: onFavorite,
        onComments: onComments,
        onTranslation: onTranslation,
        onTranslationLongPress: onTranslationLongPress,
        translationSelected: translationSelected,
        onNextChapter: onNextChapter,
        onResetZoom: onResetZoom,
      ),
    );
    if (!HazukiLiquidGlass.isAvailable) {
      return Stack(children: [top, ?indicator, bottom]);
    }
    // The page badge crosses the bottom bar. Keep it outside the shared
    // backdrop so only the two separate bars share frost and refraction.
    return GlassBackdropGroup.hoisted(
      backdrop: indicator ?? const SizedBox.shrink(),
      overlay: Positioned.fill(child: Stack(children: [top, bottom])),
    );
  }
}
