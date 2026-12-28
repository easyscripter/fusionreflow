import 'package:flutter/foundation.dart';

/// A table of contents entry pointing to a section of a `FlowBook`.
@immutable
class FlowTocEntry {
  const new({
    required this.title,
    required this.level,
    required this.sectionIndex,
  });

  /// Entry title without soft hyphens (`U+00AD`).
  final String title;

  /// Nesting level (`1` = top level, `2` = subsection, etc.; `>= 1`).
  final int level;

  /// Index of the section in `FlowBook.sections` where this entry starts.
  final int sectionIndex;

  @override
  bool operator ==(Object other) =>
      other is FlowTocEntry &&
      title == other.title &&
      level == other.level &&
      sectionIndex == other.sectionIndex;

  @override
  int get hashCode => Object.hash(title, level, sectionIndex);
}
