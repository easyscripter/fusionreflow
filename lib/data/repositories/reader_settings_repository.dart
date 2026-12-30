import 'package:drift/drift.dart';
import 'package:fusionreflow/data/services/database/app_database.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'reader_settings_repository.g.dart';

/// Persistent storage for [ReaderSettings].
abstract class ReaderSettingsRepository {
  /// Реактивный поток текущих настроек (всегда отдаёт валидные настройки,
  /// при отсутствии строки в БД — [ReaderSettings.defaults]).
  Stream<ReaderSettings> watch();

  /// Однократная загрузка текущих настроек.
  Future<ReaderSettings> load();

  /// Сохраняет [settings] (с нормализацией через `sanitized()`).
  Future<void> save(ReaderSettings settings);

  /// Сбрасывает настройки к [ReaderSettings.defaults].
  Future<void> reset();
}

/// SQLite (Drift) implementation of [ReaderSettingsRepository].
class DriftReaderSettingsRepository implements ReaderSettingsRepository {
  const new(this._db);

  static const int _rowId = 0;

  final AppDatabase _db;

  ReaderSettings _fromRow(ReaderSettingsRow? row) {
    if (row == null) return ReaderSettings.defaults;
    return ReaderSettings(
      theme: row.theme,
      font: row.font,
      fontSize: row.fontSize,
      lineHeight: row.lineHeight,
      margin: row.margin,
      justify: row.justify,
      hyphenate: row.hyphenate,
    ).sanitized();
  }

  SimpleSelectStatement<$ReaderSettingsTableTable, ReaderSettingsRow>
  _selectRow() =>
      _db.select(_db.readerSettingsTable)..where((t) => t.id.equals(_rowId));

  @override
  Stream<ReaderSettings> watch() =>
      _selectRow().watchSingleOrNull().map(_fromRow);

  @override
  Future<ReaderSettings> load() async =>
      _fromRow(await _selectRow().getSingleOrNull());

  @override
  Future<void> save(ReaderSettings settings) async {
    final safe = settings.sanitized();
    await _db
        .into(_db.readerSettingsTable)
        .insertOnConflictUpdate(
          ReaderSettingsTableCompanion.insert(
            id: const Value(_rowId),
            theme: Value(safe.theme),
            font: Value(safe.font),
            fontSize: Value(safe.fontSize),
            lineHeight: Value(safe.lineHeight),
            margin: Value(safe.margin),
            justify: Value(safe.justify),
            hyphenate: Value(safe.hyphenate),
          ),
        );
  }

  @override
  Future<void> reset() => save(ReaderSettings.defaults);
}

@Riverpod(keepAlive: true)
ReaderSettingsRepository readerSettingsRepository(Ref ref) =>
    DriftReaderSettingsRepository(ref.watch(appDatabaseProvider));
