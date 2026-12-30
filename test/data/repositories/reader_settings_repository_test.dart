import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/data/repositories/reader_settings_repository.dart';
import 'package:fusionreflow/data/services/database/app_database.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('drift_reader_settings_defaults_and_roundtrip', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = DriftReaderSettingsRepository(db);

    expect(await repo.load(), ReaderSettings.defaults);
    expect(await repo.watch().first, ReaderSettings.defaults);

    final emitted = <ReaderSettings>[];
    final sub = repo.watch().listen(emitted.add);
    addTearDown(sub.cancel);
    await Future<void>.delayed(Duration.zero);

    const custom = ReaderSettings(
      theme: ReaderTheme.sepia,
      font: ReaderFont.ptSerif,
      fontSize: 24,
      lineHeight: 1.8,
      margin: ReaderMargin.wide,
      justify: false,
      hyphenate: false,
    );
    await repo.save(custom);
    await Future<void>.delayed(Duration.zero);

    expect(await repo.load(), custom);
    expect(emitted.last, custom);

    await repo.reset();
    await Future<void>.delayed(Duration.zero);

    expect(await repo.load(), ReaderSettings.defaults);
    expect(emitted.last, ReaderSettings.defaults);
  });

  test('drift_reader_settings_handles_corrupt_values_safely', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = DriftReaderSettingsRepository(db);

    // Ensure table exists, then insert out-of-range enum indices and bounds.
    await repo.save(ReaderSettings.defaults);
    await db.customStatement(
      'UPDATE reader_settings_table '
      'SET theme = 99, font = -1, margin = 42, font_size = 5, '
      'line_height = 9.9 WHERE id = 0',
    );

    final loaded = await repo.load();
    expect(loaded.theme, ReaderTheme.system);
    expect(loaded.font, ReaderFont.literata);
    expect(loaded.margin, ReaderMargin.medium);
    expect(loaded.fontSize, ReaderSettings.minFontSize);
    expect(loaded.lineHeight, ReaderSettings.maxLineHeight);
  });
}
