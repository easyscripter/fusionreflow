import 'dart:typed_data';

import 'package:flow_render/src/layout/text_build.dart';
import 'package:flow_render/src/model/flow_block.dart';
import 'package:flow_render/src/model/flow_span.dart';
import 'package:flow_render/src/style/flow_style.dart';
import 'package:flutter/painting.dart';

const int _shyCode = 0x00AD;
const int _hyphenCode = 0x002D;
const int _unicodeHyphenCode = 0x2010;
const int _newlineCode = 0x000A;
const int _spaceCode = 0x0020;
const int _tabCode = 0x0009;
const int _minHyphenLetters = 2;

final RegExp _letterRe = RegExp(r'\p{L}', unicode: true);

bool _isLetter(String char) => _letterRe.hasMatch(char);

bool _isSpace(int unit) => unit == _spaceCode || unit == _tabCode;

bool _isExplicitHyphen(int unit) =>
    unit == _hyphenCode || unit == _unicodeHyphenCode;

/// An indivisible painted unit inside a word piece.
sealed class LineAtom {
  const new(this.start, this.end, this.width, this.height);

  final int start;
  final int end;
  final double width;
  final double height;
}

class TextAtom extends LineAtom {
  const new(
    super.start,
    super.end,
    super.width,
    super.height,
    this.text,
    this.style,
    this.script,
  );

  final String text;
  final TextStyle style;
  final FlowScript script;
}

class ImageAtom extends LineAtom {
  const new(super.start, super.end, super.width, super.height, this.bytes);

  final Uint8List bytes;
}

/// A breakable token in the linear stream of a [FlowText] block.
sealed class LineToken {
  const new(this.start, this.end);

  final int start;
  final int end;
}

class SpaceToken extends LineToken {
  const new(super.start, super.end, this.width, this.text, this.style);

  final double width;
  final String text;
  final TextStyle style;
}

class NewlineToken extends LineToken {
  const new(super.start, super.end);
}

class PieceToken extends LineToken {
  const new(
    super.start,
    super.end, {
    required this.atoms,
    required this.width,
    required this.endsWord,
    this.softHyphenStyle,
    this.softHyphenScript = FlowScript.normal,
    this.softHyphenWidth = 0,
    this.explicitHyphen = false,
  });

  final List<LineAtom> atoms;
  final double width;
  final bool endsWord;
  final TextStyle? softHyphenStyle;
  final FlowScript softHyphenScript;
  final double softHyphenWidth;
  final bool explicitHyphen;

  bool get hasSoftHyphen => softHyphenStyle != null;
  bool get isHyphenBreak => hasSoftHyphen || explicitHyphen;
}

class _RawUnit {
  const new({
    required this.start,
    required this.end,
    this.text,
    this.style,
    this.script = FlowScript.normal,
    this.imageBytes,
    this.imageHeightEm = 0,
    this.isSoftHyphen = false,
    this.isExplicitHyphen = false,
  });

  final int start;
  final int end;
  final String? text;
  final TextStyle? style;
  final FlowScript script;
  final Uint8List? imageBytes;
  final double imageHeightEm;
  final bool isSoftHyphen;
  final bool isExplicitHyphen;
}

