import 'package:freezed_annotation/freezed_annotation.dart' show immutable;

/// Cache key identifying a book's layout parameters and chapter lengths.
@immutable
class PageCountKey {
  const new({
    required this.width,
    required this.height,
    required this.fontSize,
    required this.lineHeight,
    required this.fontFamily,
    required this.paddingHorizontal,
    required this.justify,
    required this.hyphenate,
    required this.chapterCount,
    required this.chapterLengthsHash,
  });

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

  final int width;
  final int height;
  final double fontSize;
  final double lineHeight;
  final String fontFamily;
  final double paddingHorizontal;
  final bool justify;
  final bool hyphenate;
  final int chapterCount;
  final int chapterLengthsHash;

  PageCountKey copyWith({
    int? width,
    int? height,
    double? fontSize,
    double? lineHeight,
    String? fontFamily,
    double? paddingHorizontal,
    bool? justify,
    bool? hyphenate,
    int? chapterCount,
    int? chapterLengthsHash,
  }) => PageCountKey(
    width: width ?? this.width,
    height: height ?? this.height,
    fontSize: fontSize ?? this.fontSize,
    lineHeight: lineHeight ?? this.lineHeight,
    fontFamily: fontFamily ?? this.fontFamily,
    paddingHorizontal: paddingHorizontal ?? this.paddingHorizontal,
    justify: justify ?? this.justify,
    hyphenate: hyphenate ?? this.hyphenate,
    chapterCount: chapterCount ?? this.chapterCount,
    chapterLengthsHash: chapterLengthsHash ?? this.chapterLengthsHash,
  );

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

  @override
  bool operator ==(Object other) =>
      other is PageCountKey &&
      width == other.width &&
      height == other.height &&
      fontSize == other.fontSize &&
      lineHeight == other.lineHeight &&
      fontFamily == other.fontFamily &&
      paddingHorizontal == other.paddingHorizontal &&
      justify == other.justify &&
      hyphenate == other.hyphenate &&
      chapterCount == other.chapterCount &&
      chapterLengthsHash == other.chapterLengthsHash;

  @override
  int get hashCode => Object.hash(
    width,
    height,
    fontSize,
    lineHeight,
    fontFamily,
    paddingHorizontal,
    justify,
    hyphenate,
    chapterCount,
    chapterLengthsHash,
  );
}
