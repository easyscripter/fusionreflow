import 'dart:async';
import 'dart:ui' show Size;

import 'package:flow_render/flow_render.dart';
import 'package:fusionreflow/config/flow_paginator_provider.dart';
import 'package:fusionreflow/config/no_retry.dart';
import 'package:fusionreflow/data/repositories/book_exceptions.dart';
import 'package:fusionreflow/data/repositories/book_repository.dart';
import 'package:fusionreflow/data/repositories/page_count_repository.dart';
import 'package:fusionreflow/domain/models/page_count_key.dart';
import 'package:fusionreflow/domain/models/reading_position.dart';
import 'package:fusionreflow/ui/reader/page_count_key_factory.dart';
import 'package:fusionreflow/ui/reader/reader_page_metrics.dart';
import 'package:fusionreflow/ui/reader/view_models/page_count_queue_view_model.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_state.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reader_view_model.g.dart';

/// Reading of book [bookId]: opens it at the saved position, lays out the
/// current chapter and its neighbours, counts remaining chapters in the
/// background, turns pages, jumps by section or global page, and saves the
/// place.
@Riverpod(retry: noRetry)
class ReaderViewModel extends _$ReaderViewModel {
  /// Bumped by every new layout or jump request and on dispose; an older
  /// request that finishes later is dropped.
  int _generation = 0;
  final Set<int> _inFlight = {};

  /// Neighbour or background chapters whose layout failed, with the error to
  /// show when the reader turns into them.
  final Map<int, (Object, StackTrace)> _failed = {};

  @override
  Future<ReaderState> build(String bookId) async {
    ref.onDispose(() => _generation++);
    final repo = ref.watch(bookRepositoryProvider);
    final book = await repo.open(bookId);
    final entry = await repo.watch(bookId).first;
    if (entry == null) throw BookNotFoundException(bookId);
    final lengths = [for (final s in book.sections) s.length];
    final saved = entry.position;
    final chapter = saved.chapter.clamp(0, book.sections.length - 1);
    return ReaderState(
      book: book,
      position: ReadingPosition(
        chapter: chapter,
        offset: saved.offset.clamp(0, lengths[chapter]),
      ),
      chapterLengths: lengths,
      chapterPageCounts: List<int?>.filled(book.sections.length, null),
    );
  }

  /// Lays the book out for a page of [size]: the first call and every turn
  /// of the phone or change of the window. The page that contains the
  /// position stays open; a request that is not the last one is dropped.
  Future<void> setViewport(Size size, FlowStyle style) async {
    final current = state.value;
    if (current == null) return;
    final prevSize = current.viewport;
    final prevStyle = current.style;
    final sizeChanged = prevSize != size;
    // Theme-only change: keep existing pages visible and reuse cached page
    // counts, but re-run foreground layout so TextPainters receive the new
    // palette colors (textColor/mutedColor/accentColor are baked at layout).
    final themeOnly =
        prevSize != null &&
        prevStyle != null &&
        !sizeChanged &&
        isFlowLayoutEqual(prevStyle, style);
    final token = ++_generation;
    _inFlight.clear();
    _failed.clear();
    final key = pageCountKeyOf(size, style, current.chapterLengths);
    final cachedCounts = themeOnly
        ? null
        : await ref.read(pageCountRepositoryProvider).read(bookId, key);
    if (!_current(token)) return;
    final cacheHit =
        themeOnly ||
        (cachedCounts != null && cachedCounts.length == current.chapterCount);
    final nextCounts = themeOnly
        ? current.chapterPageCounts
        : (cachedCounts != null && cachedCounts.length == current.chapterCount
              ? cachedCounts
              : List<int?>.filled(current.chapterCount, null));
    state = AsyncData(
      current.copyWith(
        viewport: size,
        style: style,
        // Drop stale pages only when the viewport size changes (e.g. rotation)
        // so a portrait page is never drawn clipped to a landscape screen.
        // Keep current pages visible while relayouting style/theme changes so
        // the live preview updates smoothly without flashing a loader.
        pages: sizeChanged ? const {} : current.pages,
        chapterPageCounts: nextCounts,
      ),
    );
    try {
      await _relayout(token, size, style, key, cacheHit: cacheHit);
    } on Object catch (error, stack) {
      // The call is not awaited by the screen: show the error on it.
      if (_current(token)) state = AsyncError(error, stack);
    }
  }

  Future<T> _withForegroundHold<T>(Future<T> Function() action) async {
    final queue = ref.read(pageCountQueueViewModelProvider.notifier)
      ..pauseForForeground();
    try {
      return await action();
    } finally {
      queue.resumeFromForeground();
    }
  }

