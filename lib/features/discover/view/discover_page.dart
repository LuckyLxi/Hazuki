import 'dart:async';
import 'package:hazuki/l10n/l10n.dart';

import 'package:material_ui/material_ui.dart';

import 'package:hazuki/l10n/app_localizations.dart';
import 'package:hazuki/shared/appearance/appearance_settings.dart';
import 'package:hazuki/services/announcements/announcement.dart';
import 'package:hazuki/services/announcements/announcement_controller.dart';
import 'package:hazuki/services/discover_daily_recommendation_service.dart';
import 'package:hazuki/services/source/source_capabilities.dart';
import 'package:hazuki/shared/navigation_tags.dart';
import 'package:hazuki/shared/discover_back_to_top_notification.dart';
import 'package:hazuki/shared/liquid_glass_support.dart';

import 'package:flutter/foundation.dart';
import 'package:hazuki/services/read_history_service.dart';
import 'package:hazuki/services/reading_progress_service.dart';
import 'package:hazuki/shared/source_presentation.dart';

import '../state/discover_continue_reading_controller.dart';
import '../state/discover_page_controller.dart';
import 'discover_continue_reading_card.dart';
import 'discover_announcement_card.dart';
import 'discover_daily_recommendation_carousel.dart';
import 'discover_daily_recommendation_carousel_widgets.dart';
import 'discover_page_body.dart';
import 'discover_page_sections.dart';
import 'discover_section_page_widgets.dart';

class DiscoverPage extends StatefulWidget {
  final SourceTaskControlGateway taskControl;
  const DiscoverPage({
    required this.taskControl,
    super.key,
    required this.sourceService,
    required this.recommendationSource,
    required this.recommendationService,
    this.announcementService,
    this.onAnnouncementTap,
    required this.comicDetailPageBuilder,
    this.usePinnedSearchInAppBar = false,
    this.dailyRecommendationState =
        const DiscoverDailyRecommendationState.disabled(),
    this.discoverSectionLayout = DiscoverSectionLayout.horizontal,
    this.onSearchMorphProgressChanged,
    this.onSearchTap,
    this.searchPageBuilder,
    this.onRequestLogin,
    this.pluginPageBuilder,
    this.allowInitialLoad = true,
    this.hideLoadingUntilInitialLoadAllowed = false,
    this.comicCoverHeroTagBuilder = comicCoverHeroTag,
    this.readHistoryService,
    this.readingProgressService,
  });

  final SourceDiscoverGateway sourceService;
  final WidgetBuilder? pluginPageBuilder;
  final SourceRecommendationGateway recommendationSource;
  final DiscoverDailyRecommendationService recommendationService;
  final AnnouncementController? announcementService;
  final Future<void> Function(
    BuildContext context,
    Announcement announcement,
    VoidCallback onMorphLanding,
  )?
  onAnnouncementTap;
  final ComicDetailPageBuilder comicDetailPageBuilder;
  final bool usePinnedSearchInAppBar;
  final DiscoverDailyRecommendationState dailyRecommendationState;
  final DiscoverSectionLayout discoverSectionLayout;
  final ValueChanged<double>? onSearchMorphProgressChanged;
  final VoidCallback? onSearchTap;
  final WidgetBuilder? searchPageBuilder;
  final Future<void> Function()? onRequestLogin;
  final bool allowInitialLoad;
  final bool hideLoadingUntilInitialLoadAllowed;
  final ComicHeroTagBuilder comicCoverHeroTagBuilder;

  /// 两者都提供时，Windows 端在每日推荐右侧显示“继续阅读”卡。
  final ReadHistoryService? readHistoryService;
  final ReadingProgressService? readingProgressService;

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  static const _searchMorphDistance = kToolbarHeight;

  late final DiscoverPageController _controller;
  DiscoverContinueReadingController? _continueReading;
  final ScrollController _scrollController = ScrollController();

  // 继续阅读卡的宽度与轮播卡最大宽度一致，内容区过窄时不显示。
  static const _continueReadingCardWidth = 300.0;
  static const _continueReadingCardHeight = 213.0;
  static const _continueReadingMinWidth = 900.0;
  double _searchMorphProgress = 0;
  bool _showBackToTop = false;

  bool get _backToTopVisible =>
      widget.discoverSectionLayout != DiscoverSectionLayout.horizontal &&
      _showBackToTop;

  void _notifyBackToTop() {
    DiscoverBackToTopNotification(
      visible: _backToTopVisible,
      onPressed: _scrollToTop,
    ).dispatch(context);
  }

