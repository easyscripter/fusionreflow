import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flow_render/src/layout/line_breaker.dart';
import 'package:flow_render/src/layout/line_builder.dart';
import 'package:flow_render/src/layout/line_tokens.dart';
import 'package:flow_render/src/layout/text_build.dart';
import 'package:flow_render/src/model/flow_block.dart';
import 'package:flow_render/src/style/flow_style.dart';
import 'package:flutter/painting.dart';

const int _maxConsecutiveHyphens = 2;

/// Greedy line breaker with visible hyphenation on U+00AD, justification,
/// consecutive-hyphen limits, and explicit sup/sub baseline shifts.
class GreedyLineBreaker implements LineBreaker {
  const new();

  @override
  List<FlowLine> breakLines(
    FlowText block,
    double width,
    FlowStyle style, {
    Map<Uint8List, double> imageRatios = const {},
  }) {
    if (block.length == 0) return const [];
    final safeWidth = math.max<double>(1, width);
    final baseFontSize = roleFontSize(block, style);
    final baseStyle = blockBaseStyle(block, style, baseFontSize);
    final ref = layoutLabel(' ', baseStyle);
    final baseLineHeight = ref.height;
    final baseBaseline = ref.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    ref.dispose();
    return _Breaker(
      block: block,
      width: safeWidth,
      style: style,
      imageRatios: imageRatios,
      baseFontSize: baseFontSize,
      baseStyle: baseStyle,
      baseLineHeight: baseLineHeight,
      baseBaseline: baseBaseline,
    ).run();
  }
}

class _Breaker {
  new({
    required this.block,
    required this.width,
    required this.style,
    required this.imageRatios,
    required this.baseFontSize,
    required this.baseStyle,
    required this.baseLineHeight,
    required this.baseBaseline,
  }) : align = roleAlign(block, style),
       hyphenate =
           style.hyphenate &&
           (block.role == FlowTextRole.body ||
               block.role == FlowTextRole.footnote);

  final FlowText block;
  final double width;
  final FlowStyle style;
  final Map<Uint8List, double> imageRatios;
  final double baseFontSize;
  final TextStyle baseStyle;
  final double baseLineHeight;
  final double baseBaseline;
  final TextAlign align;
  final bool hyphenate;

  final Map<(TextStyle, String), double> _widthCache = {};

  double _measure(String text, TextStyle textStyle) {
    final key = (textStyle, text);
    final cached = _widthCache[key];
    if (cached != null) return cached;
    final painter = layoutLabel(text, textStyle);
    final measured = painter.width;
    painter.dispose();
    return _widthCache[key] = measured;
  }