  Future<void> _relayout(
    int token,
    Size size,
    FlowStyle style,
    PageCountKey key, {
    required bool cacheHit,
  }) async {
    await _withForegroundHold(() async {
      while (true) {
        final chapter = state.requireValue.chapterIndex;
        final laidOut = await _layout(chapter, size, style);
        if (!_current(token)) return;
        final latest = state.requireValue;
        if (latest.chapterIndex != chapter) continue; // the user turned a page
        // Only the page index follows the new layout. The position stays the
        // same: replacing it with the start of the new page would walk the
        // book back with every turn of the phone.
        state = AsyncData(
          latest.copyWith(
            pages: {chapter: laidOut},
            pageIndex: pageIndexOf(laidOut, latest.position.offset),
            chapterPageCounts: _withPageCount(
              latest.chapterPageCounts,
              latest.chapterCount,
              chapter,
              laidOut.length,
            ),
          ),
        );
        break;
      }
      await _layoutNeighbours(token);
    });
    if (!_current(token) || cacheHit) return;
    unawaited(_countRemainingChapters(token, size, style, key));
  }

  /// Turns the page by [delta] (only the sign counts); at the edges of the
  /// book nothing happens. Saves the place after the page is shown.
  Future<void> showPage(int delta) async {
    final current = state.value;
    final pages = current?.currentPages;
    if (current == null || pages == null || delta == 0) return;
    var chapter = current.chapterIndex;
    var index = current.pageIndex + delta.sign;
    if (index >= pages.length) {
      chapter++;
      index = 0;
    } else if (index < 0) {
      chapter--;
      index = (current.pages[chapter]?.length ?? 0) - 1;
    }
    final target = current.pages[chapter];
    if (target == null || index < 0) return; // edge of the book or not ready
    if (_failed[chapter] case (final error, final stack)) {
      state = AsyncError(error, stack);
      return;
    }
    final position = ReadingPosition(
      chapter: chapter,
      offset: target[index].start,
    );
    final shown = current.copyWith(
      position: position,
      pageIndex: index,
      pages: {
        for (final e in current.pages.entries)
          if ((e.key - chapter).abs() <= 1) e.key: e.value,
      },
    );
    state = AsyncData(shown);
    await _save(shown);
    await _layoutNeighbours(_generation);
  }

  /// Jumps to the start of [sectionIndex] (clamped to valid chapters),
  /// keeping already counted [ReaderState.chapterPageCounts].
  Future<void> jumpToSection(int sectionIndex) async {
    final current = state.value;
    if (current == null) return;
    final target = sectionIndex.clamp(0, current.chapterCount - 1);
    await _jumpTo(target, 0);
  }

  /// Jumps to the 1-based [globalPage] (clamped to `1..totalPages`).
  Future<void> jumpToGlobalPage(int globalPage) async {
    final current = state.value;
    if (current == null) return;
    final (:chapter, :pageIndex) = current.pageMetrics.locate(globalPage);
    if (chapter == current.chapterIndex) {
      final currentPages = current.currentPages;
      if (currentPages != null && currentPages.isNotEmpty) {
        final clamped = pageIndex.clamp(0, currentPages.length - 1);
        final shown = current.copyWith(
          position: ReadingPosition(
            chapter: chapter,
            offset: currentPages[clamped].start,
          ),
          pageIndex: clamped,
        );
        state = AsyncData(shown);
        await _save(shown);
        return;
      }
    }
    await _jumpTo(chapter, pageIndex);
  }

  Future<void> _jumpTo(int chapter, int desiredPageIndex) async {
    final current = state.value;
    final size = current?.viewport;
    final style = current?.style;
    if (current == null || size == null || style == null) return;
    final token = ++_generation;
    _inFlight.clear();
    List<FlowPage> laidOut;
    final cached = current.pages[chapter];
    if (cached != null && !_failed.containsKey(chapter)) {
      laidOut = cached;
    } else {
      try {
        laidOut = await _withForegroundHold(
          () => _layout(chapter, size, style),
        );
      } on Object catch (error, stack) {
        if (_current(token)) state = AsyncError(error, stack);
        return;
      }
      if (!_current(token)) return;
      _failed.remove(chapter);
    }
    final latest = state.requireValue;
    final clampedIndex = desiredPageIndex.clamp(0, laidOut.length - 1);
    final keptPages = <int, List<FlowPage>>{
      for (final e in latest.pages.entries)
        if ((e.key - chapter).abs() <= 1) e.key: e.value,
      chapter: laidOut,
    };
    final shown = latest.copyWith(
      position: ReadingPosition(
        chapter: chapter,
        offset: laidOut[clampedIndex].start,
      ),
      pageIndex: clampedIndex,
      pages: keptPages,
      chapterPageCounts: _withPageCount(
        latest.chapterPageCounts,
        latest.chapterCount,
        chapter,
        laidOut.length,
      ),
    );
    state = AsyncData(shown);
    await _save(shown);
    if (!_current(token)) return;
    await _layoutNeighbours(token);
    if (!_current(token)) return;
    final afterNeighbours = state.requireValue;
    if (afterNeighbours.isTotalExact) return;
    final key = pageCountKeyOf(size, style, afterNeighbours.chapterLengths);
    unawaited(_countRemainingChapters(token, size, style, key));
  }

