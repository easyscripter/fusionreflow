import 'dart:math' as math;

import 'package:flow_render/flow_render.dart';
import 'package:flutter/foundation.dart';

/// Default characters per page used only when all laid-out chapters are empty.
const double defaultCharsPerPage = 1500;

/// Maximum number of entries before slider ticks filter to top-level entries.
const int _maxDetailedTicks = 30;

/// Snapshot of page counts across all chapters of a book.
@immutable
class BookPageMetrics {
  const new({required this.chapterLengths, required this.chapterPageCounts});

  /// Character length of each chapter.
  final List<int> chapterLengths;

  /// Exact page count per chapter; null until that chapter is laid out.
  final List<int?> chapterPageCounts;

  /// True when every chapter has an exact page count.
  bool get isExact =>
      chapterPageCounts.length >= chapterLengths.length &&
      chapterPageCounts.take(chapterLengths.length).every((c) => c != null);

  double get _charsPerPage {
    var laidOutChars = 0;
    var laidOutPages = 0;
    final count = math.min(chapterLengths.length, chapterPageCounts.length);
    for (var i = 0; i < count; i++) {
      final pages = chapterPageCounts[i];
      if (pages != null && chapterLengths[i] > 0) {
        laidOutChars += chapterLengths[i];
        laidOutPages += pages;
      }
    }
    return laidOutPages > 0 ? laidOutChars / laidOutPages : defaultCharsPerPage;
  }

  int _pagesOfWith(int chapter, double charsPerPage) {
    if (chapter < 0 || chapter >= chapterLengths.length) return 1;
    if (chapter < chapterPageCounts.length) {
      final exact = chapterPageCounts[chapter];
      if (exact != null) return math.max(1, exact);
    }
    return math.max(1, (chapterLengths[chapter] / charsPerPage).round());
  }

  /// Exact page count of [chapter], or length-based estimate (`>= 1`).
  int pagesOf(int chapter) => _pagesOfWith(chapter, _charsPerPage);

  /// Total pages across the whole book (`>= 1`).
  int get totalPages {
    if (chapterLengths.isEmpty) return 1;
    final cpp = _charsPerPage;
    var total = 0;
    for (var i = 0; i < chapterLengths.length; i++) {
      total += _pagesOfWith(i, cpp);
    }
    return math.max(1, total);
  }

  /// 1-based global page number of the first page of [chapter].
  int chapterStartPage(int chapter) {
    final cpp = _charsPerPage;
    var start = 1;
    final end = chapter.clamp(0, chapterLengths.length);
    for (var i = 0; i < end; i++) {
      start += _pagesOfWith(i, cpp);
    }
    return start;
  }

  /// Exact 1-based start page of [chapter], or null if any chapter in
  /// `0..chapter-1` is not laid out yet.
  int? exactChapterStartPage(int chapter) {
    if (chapter < 0 || chapter >= chapterLengths.length) return null;
    var start = 1;
    for (var i = 0; i < chapter; i++) {
      if (i >= chapterPageCounts.length) return null;
      final count = chapterPageCounts[i];
      if (count == null) return null;
      start += math.max(1, count);
    }
    return start;
  }

  /// 1-based global page number for ([chapter], [pageIndex] 0-based).
  int globalPageOf(int chapter, int pageIndex) {
    final start = chapterStartPage(chapter);
    return (start + pageIndex).clamp(1, totalPages);
  }

  /// Maps a 1-based [globalPage] (clamped to `1..totalPages`) to
  /// `(chapter, pageIndex)` where `pageIndex` is 0-based within `chapter`.
  ({int chapter, int pageIndex}) locate(int globalPage) {
    if (chapterLengths.isEmpty) return (chapter: 0, pageIndex: 0);
    final cpp = _charsPerPage;
    var remaining = globalPage.clamp(1, totalPages) - 1;
    for (var i = 0; i < chapterLengths.length; i++) {
      final pages = _pagesOfWith(i, cpp);
      if (remaining < pages) {
        return (chapter: i, pageIndex: remaining);
      }
      remaining -= pages;
    }
    final last = chapterLengths.length - 1;
    return (chapter: last, pageIndex: math.max(0, _pagesOfWith(last, cpp) - 1));
  }

  /// Normalized positions in `0..1` of chapter start ticks for the slider.
  /// If [toc] has > 30 entries, only entries with `level == 1` are used
  /// (falling back to all sections if no `level == 1` exists and
  /// `sections <= 30`). Excludes `0.0` and `1.0` (edges of the track).
  List<double> chapterTicks(List<FlowTocEntry> toc) {
    if (toc.isEmpty || chapterLengths.isEmpty) return const [];
    final cpp = _charsPerPage;
    // Build prefix sums once so computing all tick positions is O(N).
    final starts = List<int>.filled(chapterLengths.length, 1);
    var total = 0;
    for (var i = 0; i < chapterLengths.length; i++) {
      starts[i] = total + 1;
      total += _pagesOfWith(i, cpp);
    }
    if (total <= 1) return const [];
    final maxStep = total - 1;
    Iterable<int> sections;
    if (toc.length > _maxDetailedTicks) {
      final topLevel = toc
          .where((e) => e.level == 1)
          .map((e) => e.sectionIndex);
      if (topLevel.isNotEmpty) {
        sections = topLevel;
      } else if (chapterLengths.length <= _maxDetailedTicks) {
        sections = Iterable<int>.generate(chapterLengths.length);
      } else {
        return const [];
      }
    } else {
      sections = toc.map((e) => e.sectionIndex);
    }
    final ticks = <double>[];
    final seen = <int>{};
    for (final section in sections) {
      if (section < 0 || section >= chapterLengths.length) continue;
      if (!seen.add(section)) continue;
      final normalized = (starts[section] - 1) / maxStep;
      if (normalized > 0 && normalized < 1) {
        ticks.add(normalized);
      }
    }
    ticks.sort();
    return ticks;
  }
}
