import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/data/repositories/reader_settings_repository.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_settings_view_model.dart';

import '../../../helpers/fake_reader_settings_repository.dart';

class _ControlledSaveRepo implements ReaderSettingsRepository {
  ReaderSettings _current = ReaderSettings.defaults;
  final List<(ReaderSettings, Completer<void>)> pending = [];

  @override
  Stream<ReaderSettings> watch() async* {
    yield _current;
  }

  @override
  Future<ReaderSettings> load() async => _current;

  @override
  Future<void> save(ReaderSettings settings) {
    final completer = Completer<void>();
    pending.add((settings, completer));
    return completer.future.then((_) => _current = settings);
  }

  @override
  Future<void> reset() => save(ReaderSettings.defaults);
}

ProviderContainer _makeContainer(FakeReaderSettingsRepository repo) {
  final container = ProviderContainer(
    overrides: [readerSettingsRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('reader_settings_vm_updates_and_clamps', () async {
    final repo = FakeReaderSettingsRepository();
    final container = _makeContainer(repo);

    await container.read(readerSettingsViewModelProvider.future);
    final vm = container.read(readerSettingsViewModelProvider.notifier);

    await vm.stepFontSize(-100);
    expect(
      container.read(readerSettingsViewModelProvider).value?.fontSize,
      ReaderSettings.minFontSize,
    );

    await vm.setFontSize(100);
    expect(
      container.read(readerSettingsViewModelProvider).value?.fontSize,
      ReaderSettings.maxFontSize,
    );

    await vm.stepLineHeight(1);
    expect(
      container.read(readerSettingsViewModelProvider).value?.lineHeight,
      1.6,
    );

    await vm.setLineHeight(0.2);
    expect(
      container.read(readerSettingsViewModelProvider).value?.lineHeight,
      ReaderSettings.minLineHeight,
    );

    await vm.setTheme(ReaderTheme.sepia);
    await vm.setFont(ReaderFont.ptSerif);
    await vm.setMargin(ReaderMargin.wide);
    await vm.setJustify(justify: false);
    await vm.setHyphenate(hyphenate: false);

    final stored = await repo.load();
    expect(stored.theme, ReaderTheme.sepia);
    expect(stored.font, ReaderFont.ptSerif);
    expect(stored.margin, ReaderMargin.wide);
    expect(stored.justify, isFalse);
    expect(stored.hyphenate, isFalse);

    await vm.reset();
    expect(
      container.read(readerSettingsViewModelProvider).value,
      ReaderSettings.defaults,
    );
    expect(await repo.load(), ReaderSettings.defaults);
  });

  test('reader_settings_vm_reverts_on_save_error', () async {
    final repo = FakeReaderSettingsRepository(
      const ReaderSettings(theme: ReaderTheme.light, fontSize: 20),
    );
    final container = _makeContainer(repo);

    await container.read(readerSettingsViewModelProvider.future);
    final vm = container.read(readerSettingsViewModelProvider.notifier);

    repo.saveError = StateError('disk full');

    await expectLater(vm.setTheme(ReaderTheme.black), throwsStateError);
    expect(
      container.read(readerSettingsViewModelProvider).value,
      const ReaderSettings(theme: ReaderTheme.light, fontSize: 20),
    );
  });

  test(
    'reader_settings_vm_stale_save_error_does_not_overwrite_newer',
    () async {
      final repo = _ControlledSaveRepo();
      final container = ProviderContainer(
        overrides: [readerSettingsRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await container.read(readerSettingsViewModelProvider.future);
      final vm = container.read(readerSettingsViewModelProvider.notifier);

      final saveB = vm.setFontSize(20);
      final saveC = vm.setFontSize(24);
      expect(repo.pending, hasLength(2));

      // C succeeds first, then older B fails.
      repo.pending[1].$2.complete();
      await saveC;

      repo.pending[0].$2.completeError(StateError('stale write failed'));
      await expectLater(saveB, throwsStateError);

      expect(
        container.read(readerSettingsViewModelProvider).value?.fontSize,
        24,
      );
    },
  );

  test(
    'reader_settings_vm_consecutive_failures_revert_to_last_persisted',
    () async {
      final repo = FakeReaderSettingsRepository();
      final container = _makeContainer(repo);

      await container.read(readerSettingsViewModelProvider.future);
      final vm = container.read(readerSettingsViewModelProvider.notifier);

      repo.saveError = StateError('disk full');
      await expectLater(vm.setFontSize(20), throwsStateError);
      await expectLater(vm.setFontSize(22), throwsStateError);

      expect(
        container.read(readerSettingsViewModelProvider).value?.fontSize,
        18,
      );
    },
  );
}
