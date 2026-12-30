import 'dart:ui' show Size;

import 'package:flow_render/flow_render.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/config/flow_paginator_provider.dart';
import 'package:fusionreflow/data/repositories/book_repository.dart';
import 'package:fusionreflow/data/repositories/page_count_repository.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';
import 'package:fusionreflow/domain/models/reading_position.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/reader/page_count_key_factory.dart';
import 'package:fusionreflow/ui/reader/reader_page_metrics.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_state.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_view_model.dart';

import '../../../helpers/book_entry.dart';
import '../../../helpers/fake_book_repository.dart';
import '../../../helpers/fake_page_count_repository.dart';
import '../../../helpers/fake_paginators.dart';
import '../../../helpers/reader_fixtures.dart';

const _id = 'b1';

class _CountingPaginator implements FlowPaginator {
  int calls = 0;
  final List<FlowStyle> seenStyles = [];

  @override
  LineBreaker get lineBreaker => const GreedyLineBreaker();

  @override
  Future<void> Function() get pause => testPaginator.pause;

  @override
  Future<List<FlowPage>> paginate(
    FlowSection section,
    Size size,
    FlowStyle style,
  ) {
    calls++;
    seenStyles.add(style);
    return testPaginator.paginate(section, size, style);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'reader_relayout_preserves_position_on_font_size_and_font_change',
    () async {
      final repo = FakeBookRepository([
        bookEntry(
          id: _id,
          position: const ReadingPosition(chapter: 0, offset: 2000),
        ),
      ])..opened[_id] = threeChapters();
      final container = ProviderContainer(
        overrides: [
          bookRepositoryProvider.overrideWithValue(repo),
          pageCountRepositoryProvider.overrideWithValue(
            FakePageCountRepository(),
          ),
          flowPaginatorProvider.overrideWithValue(testPaginator),
          backgroundFlowPaginatorProvider.overrideWithValue(testPaginator),
        ],
      );
      addTearDown(container.dispose);
      container.listen(readerViewModelProvider(_id), (_, _) {});
      await container.read(readerViewModelProvider(_id).future);
      final vm = container.read(readerViewModelProvider(_id).notifier);

      final initialStyle = flowStyleOf(
        ReaderSettings.defaults,
        portrait.width,
        ReaderPalette.light,
      );
      await vm.setViewport(portrait, initialStyle);

      final before = container.read(readerViewModelProvider(_id)).requireValue;
      expect(before.chapterIndex, 0);
      expect(before.currentPage?.contains(2000), isTrue);

      final largerStyle = flowStyleOf(
        const ReaderSettings(font: ReaderFont.ptSerif, fontSize: 26),
        portrait.width,
        ReaderPalette.light,
      );
      await vm.setViewport(portrait, largerStyle);

      final after = container.read(readerViewModelProvider(_id)).requireValue;
      expect(after.chapterIndex, 0);
      expect(after.pageIndex, greaterThan(0));
      expect(after.currentPage?.contains(2000), isTrue);
    },
  );

  test('reader_theme_change_hits_page_count_cache', () async {
    final book = threeChapters();
    final repo = FakeBookRepository([bookEntry(id: _id)])..opened[_id] = book;
    final countsRepo = FakePageCountRepository();
    final backgroundPaginator = _CountingPaginator();
    final container = ProviderContainer(
      overrides: [
        bookRepositoryProvider.overrideWithValue(repo),
        pageCountRepositoryProvider.overrideWithValue(countsRepo),
        flowPaginatorProvider.overrideWithValue(testPaginator),
        backgroundFlowPaginatorProvider.overrideWithValue(backgroundPaginator),
      ],
    );
    addTearDown(container.dispose);
    container.listen(readerViewModelProvider(_id), (_, _) {});
    await container.read(readerViewModelProvider(_id).future);
    final vm = container.read(readerViewModelProvider(_id).notifier);

    final lightStyle = flowStyleOf(
      ReaderSettings.defaults,
      portrait.width,
      ReaderPalette.light,
    );
    final sepiaStyle = flowStyleOf(
      const ReaderSettings(theme: ReaderTheme.sepia),
      portrait.width,
      ReaderPalette.sepia,
    );
    final lengths = [for (final s in book.sections) s.length];
    final keyLight = pageCountKeyOf(portrait, lightStyle, lengths);
    final keySepia = pageCountKeyOf(portrait, sepiaStyle, lengths);
    expect(keySepia, keyLight);

    await countsRepo.write(_id, keyLight, [5, 7, 9]);
    await vm.setViewport(portrait, lightStyle);
    final s1 = container.read(readerViewModelProvider(_id)).requireValue;
    expect(s1.isTotalExact, isTrue);

    final callsBefore = backgroundPaginator.calls;
    await vm.setViewport(portrait, sepiaStyle);
    final s2 = container.read(readerViewModelProvider(_id)).requireValue;
    expect(s2.isTotalExact, isTrue);
    expect(s2.totalPages, s1.totalPages);
    expect(backgroundPaginator.calls, callsBefore);
  });

  test(
    'reader_style_change_keeps_current_page_visible_during_relayout',
    () async {
      final repo = FakeBookRepository([bookEntry(id: _id)])
        ..opened[_id] = threeChapters();
      final foregroundPaginator = _CountingPaginator();
      final container = ProviderContainer(
        overrides: [
          bookRepositoryProvider.overrideWithValue(repo),
          pageCountRepositoryProvider.overrideWithValue(
            FakePageCountRepository(),
          ),
          flowPaginatorProvider.overrideWithValue(foregroundPaginator),
          backgroundFlowPaginatorProvider.overrideWithValue(testPaginator),
        ],
      );
      addTearDown(container.dispose);
      final states = <ReaderState>[];
      container.listen(readerViewModelProvider(_id), (_, next) {
        final value = next.value;
        if (value != null) states.add(value);
      });
      await container.read(readerViewModelProvider(_id).future);
      final vm = container.read(readerViewModelProvider(_id).notifier);

      final initialStyle = flowStyleOf(
        ReaderSettings.defaults,
        portrait.width,
        ReaderPalette.light,
      );
      await vm.setViewport(portrait, initialStyle);
      states.clear();
      foregroundPaginator.seenStyles.clear();

      final sepiaStyle = flowStyleOf(
        const ReaderSettings(theme: ReaderTheme.sepia),
        portrait.width,
        ReaderPalette.sepia,
      );
      await vm.setViewport(portrait, sepiaStyle);
      expect(states.every((s) => s.currentPage != null), isTrue);
      // Theme change must re-render text painters with the new palette colors.
      expect(foregroundPaginator.seenStyles, isNotEmpty);
      expect(
        foregroundPaginator.seenStyles.first.textColor,
        ReaderPalette.sepia.pageText,
      );

      states.clear();
      final largerStyle = flowStyleOf(
        const ReaderSettings(theme: ReaderTheme.sepia, fontSize: 24),
        portrait.width,
        ReaderPalette.sepia,
      );
      await vm.setViewport(portrait, largerStyle);
      expect(states, isNotEmpty);
      expect(states.every((s) => s.currentPage != null), isTrue);
    },
  );
}
