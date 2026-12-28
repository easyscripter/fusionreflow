import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/config/app_startup.dart';
import 'package:fusionreflow/config/background_processing_coordinator.dart';
import 'package:fusionreflow/config/flow_paginator_provider.dart';
import 'package:fusionreflow/data/repositories/book_repository.dart';
import 'package:fusionreflow/data/repositories/import_repository.dart';
import 'package:fusionreflow/data/repositories/page_count_repository.dart';
import 'package:fusionreflow/data/services/background_processing_service.dart';
import 'package:fusionreflow/domain/models/book_format.dart';
import 'package:fusionreflow/domain/models/import_source.dart';
import 'package:fusionreflow/domain/models/import_update.dart';
import 'package:fusionreflow/routing/app_router.dart';
import 'package:fusionreflow/routing/app_routes.dart';
import 'package:fusionreflow/ui/import/view_models/import_view_model.dart';
import 'package:fusionreflow/ui/reader/reader_layout_snapshot.dart';
import 'package:go_router/go_router.dart';

import '../helpers/book_entry.dart';
import '../helpers/fake_book_repository.dart';
import '../helpers/fake_import_repository.dart';
import '../helpers/fake_page_count_repository.dart';
import '../helpers/fake_paginators.dart';
import '../helpers/reader_fixtures.dart';

class _ProgressCall {
  const new({
    required this.title,
    required this.statusText,
    required this.done,
    required this.total,
    required this.cancellable,
  });

  final String title;
  final String statusText;
  final int done;
  final int total;
  final bool cancellable;
}

class _FakeBackgroundProcessingService extends BackgroundProcessingService {
  new();

  final List<_ProgressCall> progressCalls = [];
  final List<String> events = [];
  final List<({String bookId, String title, String header})> completedCalls =
      [];
  final List<({String title, String header, String message})> failedCalls = [];
  int permissionRequests = 0;
  int stopCalls = 0;
  bool powerSaveMode = false;
  String? pendingBookId;

  void Function()? onCancel;
  void Function(String bookId)? onOpen;

  @override
  void setEventHandlers({
    void Function()? onCancelRequested,
    void Function(String bookId)? onOpenBook,
  }) {
    onCancel = onCancelRequested;
    onOpen = onOpenBook;
  }

  @override
  Future<bool> requestNotificationPermission() async {
    permissionRequests++;
    return true;
  }

  @override
  Future<void> updateProgress({
    required String title,
    required String statusText,
    required int done,
    required int total,
    required bool cancellable,
    String cancelLabel = '',
  }) async {
    progressCalls.add(
      _ProgressCall(
        title: title,
        statusText: statusText,
        done: done,
        total: total,
        cancellable: cancellable,
      ),
    );
    events.add(cancellable ? 'progress_converting' : 'progress_page_count');
  }

  @override
  Future<void> notifyCompleted({
    required String bookId,
    required String title,
    required String header,
  }) async {
    completedCalls.add((bookId: bookId, title: title, header: header));
    events.add('completed');
  }

  @override
  Future<void> notifyFailed({
    required String title,
    required String header,
    String message = '',
  }) async {
    failedCalls.add((title: title, header: header, message: message));
    events.add('failed');
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    events.add('stop');
  }

  @override
  Future<String?> consumePendingBookId() async {
    final id = pendingBookId;
    pendingBookId = null;
    return id;
  }

  @override
  Future<bool> isPowerSaveMode() async => powerSaveMode;
}

class _FakeRouter extends Fake implements GoRouter {
  final List<String> pushed = [];

  @override
  Future<T?> push<T extends Object?>(String location, {Object? extra}) async {
    pushed.add(location);
    return null;
  }
}

