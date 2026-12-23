import '../../support/fake_source_task_control.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hazuki/features/comic_detail/view/comic_detail_destination_route.dart';
import 'package:hazuki/features/search/view/search_entry_page.dart';
import 'package:hazuki/features/search/view/search_page.dart';
import 'package:hazuki/features/search/view/search_results_page.dart';
import 'package:hazuki/l10n/app_localizations.dart';
import 'package:hazuki/l10n/l10n.dart';
import 'package:hazuki/models/hazuki_models.dart';
import 'package:hazuki/services/search_history_service.dart';
import 'package:hazuki/services/source/source_capabilities.dart';
import 'package:hazuki/services/preferences/hazuki_preference_keys.dart';
import 'package:hazuki/shared/navigation_tags.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/source_catalog_fixtures.dart';
import '../../support/source_presentation_fixtures.dart';

class _Source extends Mock implements SourceSearchGateway {}

class _History extends Mock implements SearchHistoryService {}

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.windows]) {
    for (final layout in ['list', 'grid3']) {
      testWidgets(
        'tag search reveals $layout results after the $platform transition',
        (tester) async {
          SharedPreferences.setMockInitialValues({
            hazukiSearchComicLayoutPreferenceKey: layout,
          });
          final source = _Source();
          final history = _History();
          var searchCalls = 0;
          when(() => source.activeSourceKey).thenReturn('jm');
          when(
            () => source.allowedSources,
          ).thenReturn([hazukiAllowedSourceCatalog.first]);
          when(() => source.supportsDirectComicId).thenReturn(false);
          when(
            () => source.runtimeState,
          ).thenReturn(const SourceRuntimeState.idle());
          when(
            () => source.directComicIdRulesForSource(any()),
          ).thenReturn(null);
          when(() => history.add('Action')).thenAnswer((_) async {});
          when(
            () => source.searchComics(
              taskOrigin: any<SourceTaskOrigin?>(named: 'taskOrigin'),
              keyword: any(named: 'keyword'),
              page: any(named: 'page'),
              order: any(named: 'order'),
              sourceKey: any(named: 'sourceKey'),
            ),
          ).thenAnswer((_) async {
            searchCalls++;
            return const SearchComicsResult(
              comics: [
                ExploreComic(
                  id: '1',
                  title: 'Action comic',
                  subTitle: '',
                  cover: '',
                  sourceKey: 'jm',
                ),
              ],
              maxPage: 1,
            );
          });
          await tester.pumpWidget(
            withTestSourcePresentation(
              MaterialApp(
                theme: ThemeData(platform: platform),
                localizationsDelegates: hazukiLocalizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: Builder(
                  builder: (context) => Scaffold(
                    body: TextButton(
                      onPressed: () => Navigator.of(context).push<void>(
                        buildComicDetailDestinationRoute(
                          context,
                          (_) => SearchPage(
                            taskControl: FakeSourceTaskControl(),
                            sourceService: source,
                            historyService: history,
                            initialKeyword: 'Action',
                            comicDetailPageBuilder: (_, _) => const SizedBox(),
                          ),
                        ),
                      ),
                      child: const Text('Action tag'),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Action tag'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 1));
          final route = ModalRoute.of(tester.element(find.byType(SearchPage)))!;
          await tester.pump(route.transitionDuration ~/ 2);
          expect(route.animation!.isCompleted, isFalse);
          expect(searchCalls, 1);
          expect(find.text('Action comic'), findsNothing);
          expect(find.byKey(const ValueKey('search-loading')), findsOneWidget);

          await tester.pump(route.transitionDuration ~/ 2);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 80));
          expect(route.animation!.isCompleted, isTrue);
          expect(searchCalls, 1);
          final opacityFinder = find.byKey(
            ValueKey(
              'search-${layout == 'list' ? 'list' : 'grid'}-entry-opacity-jm-1',
            ),
          );
          expect(
            tester.widget<Opacity>(opacityFinder).opacity,
            inExclusiveRange(0, 1),
          );
          await tester.pump(const Duration(milliseconds: 600));
          expect(tester.widget<Opacity>(opacityFinder).opacity, 1);
          expect(searchCalls, 1);
          verify(
            () => source.searchComics(
              taskOrigin: any<SourceTaskOrigin?>(named: 'taskOrigin'),
              keyword: any(named: 'keyword'),
              page: any(named: 'page'),
              order: any(named: 'order'),
              sourceKey: any(named: 'sourceKey'),
            ),
          ).called(1);
          verify(() => history.add('Action')).called(1);
          expect(tester.takeException(), isNull);

          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(milliseconds: 500));
        },
      );
    }
  }

  testWidgets('disposing during tag navigation cancels the initial search', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final source = _Source();
    final history = _History();
    final response = Completer<SearchComicsResult>();
    var searchCalls = 0;
    when(() => source.activeSourceKey).thenReturn('jm');
    when(
      () => source.allowedSources,
    ).thenReturn([hazukiAllowedSourceCatalog.first]);
    when(() => source.supportsDirectComicId).thenReturn(false);
    when(() => source.runtimeState).thenReturn(const SourceRuntimeState.idle());
    when(() => source.directComicIdRulesForSource(any())).thenReturn(null);
    when(() => history.add(any())).thenAnswer((_) async {});
    when(
      () => source.searchComics(
        taskOrigin: any<SourceTaskOrigin?>(named: 'taskOrigin'),
        keyword: any(named: 'keyword'),
        page: any(named: 'page'),
        order: any(named: 'order'),
        sourceKey: any(named: 'sourceKey'),
      ),
    ).thenAnswer((_) {
      searchCalls++;
      return response.future;
    });
    await tester.pumpWidget(
      withTestSourcePresentation(
        MaterialApp(
          localizationsDelegates: hazukiLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                buildComicDetailDestinationRoute(
                  context,
                  (_) => SearchPage(
                    taskControl: FakeSourceTaskControl(),
                    sourceService: source,
                    historyService: history,
                    initialKeyword: 'Action',
                    comicDetailPageBuilder: (_, _) => const SizedBox(),
                  ),
                ),
              ),
              child: const Text('Action tag'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Action tag'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    final route = ModalRoute.of(tester.element(find.byType(SearchPage)))!;
    await tester.pump(const Duration(milliseconds: 100));
    expect(route.animation!.isCompleted, isFalse);
    expect(searchCalls, 1);
    expect(find.byKey(const ValueKey('search-loading')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    response.complete(
      const SearchComicsResult(
        comics: [
          ExploreComic(
            id: '1',
            title: 'Action comic',
            subTitle: '',
            cover: '',
            sourceKey: 'jm',
          ),
        ],
        maxPage: 1,
      ),
    );
    await tester.pump(const Duration(seconds: 1));

    expect(searchCalls, 1);
    verify(
      () => source.searchComics(
        taskOrigin: any<SourceTaskOrigin?>(named: 'taskOrigin'),
        keyword: any(named: 'keyword'),
        page: any(named: 'page'),
        order: any(named: 'order'),
        sourceKey: any(named: 'sourceKey'),
      ),
    ).called(1);
    verifyNever(() => history.add(any()));
    expect(tester.takeException(), isNull);
  });

  for (final aggregate in [false, true]) {
    testWidgets(
      '${aggregate ? 'aggregate' : 'single-source'} keyword search stays loading '
      'from the first frame through history recording',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          hazukiAggregateSearchEnabledPreferenceKey: aggregate,
        });
        final source = _Source();
        final history = _History();
        final historyRecorded = Completer<void>();
        final response = Completer<SearchComicsResult>();
        when(() => source.activeSourceKey).thenReturn('jm');
        when(
          () => source.allowedSources,
        ).thenReturn([hazukiAllowedSourceCatalog.first]);
        when(() => source.supportsDirectComicId).thenReturn(false);
        when(
          () => source.runtimeState,
        ).thenReturn(const SourceRuntimeState.idle());
        when(() => source.directComicIdRulesForSource(any())).thenReturn(null);
        when(
          () => history.add('Action'),
        ).thenAnswer((_) => historyRecorded.future);
        when(
          () => source.searchComics(
            taskOrigin: any<SourceTaskOrigin?>(named: 'taskOrigin'),
            keyword: any(named: 'keyword'),
            page: any(named: 'page'),
            order: any(named: 'order'),
            sourceKey: any(named: 'sourceKey'),
          ),
        ).thenAnswer((_) => response.future);

        await tester.pumpWidget(
          withTestSourcePresentation(
            MaterialApp(
              localizationsDelegates: hazukiLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: SearchPage(
                taskControl: FakeSourceTaskControl(),
                sourceService: source,
                historyService: history,
                initialKeyword: '  Action  ',
                comicDetailPageBuilder: (_, _) => const SizedBox(),
              ),
            ),
          ),
        );

        expect(find.byKey(const ValueKey('search-idle')), findsNothing);
        expect(find.byKey(const ValueKey('search-loading')), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 600));

        verify(() => history.add('Action')).called(1);
        expect(find.byKey(const ValueKey('search-idle')), findsNothing);
        expect(find.byKey(const ValueKey('search-loading')), findsOneWidget);
        verifyNever(
          () => source.searchComics(
            taskOrigin: any<SourceTaskOrigin?>(named: 'taskOrigin'),
            keyword: any(named: 'keyword'),
            page: any(named: 'page'),
            order: any(named: 'order'),
            sourceKey: any(named: 'sourceKey'),
          ),
        );

        historyRecorded.complete();
        await tester.pump();

        verify(
          () => source.searchComics(
            taskOrigin: any<SourceTaskOrigin?>(named: 'taskOrigin'),
            keyword: 'Action',
            page: 1,
            order: 'mr',
            sourceKey: aggregate ? 'jm' : '',
          ),
        ).called(1);
        expect(find.byKey(const ValueKey('search-idle')), findsNothing);
        expect(
          find.byKey(ValueKey(aggregate ? 'loading' : 'search-loading')),
          findsOneWidget,
        );

        response.complete(
          const SearchComicsResult(
            comics: [
              ExploreComic(
                id: '1',
                title: 'Action comic',
                subTitle: '',
                cover: '',
                sourceKey: 'jm',
              ),
            ],
            maxPage: 1,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('Action comic'), findsOneWidget);
        expect(find.byKey(const ValueKey('search-idle')), findsNothing);
        expect(find.byKey(const ValueKey('search-loading')), findsNothing);
        expect(find.byKey(const ValueKey('loading')), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 500));
      },
    );
  }

  for (final layout in ['list', 'grid3']) {
    testWidgets(
      'slow $layout tag search keeps loading after the transition until response',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          hazukiSearchComicLayoutPreferenceKey: layout,
        });
        final source = _Source();
        final history = _History();
        final response = Completer<SearchComicsResult>();
        var searchCalls = 0;
        when(() => source.activeSourceKey).thenReturn('jm');
        when(
          () => source.allowedSources,
        ).thenReturn([hazukiAllowedSourceCatalog.first]);
        when(() => source.supportsDirectComicId).thenReturn(false);
        when(
          () => source.runtimeState,
        ).thenReturn(const SourceRuntimeState.idle());
        when(() => source.directComicIdRulesForSource(any())).thenReturn(null);
        when(() => history.add('Action')).thenAnswer((_) async {});
        when(
          () => source.searchComics(
            taskOrigin: any<SourceTaskOrigin?>(named: 'taskOrigin'),
            keyword: any(named: 'keyword'),
            page: any(named: 'page'),
            order: any(named: 'order'),
            sourceKey: any(named: 'sourceKey'),
          ),
        ).thenAnswer((_) {
          searchCalls++;
          return response.future;
        });
        await tester.pumpWidget(
          withTestSourcePresentation(
            MaterialApp(
              localizationsDelegates: hazukiLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.of(context).push<void>(
                      buildComicDetailDestinationRoute(
                        context,
                        (_) => SearchPage(
                          taskControl: FakeSourceTaskControl(),
                          sourceService: source,
                          historyService: history,
                          initialKeyword: 'Action',
                          comicDetailPageBuilder: (_, _) => const SizedBox(),
                        ),
                      ),
                    ),
                    child: const Text('Action tag'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Action tag'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1));
        final route = ModalRoute.of(tester.element(find.byType(SearchPage)))!;
        await tester.pump(route.transitionDuration ~/ 2);
        expect(route.animation!.isCompleted, isFalse);
        expect(searchCalls, 1);
        expect(find.text('Action comic'), findsNothing);
        expect(find.byKey(const ValueKey('search-loading')), findsOneWidget);

        await tester.pump(route.transitionDuration ~/ 2);
        await tester.pump();
        expect(route.animation!.isCompleted, isTrue);
        expect(searchCalls, 1);
        expect(find.text('Action comic'), findsNothing);
        expect(find.byKey(const ValueKey('search-loading')), findsOneWidget);

        response.complete(
          const SearchComicsResult(
            comics: [
              ExploreComic(
                id: '1',
                title: 'Action comic',
                subTitle: '',
                cover: '',
                sourceKey: 'jm',
              ),
            ],
            maxPage: 1,
          ),
        );
        await tester.pump();
        expect(find.text('Action comic'), findsOneWidget);
        final opacityFinder = find.byKey(
          ValueKey(
            'search-${layout == 'list' ? 'list' : 'grid'}-entry-opacity-jm-1',
          ),
        );
        await tester.pump(const Duration(milliseconds: 80));
        expect(
          tester.widget<Opacity>(opacityFinder).opacity,
          inExclusiveRange(0, 1),
        );
        await tester.pump(const Duration(milliseconds: 600));
        expect(tester.widget<Opacity>(opacityFinder).opacity, 1);
        expect(searchCalls, 1);
        verify(
          () => source.searchComics(
            taskOrigin: any<SourceTaskOrigin?>(named: 'taskOrigin'),
            keyword: any(named: 'keyword'),
            page: any(named: 'page'),
            order: any(named: 'order'),
            sourceKey: any(named: 'sourceKey'),
          ),
        ).called(1);
        verify(() => history.add('Action')).called(1);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 500));
      },
    );
  }

  for (final aggregate in [false, true]) {
    testWidgets(
      '${aggregate ? 'aggregate' : 'single-source'} search from the normal '
      'entry requests during the route transition and reveals after it',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          hazukiAggregateSearchEnabledPreferenceKey: aggregate,
        });
        final source = _Source();
        final history = _History();
        var searchCalls = 0;
        when(() => source.activeSourceKey).thenReturn('jm');
        when(
          () => source.allowedSources,
        ).thenReturn([hazukiAllowedSourceCatalog.first]);
        when(() => source.supportsDirectComicId).thenReturn(false);
        when(
          () => source.runtimeState,
        ).thenReturn(const SourceRuntimeState.idle());
        when(() => source.directComicIdRulesForSource(any())).thenReturn(null);
        when(() => history.cachedHistory).thenReturn(const <String>[]);
        when(() => history.load()).thenAnswer((_) async => const <String>[]);
        when(() => history.add('Action')).thenAnswer((_) async {});
        when(
          () => source.searchComics(
            taskOrigin: any<SourceTaskOrigin?>(named: 'taskOrigin'),
            keyword: any(named: 'keyword'),
            page: any(named: 'page'),
            order: any(named: 'order'),
            sourceKey: any(named: 'sourceKey'),
          ),
        ).thenAnswer((_) async {
          searchCalls++;
          return const SearchComicsResult(
            comics: [
              ExploreComic(
                id: '1',
                title: 'Action comic',
                subTitle: '',
                cover: '',
                sourceKey: 'jm',
              ),
            ],
            maxPage: 1,
          );
        });
        await tester.pumpWidget(
          withTestSourcePresentation(
            MaterialApp(
              localizationsDelegates: hazukiLocalizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: SearchEntryPage(
                taskControl: FakeSourceTaskControl(),
                sourceService: source,
                historyService: history,
                comicCoverHeroTagBuilder: comicCoverHeroTag,
                comicDetailPageBuilder: (_, _) => const SizedBox(),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey('search-entry-app-bar-search-bar')),
            matching: find.byType(EditableText),
          ),
          'Action',
        );
        await tester.pump();
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1));
        expect(find.byType(SearchResultsPage), findsOneWidget);
        final route = ModalRoute.of(
          tester.element(find.byType(SearchResultsPage)),
        )!;
        await tester.pump(route.transitionDuration ~/ 2);
        expect(route.animation!.isCompleted, isFalse);
        expect(searchCalls, 1);
        expect(find.text('Action comic'), findsNothing);
        expect(find.byKey(const ValueKey('search-loading')), findsOneWidget);

        await tester.pump(route.transitionDuration ~/ 2);
        await tester.pump();
        expect(route.animation!.isCompleted, isTrue);
        expect(searchCalls, 1);
        expect(find.text('Action comic'), findsOneWidget);
        final opacityFinder = find.byKey(
          const ValueKey('search-list-entry-opacity-jm-1'),
        );
        if (!aggregate) {
          await tester.pump(const Duration(milliseconds: 80));
          expect(
            tester.widget<Opacity>(opacityFinder).opacity,
            inExclusiveRange(0, 1),
          );
        }
        await tester.pump(const Duration(milliseconds: 600));
        if (!aggregate) {
          expect(tester.widget<Opacity>(opacityFinder).opacity, 1);
        }
        expect(searchCalls, 1);
        verify(
          () => source.searchComics(
            taskOrigin: any<SourceTaskOrigin?>(named: 'taskOrigin'),
            keyword: 'Action',
            page: 1,
            order: 'mr',
            sourceKey: aggregate ? 'jm' : '',
          ),
        ).called(1);
        verify(() => history.add('Action')).called(1);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 500));
      },
    );
  }
}
