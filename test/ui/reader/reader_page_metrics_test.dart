import 'dart:ui' show Brightness;

import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';
import 'package:fusionreflow/ui/core/theme/app_text_theme.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/reader/reader_page_metrics.dart';

void main() {
  group('ReaderPageMetrics.of', () {
    test('small phone', () {
      final m = ReaderPageMetrics.of(360);
      expect((m.fontSize, m.line, m.margin), (17, 26, 20));
    });

    test('compact phone', () {
      final m = ReaderPageMetrics.of(390);
      expect((m.fontSize, m.line, m.margin), (18, 28, 24));
    });

    test('phone in landscape follows the window width', () {
      final m = ReaderPageMetrics.of(844);
      expect((m.fontSize, m.line), (21, 32));
      // The text column is 560 wide, centered.
      expect(m.margin, (844 - 560) / 2);
    });

    test('tablet and a narrow medium window', () {
      expect(ReaderPageMetrics.of(1280).margin, (1280 - 560) / 2);
      final medium = ReaderPageMetrics.of(600);
      expect(medium.fontSize, 21);
      expect(medium.margin, 24);
    });
  });

  test('style carries sizes and palette colors', () {
    final style = ReaderPageMetrics.of(390).style(ReaderPalette.dark);

    expect(style.fontSize, 18);
    expect(style.line, closeTo(28, 1e-9));
    expect(style.padding.left, 24);
    expect(style.padding.right, 24);
    expect(style.justify, isTrue);
    expect(style.textColor, ReaderPalette.dark.pageText);
    expect(style.mutedColor, ReaderPalette.dark.onSurfaceVariant);
    expect(style.accentColor, ReaderPalette.dark.accent);
    expect(style.fontFamily, 'Literata');
    expect(style.codeFontFamily, 'JetBrainsMono');
  });

  test('header grows with the top inset', () {
    expect(readerHeaderHeightFor(0), 64);
    expect(readerHeaderHeightFor(20), 64); // fits the 30 above
    expect(readerHeaderHeightFor(90), 132);
    expect(readerHeaderTopFor(90), 98);
  });

  test('flow_style_of_maps_settings_and_tablet_column_cap', () {
    const narrowSettings = ReaderSettings(
      font: ReaderFont.system,
      fontSize: 22,
      lineHeight: 1.7,
      margin: ReaderMargin.narrow,
      justify: false,
      hyphenate: false,
    );
    final phoneStyle = flowStyleOf(narrowSettings, 390, ReaderPalette.sepia);
    expect(phoneStyle.fontFamily, '');
    expect(phoneStyle.codeFontFamily, AppFonts.code);
    expect(phoneStyle.fontSize, 22);
    expect(phoneStyle.lineHeight, 1.7);
    expect(phoneStyle.padding.horizontal, 32);
    expect(phoneStyle.justify, isFalse);
    expect(phoneStyle.hyphenate, isFalse);
    expect(phoneStyle.textColor, ReaderPalette.sepia.pageText);
    expect(phoneStyle.mutedColor, ReaderPalette.sepia.onSurfaceVariant);
    expect(phoneStyle.accentColor, ReaderPalette.sepia.accent);

    final tabletStyle = flowStyleOf(narrowSettings, 1000, ReaderPalette.sepia);
    expect(tabletStyle.padding.left, (1000 - 560) / 2);
    expect(tabletStyle.padding.right, (1000 - 560) / 2);

    const wideMargin = ReaderSettings(margin: ReaderMargin.wide);
    expect(flowStyleOf(wideMargin, 390, ReaderPalette.light).padding.left, 36);
    expect(
      flowStyleOf(
        const ReaderSettings(font: ReaderFont.ptSerif),
        390,
        ReaderPalette.light,
      ).fontFamily,
      AppFonts.ptSerif,
    );
    expect(
      flowStyleOf(
        const ReaderSettings(font: ReaderFont.ptSans),
        390,
        ReaderPalette.light,
      ).fontFamily,
      AppFonts.ptSans,
    );
    expect(
      flowStyleOf(
        ReaderSettings.defaults,
        390,
        ReaderPalette.resolve(ReaderTheme.system, Brightness.light),
      ).fontFamily,
      AppFonts.book,
    );
  });
}