  Future<void> _scrollToTop() async {
    if (!_scrollController.hasClients) return;
    await _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void initState() {
    super.initState();
    widget.announcementService?.addListener(_handleAnnouncementChanged);
    _controller = DiscoverPageController(
      sourceUiService: SourcePresentationScope.uiOf(context),
      sourceService: widget.sourceService,
      // 源切换时后台触发刷新，重新加载当前源的发现页数据
      onSourceSwitched: () {
        if (mounted) {
          unawaited(_triggerRefresh());
        }
      },
      taskControl: widget.taskControl,
    );
    final readHistory = widget.readHistoryService;
    final readingProgress = widget.readingProgressService;
    if (defaultTargetPlatform == TargetPlatform.windows &&
        readHistory != null &&
        readingProgress != null) {
      _continueReading = DiscoverContinueReadingController(
        readHistoryService: readHistory,
        readingProgressService: readingProgress,
        activeSourceKey: () => widget.sourceService.activeSourceKey,
        sourceChanges: widget.sourceService,
      );
      unawaited(_continueReading!.load());
    }
    _scrollController.addListener(_handleScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onSearchMorphProgressChanged?.call(_effectiveSearchMorphProgress);
      _notifyBackToTop();
    });
    if (widget.allowInitialLoad) {
      unawaited(_triggerLoadInitial());
    }
  }