  Future<void> _save(ReaderState shown) async {
    try {
      await ref
          .read(bookRepositoryProvider)
          .savePosition(bookId, shown.position, shown.progress);
    } on BookNotFoundException {
      // The book was deleted while it was open: nothing to save.
    } on Object {
      if (!ref.mounted) return;
      final latest = state.requireValue;
      state = AsyncData(latest.copyWith(saveFailures: latest.saveFailures + 1));
    }
  }

  bool _current(int token) => ref.mounted && token == _generation;

  List<int?> _withPageCount(
    List<int?> counts,
    int chapterCount,
    int chapter,
    int pageCount,
  ) {
    final next = counts.length == chapterCount
        ? List<int?>.from(counts)
        : List<int?>.filled(chapterCount, null);
    next[chapter] = pageCount;
    return next;
  }

  Future<List<FlowPage>> _layout(int chapter, Size size, FlowStyle style) => ref
      .read(flowPaginatorProvider)
      .paginate(state.requireValue.book.sections[chapter], size, style);

  Future<List<FlowPage>> _layoutBackground(
    int chapter,
    Size size,
    FlowStyle style,
  ) => ref
      .read(backgroundFlowPaginatorProvider)
      .paginate(state.requireValue.book.sections[chapter], size, style);

  /// Lays out the chapters next to the current one that are not ready.
  Future<void> _layoutNeighbours(int token) async {
    for (final step in const [1, -1]) {
      if (!_current(token)) return;
      final s = state.requireValue;
      final chapter = s.chapterIndex + step;
      final size = s.viewport;
      final style = s.style;
      if (size == null ||
          style == null ||
          chapter < 0 ||
          chapter >= s.chapterCount ||
          s.pages.containsKey(chapter) ||
          !_inFlight.add(chapter)) {
        continue;
      }
      List<FlowPage> laidOut;
      try {
        laidOut = await _withForegroundHold(
          () => _layout(chapter, size, style),
        );
      } on Object catch (error, stack) {
        // The page being read stays: the error is shown when the reader
        // turns into the broken chapter (an empty page stands for it).
        if (!_current(token)) return;
        _failed[chapter] = (error, stack);
        laidOut = [
          FlowPage(
            start: 0,
            end: s.chapterLengths[chapter],
            items: const [],
            last: true,
          ),
        ];
      } finally {
        _inFlight.remove(chapter);
      }
      if (!_current(token)) return;
      final latest = state.requireValue;
      if ((latest.chapterIndex - chapter).abs() > 1) continue;
      state = AsyncData(
        latest.copyWith(
          pages: {...latest.pages, chapter: laidOut},
          chapterPageCounts: _withPageCount(
            latest.chapterPageCounts,
            latest.chapterCount,
            chapter,
            laidOut.length,
          ),
        ),
      );
    }
  }

  /// Counts exact pages for all remaining chapters without keeping distant
  /// `FlowPage` lists in memory, and persists them to [PageCountRepository].
  Future<void> _countRemainingChapters(
    int token,
    Size size,
    FlowStyle style,
    PageCountKey key,
  ) async {
    final chapterCount = state.requireValue.chapterCount;
    final pending = <int, int>{};
    final pause = ref.read(backgroundLayoutPauseProvider);

    for (var i = 0; i < chapterCount; i++) {
      if (!_current(token)) return;
      final current = state.requireValue;
      if (i < current.chapterPageCounts.length &&
          current.chapterPageCounts[i] != null) {
        continue;
      }
      await pause();
      if (!_current(token)) return;
      int pageCount;
      try {
        final laidOut = await _layoutBackground(i, size, style);
        pageCount = laidOut.length;
      } on Object catch (error, stack) {
        if (!_current(token)) return;
        _failed[i] = (error, stack);
        pageCount = 1;
      }
      if (!_current(token)) return;
      pending[i] = pageCount;
    }

    if (!_current(token)) return;
    final latest = state.requireValue;
    final next = latest.chapterPageCounts.length == latest.chapterCount
        ? List<int?>.from(latest.chapterPageCounts)
        : List<int?>.filled(latest.chapterCount, null);
    for (final entry in pending.entries) {
      if (entry.key < next.length) next[entry.key] = entry.value;
    }
    if (pending.isNotEmpty) {
      state = AsyncData(latest.copyWith(chapterPageCounts: next));
    }
    if (next.every((c) => c != null && c >= 1)) {
      await ref.read(pageCountRepositoryProvider).write(bookId, key, [
        for (final c in next) c ?? 1,
      ]);
    }
  }
}
