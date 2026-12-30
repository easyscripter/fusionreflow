import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flow_render/src/model/flow_block.dart';
import 'package:flow_render/src/model/flow_span.dart';
import 'package:flow_render/src/style/flow_style.dart';
import 'package:flutter/widgets.dart';

const _softHyphen = '­';
// Zero-width, never breaks, takes no space: same length as the soft hyphen,
// so offsets stay 1:1 (hyphenation is drawn by 5.B).
const _wordJoiner = '⁠';

/// First-line indent of a body paragraph, in em.
const double firstLineIndentEm = 1.3;

/// Font size multiplier for superscript/subscript when shifted explicitly.
const double scriptFontScale = 0.7;

/// Vertical shift of superscript above the normal baseline, in em.
const double supShiftEm = 0.35;

/// Vertical shift of subscript below the normal baseline, in em.
const double subShiftEm = 0.15;

/// Fitted dimensions of an inline picture of [heightEm] em, capped to
/// [maxWidth] while preserving [ratio] (`width / height`, square when null).
Size inlineImageSize(
  double heightEm,
  double fontSize,
  double? ratio,
  double maxWidth,
) {
  var height = heightEm * fontSize;
  var width = height * (ratio ?? 1);
  if (width > maxWidth) {
    height *= maxWidth / width;
    width = maxWidth;
  }
  return Size(width, height);
}

/// Text of [spans] as read aloud: no soft hyphens, a picture takes one unit.
String plainText(List<FlowSpan> spans) => spans
    .map(
      (s) => switch (s) {
        FlowTextSpan(:final text) => text,
        FlowImageSpan() => '\uFFFC',
      },
    )
    .join();

/// [text] without the marks that are not read aloud.
String spoken(String text) =>
    text.replaceAll(_softHyphen, '').replaceAll('\uFFFC', '');

/// Font size of [block] in pixels.
double roleFontSize(FlowText block, FlowStyle style) => switch (block.role) {
  FlowTextRole.body => style.fontSize,
  FlowTextRole.heading =>
    style.fontSize *
        switch (block.headingLevel) {
          1 => 1.25,
          2 => 1.15,
          _ => 1.05,
        },
  FlowTextRole.code ||
  FlowTextRole.footnote ||
  FlowTextRole.caption => style.fontSize * 0.85,
};

/// Alignment of the lines of [block].
TextAlign roleAlign(FlowText block, FlowStyle style) => switch (block.role) {
  FlowTextRole.heading || FlowTextRole.caption => TextAlign.center,
  FlowTextRole.code => TextAlign.left,
  FlowTextRole.body ||
  FlowTextRole.footnote => style.justify ? TextAlign.justify : TextAlign.left,
};

/// Whether the first line of [block] starts with an indent.
bool hasFirstLineIndent(FlowText block) =>
    block.role == FlowTextRole.body &&
    block.marker == null &&
    block.indent == 0;

/// Text of a paragraph ready for a `TextPainter`.
class BuiltText {
  const new(this.span, this.placeholders, this.images, this.prefix);

  final TextSpan span;

  /// Placeholder sizes in the order of the placeholders in [span].
  final List<PlaceholderDimensions> placeholders;

  /// Bytes of every placeholder; null for the indent one.
  final List<Uint8List?> images;

  /// Painter units before the first unit of the block text (the indent
  /// placeholder).
  final int prefix;
}

FontWeight? _weight(FlowTextSpan span, FlowText block) {
  if (span.bold) return FontWeight.w700;
  if (block.role == FlowTextRole.heading) return FontWeight.w600;
  return null;
}

String? _fontFamilyOrNull(String family) => family.isEmpty ? null : family;

/// Base [TextStyle] of [block] at [size] pixels.
TextStyle blockBaseStyle(
  FlowText block,
  FlowStyle style,
  double size,
) => TextStyle(
  fontFamily: _fontFamilyOrNull(
    block.role == FlowTextRole.code ? style.codeFontFamily : style.fontFamily,
  ),
  fontSize: size,
  height: style.lineHeight,
  color: block.role == FlowTextRole.footnote
      ? style.mutedColor
      : style.textColor,
  fontWeight: block.role == FlowTextRole.heading
      ? FontWeight.w600
      : FontWeight.w400,
  fontVariations: [
    ui.FontVariation('wght', block.role == FlowTextRole.heading ? 600 : 400),
  ],
);

