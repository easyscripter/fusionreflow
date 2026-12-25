import 'dart:ui' show Size;

import 'package:flow_render/flow_render.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/config/flow_paginator_provider.dart';
import 'package:fusionreflow/data/repositories/book_repository.dart';
import 'package:fusionreflow/data/repositories/page_count_repository.dart';
import 'package:fusionreflow/ui/reader/page_count_key_factory.dart';
import 'package:fusionreflow/ui/reader/view_models/page_count_queue_view_model.dart';

import '../../../helpers/book_entry.dart';
import '../../../helpers/fake_book_repository.dart';
import '../../../helpers/fake_page_count_repository.dart';
import '../../../helpers/fake_paginators.dart';
import '../../../helpers/reader_fixtures.dart';

void main() {
  test('counts_books_sequentially_and_persists_to_cache', () async {
    final bookA = threeChapters();
    final bookB = FlowBook('Вторая книга', [
      FlowSection([para(20)], title: 'Раздел 1'),
    ]);
    final bookRepo =
        FakeBookRepository([bookEntry(id: 'a'), bookEntry(id: 'b')])
          ..opened['a'] = bookA
          ..opened['b'] = bookB;
    final cache = FakePageCountRepository();

    final container = ProviderContainer(
      overrides: [
        bookRepositoryProvider.overrideWithValue(bookRepo),
        pageCountRepositoryProvider.overrideWithValue(cache),
        backgroundFlowPaginatorProvider.overrideWithValue(testPaginator),
        backgroundLayoutPauseProvider.overrideWithValue(_noPause),
      ],
    );
    addTearDown(container.dispose);

    final queue = container.read(pageCountQueueViewModelProvider.notifier);
    final f1 = queue.enqueue('a', portrait, testFlowStyle);
    final f2 = queue.enqueue('b', portrait, testFlowStyle);

    final res1 = await f1;
    final res2 = await f2;

    expect(res1, hasLength(3));
    expect(res2, const [1]);
    expect(cache.writeCalls, 2);
    expect(container.read(pageCountQueueViewModelProvider), isEmpty);

    final keyA = pageCountKeyOf(portrait, testFlowStyle, [
      for (final s in bookA.sections) s.length,
    ]);
    expect(await cache.read('a', keyA), res1);
  });

  test('returns_cached_counts_without_relayout', () async {
    final bookA = threeChapters();
    final keyA = pageCountKeyOf(portrait, testFlowStyle, [
      for (final s in bookA.sections) s.length,
    ]);
    final cache = FakePageCountRepository();
    await cache.write('a', keyA, const [2, 3, 1]);
    final bookRepo = FakeBookRepository([bookEntry(id: 'a')])
      ..opened['a'] = bookA;

    final container = ProviderContainer(
      overrides: [
        bookRepositoryProvider.overrideWithValue(bookRepo),
        pageCountRepositoryProvider.overrideWithValue(cache),
        backgroundFlowPaginatorProvider.overrideWithValue(FailingPaginator()),
      ],
    );
    addTearDown(container.dispose);

    final res = await container
        .read(pageCountQueueViewModelProvider.notifier)
        .enqueue('a', portrait, testFlowStyle);
    expect(res, const [2, 3, 1]);
    expect(cache.writeCalls, 1);
  });

  test('uses_background_paginator_and_waits_during_foreground_pause', () async {
    final bookA = threeChapters();
    final bookRepo = FakeBookRepository([bookEntry(id: 'a')])
      ..opened['a'] = bookA;
    final cache = FakePageCountRepository();
    var backgroundCalls = 0;
    final bgPaginator = _CountingPaginator(onCall: () => backgroundCalls++);

    final container = ProviderContainer(
      overrides: [
        bookRepositoryProvider.overrideWithValue(bookRepo),
        pageCountRepositoryProvider.overrideWithValue(cache),
        flowPaginatorProvider.overrideWithValue(FailingPaginator()),
        backgroundFlowPaginatorProvider.overrideWithValue(bgPaginator),
        backgroundLayoutPauseProvider.overrideWithValue(_noPause),
      ],
    );
    addTearDown(container.dispose);

    final queue = container.read(pageCountQueueViewModelProvider.notifier)
      ..pauseForForeground();
    final future = queue.enqueue('a', portrait, testFlowStyle);

    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(backgroundCalls, 0);

    queue.resumeFromForeground();
    final res = await future;
    expect(res, hasLength(3));
    expect(backgroundCalls, 3);
  });
}

class _CountingPaginator implements FlowPaginator {
  new({required this.onCall});

  final void Function() onCall;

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
    onCall();
    return testPaginator.paginate(section, size, style);
  }
}

Future<void> _noPause() async {}
