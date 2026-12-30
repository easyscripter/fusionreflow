import 'package:flow_render/flow_render.dart';
import 'package:flow_render/src/layout/text_build.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('flow_render_empty_font_family_uses_null', () {
    const block = FlowText([FlowTextSpan('Hello')]);
    const codeBlock = FlowText([
      FlowTextSpan('x = 1'),
    ], role: FlowTextRole.code);
    const style = FlowStyle(
      fontFamily: '',
      codeFontFamily: '',
      fontSize: 18,
      lineHeight: 1.5,
      padding: EdgeInsets.zero,
      justify: true,
      textColor: Color(0xFF000000),
      mutedColor: Color(0xFF666666),
      accentColor: Color(0xFF0000FF),
    );

    expect(blockBaseStyle(block, style, 18).fontFamily, isNull);
    expect(blockBaseStyle(codeBlock, style, 16).fontFamily, isNull);
    expect(
      spanTextStyle(const FlowTextSpan('Hello'), block, style, 18).fontFamily,
      isNull,
    );
    expect(
      spanTextStyle(
        const FlowTextSpan('x', code: true),
        block,
        style,
        18,
      ).fontFamily,
      isNull,
    );
  });

  test('non_empty_font_family_is_preserved', () {
    const block = FlowText([FlowTextSpan('Hello')]);
    const style = FlowStyle(
      fontFamily: 'PTSerif',
      codeFontFamily: 'JetBrainsMono',
      fontSize: 18,
      lineHeight: 1.5,
      padding: EdgeInsets.zero,
      justify: true,
      textColor: Color(0xFF000000),
      mutedColor: Color(0xFF666666),
      accentColor: Color(0xFF0000FF),
    );

    expect(blockBaseStyle(block, style, 18).fontFamily, 'PTSerif');
    expect(
      spanTextStyle(
        const FlowTextSpan('x', code: true),
        block,
        style,
        18,
      ).fontFamily,
      'JetBrainsMono',
    );
  });

  test('paginator_records_text_color_on_flow_page', () async {
    const style = FlowStyle(
      fontFamily: '',
      codeFontFamily: '',
      fontSize: 18,
      lineHeight: 1.5,
      padding: EdgeInsets.zero,
      justify: true,
      textColor: Color(0xFF3B2F20),
      mutedColor: Color(0xFF6B5A43),
      accentColor: Color(0xFF8A4A1C),
    );
    const section = FlowSection([
      FlowText([FlowTextSpan('Hello world')]),
    ], title: 'Test');
    final pages = await const FlowPaginator().paginate(
      section,
      const Size(320, 480),
      style,
    );
    expect(pages, isNotEmpty);
    expect(pages.first.textColor, const Color(0xFF3B2F20));
  });
}
