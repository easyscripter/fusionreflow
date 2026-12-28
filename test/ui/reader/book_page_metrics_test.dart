import 'package:flow_render/flow_render.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/ui/reader/book_page_metrics.dart';

void main() {
  test('estimates_unlaid_chapters_by_char_density', () {
    const metrics = BookPageMetrics(
      chapterLengths: [3000, 3000, 3000],
      chapterPageCounts: [3, null, null],
    );
    expect(metrics.isExact, isFalse);
    expect(metrics.pagesOf(0), 3);
    expect(metrics.pagesOf(1), 3);
    expect(metrics.pagesOf(2), 3);
    expect(metrics.totalPages, 9);
    expect(metrics.globalPageOf(0, 1), 2);
    expect(metrics.globalPageOf(1, 0), 4);
  });

  test('estimates_with_default_density_when_no_chapters_laid_out', () {
    const metrics = BookPageMetrics(
      chapterLengths: [3000, 0],
      chapterPageCounts: [null, null],
    );
    expect(metrics.isExact, isFalse);
    expect(metrics.pagesOf(0), 2);
    expect(metrics.pagesOf(1), 1);
    expect(metrics.totalPages, 3);
  });

  test('exact_counts_when_all_chapters_laid_out', () {
    const metrics = BookPageMetrics(
      chapterLengths: [1000, 2000, 500],
      chapterPageCounts: [3, 5, 2],
    );
    expect(metrics.isExact, isTrue);
    expect(metrics.totalPages, 10);
    expect(metrics.chapterStartPage(0), 1);
    expect(metrics.chapterStartPage(1), 4);
    expect(metrics.chapterStartPage(2), 9);
    expect(metrics.exactChapterStartPage(2), 9);
  });

  test('exact_chapter_start_page_null_until_prefix_ready', () {
    const metrics = BookPageMetrics(
      chapterLengths: [1000, 1000, 1000],
      chapterPageCounts: [3, null, 2],
    );
    expect(metrics.exactChapterStartPage(0), 1);
    expect(metrics.exactChapterStartPage(1), 4);
    expect(metrics.exactChapterStartPage(2), isNull);
  });

  test('locate_maps_global_page_and_clamps_edges', () {
    const metrics = BookPageMetrics(
      chapterLengths: [1000, 2000, 500],
      chapterPageCounts: [3, 5, 2],
    );
    expect(metrics.locate(1), (chapter: 0, pageIndex: 0));
    expect(metrics.locate(3), (chapter: 0, pageIndex: 2));
    expect(metrics.locate(4), (chapter: 1, pageIndex: 0));
    expect(metrics.locate(8), (chapter: 1, pageIndex: 4));
    expect(metrics.locate(9), (chapter: 2, pageIndex: 0));
    expect(metrics.locate(10), (chapter: 2, pageIndex: 1));
    expect(metrics.locate(-5), (chapter: 0, pageIndex: 0));
    expect(metrics.locate(999), (chapter: 2, pageIndex: 1));
  });

  test('chapter_ticks_filters_deep_levels_above_30', () {
    final counts = List<int?>.filled(40, 1);
    final lengths = List<int>.filled(40, 100);
    final metrics = BookPageMetrics(
      chapterLengths: lengths,
      chapterPageCounts: counts,
    );
    final toc = [
      for (var i = 0; i < 40; i++)
        FlowTocEntry(
          title: 'Item $i',
          level: i % 10 == 0 ? 1 : 2,
          sectionIndex: i,
        ),
    ];
    final ticks = metrics.chapterTicks(toc);
    // Level 1 entries are at sections 0, 10, 20, 30.
    // Section 0 is at 0.0 and excluded; 10/39, 20/39, 30/39 remain.
    expect(ticks, hasLength(3));
    expect(ticks[0], closeTo(10 / 39, 1e-6));
    expect(ticks[1], closeTo(20 / 39, 1e-6));
    expect(ticks[2], closeTo(30 / 39, 1e-6));
  });

  test('chapter_ticks_empty_for_single_page_or_empty_toc', () {
    const single = BookPageMetrics(
      chapterLengths: [100],
      chapterPageCounts: [1],
    );
    expect(
      single.chapterTicks(const [
        FlowTocEntry(title: 'Only', level: 1, sectionIndex: 0),
      ]),
      isEmpty,
    );
    const multi = BookPageMetrics(
      chapterLengths: [100, 100],
      chapterPageCounts: [2, 2],
    );
    expect(multi.chapterTicks(const []), isEmpty);
  });
}
