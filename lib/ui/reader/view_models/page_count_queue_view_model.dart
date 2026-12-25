import 'dart:async';
import 'dart:collection';
import 'dart:ui' show Size;

import 'package:flow_render/flow_render.dart';
import 'package:freezed_annotation/freezed_annotation.dart' show immutable;
import 'package:fusionreflow/config/flow_paginator_provider.dart';
import 'package:fusionreflow/data/repositories/book_repository.dart';
import 'package:fusionreflow/data/repositories/page_count_repository.dart';
import 'package:fusionreflow/domain/models/page_count_key.dart';
import 'package:fusionreflow/ui/reader/page_count_key_factory.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'page_count_queue_view_model.g.dart';

/// Status of a background page-count job shown on a library book card.
@immutable
class PageCountTaskStatus {
  const new({required this.done, required this.total, required this.key});

  final int done;
  final int total;
  final PageCountKey key;

  double get fraction => total <= 0 ? 0 : (done / total).clamp(0, 1);
}

class _QueuedJob {
  new({
    required this.bookId,
    required this.viewport,
    required this.style,
    this.book,
  });

  final String bookId;
  final Size viewport;
  final FlowStyle style;
  final FlowBook? book;
}

/// Keeps a sequential background queue that counts exact pages per chapter
/// for books and persists results to [PageCountRepository].
@Riverpod(keepAlive: true)
class PageCountQueueViewModel extends _$PageCountQueueViewModel {
  final Queue<_QueuedJob> _queue = Queue();
  final Map<String, Completer<List<int>?>> _waiters = {};
  final Set<String> _pendingIds = {};
  bool _running = false;
  int _foregroundHolds = 0;
  Completer<void>? _foregroundResume;

  @override
  Map<String, PageCountTaskStatus> build() => const {};

  /// Pauses starting new background sections while the reader performs
  /// foreground layout. Calls are reference-counted.
  void pauseForForeground() {
    _foregroundHolds++;
    _foregroundResume ??= Completer<void>();
  }

  /// Releases one foreground hold previously acquired with
  /// [pauseForForeground].
  void resumeFromForeground() {
    if (_foregroundHolds == 0) return;
    _foregroundHolds--;
    if (_foregroundHolds == 0) {
      final completer = _foregroundResume;
      _foregroundResume = null;
      if (completer != null && !completer.isCompleted) completer.complete();
    }
  }

  Future<void> _waitIfForegroundBusy() async {
    while (_foregroundHolds > 0) {
      await _foregroundResume?.future;
      if (!ref.mounted) return;
    }
  }

  /// Schedules background page counting for [bookId] under [viewport]/[style].
  /// Returns a future that completes with exact counts (or null if skipped /
  /// failed).
  Future<List<int>?> enqueue(
    String bookId,
    Size viewport,
    FlowStyle style, {
    FlowBook? book,
  }) {
    final existing = _waiters[bookId];
    if (existing != null) return existing.future;
    final completer = Completer<List<int>?>();
    _waiters[bookId] = completer;
    _pendingIds.add(bookId);
    _queue.add(
      _QueuedJob(bookId: bookId, viewport: viewport, style: style, book: book),
    );
    if (!_running) unawaited(_drain());
    return completer.future;
  }

  /// True when [bookId] is currently queued or being processed.
  bool isActive(String bookId) => _pendingIds.contains(bookId);

  Future<void> _drain() async {
    _running = true;
    try {
      while (_queue.isNotEmpty) {
        if (!ref.mounted) return;
        final job = _queue.removeFirst();
        List<int>? result;
        try {
          result = await _process(job);
        } on Object {
          result = null;
        } finally {
          _pendingIds.remove(job.bookId);
          final completer = _waiters.remove(job.bookId);
          if (completer != null && !completer.isCompleted) {
            completer.complete(result);
          }
          if (ref.mounted && state.containsKey(job.bookId)) {
            state = {...state}..remove(job.bookId);
          }
        }
      }
    } finally {
      _running = false;
    }
  }

  Future<List<int>?> _process(_QueuedJob job) async {
    final book =
        job.book ?? await ref.read(bookRepositoryProvider).open(job.bookId);
    if (!ref.mounted) return null;
    final lengths = [for (final s in book.sections) s.length];
    final key = pageCountKeyOf(job.viewport, job.style, lengths);
    final cache = ref.read(pageCountRepositoryProvider);
    final cached = await cache.read(job.bookId, key);
    if (cached != null) return cached;
    if (!ref.mounted) return null;

    final total = book.sections.length;
    final counts = List<int>.filled(total, 1);
    final paginator = ref.read(backgroundFlowPaginatorProvider);
    final pause = ref.read(backgroundLayoutPauseProvider);

    state = {
      ...state,
      job.bookId: PageCountTaskStatus(done: 0, total: total, key: key),
    };

    for (var i = 0; i < total; i++) {
      await _waitIfForegroundBusy();
      if (!ref.mounted) return null;
      await pause();
      if (!ref.mounted) return null;
      await _waitIfForegroundBusy();
      if (!ref.mounted) return null;
      try {
        final pages = await paginator.paginate(
          book.sections[i],
          job.viewport,
          job.style,
        );
        counts[i] = pages.isEmpty ? 1 : pages.length;
      } on Object {
        counts[i] = 1;
      }
      if (!ref.mounted) return null;
      state = {
        ...state,
        job.bookId: PageCountTaskStatus(done: i + 1, total: total, key: key),
      };
    }

    await cache.write(job.bookId, key, counts);
    return counts;
  }
}
