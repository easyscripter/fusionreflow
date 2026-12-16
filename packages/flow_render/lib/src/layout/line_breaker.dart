import 'dart:typed_data';

import 'package:flow_render/src/layout/flow_page.dart';
import 'package:flow_render/src/model/flow_block.dart';
import 'package:flow_render/src/style/flow_style.dart';
import 'package:flutter/painting.dart';

/// A laid-out text fragment of a line and its position within the line rect.
class FlowLineRun {
  const new({required this.painter, required this.offset});

  final TextPainter painter;
  final Offset offset;
}

/// A line of a paragraph: text range `[start, end)` of the block, its [height],
/// and the positioned runs and inline pictures needed to draw it.
class FlowLine {
  const new({
    required this.start,
    required this.end,
    required this.height,
    required this.runs,
    required this.inlineImages,
    this.hyphenated = false,
  });

  final int start;
  final int end;
  final double height;
  final List<FlowLineRun> runs;
  final List<FlowInlineImage> inlineImages;

  /// Whether this line ends with a hyphen break (soft U+00AD or explicit).
  final bool hyphenated;
}

/// Splits a text block into positioned lines.
abstract interface class LineBreaker {
  /// [imageRatios]: width / height of the inline pictures by their bytes.
  List<FlowLine> breakLines(
    FlowText block,
    double width,
    FlowStyle style, {
    Map<Uint8List, double> imageRatios = const {},
  });
}
