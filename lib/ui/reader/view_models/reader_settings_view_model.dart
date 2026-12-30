import 'package:fusionreflow/config/no_retry.dart';
import 'package:fusionreflow/data/repositories/reader_settings_repository.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reader_settings_view_model.g.dart';

/// Manages the active [ReaderSettings] with optimistic updates and persistence.
@Riverpod(keepAlive: true, retry: noRetry)
class ReaderSettingsViewModel extends _$ReaderSettingsViewModel {
  int _mutationId = 0;
  ReaderSettings _lastPersisted = ReaderSettings.defaults;

  @override
  Future<ReaderSettings> build() async {
    final loaded = await ref.read(readerSettingsRepositoryProvider).load();
    _lastPersisted = loaded;
    return loaded;
  }

  Future<void> _update(
    ReaderSettings Function(ReaderSettings current) fn,
  ) async {
    final previous = state.value ?? _lastPersisted;
    final next = fn(previous).sanitized();
    if (next == previous) return;
    final id = ++_mutationId;
    state = AsyncData(next);
    try {
      await ref.read(readerSettingsRepositoryProvider).save(next);
      if (id == _mutationId) _lastPersisted = next;
    } on Object {
      // Only revert to the last persisted state if no newer optimistic update
      // has superseded this one.
      if (id == _mutationId) {
        state = AsyncData(_lastPersisted);
      }
      rethrow;
    }
  }

  Future<void> setTheme(ReaderTheme theme) =>
      _update((s) => s.copyWith(theme: theme));

  Future<void> setFont(ReaderFont font) =>
      _update((s) => s.copyWith(font: font));

  Future<void> setFontSize(int size) =>
      _update((s) => s.copyWith(fontSize: size));

  Future<void> stepFontSize(int delta) =>
      _update((s) => s.copyWith(fontSize: s.fontSize + delta));

  Future<void> setLineHeight(double lineHeight) =>
      _update((s) => s.copyWith(lineHeight: lineHeight));

  Future<void> stepLineHeight(int deltaSteps) => _update(
    (s) => s.copyWith(
      lineHeight: s.lineHeight + deltaSteps * ReaderSettings.lineHeightStep,
    ),
  );

  Future<void> setMargin(ReaderMargin margin) =>
      _update((s) => s.copyWith(margin: margin));

  Future<void> setJustify({required bool justify}) =>
      _update((s) => s.copyWith(justify: justify));

  Future<void> setHyphenate({required bool hyphenate}) =>
      _update((s) => s.copyWith(hyphenate: hyphenate));

  Future<void> reset() => _update((_) => ReaderSettings.defaults);
}
