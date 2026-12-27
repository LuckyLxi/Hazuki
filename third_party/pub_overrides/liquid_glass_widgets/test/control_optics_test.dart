import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:liquid_glass_widgets/src/engine/glass_face_optics.dart';

void main() {
  for (final preset in [
    LiquidGlassSettings.ios27Dark,
    LiquidGlassSettings.ios27Light,
  ]) {
    test('tall controls retain navigation optics for ${preset.glassColor}', () {
      final control = preset.copyWith(maxOpticalSize: 58);
      final bar = resolveGlassFaceOptics(preset, 58);
      final reader = resolveGlassFaceOptics(control, 124);
      expect(reader.faceMaxLuma, bar.faceMaxLuma);
      expect(reader.effectiveFrostOpacity, bar.effectiveFrostOpacity);
      expect(reader.bleedStrength, bar.bleedStrength);
      expect(reader.effectiveThickness, bar.effectiveThickness);
      expect(resolveEffectiveGlassThickness(control, 22),
          resolveEffectiveGlassThickness(preset, 22));
      expect(resolveGlassFaceOptics(preset, 200).effectiveFrostOpacity, 1);
      final picker =
          resolveGlassFaceOptics(control.copyWith(blur: 0, frost: 0), 310);
      expect(picker.effectiveFrostSigma, 0);
      expect(picker.faceMaxLuma, bar.faceMaxLuma);
    });
  }
}
