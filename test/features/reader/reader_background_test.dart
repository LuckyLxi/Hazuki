import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hazuki/app/service_locator.dart';
import 'package:hazuki/features/reader/state/reader_runtime_state.dart';
import 'package:hazuki/features/reader/support/reader_dependencies.dart';
import 'package:hazuki/features/reader/support/reader_image_pipeline_controller.dart';
import 'package:hazuki/features/reader/support/reader_navigation_controller.dart';
import 'package:hazuki/features/reader/support/reader_zoom_controller.dart';
import 'package:hazuki/features/reader/view/reader_image_views.dart';
import 'package:hazuki/features/reader/view/reader_overlay_host.dart';
import 'package:hazuki/features/reader/view/reader_page.dart';
import 'package:hazuki/features/reader/view/reader_state_views.dart';
import 'package:hazuki/l10n/app_localizations.dart';
import 'package:hazuki/l10n/l10n.dart';
import 'package:hazuki/services/cloud_sync/cloud_sync_comment_filter_participant.dart';
import 'package:hazuki/services/cloud_sync/cloud_sync_favorites_participant.dart';
import 'package:hazuki/services/cloud_sync/cloud_sync_participant.dart';
import 'package:hazuki/services/cloud_sync/cloud_sync_settings_participant.dart';
import 'package:hazuki/services/comment_filter_service.dart';
import 'package:hazuki/services/download_groups_service.dart';
import 'package:hazuki/services/local_favorites_service.dart';
import 'package:hazuki/services/manga_download/manga_download_service.dart';
import 'package:hazuki/services/reading_progress_service.dart';
import 'package:hazuki/services/source/interaction/source_ui_service.dart';
import 'package:hazuki/services/source/source_capabilities.dart';
import 'package:hazuki/services/storage/hazuki_database.dart';
import 'package:hazuki/shared/liquid_glass_support.dart';
import 'package:hazuki/shared/reading/reader_background.dart';
import 'package:hazuki/shared/reading/reader_mode.dart';
import 'package:hazuki/shared/reading/reader_settings_store.dart';
import 'package:hazuki/shared/ui_flags.dart';
import 'package:hazuki/shared/windows/window_title_bar_control.dart';
import 'package:hazuki/widgets/reader_settings_content.dart';
import 'package:hazuki/widgets/sticker_loading_indicator.dart';

import '../../support/source_presentation_fixtures.dart';
import '../../support/test_service_locator.dart';

class _Pipeline extends Mock implements ReaderImagePipelineController {}

class _Navigation extends Mock implements ReaderNavigationController {}

class _Zoom extends Mock implements ReaderZoomController {}

class _FakeBuildContext extends Fake implements BuildContext {}

_Pipeline _createPipeline({
  required Future<ImageProvider> Function() getProvider,
}) {
  final pipeline = _Pipeline();
  when(() => pipeline.readerListCacheExtent(any())).thenReturn(2000);
  when(() => pipeline.imageAspectRatioCache).thenReturn(<String, double>{});
  when(() => pipeline.resolvePlaceholderAspectRatio(any())).thenReturn(1.0);
  when(() => pipeline.isRetrying(any())).thenReturn(false);
  when(() => pipeline.retryImage(any())).thenAnswer((_) async {});
  when(() => pipeline.cachedProviderFor(any())).thenReturn(null);
  when(
    () => pipeline.getImageProvider(any(), priority: any(named: 'priority')),
  ).thenAnswer((_) => getProvider());
  return pipeline;
}