/// Splits [block] into spaces, newlines, and word pieces with validated
/// soft-hyphen and explicit-hyphen break points.
List<LineToken> tokenizeBlock({
  required FlowText block,
  required FlowStyle style,
  required TextStyle baseStyle,
  required double baseFontSize,
  required double baseLineHeight,
  required double maxWidth,
  required bool hyphenate,
  required Map<Uint8List, double> imageRatios,
  required double Function(String text, TextStyle textStyle) measure,
}) {
  final tokens = <LineToken>[];
  final word = <_RawUnit>[];
  var offset = 0;

  void flushWord() {
    if (word.isEmpty) return;
    tokens.addAll(
      _buildWordPieces(
        word,
        baseStyle: baseStyle,
        baseFontSize: baseFontSize,
        baseLineHeight: baseLineHeight,
        maxWidth: maxWidth,
        hyphenate: hyphenate,
        imageRatios: imageRatios,
        measure: measure,
      ),
    );
    word.clear();
  }

  for (final span in block.spans) {
    switch (span) {
      case FlowImageSpan():
        word.add(
          _RawUnit(
            start: offset,
            end: offset + 1,
            imageBytes: span.bytes,
            imageHeightEm: span.heightEm,
          ),
        );
        offset += 1;
      case FlowTextSpan():
        final text = span.text;
        final resolved = baseStyle.merge(
          spanTextStyle(
            span,
            block,
            style,
            baseFontSize,
            explicitScriptShift: true,
          ),
        );
        var i = 0;
        while (i < text.length) {
          final unit = text.codeUnitAt(i);
          if (unit == _newlineCode) {
            flushWord();
            tokens.add(NewlineToken(offset + i, offset + i + 1));
            i++;
          } else if (_isSpace(unit)) {
            flushWord();
            final s = i;
            while (i < text.length && _isSpace(text.codeUnitAt(i))) {
              i++;
            }
            final slice = text.substring(s, i);
            tokens.add(
              SpaceToken(
                offset + s,
                offset + i,
                measure(slice, resolved),
                slice,
                resolved,
              ),
            );
          } else if (unit == _shyCode) {
            word.add(
              _RawUnit(
                start: offset + i,
                end: offset + i + 1,
                style: resolved,
                script: span.script,
                isSoftHyphen: true,
              ),
            );
            i++;
          } else if (_isExplicitHyphen(unit)) {
            word.add(
              _RawUnit(
                start: offset + i,
                end: offset + i + 1,
                text: text.substring(i, i + 1),
                style: resolved,
                script: span.script,
                isExplicitHyphen: true,
              ),
            );
            i++;
          } else {
            final s = i;
            while (i < text.length) {
              final c = text.codeUnitAt(i);
              if (c == _newlineCode ||
                  _isSpace(c) ||
                  c == _shyCode ||
                  _isExplicitHyphen(c)) {
                break;
              }
              i++;
            }
            word.add(
              _RawUnit(
                start: offset + s,
                end: offset + i,
                text: text.substring(s, i),
                style: resolved,
                script: span.script,
              ),
            );
          }
        }
        offset += text.length;
    }
  }
  flushWord();
  return tokens;
}

