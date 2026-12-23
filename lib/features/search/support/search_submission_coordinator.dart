import 'package:hazuki/services/source/source_capabilities.dart';
import 'package:hazuki/services/source/interaction/source_ui_scope.dart';
import 'package:hazuki/models/hazuki_models.dart';

import '../state/aggregate_search_results_controller.dart';
import '../state/search_results_controller.dart';
import 'search_contracts.dart';

/// Coordinates search decisions; the view owns focus and route presentation.
class SearchSubmissionCoordinator {
  SearchSubmissionCoordinator({
    required this.results,
    required this.sourceService,
    required this.aggregateResults,
    required this.recordHistory,
    required this.openComic,
    required this.isActive,
  });

  final SearchResultsController results;
  final SourceSearchGateway sourceService;
  final AggregateSearchResultsController aggregateResults;
  final Future<void> Function(String keyword) recordHistory;
  final Future<void> Function(ExploreComic comic) openComic;
  final bool Function() isActive;
  int _generation = 0;

  void invalidate() => _generation++;

  Future<void> submit({
    required String keyword,
    required bool aggregate,
    required String activeSourceKey,
    required SearchMessages messages,
    Future<void>? historyGate,
  }) async {
    final generation = ++_generation;
    results.stopPending(SourceTaskStopReason.superseded);
    aggregateResults.stopPending(SourceTaskStopReason.superseded);
    final matches = <({String sourceKey, String comicId})>[];
    final candidates = aggregate
        ? aggregateResults.sections.map((section) => section.source.key)
        : [activeSourceKey];
    for (final key in candidates) {
      final id = sourceService.directComicIdRulesForSource(key)?.match(keyword);
      if (id != null) matches.add((sourceKey: key, comicId: id));
    }
    final lookup = matches.length == 1 ? matches.single : null;
    final comicId = lookup?.comicId;
    final sourceKey = lookup?.sourceKey;
    final token = comicId == null
        ? null
        : results.prepareDirectIdLookup(keyword);
    bool currentSubmission() =>
        isActive() &&
        generation == _generation &&
        (sourceService.activeSourceKey ?? '') == activeSourceKey;
    bool current() =>
        currentSubmission() &&
        (token == null || results.isCurrentRequest(token));

    if (comicId != null) {
      try {
        final details = await results.loadComicById(
          comicId,
          sourceKey: sourceKey!,
        );
        if (!current()) return;
        final comic = ExploreComic(
          id: details.id,
          title: details.title.trim().isEmpty ? keyword.trim() : details.title,
          subTitle: details.subTitle,
          cover: details.cover,
          sourceKey: details.sourceKey,
        );
        if (historyGate != null) {
          await historyGate;
          if (!current()) return;
        }
        await recordHistory(keyword);
        if (!current()) return;
        await openComic(comic);
        if (current()) results.finishDirectIdLookup(token!);
        return;
      } catch (error) {
        if (isSourceTaskCancellation(error) || isSourceUiCancellation(error)) {
          results.finishDirectIdLookup(token!);
          return;
        }
        // Preserve keyword search fallback when direct lookup cannot be opened.
      }
    }
    if (!current()) return;
    if (historyGate == null) {
      await recordHistory(keyword);
      if (!current()) return;
    }
    if (token != null) results.finishDirectIdLookup(token);
    final search = aggregate
        ? aggregateResults.search(messages, keyword)
        : results.search(messages, keyword: keyword, page: 1);
    if (historyGate != null) {
      // A keyword fallback starts a new request within the same submission.
      await historyGate;
      if (currentSubmission()) await recordHistory(keyword);
    }
    await search;
  }
}