  @override
  void didUpdateWidget(covariant DiscoverPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.discoverSectionLayout != widget.discoverSectionLayout) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _notifyBackToTop();
      });
    }
    if (oldWidget.announcementService != widget.announcementService) {
      oldWidget.announcementService?.removeListener(_handleAnnouncementChanged);
      widget.announcementService?.addListener(_handleAnnouncementChanged);
    }
    if (oldWidget.onSearchMorphProgressChanged !=
        widget.onSearchMorphProgressChanged) {
      widget.onSearchMorphProgressChanged?.call(_effectiveSearchMorphProgress);
    }
    if (oldWidget.usePinnedSearchInAppBar != widget.usePinnedSearchInAppBar) {
      widget.onSearchMorphProgressChanged?.call(_effectiveSearchMorphProgress);
    }
    if (!oldWidget.allowInitialLoad &&
        widget.allowInitialLoad &&
        _controller.initialLoading) {
      unawaited(_triggerLoadInitial());
    }
  }

  @override
  void dispose() {
    widget.announcementService?.removeListener(_handleAnnouncementChanged);
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    _controller.dispose();
    _continueReading?.dispose();
    super.dispose();
  }

  void _handleAnnouncementChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _triggerLoadInitial() async {
    final strings = AppLocalizations.of(context)!;
    await _controller.loadInitial(
      timeoutMessage: strings.discoverLoadTimeout,
      loadFailedMessage: strings.discoverLoadFailed,
    );
  }

  Future<void> _triggerRefresh() async {
    final strings = AppLocalizations.of(context)!;
    await _controller.refresh(
      timeoutMessage: strings.discoverLoadTimeout,
      loadFailedMessage: strings.discoverLoadFailed,
    );
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final showBackToTop = _scrollController.position.pixels > 520;
    if (showBackToTop != _showBackToTop) {
      _showBackToTop = showBackToTop;
      if (!HazukiLiquidGlass.isAvailable) setState(() {});
      _notifyBackToTop();
    }
    if (widget.usePinnedSearchInAppBar) return;
    final pixels = _scrollController.position.pixels.clamp(
      0.0,
      double.infinity,
    );
    final progress = (pixels / _searchMorphDistance).clamp(0.0, 1.0);
    if ((progress - _searchMorphProgress).abs() < 0.001) return;
    setState(() {
      _searchMorphProgress = progress;
    });
    widget.onSearchMorphProgressChanged?.call(progress);
  }

  double get _effectiveSearchMorphProgress =>
      widget.usePinnedSearchInAppBar ? 1 : _searchMorphProgress;

  void _openSearch() {
    if (widget.onSearchTap != null) {
      widget.onSearchTap!.call();
      return;
    }
    final pageBuilder = widget.searchPageBuilder;
    if (pageBuilder == null) {
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: pageBuilder));
  }

  Future<void> _requestLogin() async {
    final requestLogin = widget.onRequestLogin;
    if (requestLogin == null) {
      return;
    }
    await requestLogin();
    if (!mounted || _controller.showLoginRequired) {
      return;
    }
    if (_controller.sections.isEmpty) {
      await _triggerRefresh();
    }
  }

  // 开启推荐即占住轮播区域，数据未就绪时由占位组件填充
  bool get _showRecommendationCarousel =>
      widget.usePinnedSearchInAppBar && widget.dailyRecommendationState.enabled;

  int get _headerItemCount =>
      (widget.usePinnedSearchInAppBar ? 0 : 1) +
      (_showRecommendationCarousel ? 1 : 0) +
      (widget.announcementService == null ? 0 : 1);

  Widget _buildDailyRecommendationCarousel() {
    final state = widget.dailyRecommendationState;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(
        bottom: widget.announcementService?.latestDiscoverCard == null ? 20 : 8,
      ),
      child: _wrapWithContinueReading(
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: state.displayedRecommendations.isEmpty
              ? DiscoverDailyRecommendationCarouselPlaceholder(
                  key: ValueKey(
                    'discover_daily_recommendation_placeholder_${state.isLoading}',
                  ),
                  loading: state.isLoading,
                )
              : DiscoverDailyRecommendationCarousel(
                  key: const ValueKey('discover_daily_recommendation_carousel'),
                  displayedRecommendations: state.displayedRecommendations,
                  pendingRecommendations: state.pendingRecommendations,
                  isPendingReady: state.isPendingReady,
                  comicDetailPageBuilder: widget.comicDetailPageBuilder,
                  comicCoverHeroTagBuilder: widget.comicCoverHeroTagBuilder,
                  sourceService: widget.recommendationSource,
                  recommendationService: widget.recommendationService,
                ),
        ),
      ),
    );
  }

  // 轮播始终作为 Row 的首个子组件，继续阅读卡出现或消失时不重建轮播状态。
  Widget _wrapWithContinueReading(Widget carousel) {
    final continueReading = _continueReading;
    if (continueReading == null) return carousel;
    return ListenableBuilder(
      listenable: continueReading,
      child: carousel,
      builder: (context, child) => LayoutBuilder(
        builder: (context, constraints) {
          final entries = continueReading.entries;
          final showCard =
              entries.isNotEmpty &&
              constraints.maxWidth >= _continueReadingMinWidth;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: child!),
              if (showCard) ...[
                const SizedBox(width: 16),
                SizedBox(
                  width: _continueReadingCardWidth,
                  child: DiscoverContinueReadingCard(
                    entries: entries,
                    height: _continueReadingCardHeight,
                    comicDetailPageBuilder: widget.comicDetailPageBuilder,
                    comicCoverHeroTagBuilder: widget.comicCoverHeroTagBuilder,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeaderItem(BuildContext context, int index) {
    var currentIndex = index;
    if (!widget.usePinnedSearchInAppBar) {
      if (currentIndex == 0) {
        return DiscoverTopSearchBox(
          searchMorphProgress: _searchMorphProgress,
          onOpenSearch: _openSearch,
        );
      }
      currentIndex -= 1;
    }
    if (_showRecommendationCarousel && currentIndex == 0) {
      return _buildDailyRecommendationCarousel();
    }
    if (_showRecommendationCarousel) {
      currentIndex -= 1;
    }
    final service = widget.announcementService;
    if (service != null && currentIndex == 0) {
      return DiscoverAnnouncementAnimatedSlot(
        announcements: service.discoverCardAnnouncements,
        isRead: service.isRead,
        onHideCurrent: service.hideCardFromDiscover,
        onHideAll: service.hideAllCardsFromDiscover,
        onTap: widget.onAnnouncementTap == null
            ? null
            : (anchorContext, announcement, onMorphLanding) =>
                  widget.onAnnouncementTap!(
                    anchorContext,
                    announcement,
                    onMorphLanding,
                  ),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    if ((widget.sourceService.activeSourceKey?.isEmpty ?? true)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n(context).sourceInstallRequired,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.extension_outlined),
                label: Text(l10n(context).pluginsTitle),
                onPressed: widget.pluginPageBuilder == null
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: widget.pluginPageBuilder!,
                        ),
                      ),
              ),
            ],
          ),
        ),
      );
    }
    return Stack(
      children: [
        DiscoverPageBody(
          taskControl: widget.taskControl,
          controller: _controller,
          scrollController: _scrollController,
          headerItemCount: _headerItemCount,
          headerItemBuilder: _buildHeaderItem,
          onRefresh: _triggerRefresh,
          onLoginPressed: widget.onRequestLogin == null
              ? null
              : () {
                  unawaited(_requestLogin());
                },
          allowInitialLoad: widget.allowInitialLoad,
          hideLoadingUntilInitialLoadAllowed:
              widget.hideLoadingUntilInitialLoadAllowed,
          sectionLayout: widget.discoverSectionLayout,
          comicDetailPageBuilder: widget.comicDetailPageBuilder,
          comicCoverHeroTagBuilder: widget.comicCoverHeroTagBuilder,
          sourceService: widget.sourceService,
        ),
        if (!HazukiLiquidGlass.isAvailable)
          DiscoverSectionBackToTopButton(
            showBackToTop: _backToTopVisible,
            onPressed: _scrollToTop,
          ),
      ],
    );
  }
}
