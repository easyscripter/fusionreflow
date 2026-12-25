import 'dart:ui' show Size;

import 'package:flow_render/flow_render.dart';
import 'package:fusionreflow/domain/models/page_count_key.dart';

/// Builds a [PageCountKey] from the reader viewport, style and chapter lengths.
PageCountKey pageCountKeyOf(
  Size viewport,
  FlowStyle style,
  List<int> chapterLengths,
) => PageCountKey(
  width: viewport.width.round(),
  height: viewport.height.round(),
  fontSize: style.fontSize,
  lineHeight: style.lineHeight,
  fontFamily: style.fontFamily,
  paddingHorizontal: style.padding.horizontal,
  justify: style.justify,
  hyphenate: style.hyphenate,
  chapterCount: chapterLengths.length,
  chapterLengthsHash: PageCountKey.hashLengths(chapterLengths),
);
