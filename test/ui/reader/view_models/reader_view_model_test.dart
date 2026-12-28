import 'dart:ui' show Size;

import 'package:flow_render/flow_render.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/config/flow_paginator_provider.dart';
import 'package:fusionreflow/data/repositories/book_exceptions.dart';
import 'package:fusionreflow/data/repositories/book_repository.dart';
import 'package:fusionreflow/data/repositories/page_count_repository.dart';
import 'package:fusionreflow/domain/models/reading_position.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_state.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_view_model.dart';

import '../../../helpers/book_entry.dart';
import '../../../helpers/fake_book_repository.dart';
import '../../../helpers/fake_page_count_repository.dart';
import '../../../helpers/fake_paginators.dart';
import '../../../helpers/reader_fixtures.dart';

const _id = 'b1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeBookRepository repo;
  late ProviderContainer container;

  ReaderViewModel vm() => container.read(readerViewModelProvider(_id).notifier);
  ReaderState state() =>
      container.read(readerViewModelProvider(_id)).requireValue;

  Future<void> start({
    ReadingPosition position = ReadingPosition.start,
    FlowBook? book,
    Size? size = portrait,
    FlowPaginator? paginator,
    FlowPaginator? backgroundPaginator,
  }) async {
    repo = FakeBookRepository([bookEntry(id: _id, position: position)])
      ..opened[_id] = book ?? threeChapters();
    container = ProviderContainer(
      overrides: [
        bookRepositoryProvider.overrideWithValue(repo),
        pageCountRepositoryProvider.overrideWithValue(
          FakePageCountRepository(),
        ),
        if (paginator != null)
          flowPaginatorProvider.overrideWithValue(paginator),
        if (backgroundPaginator != null)
          backgroundFlowPaginatorProvider.overrideWithValue(
            backgroundPaginator,
          ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(readerViewModelProvider(_id), (_, _) {});
    await container.read(readerViewModelProvider(_id).future);
    if (size != null) await vm().setViewport(size, testFlowStyle);
  }

  test('loads the book before the viewport is known', () async {
    await start(size: null);

    expect(state().book.title, 'Книга');
    expect(state().currentPage, isNull);
    expect(state().viewport, isNull);
    expect(repo.openCalls, [_id]);
  });

  test('opens_at_saved_position', () async {
    await start(position: const ReadingPosition(chapter: 1, offset: 2000));

    final s = state();
    expect(s.chapterIndex, 1);
    expect(s.currentPage?.contains(2000), isTrue);
    expect(s.chapterTitle, 'Вторая');
    expect(s.pages.keys.toSet(), {0, 1, 2});
  });

  test('clamps_position_outside_book', () async {
    await start(
      position: const ReadingPosition(chapter: 99, offset: 1000000000),
    );

    final s = state();
    expect(s.chapterIndex, 2);
    expect(s.currentPage?.last, isTrue);
    expect(s.pageInChapter, s.pagesInChapter);
    expect(s.pages.keys.toSet(), {1, 2});
    expect(s.percent, 100);
  });

  test('negative position is clamped to the start', () async {
    await start(position: const ReadingPosition(chapter: -3, offset: -5));

    expect(state().chapterIndex, 0);
    expect(state().pageInChapter, 1);
    expect(state().percent, 0);
  });

  test('missing book fails with not found', () async {
    repo = FakeBookRepository([bookEntry(id: _id)]);
    container = ProviderContainer(
      overrides: [bookRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    container.listen(readerViewModelProvider(_id), (_, _) {});

    await expectLater(
      container.read(readerViewModelProvider(_id).future),
      throwsA(isA<BookNotFoundException>()),
    );
  });

  test('book removed from the library fails with not found', () async {
    repo = FakeBookRepository()..opened[_id] = threeChapters();
    container = ProviderContainer(
      overrides: [bookRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    container.listen(readerViewModelProvider(_id), (_, _) {});

    await expectLater(
      container.read(readerViewModelProvider(_id).future),
      throwsA(isA<BookNotFoundException>()),
    );
  });

  test('next_page_saves_position', () async {
    await start();
    final first = state().currentPage!;

    await vm().showPage(1);

    final s = state();
    expect(s.pageInChapter, 2);
    final page = s.currentPage!;
    expect(page.start, first.end);
    final total = threeChapters().sections.fold<int>(0, (a, b) => a + b.length);
    expect(repo.saved, hasLength(1));
    final (id, position, progress) = repo.saved.single;
    expect(id, _id);
    expect(position, ReadingPosition(chapter: 0, offset: page.start));
    expect(progress, closeTo(page.start / total, 1e-9));
    expect(s.percent, (progress * 100).floor());
  });

  test('crosses_chapter_boundary', () async {
    await start();
    final pages0 = state().pages[0]!;
    for (var i = 1; i < pages0.length; i++) {
      await vm().showPage(1);
    }
    expect(state().chapterIndex, 0);
    expect(state().currentPage, pages0.last);

    await vm().showPage(1);

    expect(state().chapterIndex, 1);
    expect(state().pageInChapter, 1);
    expect(state().chapterTitle, 'Вторая');
    expect(repo.saved.last.$2, const ReadingPosition(chapter: 1, offset: 0));

    await vm().showPage(-1);

    expect(state().chapterIndex, 0);
    expect(state().currentPage, pages0.last);
    expect(state().pages.keys.toSet(), {0, 1});
  });

  test('stops_at_book_edges', () async {
    await start();

    await vm().showPage(-1);
    expect(state().pageInChapter, 1);
    expect(repo.saved, isEmpty);

    await start(position: const ReadingPosition(chapter: 2, offset: 1000000));
    final last = state().currentPage;
    await vm().showPage(1);
    expect(state().currentPage, last);
    expect(repo.saved, isEmpty);
  });

  test('neighbour pages follow the current one', () async {
    await start();
    expect(state().previousPage, isNull);
    expect(state().nextPage, state().currentPages![1]);

    await vm().showPage(1);
    expect(state().previousPage, state().currentPages![0]);

    final s = state();
    expect(s.pagesInChapter, s.currentPages!.length);
    // Last page of chapter 0: next is the first page of chapter 1.
    for (var i = 2; i < s.pagesInChapter; i++) {
      await vm().showPage(1);
    }
    expect(state().nextPage, state().pages[1]!.first);
  });

  test('resize_keeps_fragment', () async {
    await start(position: const ReadingPosition(chapter: 1, offset: 2500));
    final page = state().currentPage;

    // Several turns of the phone without paging: nothing drifts.
    for (var i = 0; i < 6; i++) {
      await vm().setViewport(landscape, testFlowStyle);
      expect(state().currentPage?.contains(2500), isTrue);
      await vm().setViewport(portrait, testFlowStyle);
      expect(state().position.offset, 2500);
    }

    expect(state().currentPage?.start, page?.start);
    expect(repo.saved, isEmpty);
  });

  test('rotation_after_paging_keeps_first_char_of_page', () async {
    await start(position: const ReadingPosition(chapter: 1, offset: 0));
    for (var i = 0; i < 3; i++) {
      await vm().showPage(1);
    }
    final shown = state().currentPage!.start;

    for (var i = 0; i < 6; i++) {
      await vm().setViewport(landscape, testFlowStyle);
      expect(state().currentPage!.contains(shown), isTrue);
      await vm().setViewport(portrait, testFlowStyle);
      expect(state().currentPage!.start, shown);
    }
    expect(state().position.offset, shown);
  });

  test('stale_relayout_is_dropped', () async {
    final paginator = GatedPaginator();
    await start(size: null, paginator: paginator);

    final first = vm().setViewport(portrait, testFlowStyle);
    final second = vm().setViewport(landscape, testFlowStyle);
    // The new layout finishes first, the old one after it.
    await paginator.release(landscape);
    await paginator.release(portrait);
    await Future.wait([first, second]);

    expect(state().viewport, landscape);
    expect(
      state().currentPages!.single.items,
      isEmpty,
      reason: 'a gated page has no items',
    );
    expect(state().currentPages!.single.end, landscape.width);
  });

  test('a failed layout is shown as an error', () async {
    await start(size: null, paginator: FailingPaginator());

    await vm().setViewport(portrait, testFlowStyle);

    final value = container.read(readerViewModelProvider(_id));
    expect(value.hasError, isTrue);
  });

  test(
    'a broken neighbour chapter does not hide the page being read',
    () async {
      final broken = threeChapters().sections[1];
      await start(paginator: FailingSectionPaginator(broken));

      var value = container.read(readerViewModelProvider(_id));
      expect(value.hasError, isFalse);
      expect(state().currentPage, isNotNull);
      expect(state().chapterIndex, 0);

      // Turning into it shows the error.
      final last = state().pagesInChapter;
      for (var i = 1; i < last; i++) {
        await vm().showPage(1);
      }
      await vm().showPage(1);

      value = container.read(readerViewModelProvider(_id));
      expect(value.hasError, isTrue);
    },
  );

  test('showPage before the viewport is known does nothing', () async {
    await start(size: null);

    await vm().showPage(1);

    expect(repo.saved, isEmpty);
    expect(state().position, ReadingPosition.start);
  });

  test('save_failure_reports_error', () async {
    await start();
    repo.saveError = Exception('disk full');

    await vm().showPage(1);

    expect(state().saveFailures, 1);
    expect(state().pageInChapter, 2);

    repo.saveError = const BookNotFoundException(_id);
    await vm().showPage(1);

    expect(state().saveFailures, 1);
    expect(state().pageInChapter, 3);
  });

  test('empty book has one empty page', () async {
    await start(book: const FlowBook('Пусто', [FlowSection([])]));

    expect(state().currentPage?.items, isEmpty);
    expect(state().pagesInChapter, 1);
    expect(state().percent, 100);
    await vm().showPage(1);
    expect(repo.saved, isEmpty);
  });

  test('a late relayout does not resurrect a disposed model', () async {
    await start(size: null);
    final pending = vm().setViewport(portrait, testFlowStyle);
    container.dispose();

    await pending;
  });

  test('progress is weighted by the text of the chapters', () {
    // Chapter 4 of 5 is long, but the book is dominated by the last one.
    const state = ReaderState(
      book: FlowBook('', [FlowSection([])]),
      position: ReadingPosition(chapter: 3, offset: 30000),
      chapterLengths: [759, 21, 1823, 60013, 5066792],
    );

    expect(state.progress, closeTo((2603 + 30000) / 5129408, 1e-12));
    expect(state.progress * 100, lessThan(1));
  });

  FlowBook sixChapters() => FlowBook('Шесть глав', [
    for (var i = 0; i < 6; i++)
      FlowSection([
        FlowText([FlowTextSpan('Слово ' * 400)]),
      ], title: 'Глава ${i + 1}'),
  ]);

  Future<void> waitForExactCounts() async {
    for (var i = 0; i < 50; i++) {
      if (state().isTotalExact) return;
      await Future<void>.delayed(Duration.zero);
    }
  }

  test(
    'background_counts_all_chapters_without_keeping_distant_pages',
    () async {
      await start(book: sixChapters());
      await waitForExactCounts();

      final s = state();
      expect(s.isTotalExact, isTrue);
      expect(s.chapterPageCounts, hasLength(6));
      expect(s.chapterPageCounts.every((c) => c != null && c >= 1), isTrue);
      expect(s.pages.keys.toSet(), {0, 1});
    },
  );

  test('relayout_cancels_stale_background_count', () async {
    final paginator = GatedPaginator();
    await start(
      size: null,
      book: sixChapters(),
      paginator: paginator,
      backgroundPaginator: paginator,
    );

    final first = vm().setViewport(portrait, testFlowStyle);
    final second = vm().setViewport(landscape, testFlowStyle);
    await paginator.release(landscape);
    await paginator.release(portrait);
    await Future.wait([first, second]);
    await waitForExactCounts();

    final s = state();
    expect(s.viewport, landscape);
    expect(s.isTotalExact, isTrue);
    expect(s.chapterPageCounts, everyElement(1));
  });

  test('jump_to_section_loads_chapter_and_saves_position', () async {
    await start(book: sixChapters());
    await waitForExactCounts();
    final countsBefore = List<int?>.from(state().chapterPageCounts);

    await vm().jumpToSection(4);

    final s = state();
    expect(s.position, const ReadingPosition(chapter: 4, offset: 0));
    expect(s.pageIndex, 0);
    expect(s.pages.keys.toSet(), {3, 4, 5});
    expect(s.chapterPageCounts, countsBefore);
    expect(repo.saved.last.$2, const ReadingPosition(chapter: 4, offset: 0));
  });

  test('jump_to_global_page_lands_on_target_page_and_saves', () async {
    await start(book: sixChapters());
    await waitForExactCounts();
    final targetGlobal = (state().totalPages ~/ 2).clamp(2, state().totalPages);
    final expected = state().pageMetrics.locate(targetGlobal);

    await vm().jumpToGlobalPage(targetGlobal);

    final s = state();
    expect(s.chapterIndex, expected.chapter);
    expect(s.pageIndex, expected.pageIndex);
    expect(s.position.offset, s.currentPage!.start);
    expect(repo.saved.last.$2, s.position);
  });

  test('jump_clamps_out_of_range_values', () async {
    await start(book: sixChapters());
    await waitForExactCounts();

    await vm().jumpToSection(999);
    expect(state().chapterIndex, 5);
    expect(state().pageIndex, 0);

    await vm().jumpToGlobalPage(0);
    expect(state().chapterIndex, 0);
    expect(state().pageIndex, 0);
    expect(state().globalPage, 1);
  });

  test('background_count_uses_background_paginator', () async {
    final bgPaginator = _RecordingPaginator();
    final fgPaginator = _RecordingPaginator();
    await start(
      book: sixChapters(),
      paginator: fgPaginator,
      backgroundPaginator: bgPaginator,
    );
    await waitForExactCounts();

    // Foreground laid out chapter 0 and neighbour 1.
    expect(fgPaginator.calls, 2);
    // Background counted chapters 2, 3, 4, 5.
    expect(bgPaginator.calls, 4);
    expect(state().isTotalExact, isTrue);
  });
}

class _RecordingPaginator implements FlowPaginator {
  int calls = 0;

  @override
  LineBreaker get lineBreaker => const GreedyLineBreaker();

  @override
  Future<void> Function() get pause => _noPause;

  @override
  Future<List<FlowPage>> paginate(
    FlowSection section,
    Size size,
    FlowStyle style,
  ) {
    calls++;
    return testPaginator.paginate(section, size, style);
  }
}

Future<void> _noPause() async {}