/// Style overrides of [span] inside [block]. When [explicitScriptShift] is
/// true, sup/sub use [scriptFontScale] without OpenType font features (shifted
/// explicitly on the canvas by `GreedyLineBreaker`).
TextStyle spanTextStyle(
  FlowTextSpan span,
  FlowText block,
  FlowStyle style,
  double size, {
  bool explicitScriptShift = false,
}) {
  final weight = _weight(span, block);
  final script = span.script;
  final scale = explicitScriptShift ? scriptFontScale : 0.75;
  return TextStyle(
    fontFamily: _fontFamilyOrNull(
      span.code || block.role == FlowTextRole.code
          ? style.codeFontFamily
          : style.fontFamily,
    ),
    fontSize: script == FlowScript.normal ? null : size * scale,
    fontWeight: weight,
    // Literata is a variable font: the axis has to be set too.
    fontVariations: weight == null
        ? null
        : [ui.FontVariation('wght', weight.value.toDouble())],
    fontStyle: span.italic ? FontStyle.italic : null,
    color: span.link ? style.accentColor : null,
    fontFeatures: explicitScriptShift
        ? null
        : switch (script) {
            FlowScript.normal => null,
            FlowScript.sup => const [ui.FontFeature.superscripts()],
            FlowScript.sub => const [ui.FontFeature.subscripts()],
          },
  );
}

/// Builds the inline tree of [block] (the indent placeholder first, if any).
/// Inline pictures are never wider than [maxWidth]; [fontSize] overrides the
/// size of the role (table cells). [imageRatios] gives width / height of the
/// inline pictures by their bytes; an unknown one is square.
BuiltText buildText(
  FlowText block,
  FlowStyle style, {
  double maxWidth = double.infinity,
  double? fontSize,
  Map<Uint8List, double> imageRatios = const {},
}) {
  final size = fontSize ?? roleFontSize(block, style);
  final placeholders = <PlaceholderDimensions>[];
  final images = <Uint8List?>[];
  final children = <InlineSpan>[];
  var prefix = 0;
  if (hasFirstLineIndent(block)) {
    prefix = 1;
    children.add(const WidgetSpan(child: SizedBox.shrink()));
    placeholders.add(
      PlaceholderDimensions(
        size: Size(size * firstLineIndentEm, 0),
        alignment: ui.PlaceholderAlignment.bottom,
      ),
    );
    images.add(null);
  }
  for (final span in block.spans) {
    switch (span) {
      case FlowTextSpan():
        children.add(
          TextSpan(
            text: span.text.replaceAll(_softHyphen, _wordJoiner),
            style: spanTextStyle(span, block, style, size),
          ),
        );
      case FlowImageSpan():
        children.add(
          const WidgetSpan(
            child: SizedBox.shrink(),
            alignment: ui.PlaceholderAlignment.middle,
          ),
        );
        final imgSize = inlineImageSize(
          span.heightEm,
          size,
          imageRatios[span.bytes],
          maxWidth,
        );
        placeholders.add(
          PlaceholderDimensions(
            size: imgSize,
            alignment: ui.PlaceholderAlignment.middle,
          ),
        );
        images.add(span.bytes);
    }
  }
  return BuiltText(
    TextSpan(style: blockBaseStyle(block, style, size), children: children),
    placeholders,
    images,
    prefix,
  );
}

/// Lays out [built] in [width] pixels.
TextPainter layoutPainter(BuiltText built, TextAlign align, double width) {
  final painter =
      TextPainter(
          text: built.span,
          textAlign: align,
          textDirection: TextDirection.ltr,
        )
        ..setPlaceholderDimensions(built.placeholders)
        ..layout(minWidth: width, maxWidth: width);
  return painter;
}

/// A single-line label (marker, cell): sized to its text, no wrapping.
TextPainter layoutLabel(String text, TextStyle style) => TextPainter(
  text: TextSpan(text: text, style: style),
  textDirection: TextDirection.ltr,
)..layout();
