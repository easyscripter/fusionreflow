import 'package:freezed_annotation/freezed_annotation.dart';

part 'page_count_key.freezed.dart';

/// Cache key identifying a book's layout parameters and chapter lengths.
@freezed
abstract class PageCountKey with _$PageCountKey {
  /// Creates a cache key.
  const factory({
    required int width,
    required int height,
    required double fontSize,
    required double lineHeight,
    required String fontFamily,
    required double paddingHorizontal,
    required bool justify,
    required bool hyphenate,
    required int chapterCount,
    required int chapterLengthsHash,
  }) = _PageCountKey;

  // ignore: unnecessary_type_name_in_constructor (required by freezed)
  const PageCountKey._();

  /// Creates a [PageCountKey] from a JSON map, or null if malformed.
  static PageCountKey? tryFromJson(Map<String, Object?> json) {
    final width = json['width'];
    final height = json['height'];
    final fontSize = json['fontSize'];
    final lineHeight = json['lineHeight'];
    final fontFamily = json['fontFamily'];
    final paddingHorizontal = json['paddingHorizontal'];
    final justify = json['justify'];
    final hyphenate = json['hyphenate'];
    final chapterCount = json['chapterCount'];
    final chapterLengthsHash = json['chapterLengthsHash'];
    if (width is! num ||
        height is! num ||
        fontSize is! num ||
        lineHeight is! num ||
        fontFamily is! String ||
        paddingHorizontal is! num ||
        justify is! bool ||
        hyphenate is! bool ||
        chapterCount is! int ||
        chapterLengthsHash is! int) {
      return null;
    }
    return PageCountKey(
      width: width.toInt(),
      height: height.toInt(),
      fontSize: fontSize.toDouble(),
      lineHeight: lineHeight.toDouble(),
      fontFamily: fontFamily,
      paddingHorizontal: paddingHorizontal.toDouble(),
      justify: justify,
      hyphenate: hyphenate,
      chapterCount: chapterCount,
      chapterLengthsHash: chapterLengthsHash,
    );
  }

  /// Stable FNV-1a 32-bit hash of chapter character lengths.
  static int hashLengths(List<int> lengths) {
    var hash = 0x811c9dc5;
    for (final len in lengths) {
      hash ^= len;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  /// Serializes this key to JSON.
  Map<String, Object?> toJson() => {
    'width': width,
    'height': height,
    'fontSize': fontSize,
    'lineHeight': lineHeight,
    'fontFamily': fontFamily,
    'paddingHorizontal': paddingHorizontal,
    'justify': justify,
    'hyphenate': hyphenate,
    'chapterCount': chapterCount,
    'chapterLengthsHash': chapterLengthsHash,
  };
}
