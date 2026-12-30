import 'package:freezed_annotation/freezed_annotation.dart';

part 'reader_settings.freezed.dart';

/// Палитра экрана чтения.
enum ReaderTheme { system, light, sepia, dark, black }

/// Шрифт основного текста книги.
enum ReaderFont { literata, ptSerif, ptSans, system }

/// Пресет боковых полей страницы.
enum ReaderMargin { narrow, medium, wide }

/// Настройки отображения текста и темы на экране чтения.
@freezed
sealed class ReaderSettings with _$ReaderSettings {
  const factory({
    @Default(ReaderTheme.system) ReaderTheme theme,
    @Default(ReaderFont.literata) ReaderFont font,
    @Default(18) int fontSize,
    @Default(1.5) double lineHeight,
    @Default(ReaderMargin.medium) ReaderMargin margin,
    @Default(true) bool justify,
    @Default(true) bool hyphenate,
  }) = _ReaderSettings;

  const new _();

  static const int minFontSize = 12;
  static const int maxFontSize = 32;
  static const double minLineHeight = 1.1;
  static const double maxLineHeight = 2.2;
  static const double lineHeightStep = 0.1;
  static const double _epsilon = 1e-6;

  static const ReaderSettings defaults = ReaderSettings();

  /// Whether [fontSize] can be decreased further.
  bool get canDecreaseFontSize => fontSize > minFontSize;

  /// Whether [fontSize] can be increased further.
  bool get canIncreaseFontSize => fontSize < maxFontSize;

  /// Whether [lineHeight] can be decreased further.
  bool get canDecreaseLineHeight => lineHeight > minLineHeight + _epsilon;

  /// Whether [lineHeight] can be increased further.
  bool get canIncreaseLineHeight => lineHeight < maxLineHeight - _epsilon;

  /// Возвращает копию с зажатыми в допустимые границы значениями
  /// (округление [lineHeight] до десятых).
  ReaderSettings sanitized() {
    final safeFontSize = fontSize.clamp(minFontSize, maxFontSize);
    final rawLineHeight = lineHeight.isFinite
        ? lineHeight
        : defaults.lineHeight;
    final roundedLineHeight = (rawLineHeight * 10).round() / 10;
    final safeLineHeight = roundedLineHeight.clamp(
      minLineHeight,
      maxLineHeight,
    );
    return copyWith(fontSize: safeFontSize, lineHeight: safeLineHeight);
  }
}