  List<FlowLine> run() {
    final tokens = tokenizeBlock(
      block: block,
      style: style,
      baseStyle: baseStyle,
      baseFontSize: baseFontSize,
      baseLineHeight: baseLineHeight,
      maxWidth: width,
      hyphenate: hyphenate,
      imageRatios: imageRatios,
      measure: _measure,
    );
    if (tokens.isEmpty) return const [];
    final lines = <FlowLine>[];
    var index = 0;
    var consecutiveHyphens = 0;

    while (index < tokens.length) {
      final isFirst = lines.isEmpty;
      final indent = isFirst && hasFirstLineIndent(block)
          ? firstLineIndentEm * baseFontSize
          : 0.0;
      final avail = math.max<double>(1, width - indent);
      final lineStart = tokens[index].start;

      var scan = index;
      var used = 0.0;
      var pendingSpaceWidth = 0.0;
      var hasContent = false;
      int? bestSpaceEnd;
      int? bestHyphenEnd;
      var endedByNewline = false;

      while (scan < tokens.length) {
        final token = tokens[scan];
        switch (token) {
          case NewlineToken():
            endedByNewline = true;
            scan++;
          case SpaceToken():
            if (!hasContent) {
              if (used + token.width > avail + 0.01 && scan > index) {
                break;
              }
              used += token.width;
              scan++;
              continue;
            }
            pendingSpaceWidth += token.width;
            scan++;
            continue;
          case PieceToken():
            final nextUsed = used + pendingSpaceWidth + token.width;
            if (nextUsed > avail + 0.01) break;
            used = nextUsed;
            pendingSpaceWidth = 0;
            hasContent = true;
            scan++;
            if (token.endsWord) {
              bestSpaceEnd = scan;
            } else if (token.isHyphenBreak) {
              final hyphenExtra = token.hasSoftHyphen
                  ? token.softHyphenWidth
                  : 0.0;
              if (used + hyphenExtra <= avail + 0.01) {
                bestHyphenEnd = scan;
              }
            }
            continue;
        }
        break;
      }

      if (endedByNewline) {
        final lineTokens = _trimTrailingSpaces(tokens.sublist(index, scan - 1));
        lines.add(
          _line(
            lineTokens,
            start: lineStart,
            end: tokens[scan - 1].end,
            indent: indent,
            justify: false,
            softHyphen: false,
            hyphenated: false,
          ),
        );
        consecutiveHyphens = 0;
        index = scan;
        continue;
      }

      if (scan == tokens.length) {
        final lineTokens = _trimTrailingSpaces(tokens.sublist(index, scan));
        lines.add(
          _line(
            lineTokens,
            start: lineStart,
            end: tokens.last.end,
            indent: indent,
            justify: false,
            softHyphen: false,
            hyphenated: false,
          ),
        );
        break;
      }

      var chosenEnd = bestSpaceEnd;
      var useHyphen = false;
      if (bestHyphenEnd != null &&
          (bestSpaceEnd == null || bestHyphenEnd > bestSpaceEnd)) {
        if (consecutiveHyphens < _maxConsecutiveHyphens ||
            bestSpaceEnd == null) {
          chosenEnd = bestHyphenEnd;
          useHyphen = true;
        }
      }

      if (chosenEnd == null) {
        final first = tokens[index];
        if (first is PieceToken) {
          final (taken, rest) = splitOverflowPiece(first, avail, _measure);
          final nextStart = rest != null ? rest.start : first.end;
          if (rest != null) {
            tokens[index] = rest;
          } else {
            index++;
          }
          lines.add(
            _line(
              [taken],
              start: lineStart,
              end: nextStart,
              indent: indent,
              justify: false,
              softHyphen: false,
              hyphenated: false,
            ),
          );
          consecutiveHyphens = 0;
          continue;
        }
        chosenEnd = index + 1;
      }

      final lineTokens = _trimTrailingSpaces(tokens.sublist(index, chosenEnd));
      final lastPiece = lineTokens.isNotEmpty && lineTokens.last is PieceToken
          ? lineTokens.last as PieceToken
          : null;
      final softHyphen =
          useHyphen && lastPiece != null && lastPiece.hasSoftHyphen;
      final hyphenated =
          useHyphen && lastPiece != null && lastPiece.isHyphenBreak;

      var nextIndex = chosenEnd;
      if (!hyphenated) {
        while (nextIndex < tokens.length && tokens[nextIndex] is SpaceToken) {
          nextIndex++;
        }
      }
      final lineEnd = nextIndex > index
          ? tokens[nextIndex - 1].end
          : tokens[index].end;
      final isLast = nextIndex >= tokens.length;

      lines.add(
        _line(
          lineTokens,
          start: lineStart,
          end: lineEnd,
          indent: indent,
          justify: !isLast && align == TextAlign.justify,
          softHyphen: softHyphen,
          hyphenated: hyphenated,
        ),
      );
      consecutiveHyphens = hyphenated ? consecutiveHyphens + 1 : 0;
      index = nextIndex;
    }

    return lines;
  }

  FlowLine _line(
    List<LineToken> tokens, {
    required int start,
    required int end,
    required double indent,
    required bool justify,
    required bool softHyphen,
    required bool hyphenated,
  }) => buildFlowLine(
    tokens,
    start: start,
    end: end,
    width: width,
    indent: indent,
    align: align,
    baseFontSize: baseFontSize,
    baseLineHeight: baseLineHeight,
    baseBaseline: baseBaseline,
    justify: justify,
    softHyphen: softHyphen,
    hyphenated: hyphenated,
  );

  List<LineToken> _trimTrailingSpaces(List<LineToken> list) {
    var end = list.length;
    while (end > 0 && list[end - 1] is SpaceToken) {
      end--;
    }
    return end == list.length ? list : list.sublist(0, end);
  }
}