List<PieceToken> _buildWordPieces(
  List<_RawUnit> units, {
  required TextStyle baseStyle,
  required double baseFontSize,
  required double baseLineHeight,
  required double maxWidth,
  required bool hyphenate,
  required Map<Uint8List, double> imageRatios,
  required double Function(String text, TextStyle textStyle) measure,
}) {
  final validShy = hyphenate
      ? _validSoftHyphens(units)
      : List<bool>.filled(units.length, false);
  final pieces = <PieceToken>[];
  var atoms = <LineAtom>[];
  var pieceStart = units.first.start;
  var pieceWidth = 0.0;

  for (var i = 0; i < units.length; i++) {
    final u = units[i];
    if (u.isSoftHyphen) {
      if (atoms.isEmpty) {
        // Consecutive U+00AD: fold into the previous piece's offset range.
        if (pieces.isNotEmpty) {
          final prev = pieces.removeLast();
          pieces.add(
            PieceToken(
              prev.start,
              u.end,
              atoms: prev.atoms,
              width: prev.width,
              endsWord: prev.endsWord,
              softHyphenStyle: prev.softHyphenStyle,
              softHyphenScript: prev.softHyphenScript,
              softHyphenWidth: prev.softHyphenWidth,
              explicitHyphen: prev.explicitHyphen,
            ),
          );
          if (i + 1 < units.length) pieceStart = units[i + 1].start;
        }
        continue;
      }
      final fallbackStyle = u.style;
      if (validShy[i] && fallbackStyle != null) {
        final lastText = atoms.last is TextAtom ? atoms.last as TextAtom : null;
        final hyphenStyle = lastText?.style ?? fallbackStyle;
        final hyphenScript = lastText?.script ?? u.script;
        pieces.add(
          PieceToken(
            pieceStart,
            u.end,
            atoms: atoms,
            width: pieceWidth,
            endsWord: false,
            softHyphenStyle: hyphenStyle,
            softHyphenScript: hyphenScript,
            softHyphenWidth: measure('-', hyphenStyle),
          ),
        );
        atoms = [];
        pieceWidth = 0;
        if (i + 1 < units.length) pieceStart = units[i + 1].start;
      }
      continue;
    }

    final atom = _makeAtom(
      u,
      baseStyle: baseStyle,
      baseFontSize: baseFontSize,
      baseLineHeight: baseLineHeight,
      maxWidth: maxWidth,
      imageRatios: imageRatios,
      measure: measure,
    );
    atoms.add(atom);
    pieceWidth += atom.width;

    if (u.isExplicitHyphen && i + 1 < units.length) {
      pieces.add(
        PieceToken(
          pieceStart,
          u.end,
          atoms: atoms,
          width: pieceWidth,
          endsWord: false,
          explicitHyphen: true,
        ),
      );
      atoms = [];
      pieceWidth = 0;
      pieceStart = units[i + 1].start;
    }
  }

  if (atoms.isNotEmpty || pieces.isEmpty) {
    pieces.add(
      PieceToken(
        pieceStart,
        units.last.end,
        atoms: atoms,
        width: pieceWidth,
        endsWord: true,
      ),
    );
  } else {
    final last = pieces.removeLast();
    pieces.add(
      PieceToken(
        last.start,
        units.last.end,
        atoms: last.atoms,
        width: last.width,
        endsWord: true,
      ),
    );
  }
  return pieces;
}

/// Marks which soft-hyphen units in [units] have at least [_minHyphenLetters]
/// letters on both sides within the same alphabetic run.
List<bool> _validSoftHyphens(List<_RawUnit> units) {
  final valid = List<bool>.filled(units.length, false);
  final entries = <({bool isLetter, int? shyIndex})>[];
  for (var i = 0; i < units.length; i++) {
    final u = units[i];
    if (u.isSoftHyphen) {
      entries.add((isLetter: false, shyIndex: i));
    } else if (u.text case final text?) {
      for (final rune in text.runes) {
        entries.add((
          isLetter: _isLetter(String.fromCharCode(rune)),
          shyIndex: null,
        ));
      }
    } else {
      entries.add((isLetter: false, shyIndex: null));
    }
  }

  for (var i = 0; i < entries.length; i++) {
    final shyIndex = entries[i].shyIndex;
    if (shyIndex == null) continue;
    var before = 0;
    for (var j = i - 1; j >= 0 && before < _minHyphenLetters; j--) {
      if (entries[j].shyIndex != null) continue;
      if (!entries[j].isLetter) break;
      before++;
    }
    var after = 0;
    for (var j = i + 1; j < entries.length && after < _minHyphenLetters; j++) {
      if (entries[j].shyIndex != null) continue;
      if (!entries[j].isLetter) break;
      after++;
    }
    valid[shyIndex] = before >= _minHyphenLetters && after >= _minHyphenLetters;
  }
  return valid;
}

LineAtom _makeAtom(
  _RawUnit u, {
  required TextStyle baseStyle,
  required double baseFontSize,
  required double baseLineHeight,
  required double maxWidth,
  required Map<Uint8List, double> imageRatios,
  required double Function(String text, TextStyle textStyle) measure,
}) {
  if (u.imageBytes case final bytes?) {
    final size = inlineImageSize(
      u.imageHeightEm,
      baseFontSize,
      imageRatios[bytes],
      maxWidth,
    );
    return ImageAtom(u.start, u.end, size.width, size.height, bytes);
  }
  final text = u.text ?? '';
  final resolved = u.style ?? baseStyle;
  return TextAtom(
    u.start,
    u.end,
    measure(text, resolved),
    baseLineHeight,
    text,
    resolved,
    u.script,
  );
}
