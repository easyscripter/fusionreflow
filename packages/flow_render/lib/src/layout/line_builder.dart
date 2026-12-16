import 'dart:math' as math;

import 'package:flow_render/src/layout/flow_page.dart';
import 'package:flow_render/src/layout/line_breaker.dart';
import 'package:flow_render/src/layout/line_tokens.dart';
import 'package:flow_render/src/layout/text_build.dart';
import 'package:flow_render/src/model/flow_span.dart';
import 'package:flutter/painting.dart';

bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;

bool _isLowSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;

/// Splits an overflowing [piece] into a prefix that fits within [avail] and
/// the remaining tail (or null if all atoms fit). Always advances by at least
/// one code point or atom without splitting UTF-16 surrogate pairs.
(PieceToken, PieceToken?) splitOverflowPiece(
  PieceToken piece,
  double avail,
  double Function(String text, TextStyle textStyle) measure,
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
        measure,
        atLeastOne: taken.isEmpty,
      );
      if (cut > 0) {
        final leftText = atom.text.substring(0, cut);
        final leftWidth = measure(leftText, atom.style);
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
              measure(rightText, atom.style),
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
  double maxWidth,
  double Function(String text, TextStyle textStyle) measure, {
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
    if (measure(text.substring(0, mid), textStyle) <= maxWidth + 0.01) {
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

/// Lays out [tokens] into positioned [FlowLineRun]s and inline pictures with
/// justification, centering, visible soft hyphen, and explicit sup/sub shifts.
FlowLine buildFlowLine(
  List<LineToken> tokens, {
  required int start,
  required int end,
  required double width,
  required double indent,
  required TextAlign align,
  required double baseFontSize,
  required double baseLineHeight,
  required double baseBaseline,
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
    final painter = layoutLabel(buf.toString(), currentStyle);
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