void main() {
  const source = ImportSource(
    uri: 'content://test',
    name: 'book.epub',
    format: BookFormat.epub,
  );
  const viewport = Size(360, 700);

  ({
    ProviderContainer container,
    _FakeBackgroundProcessingService service,
    FakeBookRepository books,
    FakeImportRepository imports,
    FakePageCountRepository pageCounts,
    _FakeRouter router,
    void Function(Duration) advanceClock,
  })
  setup({
    bool powerSave = false,
    String? pendingBookId,
    bool withSnapshot = true,
  }) {
    var now = DateTime.utc(2026, 12, 28, 12);
    final service = _FakeBackgroundProcessingService()
      ..powerSaveMode = powerSave
      ..pendingBookId = pendingBookId;
    final books = FakeBookRepository([bookEntry(id: 'existing', title: 'Old')]);
    books.opened['new'] = threeChapters();
    final imports = FakeImportRepository(picked: source);
    final pageCounts = FakePageCountRepository();
    final router = _FakeRouter();

    final container = ProviderContainer(
      overrides: [
        backgroundProcessingServiceProvider.overrideWithValue(service),
        bookRepositoryProvider.overrideWithValue(books),
        importRepositoryProvider.overrideWithValue(imports),
        pageCountRepositoryProvider.overrideWithValue(pageCounts),
        backgroundFlowPaginatorProvider.overrideWithValue(testPaginator),
        backgroundLayoutPauseProvider.overrideWithValue(() async {}),
        appRouterProvider.overrideWithValue(router),
        appStartupProvider.overrideWith((ref) async {}),
        backgroundClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);

    if (withSnapshot) {
      container
          .read(readerLayoutSnapshotProvider.notifier)
          .update(viewport, testFlowStyle);
    }
    container.read(backgroundProcessingCoordinatorProvider);

    return (
      container: container,
      service: service,
      books: books,
      imports: imports,
      pageCounts: pageCounts,
      router: router,
      advanceClock: (d) => now = now.add(d),
    );
  }

  Future<void> flush() async {
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }

  test('conversion hands off to page count without stopping service', () async {
    final h = setup();

    final importFuture = h.container
        .read(importViewModelProvider.notifier)
        .pickAndImport();
    await flush();

    expect(h.service.progressCalls, isNotEmpty);
    expect(h.service.progressCalls.first.cancellable, isTrue);

    h.imports.current.add(ImportUpdate.converted(Uint8List.fromList([1, 2])));
    await h.imports.current.close();
    await importFuture;
    for (var i = 0; i < 15; i++) {
      await flush();
    }

    expect(h.pageCounts.writeCalls, 1);
    expect(h.service.events, contains('progress_converting'));
    expect(h.service.events, contains('progress_page_count'));
    final firstStop = h.service.events.indexOf('stop');
    final firstPageCount = h.service.events.indexOf('progress_page_count');
    expect(firstPageCount, greaterThanOrEqualTo(0));
    expect(firstStop, greaterThan(firstPageCount));
    expect(h.service.completedCalls, hasLength(1));
    expect(h.service.stopCalls, 1);
  });

  test('throttles frequent conversion progress updates', () async {
    final h = setup();

    final importFuture = h.container
        .read(importViewModelProvider.notifier)
        .pickAndImport();
    await flush();
    // Initial start event.
    expect(h.service.progressCalls, hasLength(1));

    // Rapid progress updates within 1s -> throttled.
    h.imports.current.add(const ImportUpdate.progress(done: 1, total: 10));
    await flush();
    h.advanceClock(const Duration(milliseconds: 500));
    h.imports.current.add(const ImportUpdate.progress(done: 2, total: 10));
    await flush();
    expect(h.service.progressCalls, hasLength(1));

    // After 1s -> update goes through.
    h.advanceClock(const Duration(milliseconds: 600));
    h.imports.current.add(const ImportUpdate.progress(done: 3, total: 10));
    await flush();
    expect(h.service.progressCalls, hasLength(2));
    expect(h.service.progressCalls.last.done, 3);

    // Cancel to finish cleanly.
    h.imports.current.add(const ImportUpdate.failed(ImportFailure.cancelled));
    await h.imports.current.close();
    await importFuture;
    await flush();
  });

  test('cancel from notification stops service without notifyFailed', () async {
    final h = setup();

    final importFuture = h.container
        .read(importViewModelProvider.notifier)
        .pickAndImport();
    await flush();

    h.service.onCancel?.call();
    await flush();
    expect(h.imports.cancelCalls, 1);

    h.imports.current.add(const ImportUpdate.failed(ImportFailure.cancelled));
    await h.imports.current.close();
    await importFuture;
    await flush();

    expect(h.service.failedCalls, isEmpty);
    expect(h.service.stopCalls, 1);
  });

  test('import failure notifies failed and stops service', () async {
    final h = setup();

    final importFuture = h.container
        .read(importViewModelProvider.notifier)
        .pickAndImport();
    await flush();

    h.imports.current.add(const ImportUpdate.failed(ImportFailure.unreadable));
    await h.imports.current.close();
    await importFuture;
    await flush();

    expect(h.service.failedCalls, hasLength(1));
    expect(h.service.stopCalls, 1);
  });

  test('power save mode skips page count and completes immediately', () async {
    final h = setup(powerSave: true);

    final importFuture = h.container
        .read(importViewModelProvider.notifier)
        .pickAndImport();
    await flush();

    h.imports.current.add(ImportUpdate.converted(Uint8List.fromList([1])));
    await h.imports.current.close();
    await importFuture;
    await flush();
    await flush();

    expect(h.pageCounts.writeCalls, 0);
    expect(h.service.completedCalls, hasLength(1));
    expect(h.service.stopCalls, 1);
  });

  test('onOpenBook opens live book and ignores deleted book', () async {
    final h = setup();

    h.service.onOpen?.call('existing');
    await flush();
    expect(h.router.pushed, [AppRoutes.readerOf('existing')]);

    h.service.onOpen?.call('deleted-id');
    await flush();
    expect(h.router.pushed, [AppRoutes.readerOf('existing')]);
  });

  test('consumePendingBookId opens live book after startup', () async {
    final h = setup(pendingBookId: 'existing');
    await flush();
    await flush();
    expect(h.router.pushed, [AppRoutes.readerOf('existing')]);
  });
}
