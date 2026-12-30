import 'dart:math' as math;
import 'dart:ui' show DisplayFeatureType;

import 'package:flow_render/flow_render.dart';
import 'package:flutter/widgets.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';
import 'package:fusionreflow/ui/core/theme/app_text_theme.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/reader/reader_layout_snapshot.dart';
import 'package:fusionreflow/utils/window_size_class.dart';

/// Builds a [ReaderLayoutSnapshot] for the given [media], [brightness] and
/// [settings].
ReaderLayoutSnapshot readerLayoutSnapshotOf(
  MediaQueryData media,
  Brightness brightness, [
  ReaderSettings settings = ReaderSettings.defaults,
]) {
  final viewport = readerViewportOf(media.size, readerTopInsetOf(media));
  final palette = ReaderPalette.resolve(settings.theme, brightness);
  final style = flowStyleOf(settings, media.size.width, palette);
  return ReaderLayoutSnapshot(viewport: viewport, style: style);
}

/// Base side margin preset in dp.
double _marginPresetDp(ReaderMargin margin) => switch (margin) {
  ReaderMargin.narrow => 16,
  ReaderMargin.medium => 24,
  ReaderMargin.wide => 36,
};

/// Resolves [font] to the font family name expected by `flow_render`.
/// Empty string means system font (mapped to `null` inside `flow_render`).
String readerFontFamilyOf(ReaderFont font) => switch (font) {
  ReaderFont.literata => AppFonts.book,
  ReaderFont.ptSerif => AppFonts.ptSerif,
  ReaderFont.ptSans => AppFonts.ptSans,
  ReaderFont.system => '',
};

/// Вычисляет боковой отступ для окна шириной [width] с учётом выбранного
/// пресета [margin] и ограничения максимальной ширины колонки на широких
/// экранах (`_maxColumn = 560 dp`).
double readerMarginFor(double width, ReaderMargin margin) {
  final preset = _marginPresetDp(margin);
  if (windowSizeClassOf(width) == WindowSizeClass.compact) return preset;
  return math.max(preset, (width - _maxColumn) / 2);
}

/// Whether [a] and [b] produce the same page layout (ignoring colors).
bool isFlowLayoutEqual(FlowStyle a, FlowStyle b) =>
    a.fontFamily == b.fontFamily &&
    a.codeFontFamily == b.codeFontFamily &&
    a.fontSize == b.fontSize &&
    a.lineHeight == b.lineHeight &&
    a.padding == b.padding &&
    a.justify == b.justify &&
    a.hyphenate == b.hyphenate;

/// Строит [FlowStyle] из пользовательских [settings], ширины окна [width]
/// и разрешённой [palette].
FlowStyle flowStyleOf(
  ReaderSettings settings,
  double width,
  ReaderPalette palette,
) {
  final safe = settings.sanitized();
  return FlowStyle(
    fontFamily: readerFontFamilyOf(safe.font),
    codeFontFamily: AppFonts.code,
    fontSize: safe.fontSize.toDouble(),
    lineHeight: safe.lineHeight,
    padding: EdgeInsets.symmetric(
      horizontal: readerMarginFor(width, safe.margin),
    ),
    justify: safe.justify,
    hyphenate: safe.hyphenate,
    textColor: palette.pageText,
    mutedColor: palette.onSurfaceVariant,
    accentColor: palette.accent,
  );
}

/// Top inset (status bar / top display cutout) used by the reader header.
double readerTopInsetOf(MediaQueryData media) {
  final cutout = media.displayFeatures
      // Only a cutout on the top edge covers the header; a side one (the
      // phone turned) does not.
      .where((f) => f.type == DisplayFeatureType.cutout && f.bounds.top <= 0)
      .fold<double>(0, (m, f) => math.max(m, f.bounds.bottom));
  return math.max(math.max(media.padding.top, media.viewPadding.top), cutout);
}

/// Page text viewport inside an available [area] for the given [topInset].
Size readerViewportOf(Size area, double topInset) => Size(
  area.width,
  (area.height - readerHeaderHeightFor(topInset) - readerFooterHeight).clamp(
    1,
    double.infinity,
  ),
);

/// Height of the header (chapter title) above the page text.
const double readerHeaderHeight = 64;

/// Space above the header text.
const double readerHeaderTop = 30;

/// Space above the header text on a screen whose top [inset] (display cutout,
/// status bar) is covered: the title stays under it.
double readerHeaderTopFor(double inset) => math.max(readerHeaderTop, inset + 8);

/// Height of the header for the top [inset].
double readerHeaderHeightFor(double inset) =>
    readerHeaderTopFor(inset) + readerHeaderHeight - readerHeaderTop;

/// Height of the footer (chapter, page, percent) under the page text.
const double readerFooterHeight = 66;

/// Side margin of the header and the footer.
const double readerChromeMargin = 24;

/// Below this window width the page is set for a small phone, dp.
const double smallPhoneMaxWidth = 380;

/// Widest column of text on a wide window, dp.
const double _maxColumn = 560;

const double _minMargin = 24;

/// Page style of task 5.A: fixed sizes by the window width (settings come
/// with 6.1).
class ReaderPageMetrics {
  const new({required this.fontSize, required this.line, required this.margin});

  /// Metrics of a window [width] dp wide (the window, not the screen: split
  /// screen and a turned phone change it).
  // ignore: unnecessary_type_name_in_constructor
  factory ReaderPageMetrics.of(double width) {
    if (width < smallPhoneMaxWidth) {
      return const ReaderPageMetrics(fontSize: 17, line: 26, margin: 20);
    }
    return switch (windowSizeClassOf(width)) {
      WindowSizeClass.compact => const ReaderPageMetrics(
        fontSize: 18,
        line: 28,
        margin: 24,
      ),
      WindowSizeClass.medium || WindowSizeClass.expanded => ReaderPageMetrics(
        fontSize: 21,
        line: 32,
        margin: math.max(_minMargin, (width - _maxColumn) / 2),
      ),
    };
  }

  final double fontSize;

  /// Line height, dp.
  final double line;

  /// Left and right margin of the text, dp.
  final double margin;

  /// The render style with the colors of [palette].
  FlowStyle style(ReaderPalette palette) => FlowStyle(
    fontFamily: 'Literata',
    codeFontFamily: 'JetBrainsMono',
    fontSize: fontSize,
    lineHeight: line / fontSize,
    padding: EdgeInsets.symmetric(horizontal: margin),
    justify: true,
    textColor: palette.pageText,
    mutedColor: palette.onSurfaceVariant,
    accentColor: palette.accent,
  );
}
