import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';

void main() {
  test('reader_settings_defaults_match_spec', () {
    const s = ReaderSettings.defaults;
    expect(s.theme, ReaderTheme.system);
    expect(s.font, ReaderFont.literata);
    expect(s.fontSize, 18);
    expect(s.lineHeight, 1.5);
    expect(s.margin, ReaderMargin.medium);
    expect(s.justify, isTrue);
    expect(s.hyphenate, isTrue);
  });

  test('reader_settings_sanitized_clamps_bounds', () {
    const low = ReaderSettings(fontSize: 5, lineHeight: 0.5);
    expect(low.sanitized().fontSize, ReaderSettings.minFontSize);
    expect(low.sanitized().lineHeight, ReaderSettings.minLineHeight);

    const high = ReaderSettings(fontSize: 99, lineHeight: 3.14);
    expect(high.sanitized().fontSize, ReaderSettings.maxFontSize);
    expect(high.sanitized().lineHeight, ReaderSettings.maxLineHeight);

    const drift = ReaderSettings(lineHeight: 1.5000000000000002);
    expect(drift.sanitized().lineHeight, 1.5);

    const nan = ReaderSettings(lineHeight: double.nan);
    expect(nan.sanitized().lineHeight, ReaderSettings.defaults.lineHeight);
  });
}
