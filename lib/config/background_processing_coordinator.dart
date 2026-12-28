import 'dart:async';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:fusionreflow/config/app_startup.dart';
import 'package:fusionreflow/data/repositories/book_repository.dart';
import 'package:fusionreflow/data/services/background_processing_service.dart';
import 'package:fusionreflow/domain/models/import_update.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/routing/app_router.dart';
import 'package:fusionreflow/routing/app_routes.dart';
import 'package:fusionreflow/ui/import/view_models/import_state.dart';
import 'package:fusionreflow/ui/import/view_models/import_view_model.dart';
import 'package:fusionreflow/ui/reader/reader_layout_snapshot.dart';
import 'package:fusionreflow/ui/reader/view_models/page_count_queue_view_model.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'background_processing_coordinator.g.dart';

/// Minimum interval between intermediate progress notifications to avoid
/// waking SystemUI too frequently.
const Duration backgroundNotificationThrottle = Duration(seconds: 1);

/// Injectable clock for throttling tests.
@Riverpod(keepAlive: true)
DateTime Function() backgroundClock(Ref ref) => DateTime.now;

typedef _NotificationPayload = ({
  String stage,
  String title,
  String statusText,
  int done,
  int total,
  bool cancellable,
  String cancelLabel,
});

/// Coordinates conversion, automatic background page counting, Android
/// foreground-service notifications, cancel actions, and notification taps.
@Riverpod(keepAlive: true)
class BackgroundProcessingCoordinator
    extends _$BackgroundProcessingCoordinator {
  final Set<String> _awaitingPageCount = {};
  final Map<String, String> _bookTitles = {};
  final Set<String> _loadingTitles = {};
  bool _serviceActive = false;
  bool _permissionRequested = false;
  bool _pendingBookChecked = false;
  DateTime? _lastSentAt;
  _NotificationPayload? _lastPayload;

  @override
  void build() {
    final service = ref.read(backgroundProcessingServiceProvider)
      ..setEventHandlers(
        onCancelRequested: () => unawaited(_onCancelRequested()),
        onOpenBook: (bookId) => unawaited(_openBook(bookId)),
      );

    ref.onDispose(service.setEventHandlers);

    ref
      ..listen<ImportState>(importViewModelProvider, (_, next) {
        _onImportStateChanged(next);
      })
      ..listen<Map<String, PageCountTaskStatus>>(
        pageCountQueueViewModelProvider,
        (_, _) {
          _syncNotification();
        },
      )
      ..listen<AsyncValue<void>>(appStartupProvider, (_, next) {
        if (next.hasValue) unawaited(_checkPendingBookId());
      });

    if (ref.read(appStartupProvider).hasValue) {
      unawaited(_checkPendingBookId());
    }
    _syncNotification();
  }

  /// Requests `POST_NOTIFICATIONS` at most once per session without blocking
  /// or failing the import flow.
  Future<void> ensureNotificationPermission() async {
    if (_permissionRequested) return;
    _permissionRequested = true;
    await ref
        .read(backgroundProcessingServiceProvider)
        .requestNotificationPermission();
  }

  Future<void> _onCancelRequested() async {
    await ref.read(importViewModelProvider.notifier).cancel();
  }

  Future<void> _checkPendingBookId() async {
    if (_pendingBookChecked) return;
    _pendingBookChecked = true;
    final bookId = await ref
        .read(backgroundProcessingServiceProvider)
        .consumePendingBookId();
    if (bookId != null && bookId.isNotEmpty && ref.mounted) {
      await _openBook(bookId);
    }
  }

  Future<void> _openBook(String bookId) async {
    final entry = await ref.read(bookRepositoryProvider).watch(bookId).first;
    if (entry == null || !ref.mounted) return;
    unawaited(ref.read(appRouterProvider).push(AppRoutes.readerOf(bookId)));
  }

  void _onImportStateChanged(ImportState next) {
    switch (next) {
      case ImportRunning():
        // Request POST_NOTIFICATIONS once after the file picker has closed so
        // the two system dialogs never race each other.
        unawaited(ensureNotificationPermission());
        _syncNotification();
      case ImportAdded(:final bookId):
        // Keep the foreground service alive across the hand-off to page count.
        _awaitingPageCount.add(bookId);
        unawaited(_handleImportAdded(bookId));
      case ImportFailedState(:final source, :final failure):
        if (failure != ImportFailure.cancelled) {
          final l10n = _l10n();
          unawaited(
            ref
                .read(backgroundProcessingServiceProvider)
                .notifyFailed(
                  title: source.name,
                  header: l10n.notificationImportFailed,
                ),
          );
        }
        _syncNotification();
      case ImportIdle() || ImportPickFailed():
        _syncNotification();
    }
  }

  Future<void> _handleImportAdded(String bookId) async {
    final l10n = _l10n();
    final service = ref.read(backgroundProcessingServiceProvider);
    final importVm = ref.read(importViewModelProvider.notifier);

    String title;
    try {
      final entry = await ref.read(bookRepositoryProvider).watch(bookId).first;
      final raw = entry?.title.trim() ?? '';
      title = raw.isEmpty ? l10n.libraryUntitled : raw;
    } on Object {
      title = l10n.libraryUntitled;
    }
    if (!ref.mounted) return;
    _bookTitles[bookId] = title;

    final powerSave = await service.isPowerSaveMode();
    if (!ref.mounted) return;

    final snapshot = ref.read(readerLayoutSnapshotProvider);
    if (powerSave || snapshot == null) {
      _awaitingPageCount.remove(bookId);
      importVm.acknowledge();
      await service.notifyCompleted(
        bookId: bookId,
        title: title,
        header: l10n.notificationBookReady,
      );
      _syncNotification();
      return;
    }

    // Start page counting before acknowledging import so the foreground
    // service never stops between conversion and pagination.
    final queueFuture = ref
        .read(pageCountQueueViewModelProvider.notifier)
        .enqueue(bookId, snapshot.viewport, snapshot.style);
    importVm.acknowledge();
    _syncNotification();

    try {
      await queueFuture;
    } on Object {
      // Book is already saved; report completion even if pagination failed.
    } finally {
      _awaitingPageCount.remove(bookId);
      _bookTitles.remove(bookId);
    }
    if (!ref.mounted) return;

    await service.notifyCompleted(
      bookId: bookId,
      title: title,
      header: l10n.notificationBookReady,
    );
    _syncNotification();
  }

  void _syncNotification() {
    if (!ref.mounted) return;
    final importState = ref.read(importViewModelProvider);
    final queueState = ref.read(pageCountQueueViewModelProvider);
    final service = ref.read(backgroundProcessingServiceProvider);
    final l10n = _l10n();

    _NotificationPayload? next;
    if (importState is ImportRunning) {
      final total = importState.total ?? 0;
      final done = importState.done ?? 0;
      final statusText = total > 0
          ? l10n.notificationConvertingProgress(done, total)
          : l10n.notificationConverting;
      next = (
        stage: 'converting',
        title: importState.source.name,
        statusText: statusText,
        done: done,
        total: total,
        cancellable: true,
        cancelLabel: l10n.notificationCancel,
      );
    } else if (queueState.isNotEmpty) {
      final entry = queueState.entries.first;
      final status = entry.value;
      final cachedTitle = _bookTitles[entry.key];
      if (cachedTitle == null) unawaited(_ensureBookTitle(entry.key));
      final title = cachedTitle ?? l10n.libraryUntitled;
      _bookTitles.removeWhere(
        (id, _) =>
            !queueState.containsKey(id) && !_awaitingPageCount.contains(id),
      );
      next = (
        stage: 'page_count',
        title: title,
        statusText: l10n.notificationPageCountProgress(
          status.done,
          status.total,
        ),
        done: status.done,
        total: status.total,
        cancellable: false,
        cancelLabel: '',
      );
    } else if (_awaitingPageCount.isNotEmpty) {
      // Keep the foreground service alive during the async gap between
      // ImportAdded and the first PageCountQueueViewModel progress update.
      return;
    }

    if (next == null) {
      _bookTitles.clear();
      if (_serviceActive) {
        _serviceActive = false;
        _lastPayload = null;
        _lastSentAt = null;
        unawaited(service.stop());
      }
      return;
    }

    final now = ref.read(backgroundClockProvider)();
    final prev = _lastPayload;
    final prevAt = _lastSentAt;
    final stageChanged = prev == null || prev.stage != next.stage;
    final finishedProgress = next.total > 0 && next.done >= next.total;

    if (!stageChanged && prev == next) return;
    if (!stageChanged &&
        !finishedProgress &&
        prevAt != null &&
        now.difference(prevAt) < backgroundNotificationThrottle) {
      return;
    }

    _serviceActive = true;
    _lastPayload = next;
    _lastSentAt = now;
    unawaited(
      service.updateProgress(
        title: next.title,
        statusText: next.statusText,
        done: next.done,
        total: next.total,
        cancellable: next.cancellable,
        cancelLabel: next.cancelLabel,
      ),
    );
  }

  Future<void> _ensureBookTitle(String bookId) async {
    if (!_loadingTitles.add(bookId)) return;
    final l10n = _l10n();
    try {
      final entry = await ref.read(bookRepositoryProvider).watch(bookId).first;
      if (!ref.mounted) return;
      final raw = entry?.title.trim() ?? '';
      _bookTitles[bookId] = raw.isEmpty ? l10n.libraryUntitled : raw;
      _syncNotification();
    } on Object {
      // Keep fallback title on repository errors.
    } finally {
      _loadingTitles.remove(bookId);
    }
  }

  AppLocalizations _l10n() {
    final locale = PlatformDispatcher.instance.locale;
    if (AppLocalizations.delegate.isSupported(locale)) {
      return lookupAppLocalizations(locale);
    }
    return lookupAppLocalizations(const Locale('en'));
  }
}