Future<void> _pumpImageViews(
  WidgetTester tester, {
  required _Pipeline pipeline,
  required ReaderBackground background,
  ReaderMode mode = ReaderMode.rightToLeft,
  bool doublePage = false,
  bool pinchToZoom = false,
  List<String> images = const ['image'],
  required bool pageMode,
  ThemeData? theme,
  ThemeData? comicTheme,
}) async {
  final runtimeState = ReaderRuntimeState()
    ..applyImages(images)
    ..updateSettings(
      readerMode: mode,
      doublePageMode: doublePage,
      pinchToZoom: pinchToZoom,
      background: background,
    );
  addTearDown(runtimeState.dispose);
  final zoomController = TransformationController();
  addTearDown(zoomController.dispose);
  final scrollController = ScrollController();
  addTearDown(scrollController.dispose);
  final pageController = PageController();
  addTearDown(pageController.dispose);
  final navigationController = _Navigation();
  final readerZoomController = _Zoom();
  final effectiveTheme = theme ?? ThemeData.light();
  late ReaderImageViews views;

  await tester.pumpWidget(
    MaterialApp(
      theme: effectiveTheme,
      localizationsDelegates: hazukiLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) {
          views = ReaderImageViews(
            context: context,
            comicId: 'comic',
            epId: 'episode',
            comicTheme: comicTheme,
            runtimeState: runtimeState,
            zoomController: zoomController,
            imagePipelineController: pipeline,
            navigationController: navigationController,
            scrollController: scrollController,
            pageController: pageController,
            readerZoomController: readerZoomController,
            enableInteractiveScaling: true,
            blockPageScrolling: false,
            wrapImageWidget: (widget, _) => widget,
            noImageModeEnabled: false,
          );
          return Scaffold(
            body: pageMode
                ? views.buildReaderPageView()
                : views.buildTopToBottomReaderView(),
          );
        },
      ),
    ),
  );
  await tester.pump();
}

bool _hasAncestorColoredBox(WidgetTester tester, Finder finder, Color color) {
  return tester
      .widgetList<ColoredBox>(
        find.ancestor(of: finder, matching: find.byType(ColoredBox)),
      )
      .any((box) => box.color == color);
}

bool _hasDescendantDecoratedBox(
  WidgetTester tester,
  Finder finder,
  Color color,
) {
  return tester
      .widgetList<DecoratedBox>(
        find.descendant(of: finder, matching: find.byType(DecoratedBox)),
      )
      .any((box) {
        final decoration = box.decoration;
        return decoration is BoxDecoration && decoration.color == color;
      });
}

