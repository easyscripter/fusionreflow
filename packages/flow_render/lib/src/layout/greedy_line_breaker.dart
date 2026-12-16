import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flow_render/src/layout/flow_page.dart';
import 'package:flow_render/src/layout/line_breaker.dart';
import 'package:flow_render/src/layout/line_tokens.dart';
import 'package:flow_render/src/layout/text_build.dart';
import 'package:flow_render/src/model/flow_block.dart';
import 'package:flow_render/src/model/flow_span.dart';
import 'package:flow_render/src/style/flow_style.dart';
import 'package:flutter/painting.dart';

const int _maxConsecutiveHyphens = 2;

bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;

bool _isLowSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;

TextPainter _paintRun(String text, TextStyle textStyle) => TextPainter(
  text: TextSpan(text: text, style: textStyle),
  textDirection: TextDirection.ltr,
)..layout();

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
    final ref = _paintRun(' ', baseStyle);
    return _Breaker(
      block: block,
      width: safeWidth,
      style: style,
      imageRatios: imageRatios,
      baseFontSize: baseFontSize,
      baseStyle: baseStyle,
      baseLineHeight: ref.height,
      baseBaseline: ref.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      ),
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

  double _measure(String text, TextStyle textStyle) =>
      _widthCache[(textStyle, text)] ??= _paintRun(text, textStyle).width;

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
          _buildLine(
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
          _buildLine(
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
          final (taken, rest) = _splitOverflowPiece(first, avail);
          final nextStart = rest != null ? rest.start : first.end;
          if (rest != null) {
            tokens[index] = rest;
          } else {
            index++;
          }
          lines.add(
            _buildLine(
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
        _buildLine(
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

  List<LineToken> _trimTrailingSpaces(List<LineToken> list) {
    var end = list.length;
    while (end > 0 && list[end - 1] is SpaceToken) {
      end--;
    }
    return end == list.length ? list : list.sublist(0, end);
  }

  (PieceToken, PieceToken?) _splitOverflowPiece(
    PieceToken piece,
    double avail,
  ) {
    if (piece.atoms.isEmpty) return (piece, null);
    final taken = <LineAtom>[];
    var used = 0.0;
    for (var i = 0; i < piece.atoms.length; i++) {
      final atom = piece.atoms[i];
      if (used + atom.width <= avail + 0.01) {
        taken.add(atom);
        used += atom.width;
        continue;
      }
      if (atom is TextAtom && atom.text.isNotEmpty) {
        final cut = _fitPrefix(
          atom.text,
          atom.style,
          avail - used,
          atLeastOne: taken.isEmpty,
        );
        if (cut > 0) {
          final leftText = atom.text.substring(0, cut);
          final leftWidth = _measure(leftText, atom.style);
          taken.add(
            TextAtom(
              atom.start,
              atom.start + cut,
              leftWidth,
              atom.height,
              leftText,
              atom.style,
              atom.script,
            ),
          );
          used += leftWidth;
          final restAtoms = <LineAtom>[];
          if (cut < atom.text.length) {
            final rightText = atom.text.substring(cut);
            restAtoms.add(
              TextAtom(
                atom.start + cut,
                atom.end,
                _measure(rightText, atom.style),
                atom.height,
                rightText,
                atom.style,
                atom.script,
              ),
            );
          }
          restAtoms.addAll(piece.atoms.sublist(i + 1));
          return _pairFromSplit(piece, taken, used, restAtoms);
        }
      }
      if (taken.isEmpty) {
        taken.add(atom);
        used += atom.width;
        return _pairFromSplit(piece, taken, used, piece.atoms.sublist(i + 1));
      }
      return _pairFromSplit(piece, taken, used, piece.atoms.sublist(i));
    }
    return (piece, null);
  }

  (PieceToken, PieceToken?) _pairFromSplit(
    PieceToken original,
    List<LineAtom> taken,
    double takenWidth,
    List<LineAtom> restAtoms,
  ) {
    if (restAtoms.isEmpty) {
      return (
        PieceToken(
          original.start,
          original.end,
          atoms: taken,
          width: takenWidth,
          endsWord: original.endsWord,
          softHyphenStyle: original.softHyphenStyle,
          softHyphenScript: original.softHyphenScript,
          softHyphenWidth: original.softHyphenWidth,
          explicitHyphen: original.explicitHyphen,
        ),
        null,
      );
    }
    final splitOffset = restAtoms.first.start;
    final restWidth = restAtoms.fold<double>(0, (s, a) => s + a.width);
    return (
      PieceToken(
        original.start,
        splitOffset,
        atoms: taken,
        width: takenWidth,
        endsWord: false,
      ),
      PieceToken(
        splitOffset,
        original.end,
        atoms: restAtoms,
        width: restWidth,
        endsWord: original.endsWord,
        softHyphenStyle: original.softHyphenStyle,
        softHyphenScript: original.softHyphenScript,
        softHyphenWidth: original.softHyphenWidth,
        explicitHyphen: original.explicitHyphen,
      ),
    );
  }

  int _fitPrefix(
    String text,
    TextStyle textStyle,
    double maxWidth, {
    required bool atLeastOne,
  }) {
    var lo = 0;
    var hi = text.length;
    while (lo < hi) {
      var mid = (lo + hi + 1) >> 1;
      if (mid < text.length &&
          _isLowSurrogate(text.codeUnitAt(mid)) &&
          mid > 0 &&
          _isHighSurrogate(text.codeUnitAt(mid - 1))) {
        mid++;
      }
      if (mid > hi) mid = hi;
      if (_measure(text.substring(0, mid), textStyle) <= maxWidth + 0.01) {
        lo = mid;
      } else {
        hi = mid - 1;
        if (hi > 0 && _isHighSurrogate(text.codeUnitAt(hi - 1))) {
          hi--;
        }
      }
    }
    if (lo == 0 && atLeastOne && text.isNotEmpty) {
      return text.length >= 2 && _isHighSurrogate(text.codeUnitAt(0)) ? 2 : 1;
    }
    return lo;
  }

  FlowLine _buildLine(
    List<LineToken> tokens, {
    required int start,
    required int end,
    required double indent,
    required bool justify,
    required bool softHyphen,
    required bool hyphenated,
  }) {
    var contentWidth = 0.0;
    var maxImageHeight = 0.0;
    var spaceGaps = 0;
    var seenPiece = false;

    for (final token in tokens) {
      switch (token) {
        case SpaceToken():
          contentWidth += token.width;
          if (seenPiece) spaceGaps++;
        case PieceToken():
          seenPiece = true;
          contentWidth += token.width;
          for (final atom in token.atoms) {
            if (atom is ImageAtom && atom.height > maxImageHeight) {
              maxImageHeight = atom.height;
            }
          }
        case NewlineToken():
      }
    }

    TextStyle? trailingHyphenStyle;
    var trailingHyphenScript = FlowScript.normal;
    if (softHyphen && tokens.isNotEmpty && tokens.last is PieceToken) {
      final last = tokens.last as PieceToken;
      trailingHyphenStyle = last.softHyphenStyle;
      trailingHyphenScript = last.softHyphenScript;
      contentWidth += last.softHyphenWidth;
    }

    final lineHeight = math.max(baseLineHeight, maxImageHeight);
    final normalBaseline = (lineHeight - baseLineHeight) / 2 + baseBaseline;
    final avail = math.max<double>(1, width - indent);
    final extraPerGap = justify && spaceGaps > 0
        ? math.max<double>(0, (avail - contentWidth) / spaceGaps)
        : 0.0;
    var x = switch (align) {
      TextAlign.center => math.max<double>(0, (width - contentWidth) / 2),
      _ => indent,
    };

    final runs = <FlowLineRun>[];
    final images = <FlowInlineImage>[];
    final buf = StringBuffer();
    TextStyle? bufStyle;
    var bufScript = FlowScript.normal;
    var bufX = x;

    void flushText() {
      final currentStyle = bufStyle;
      if (buf.isEmpty || currentStyle == null) return;
      final painter = _paintRun(buf.toString(), currentStyle);
      final runBaseline = painter.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      final shift = switch (bufScript) {
        FlowScript.normal => 0.0,
        FlowScript.sup => -supShiftEm * baseFontSize,
        FlowScript.sub => subShiftEm * baseFontSize,
      };
      runs.add(
        FlowLineRun(
          painter: painter,
          offset: Offset(bufX, normalBaseline + shift - runBaseline),
        ),
      );
      buf.clear();
      bufStyle = null;
    }

    void appendText(String text, TextStyle textStyle, FlowScript script) {
      if (text.isEmpty) return;
      if (buf.isNotEmpty && (bufStyle != textStyle || bufScript != script)) {
        flushText();
      }
      if (buf.isEmpty) {
        bufStyle = textStyle;
        bufScript = script;
        bufX = x;
      }
      buf.write(text);
    }

    var placedPiece = false;
    for (final token in tokens) {
      switch (token) {
        case SpaceToken():
          if (placedPiece && extraPerGap > 0) {
            flushText();
            x += token.width + extraPerGap;
          } else {
            appendText(token.text, token.style, FlowScript.normal);
            x += token.width;
          }
        case PieceToken():
          placedPiece = true;
          for (final atom in token.atoms) {
            switch (atom) {
              case TextAtom():
                appendText(atom.text, atom.style, atom.script);
                x += atom.width;
              case ImageAtom():
                flushText();
                final top = (lineHeight - atom.height) / 2;
                images.add(
                  FlowInlineImage(
                    Rect.fromLTWH(x, top, atom.width, atom.height),
                    atom.bytes,
                  ),
                );
                x += atom.width;
            }
          }
        case NewlineToken():
      }
    }

    if (trailingHyphenStyle != null) {
      appendText('-', trailingHyphenStyle, trailingHyphenScript);
    }
    flushText();

    return FlowLine(
      start: start,
      end: end,
      height: lineHeight,
      runs: runs,
      inlineImages: images,
      hyphenated: hyphenated,
    );
  }
}
