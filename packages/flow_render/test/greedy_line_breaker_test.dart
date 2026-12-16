import 'dart:typed_data';

import 'package:flow_render/flow_render.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

const _breaker = GreedyLineBreaker();
const _shy = '\u00AD';
const _nbsp = '\u00A0';

/// Concatenated painted text of [line] (ignoring gaps between runs).
String _painted(FlowLine line) =>
    line.runs.map((r) => r.painter.text?.toPlainText() ?? '').join();

/// Right edge of the rightmost painted run of [line].
double _rightEdge(FlowLine line) => line.runs.fold<double>(0, (maxRight, run) {
  final edge = run.offset.dx + run.painter.width;
  return edge > maxRight ? edge : maxRight;
});

FlowStyle _style({bool justify = true, bool hyphenate = true}) => FlowStyle(
  fontFamily: testStyle.fontFamily,
  codeFontFamily: testStyle.codeFontFamily,
  fontSize: testStyle.fontSize,
  lineHeight: testStyle.lineHeight,
  padding: testStyle.padding,
  justify: justify,
  textColor: testStyle.textColor,
  mutedColor: testStyle.mutedColor,
  accentColor: testStyle.accentColor,
  hyphenate: hyphenate,
);

void main() {
  test('empty_block_returns_no_lines', () {
    expect(_breaker.breakLines(const FlowText([]), 280, testStyle), isEmpty);
  });

  test('offsets_cover_block_without_gaps_with_soft_hyphens', () {
    final block = FlowText([
      const FlowTextSpan('Пред$_shyстав$_shyле$_shyние о со$_shyбытии '),
      FlowImageSpan(Uint8List.fromList([1, 2, 3]), 1.2),
      const FlowTextSpan(' рас$_shyпро$_shyстра$_shyни$_shyлось быстро.'),
    ]);
    final lines = _breaker.breakLines(block, 200, testStyle);
    expect(lines.length, greaterThan(1));
    expect(lines.first.start, 0);
    for (var i = 0; i < lines.length - 1; i++) {
      expect(lines[i].end, lines[i + 1].start);
    }
    expect(lines.last.end, block.length);
  });

  test('breaks_at_soft_hyphen_and_draws_hyphen', () {
    // indent = 1 disables first-line indent so available width is exact.
    // In Ahem at 18px: 10 glyphs = 180px.
    const block = FlowText([
      FlowTextSpan('элек$_shyтро$_shyэнце$_shyфало$_shyграфия'),
    ], indent: 1);
    final lines = _breaker.breakLines(block, 180, testStyle);
    expect(lines.length, greaterThan(1));
    expect(lines.first.hyphenated, isTrue);
    final firstPainted = _painted(lines.first);
    expect(firstPainted.endsWith('-'), isTrue);
    for (final line in lines) {
      expect(_painted(line).contains(_shy), isFalse);
      expect(_rightEdge(line), lessThanOrEqualTo(180.5));
    }
  });

  test('respects_min_two_letters_on_both_sides', () {
    // 1 letter before soft hyphen: must not break at it.
    const leftShort = FlowText([FlowTextSpan('слово о$_shyбраз')], indent: 1);
    // "слово " = 6*18 = 108px; "о-" = 2*18 = 36px -> 144px fits in 160px,
    // "образ" = 5*18 = 90px -> 198px does not fit in 160px.
    final leftLines = _breaker.breakLines(leftShort, 160, testStyle);
    expect(leftLines.first.hyphenated, isFalse);
    expect(_painted(leftLines.first), 'слово');

    // 1 letter after soft hyphen: must not break at it.
    // "раз " (4) + "паро-" (5) = 9*18 = 162 <= 165;
    // "раз паром." = 10*18 = 180 > 165.
    const rightShortPunct = FlowText([
      FlowTextSpan('раз паро$_shyм.'),
    ], indent: 1);
    final rightLines = _breaker.breakLines(rightShortPunct, 165, testStyle);
    expect(rightLines.first.hyphenated, isFalse);
    expect(_painted(rightLines.first), 'раз');
  });

  test('limits_consecutive_hyphens_to_two', () {
    // Craft a paragraph where greedy breaking wants to hyphenate 5 lines in a
    // row. Width = 162px (9 glyphs in Ahem).
    const word = 'абв деж$_shyзик';
    final block = FlowText([
      FlowTextSpan(List.filled(10, word).join(' ')),
    ], indent: 1);
    final lines = _breaker.breakLines(block, 162, testStyle);
    var streak = 0;
    var maxStreak = 0;
    for (final line in lines) {
      if (line.hyphenated) {
        streak++;
        if (streak > maxStreak) maxStreak = streak;
      } else {
        streak = 0;
      }
    }
    expect(maxStreak, lessThanOrEqualTo(2));
    expect(maxStreak, greaterThan(0));
  });

  test('counts_explicit_hyphen_in_consecutive_limit', () {
    // Width = 144px (8 glyphs).
    // Line 1: "аа ббб-" (7 <= 8), Line 2: "ввв ггг-" (8 <= 8),
    // Line 3: "ддд " + "что-то": consecutiveHyphens == 2 with space after
    // "ддд", so line 3 must break at the space instead of after '-'.
    const block = FlowText([
      FlowTextSpan('аа ббб$_shyввв ггг$_shyддд что-то'),
    ], indent: 1);
    final lines = _breaker.breakLines(block, 144, testStyle);
    expect(lines.length, greaterThanOrEqualTo(4));
    expect(lines[0].hyphenated, isTrue);
    expect(lines[1].hyphenated, isTrue);
    expect(lines[2].hyphenated, isFalse);
    expect(_painted(lines[2]), 'ддд');
  });

  test('explicit_hyphen_breaks_without_double_hyphen', () {
    for (final hyphen in ['-', '\u2010']) {
      final block = FlowText([FlowTextSpan('светло$hyphenзелёный')], indent: 1);
      final lines = _breaker.breakLines(block, 144, testStyle);
      expect(lines, hasLength(2));
      expect(lines.first.hyphenated, isTrue);
      expect(_painted(lines.first), 'светло$hyphen');
      expect(_painted(lines.first).endsWith('$hyphen-'), isFalse);
      expect(_painted(lines.last), 'зелёный');
    }
  });

  test('allows_third_hyphen_when_single_word_overflows', () {
    // Single overflowing word at width 108px (6 glyphs): each line has no
    // earlier space break, so the 3rd hyphen is allowed to avoid mid-syllable
    // chopping.
    const block = FlowText([
      FlowTextSpan('ааа$_shyбббб$_shyвввв$_shyгггг'),
    ], indent: 1);
    final lines = _breaker.breakLines(block, 108, testStyle);
    expect(lines, hasLength(4));
    expect(lines[0].hyphenated, isTrue);
    expect(lines[1].hyphenated, isTrue);
    expect(lines[2].hyphenated, isTrue);
    expect(_painted(lines[2]), 'вввв-');
    expect(_painted(lines[3]), 'гггг');
  });

  test('no_hyphenation_when_style_disabled', () {
    const block = FlowText([
      FlowTextSpan('элек$_shyтро$_shyэнце$_shyфало$_shyграфия слово'),
    ], indent: 1);
    final lines = _breaker.breakLines(block, 180, _style(hyphenate: false));
    expect(lines, isNotEmpty);
    expect(lines.every((l) => !l.hyphenated), isTrue);
    for (final line in lines) {
      expect(_painted(line).contains('-'), isFalse);
      expect(_painted(line).contains(_shy), isFalse);
    }
  });

  test('no_hyphenation_in_heading_caption_code', () {
    for (final role in [
      FlowTextRole.heading,
      FlowTextRole.caption,
      FlowTextRole.code,
    ]) {
      final block = FlowText(const [
        FlowTextSpan('слово элек$_shyтро$_shyэнце$_shyфало$_shyграфия'),
      ], role: role);
      final lines = _breaker.breakLines(block, 180, testStyle);
      expect(lines, isNotEmpty);
      expect(
        lines.every((l) => !l.hyphenated),
        isTrue,
        reason: 'role $role must not hyphenate',
      );
      for (final line in lines) {
        expect(_painted(line).contains(_shy), isFalse);
      }
    }

    // Footnote role DOES hyphenate when style.hyphenate is true.
    const footnote = FlowText([
      FlowTextSpan('элек$_shyтро$_shyэнце$_shyфало$_shyграфия'),
    ], role: FlowTextRole.footnote);
    final footnoteLines = _breaker.breakLines(footnote, 160, testStyle);
    expect(footnoteLines.length, greaterThan(1));
    expect(footnoteLines.first.hyphenated, isTrue);
  });

  test('justifies_non_last_lines_to_exact_width', () {
    const width = 260.0;
    final block = para(20);
    final lines = _breaker.breakLines(block, width, _style());
    expect(lines.length, greaterThan(2));
    for (var i = 0; i < lines.length - 1; i++) {
      expect(
        _rightEdge(lines[i]),
        closeTo(width, 0.5),
        reason: 'line $i should reach right edge',
      );
    }
    expect(lines.last.runs.first.offset.dx, closeTo(0, 0.5));
    expect(_rightEdge(lines.last), lessThan(width - 1));
  });

  test('left_aligns_single_word_line_and_hard_newline', () {
    const width = 260.0;
    const block = FlowText([
      FlowTextSpan('раз два\nдлинноеслово следующеедлинноеслово'),
    ], indent: 1);
    final lines = _breaker.breakLines(block, width, _style());
    expect(lines.length, greaterThanOrEqualTo(3));
    expect(lines[0].runs.first.offset.dx, closeTo(0, 0.5));
    expect(_rightEdge(lines[0]), lessThan(width - 10));
    expect(lines[1].runs.first.offset.dx, closeTo(0, 0.5));
    expect(_rightEdge(lines[1]), lessThan(width - 10));
  });

  test('centers_heading_and_caption', () {
    const width = 300.0;
    for (final role in [FlowTextRole.heading, FlowTextRole.caption]) {
      final block = FlowText(const [FlowTextSpan('Глава')], role: role);
      final lines = _breaker.breakLines(block, width, testStyle);
      expect(lines, hasLength(1));
      final left = lines.single.runs.first.offset.dx;
      final rightGap = width - _rightEdge(lines.single);
      expect(left, greaterThan(0));
      expect(left, closeTo(rightGap, 0.5));
    }
  });

  test('indents_first_line_of_body_only', () {
    final body = para(12);
    final bodyLines = _breaker.breakLines(body, 220, _style(justify: false));
    expect(bodyLines.length, greaterThan(1));
    expect(
      bodyLines[0].runs.first.offset.dx,
      closeTo(1.3 * testStyle.fontSize, 0.5),
    );
    expect(bodyLines[1].runs.first.offset.dx, closeTo(0, 0.5));

    const marked = FlowText([FlowTextSpan('пункт списка')], marker: '•');
    final markedLines = _breaker.breakLines(
      marked,
      220,
      _style(justify: false),
    );
    expect(markedLines.first.runs.first.offset.dx, closeTo(0, 0.5));

    const quoted = FlowText([FlowTextSpan('цитата')], indent: 1);
    final quotedLines = _breaker.breakLines(
      quoted,
      220,
      _style(justify: false),
    );
    expect(quotedLines.first.runs.first.offset.dx, closeTo(0, 0.5));
  });

  test('shifts_sup_up_and_sub_down_without_growing_line_height', () {
    const normalBlock = FlowText([FlowTextSpan('a')], indent: 1);
    final normalLine = _breaker.breakLines(normalBlock, 200, testStyle).single;

    const scriptBlock = FlowText([
      FlowTextSpan('a'),
      FlowTextSpan('2', script: FlowScript.sup),
      FlowTextSpan('i', script: FlowScript.sub),
    ], indent: 1);
    final line = _breaker.breakLines(scriptBlock, 200, testStyle).single;
    expect(line.runs.length, greaterThanOrEqualTo(3));

    final normalRun = line.runs.firstWhere(
      (r) => r.painter.text?.toPlainText() == 'a',
    );
    final supRun = line.runs.firstWhere(
      (r) => r.painter.text?.toPlainText() == '2',
    );
    final subRun = line.runs.firstWhere(
      (r) => r.painter.text?.toPlainText() == 'i',
    );
    expect(supRun.offset.dy, lessThan(normalRun.offset.dy));
    expect(subRun.offset.dy, greaterThan(normalRun.offset.dy));
    expect(line.height, closeTo(normalLine.height, 0.5));
  });

  test('breaks_long_word_without_hyphens_inside_width', () {
    final block = FlowText([FlowTextSpan(longWord)], indent: 1);
    final lines = _breaker.breakLines(block, 200, testStyle);
    expect(lines.length, greaterThan(1));
    var total = 0;
    for (final line in lines) {
      expect(_rightEdge(line), lessThanOrEqualTo(200.5));
      total += line.end - line.start;
    }
    expect(total, longWord.length);
  });

  test('handles_mixed_inline_styles_inside_single_word', () {
    const block = FlowText([
      FlowTextSpan('при', bold: true),
      FlowTextSpan('$_shyвет'),
    ], indent: 1);
    final lines = _breaker.breakLines(block, 90, testStyle);
    expect(lines, hasLength(2));
    expect(lines.first.hyphenated, isTrue);
    expect(_painted(lines.first), 'при-');
    expect(_painted(lines.last), 'вет');

    // No break between adjacent styled spans without space or hyphen.
    const joined = FlowText([
      FlowTextSpan('раз '),
      FlowTextSpan('аб', bold: true),
      FlowTextSpan('вг'),
    ], indent: 1);
    // "раз " (4) + "аб" (2) = 108 <= 120, "раз абвг" = 144 > 120.
    final joinedLines = _breaker.breakLines(joined, 120, testStyle);
    expect(joinedLines, hasLength(2));
    expect(_painted(joinedLines.first), 'раз');
    expect(_painted(joinedLines.last), 'абвг');
  });

  test('handles_surrogate_pairs_and_nbsp', () {
    final emojis = '😀' * 10;
    final emojiBlock = FlowText([FlowTextSpan(emojis)], indent: 1);
    final emojiLines = _breaker.breakLines(emojiBlock, 54, testStyle);
    expect(emojiLines.length, greaterThan(1));
    for (final line in emojiLines) {
      // Every slice must stay on even UTF-16 boundaries (no split pair).
      expect(line.start.isEven, isTrue);
      expect(line.end.isEven, isTrue);
    }
    expect(emojiLines.last.end, emojis.length);

    const nbspBlock = FlowText([FlowTextSpan('раз А$_nbspБ')], indent: 1);
    // "раз " (4) + "А" (1) = 90 <= 108, "раз А Б" = 126 > 108.
    final nbspLines = _breaker.breakLines(nbspBlock, 108, testStyle);
    expect(nbspLines, hasLength(2));
    expect(_painted(nbspLines.first), 'раз');
    expect(_painted(nbspLines.last), 'А$_nbspБ');
  });

  test('places_inline_image_with_text', () {
    final bytes = Uint8List.fromList([1, 2, 3]);
    final block = FlowText([
      const FlowTextSpan('до '),
      FlowImageSpan(bytes, 2),
      const FlowTextSpan(' после'),
    ], indent: 1);
    final lines = _breaker.breakLines(
      block,
      300,
      testStyle,
      imageRatios: {bytes: 1.5},
    );
    expect(lines, hasLength(1));
    expect(lines.single.inlineImages, hasLength(1));
    final imgBox = lines.single.inlineImages.single.box;
    expect(imgBox.left, greaterThan(0));
    expect(imgBox.right, lessThanOrEqualTo(300.5));
    expect(imgBox.height, closeTo(2 * testStyle.fontSize, 0.5));
    expect(imgBox.width, closeTo(3 * testStyle.fontSize, 0.5));
    expect(lines.single.height, greaterThanOrEqualTo(imgBox.height));
  });

  test('handles_degenerate_inputs_and_tiny_width', () {
    for (final text in ['   ', '$_shy$_shy', '\n\n', 'абв']) {
      final block = FlowText([FlowTextSpan(text)], indent: 1);
      final lines = _breaker.breakLines(block, 1, testStyle);
      expect(lines, isNotEmpty);
      expect(lines.first.start, 0);
      expect(lines.last.end, text.length);
      for (var i = 0; i < lines.length - 1; i++) {
        expect(lines[i].end, lines[i + 1].start);
      }
    }

    // Consecutive U+00AD inside a word must not produce empty hyphen-only
    // pieces or lose offsets, even across a style change.
    const doubleShy = FlowText([
      FlowTextSpan('при$_shy', bold: true),
      FlowTextSpan('$_shyвет'),
    ], indent: 1);
    final lines = _breaker.breakLines(doubleShy, 90, testStyle);
    expect(lines, hasLength(2));
    expect(lines.first.start, 0);
    expect(lines.first.end, lines.last.start);
    expect(lines.last.end, doubleShy.length);
    expect(_painted(lines.first), 'при-');
    expect(_painted(lines.last), 'вет');
  });
}