class _TitleBar extends ChangeNotifier implements WindowTitleBarControl {
  @override
  bool get useSystemTitleBar => true;
  @override
  bool get shouldShowCustomTitleBar => false;
  @override
  void suppressCustomTitleBar(Object owner) {}
  @override
  void releaseCustomTitleBarSuppression(Object owner) {}
  @override
  Future<void> updateUseSystemTitleBar(bool value) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    registerFallbackValue(_FakeBuildContext());
  });

  test('cloud sync exports and restores background preference', () async {
    SharedPreferences.setMockInitialValues({
      ReaderSettingsStore.backgroundKey: ReaderBackground.sepia.prefsValue,
      ReaderSettingsStore.filterEnabledKey: true,
    });
    final database = HazukiDatabase.memory();
    addTearDown(database.close);
    final groups = DownloadGroupsService(database: database);
    addTearDown(groups.dispose);
    final participant = CloudSyncSettingsParticipant(
      localFavorites: LocalFavoritesSyncParticipant(
        LocalFavoritesService(database: database),
      ),
      downloadGroups: DownloadGroupsSyncParticipant(groups),
      commentFilter: CommentFilterSyncParticipant(CommentFilterService()),
    );

    final exported = jsonDecode(await participant.exportSnapshot()) as Map;
    final exportedData = exported['data'] as Map;
    expect(
      exportedData[ReaderSettingsStore.backgroundKey],
      ReaderBackground.sepia.prefsValue,
    );
    expect(exportedData, isNot(contains(ReaderSettingsStore.filterEnabledKey)));

    await participant.restoreSnapshot(
      jsonEncode({
        'version': 2,
        'data': {
          ReaderSettingsStore.backgroundKey:
              ReaderBackground.darkGrey.prefsValue,
        },
      }),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString(ReaderSettingsStore.backgroundKey),
      ReaderBackground.darkGrey.prefsValue,
    );
    expect(
      (await const ReaderSettingsStore().load()).background,
      ReaderBackground.darkGrey,
    );
  });

  group('ReaderImageViews background', () {
    for (final doublePage in [false, true]) {
      testWidgets(
        'manual background paints spread canvas and loading placeholders '
        '(doublePage=$doublePage)',
        (tester) async {
          final pending = Completer<ImageProvider>();
          final pipeline = _createPipeline(getProvider: () => pending.future);
          await _pumpImageViews(
            tester,
            pipeline: pipeline,
            background: ReaderBackground.sepia,
            doublePage: doublePage,
            images: doublePage ? ['a', 'b'] : ['a'],
            pageMode: true,
          );

          final pageView = find.byType(PageView);
          expect(pageView, findsOneWidget);
          expect(
            _hasAncestorColoredBox(tester, pageView, const Color(0xFFF5EBD7)),
            isTrue,
          );
          final expectedImages = doublePage ? ['a', 'b'] : ['a'];
          for (final image in expectedImages) {
            final futureFinder = find.byKey(
              ValueKey<String>('reader-page-future-$image'),
            );
            expect(futureFinder, findsOneWidget);
            expect(
              _hasDescendantDecoratedBox(
                    tester,
                    futureFinder,
                    const Color(0xFFF5EBD7),
                  ) ||
                  tester
                      .widgetList<ColoredBox>(
                        find.descendant(
                          of: futureFinder,
                          matching: find.byType(ColoredBox),
                        ),
                      )
                      .any((box) => box.color == const Color(0xFFF5EBD7)),
              isTrue,
            );
          }
          final indicators = tester.widgetList<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          );
          expect(indicators, isNotEmpty);
          for (final indicator in indicators) {
            expect(indicator.valueColor?.value, Colors.black);
          }
        },
      );
    }

    for (final pinchToZoom in [false, true]) {
      testWidgets('manual background covers top-to-bottom list rows and gaps '
          '(pinch=$pinchToZoom)', (tester) async {
        final pending = Completer<ImageProvider>();
        final pipeline = _createPipeline(getProvider: () => pending.future);
        await _pumpImageViews(
          tester,
          pipeline: pipeline,
          background: ReaderBackground.darkGrey,
          mode: ReaderMode.topToBottom,
          doublePage: true,
          pinchToZoom: pinchToZoom,
          images: ['a', 'b'],
          pageMode: false,
        );

        final listView = find.byType(ListView);
        expect(listView, findsOneWidget);
        expect(
          _hasAncestorColoredBox(tester, listView, const Color(0xFF212121)),
          isTrue,
        );
        expect(
          find.byType(InteractiveViewer),
          pinchToZoom ? findsOneWidget : findsNothing,
        );
        for (final image in ['a', 'b']) {
          final itemFinder = find.byKey(ValueKey<String>(image));
          expect(itemFinder, findsOneWidget);
          expect(
            _hasDescendantDecoratedBox(
              tester,
              itemFinder,
              const Color(0xFF212121),
            ),
            isTrue,
          );
        }
        final indicators = tester.widgetList<CircularProgressIndicator>(
          find.byType(CircularProgressIndicator),
        );
        expect(indicators, isNotEmpty);
        for (final indicator in indicators) {
          expect(indicator.valueColor?.value, Colors.white);
        }
      });
    }

    for (final (background, foreground) in [
      (ReaderBackground.black, Colors.white),
      (ReaderBackground.darkGrey, Colors.white),
      (ReaderBackground.white, Colors.black),
      (ReaderBackground.sepia, Colors.black),
    ]) {
      testWidgets(
        'image error placeholder follows manual background and foreground '
        '(${background.name})',
        (tester) async {
          final pipeline = _createPipeline(
            getProvider: () =>
                Future<ImageProvider>.error(StateError('image failed')),
          );
          await _pumpImageViews(
            tester,
            pipeline: pipeline,
            background: background,
            pageMode: true,
          );
          await tester.pump();

          final surface = background.resolve(
            ThemeData.light().colorScheme.surface,
          );
          final iconFinder = find.byIcon(Icons.broken_image_outlined);
          expect(iconFinder, findsOneWidget);
          expect(tester.widget<Icon>(iconFinder).color, foreground);
          final futureFinder = find.byKey(
            const ValueKey<String>('reader-page-future-image'),
          );
          expect(
            tester
                .widgetList<ColoredBox>(
                  find.descendant(
                    of: futureFinder,
                    matching: find.byType(ColoredBox),
                  ),
                )
                .any((box) => box.color == surface),
            isTrue,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('manual background covers list image errors', (tester) async {
      final pipeline = _createPipeline(
        getProvider: () =>
            Future<ImageProvider>.error(StateError('image failed')),
      );
      await _pumpImageViews(
        tester,
        pipeline: pipeline,
        background: ReaderBackground.white,
        mode: ReaderMode.topToBottom,
        pageMode: false,
      );
      await tester.pump();

      final iconFinder = find.byIcon(Icons.broken_image_outlined);
      expect(iconFinder, findsOneWidget);
      expect(tester.widget<Icon>(iconFinder).color, Colors.black);
      final itemFinder = find.byKey(const ValueKey<String>('image'));
      expect(
        tester
            .widgetList<ColoredBox>(
              find.descendant(
                of: itemFinder,
                matching: find.byType(ColoredBox),
              ),
            )
            .any((box) => box.color == const Color(0xFFFFFFFF)),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('follow-theme mode preserves original canvas and placeholder', (
      tester,
    ) async {
      final theme = ThemeData.light().copyWith(
        colorScheme: ThemeData.light().colorScheme.copyWith(
          surface: const Color(0xFF102030),
          surfaceContainerHighest: const Color(0xFF203040),
          onSurfaceVariant: const Color(0xFF405060),
        ),
      );
      final pending = Completer<ImageProvider>();
      await _pumpImageViews(
        tester,
        pipeline: _createPipeline(getProvider: () => pending.future),
        background: ReaderBackground.theme,
        pageMode: true,
        theme: theme,
        comicTheme: theme,
      );

      final pageView = find.byType(PageView);
      expect(
        _hasAncestorColoredBox(tester, pageView, const Color(0xFF102030)),
        isTrue,
      );
      final indicators = tester.widgetList<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator),
      );
      expect(indicators, isNotEmpty);
      for (final indicator in indicators) {
        expect(indicator.valueColor, isNull);
      }
      final futureFinder = find.byKey(
        const ValueKey<String>('reader-page-future-image'),
      );
      expect(
        tester
            .widgetList<ColoredBox>(
              find.descendant(
                of: futureFinder,
                matching: find.byType(ColoredBox),
              ),
            )
            .any((box) => box.color == const Color(0xFF102030)),
        isTrue,
      );

      await _pumpImageViews(
        tester,
        pipeline: _createPipeline(
          getProvider: () =>
              Future<ImageProvider>.error(StateError('image failed')),
        ),
        background: ReaderBackground.theme,
        pageMode: true,
        theme: theme,
        comicTheme: theme,
      );
      await tester.pump();

      final errorFinder = find.byKey(
        const ValueKey<String>('reader-page-future-image'),
      );
      expect(
        tester
            .widgetList<ColoredBox>(
              find.descendant(
                of: errorFinder,
                matching: find.byType(ColoredBox),
              ),
            )
            .any((box) => box.color == const Color(0xFF203040)),
        isTrue,
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.broken_image_outlined)).color,
        const Color(0xFF405060),
      );
    });

    testWidgets('manual background stays independent from comic theme colors', (
      tester,
    ) async {
      final theme = ThemeData.light().copyWith(
        colorScheme: ThemeData.light().colorScheme.copyWith(
          surface: const Color(0xFF102030),
          surfaceContainerHighest: const Color(0xFF203040),
          onSurfaceVariant: const Color(0xFF405060),
        ),
      );
      final pipeline = _createPipeline(
        getProvider: () =>
            Future<ImageProvider>.error(StateError('image failed')),
      );
      await _pumpImageViews(
        tester,
        pipeline: pipeline,
        background: ReaderBackground.sepia,
        pageMode: true,
        theme: theme,
        comicTheme: theme,
      );
      await tester.pump();

      final pageView = find.byType(PageView);
      expect(
        _hasAncestorColoredBox(tester, pageView, const Color(0xFFF5EBD7)),
        isTrue,
      );
      final errorFinder = find.byKey(
        const ValueKey<String>('reader-page-future-image'),
      );
      expect(
        tester
            .widgetList<ColoredBox>(
              find.descendant(
                of: errorFinder,
                matching: find.byType(ColoredBox),
              ),
            )
            .any((box) => box.color == const Color(0xFFF5EBD7)),
        isTrue,
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.broken_image_outlined)).color,
        Colors.black,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('ReaderStateViews background', () {
    final theme = ThemeData.light().copyWith(
      colorScheme: ThemeData.light().colorScheme.copyWith(
        surface: const Color(0xFF102030),
        onSurfaceVariant: const Color(0xFF405060),
      ),
    );

    testWidgets('manual backgrounds paint scaffolds and adapt foreground', (
      tester,
    ) async {
      for (final (background, foreground) in [
        (ReaderBackground.black, Colors.white),
        (ReaderBackground.darkGrey, Colors.white),
        (ReaderBackground.white, Colors.black),
        (ReaderBackground.sepia, Colors.black),
      ]) {
        final surface = background.resolve(theme.colorScheme.surface);
        final expectedBrightness = ThemeData.estimateBrightnessForColor(
          surface,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: ReaderErrorStateView(
              key: ValueKey<String>('error-${background.name}'),
              theme: theme,
              background: background,
              message: 'load failed',
              retryLabel: 'retry',
              onRetry: () {},
            ),
          ),
        );
        await tester.pump();

        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          surface,
        );
        expect(
          tester.widget<Text>(find.text('load failed')).style?.color,
          foreground,
        );
        final errorContext = tester.element(find.text('load failed'));
        expect(
          Theme.of(errorContext).colorScheme.brightness,
          expectedBrightness,
        );
        expect(Theme.of(errorContext).colorScheme.onSurface, foreground);

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: ReaderEmptyStateView(
              key: ValueKey<String>('empty-${background.name}'),
              theme: theme,
              background: background,
              message: 'no images',
            ),
          ),
        );
        await tester.pump();

        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          surface,
        );
        expect(
          tester.widget<Text>(find.text('no images')).style?.color,
          foreground,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: ReaderLoadingStateView(
              key: ValueKey<String>('loading-${background.name}'),
              theme: theme,
              background: background,
            ),
          ),
        );
        await tester.pump();

        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          surface,
        );
        final loadingContext = tester.element(
          find.byType(HazukiMangaPanelsLoadingIndicator),
        );
        expect(
          Theme.of(loadingContext).colorScheme.brightness,
          expectedBrightness,
        );
        expect(Theme.of(loadingContext).colorScheme.surface, surface);
      }
    });

    testWidgets('follow-theme state views keep original theme colors', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: ReaderLoadingStateView(
            key: const ValueKey<String>('loading-theme'),
            theme: theme,
          ),
        ),
      );
      await tester.pump();

      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        theme.colorScheme.surface,
      );
      final loadingContext = tester.element(
        find.byType(HazukiMangaPanelsLoadingIndicator),
      );
      expect(
        Theme.of(loadingContext).colorScheme.primary,
        theme.colorScheme.primary,
      );
      expect(Theme.of(loadingContext).colorScheme.brightness, theme.brightness);

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: ReaderErrorStateView(
            key: const ValueKey<String>('error-theme'),
            theme: theme,
            message: 'load failed',
            retryLabel: 'retry',
            onRetry: () {},
          ),
        ),
      );
      await tester.pump();

      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        theme.colorScheme.surface,
      );
      expect(
        tester.widget<Text>(find.text('load failed')).style?.color,
        theme.colorScheme.onSurfaceVariant,
      );
    });
  });

  group('ReaderOverlayHost background', () {
    Widget buildHost(ReaderRuntimeState runtimeState, VoidCallback onReset) {
      return MaterialApp(
        theme: ThemeData.light(),
        localizationsDelegates: hazukiLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ReaderOverlayHost(
            runtimeState: runtimeState,
            readerTheme: ThemeData.light(),
            title: 'Comic',
            chapterIndex: 0,
            chapterPanelLoading: false,
            updateState: (update) => update(),
            goToPage: (_) async {},
            onBackPressed: () {},
            onOpenSettingsDrawer: () {},
            onResetZoom: onReset,
            child: const ColoredBox(
              key: ValueKey<String>('reader-canvas-child'),
              color: Colors.transparent,
              child: SizedBox.expand(),
            ),
          ),
        ),
      );
    }

    testWidgets('uses resolved runtime background on fallback canvas', (
      tester,
    ) async {
      final runtimeState = ReaderRuntimeState()
        ..applyImages(['page'])
        ..updateSettings(background: ReaderBackground.darkGrey);
      addTearDown(runtimeState.dispose);
      await tester.pumpWidget(buildHost(runtimeState, () {}));
      await tester.pump();

      expect(find.byType(GlassScaffold), findsNothing);
      expect(
        _hasAncestorColoredBox(
          tester,
          find.byKey(const ValueKey<String>('reader-canvas-child')),
          const Color(0xFF212121),
        ),
        isTrue,
      );
    });

    testWidgets('uses resolved runtime background in glass scaffold', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await tester.runAsync(() => HazukiLiquidGlass.initialize(enabled: true));
      final runtimeState = ReaderRuntimeState()
        ..applyImages(['page'])
        ..updateSettings(background: ReaderBackground.sepia);
      addTearDown(runtimeState.dispose);
      await tester.pumpWidget(buildHost(runtimeState, () {}));
      await tester.pump();

      final glass = tester.widget<GlassScaffold>(find.byType(GlassScaffold));
      expect(glass.backgroundColor, const Color(0xFFF5EBD7));
      debugDefaultTargetPlatformOverride = null;
      await tester.runAsync(() => HazukiLiquidGlass.initialize(enabled: false));
    });
  });

  group('ReaderPage background wiring', () {
    late SourceUiService sourceUiService;

    setUp(() async {
      await HazukiLiquidGlass.initialize(enabled: false);
      sourceUiService = SourceUiService();
      SharedPreferences.setMockInitialValues({
        hazukiNoImageModePreferenceKey: true,
        ReaderSettingsStore.windowsShortcutsGuideSeenKey: true,
      });
      await ensureTestServiceLocator();
      final previous = hazukiNoImageModeNotifier.value;
      hazukiNoImageModeNotifier.value = true;
      addTearDown(() => hazukiNoImageModeNotifier.value = previous);
    });

    tearDown(() {
      sourceUiService.detach();
    });

    testWidgets(
      'drawer switches canvas immediately and restores follow theme',
      (tester) async {
        final titleBar = _TitleBar();
        addTearDown(titleBar.dispose);
        final comicTheme = ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.teal,
          ).copyWith(surface: const Color(0xFFF2E8D5)),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              brightness: Brightness.dark,
              colorSchemeSeed: Colors.indigo,
            ),
            locale: const Locale('en'),
            localizationsDelegates: hazukiLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => withTestSourcePresentation(
              HazukiWindowsTitleBarScope(controller: titleBar, child: child!),
              activeSourceKey: 'picacg',
              catalog: [
                SourceCatalogEntry(
                  key: 'picacg',
                  name: 'Pica',
                  fileName: 'main.js',
                  presentation: {'showComments': false},
                ),
              ],
            ),
            home: ReaderPage(
              title: 'Comic',
              chapterTitle: 'Chapter',
              comicId: 'comic',
              epId: 'chapter',
              chapterIndex: 0,
              images: const ['fixture-image'],
              sourceKey: 'picacg',
              offlineMode: true,
              comicTheme: comicTheme,
              dependencies: ReaderDependencies(
                sourceUiService: sourceUiService,
                sourceReader: sl<SourceReaderGateway>(),
                sourceSettings: sl<SourceSettingsGateway>(),
                readingProgressService: sl<ReadingProgressService>(),
                downloader: sl<MangaDownloadService>(),
              ),
              commentsWidgetBuilder:
                  ({
                    required comicId,
                    required sourceKey,
                    subId,
                    chapterId,
                    scrollController,
                    onRequestTabFullscreen,
                    interactionState,
                  }) => const SizedBox.shrink(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final host = tester.widget<ReaderOverlayHost>(
          find.byType(ReaderOverlayHost),
        );
        Scaffold mainScaffold() {
          return tester.widget<Scaffold>(
            find
                .byWidgetPredicate(
                  (widget) => widget is Scaffold && widget.endDrawer != null,
                )
                .first,
          );
        }

        expect(host.runtimeState.background, ReaderBackground.theme);
        expect(mainScaffold().backgroundColor, comicTheme.colorScheme.surface);

        host.onOpenSettingsDrawer();
        await tester.pumpAndSettle();
        var content = tester.widget<ReaderSettingsContent>(
          find.byType(ReaderSettingsContent),
        );
        expect(content.background, ReaderBackground.theme);

        content.onBackgroundChanged(ReaderBackground.black);
        await tester.pump();
        expect(host.runtimeState.background, ReaderBackground.black);
        expect(mainScaffold().backgroundColor, const Color(0xFF000000));
        expect(
          tester
              .widget<ReaderOverlayHost>(find.byType(ReaderOverlayHost))
              .readerTheme,
          comicTheme,
        );

        for (final (background, expected) in [
          (ReaderBackground.white, const Color(0xFFFFFFFF)),
          (ReaderBackground.darkGrey, const Color(0xFF212121)),
          (ReaderBackground.sepia, const Color(0xFFF5EBD7)),
        ]) {
          content = tester.widget<ReaderSettingsContent>(
            find.byType(ReaderSettingsContent),
          );
          content.onBackgroundChanged(background);
          await tester.pump();
          expect(host.runtimeState.background, background);
          expect(mainScaffold().backgroundColor, expected);
        }

        content = tester.widget<ReaderSettingsContent>(
          find.byType(ReaderSettingsContent),
        );
        content.onBackgroundChanged(ReaderBackground.theme);
        await tester.pump();
        expect(host.runtimeState.background, ReaderBackground.theme);
        expect(mainScaffold().backgroundColor, comicTheme.colorScheme.surface);

        content = tester.widget<ReaderSettingsContent>(
          find.byType(ReaderSettingsContent),
        );
        content.onBackgroundChanged(ReaderBackground.sepia);
        await tester.pump();
        content = tester.widget<ReaderSettingsContent>(
          find.byType(ReaderSettingsContent),
        );
        content.onClose?.call();
        await tester.pumpAndSettle();

        host.updateState(() {
          host.runtimeState.markLoadImagesFailed('chapter failed');
        });
        await tester.pump();
        expect(find.byType(ReaderErrorStateView), findsOneWidget);
        expect(
          tester
              .widget<ReaderErrorStateView>(find.byType(ReaderErrorStateView))
              .background,
          ReaderBackground.sepia,
        );
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          const Color(0xFFF5EBD7),
        );
        expect(
          tester.widget<Text>(find.text('chapter failed')).style?.color,
          Colors.black,
        );

        host.updateState(() {
          host.runtimeState.markLoadingImages();
        });
        await tester.pump();
        expect(find.byType(ReaderLoadingStateView), findsOneWidget);
        expect(
          tester
              .widget<ReaderLoadingStateView>(
                find.byType(ReaderLoadingStateView),
              )
              .background,
          ReaderBackground.sepia,
        );
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          const Color(0xFFF5EBD7),
        );

        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      },
    );
  });
}
