import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('separating tab action matches the general union shader',
      (tester) async {
    await tester.runAsync(() async {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/liquid_glass_geometry_blended.frag',
      );
      final pair = await ui.FragmentProgram.fromAsset(
          'shaders/liquid_glass_geometry_pair.frag');
      for (final dpr in [1.0, 3.0, 3.5]) {
        for (final (x, size, blend) in [
          (0.0, 0.0, 0.0),
          (174.5, 12.0, 10.0),
          (211.0, 45.0, 0.0),
          (224.0, 51.0, 38.0),
          (257.0, 58.0, 10.0)
        ]) {
          Future<Uint8List> render(ui.FragmentProgram source, int count) async {
            final shader = source.fragmentShader();
            final values = <double>[
              296.0 * dpr,
              68.0 * dpr,
              1.24,
              0,
              32.0 * dpr,
              blend * dpr,
              count.toDouble(),
              dpr,
              for (final (cx, w, h) in [
                (112.0, 216.0, 58.0),
                (x, size, size),
                // A distant third shape selects the general path without
                // changing either of the two nearest shapes in this image.
                (2000.0, 10.0, 10.0),
              ]) ...[
                3,
                cx * dpr,
                34.0 * dpr,
                w * dpr,
                h * dpr,
                if (count == 1) ...[18 * dpr, 18 * dpr] else ...[9999, 9999]
              ],
            ];
            for (var i = 0; i < 120; i++) {
              shader.setFloat(i, i < values.length ? values[i] : 0);
            }
            shader.setFloat(120, 1);
            final recorder = ui.PictureRecorder();
            ui.Canvas(recorder).drawRect(
                ui.Rect.fromLTWH(0, 0, values[0], values[1]),
                ui.Paint()..shader = shader);
            final picture = recorder.endRecording();
            final image =
                await picture.toImage((296 * dpr).round(), (68 * dpr).round());
            try {
              return (await image.toByteData())!.buffer.asUint8List();
            } finally {
              image.dispose();
              picture.dispose();
              shader.dispose();
            }
          }

          if (size == 0) {
            expect(await render(pair, 1), await render(program, 1),
                reason: 'single rounded surface at DPR $dpr');
            continue;
          }
          final reference = await render(program, 3);
          for (final source in [program, pair]) {
            expect(await render(source, 2), reference,
                reason: 'DPR $dpr, center $x');
          }
        }
      }
    });
  });
}
