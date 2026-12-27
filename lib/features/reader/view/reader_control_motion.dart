import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:hazuki/shared/liquid_glass_support.dart';

/// Refreshes surfaces that need their screen coordinates during paint.
class ReaderControlMotion extends SingleChildRenderObjectWidget {
  const ReaderControlMotion({
    super.key,
    required this.position,
    required super.child,
  });

  final Offset position;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderReaderControlMotion(position);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderReaderControlMotion).position = position;
  }
}

class _RenderReaderControlMotion extends RenderProxyBox {
  _RenderReaderControlMotion(this._position);

  Offset _position;

  set position(Offset value) {
    if (_position == value) return;
    _position = value;
    // Premium glass tracks translations in addToScene, including the frost
    // rows. Forcing paint here would redraw the controls before every composite.
    if (HazukiLiquidGlass.isAvailable &&
        HazukiLiquidGlass.navigationQuality == GlassQuality.premium) {
      return;
    }
    visitChildren(_repaintSurface);
  }

  void _repaintSurface(RenderObject child) {
    if (child.isRepaintBoundary) {
      child.markNeedsPaint();
    } else {
      child.visitChildren(_repaintSurface);
    }
  }
}

/// Matches AnimatedSlide while keeping the backdrop aligned with the controls.
class ReaderControlSlide extends StatelessWidget {
  const ReaderControlSlide({
    super.key,
    required this.offset,
    required this.duration,
    required this.curve,
    required this.child,
  });

  final Offset offset;
  final Duration duration;
  final Curve curve;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Offset>(
    tween: Tween<Offset>(begin: offset, end: offset),
    duration: duration,
    curve: curve,
    builder: (context, position, child) => FractionalTranslation(
      translation: position,
      child: ReaderControlMotion(position: position, child: child!),
    ),
    child: child,
  );
}
