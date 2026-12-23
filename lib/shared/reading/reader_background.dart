import 'package:material_ui/material_ui.dart';

/// 阅读器背景选项；缺失或无效的持久化值回退到主题表面色。
enum ReaderBackground {
  theme,
  black,
  white,
  darkGrey,
  sepia;

  String get prefsValue => switch (this) {
    ReaderBackground.theme => 'theme',
    ReaderBackground.black => 'black',
    ReaderBackground.white => 'white',
    ReaderBackground.darkGrey => 'dark_grey',
    ReaderBackground.sepia => 'sepia',
  };

  Color resolve(Color surface) => switch (this) {
    ReaderBackground.theme => surface,
    ReaderBackground.black => const Color(0xFF000000),
    ReaderBackground.white => const Color(0xFFFFFFFF),
    ReaderBackground.darkGrey => const Color(0xFF212121),
    ReaderBackground.sepia => const Color(0xFFF5EBD7),
  };
}

ReaderBackground readerBackgroundFromRaw(String? raw) {
  return switch (raw) {
    'black' => ReaderBackground.black,
    'white' => ReaderBackground.white,
    'dark_grey' || 'darkGrey' => ReaderBackground.darkGrey,
    'sepia' => ReaderBackground.sepia,
    _ => ReaderBackground.theme,
  };
}
