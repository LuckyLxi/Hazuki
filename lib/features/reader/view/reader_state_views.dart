import 'package:material_ui/material_ui.dart';
import 'package:hazuki/shared/reading/reader_background.dart';
import 'package:hazuki/widgets/widgets.dart';

/// 手动背景按画布亮度生成状态页主题；跟随主题时保留原始主题。
ThemeData _resolveCanvasTheme(ThemeData theme, ReaderBackground background) {
  if (background == ReaderBackground.theme) {
    return theme;
  }
  final surface = background.resolve(theme.colorScheme.surface);
  final isDark =
      ThemeData.estimateBrightnessForColor(surface) == Brightness.dark;
  final foreground = isDark ? Colors.white : Colors.black;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: theme.colorScheme.primary,
        brightness: isDark ? Brightness.dark : Brightness.light,
      ).copyWith(
        surface: surface,
        onSurface: foreground,
        onSurfaceVariant: foreground.withValues(alpha: 0.78),
      );
  return theme.copyWith(colorScheme: scheme);
}

Color _resolveCanvasForeground(ThemeData theme, ReaderBackground background) {
  if (background == ReaderBackground.theme) {
    return theme.colorScheme.onSurfaceVariant;
  }
  final surface = background.resolve(theme.colorScheme.surface);
  return ThemeData.estimateBrightnessForColor(surface) == Brightness.dark
      ? Colors.white
      : Colors.black;
}

class ReaderStateScaffold extends StatelessWidget {
  const ReaderStateScaffold({
    super.key,
    required this.theme,
    this.background = ReaderBackground.theme,
    required this.child,
  });

  final ThemeData theme;
  final ReaderBackground background;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedTheme(
      data: _resolveCanvasTheme(theme, background),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      child: Scaffold(
        backgroundColor: background.resolve(theme.colorScheme.surface),
        body: child,
      ),
    );
  }
}

class ReaderLoadingStateView extends StatelessWidget {
  const ReaderLoadingStateView({
    super.key,
    required this.theme,
    this.background = ReaderBackground.theme,
  });

  final ThemeData theme;
  final ReaderBackground background;

  @override
  Widget build(BuildContext context) {
    return ReaderStateScaffold(
      theme: theme,
      background: background,
      child: const Center(child: HazukiMangaPanelsLoadingIndicator(size: 136)),
    );
  }
}

class ReaderErrorStateView extends StatelessWidget {
  const ReaderErrorStateView({
    super.key,
    required this.theme,
    this.background = ReaderBackground.theme,
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  final ThemeData theme;
  final ReaderBackground background;
  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ReaderStateScaffold(
      theme: theme,
      background: background,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                message,
                style: TextStyle(
                  color: _resolveCanvasForeground(theme, background),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton(onPressed: onRetry, child: Text(retryLabel)),
            ],
          ),
        ),
      ),
    );
  }
}

class ReaderEmptyStateView extends StatelessWidget {
  const ReaderEmptyStateView({
    super.key,
    required this.theme,
    this.background = ReaderBackground.theme,
    required this.message,
  });

  final ThemeData theme;
  final ReaderBackground background;
  final String message;

  @override
  Widget build(BuildContext context) {
    return ReaderStateScaffold(
      theme: theme,
      background: background,
      child: Center(
        child: Text(
          message,
          style: TextStyle(color: _resolveCanvasForeground(theme, background)),
        ),
      ),
    );
  }
}
