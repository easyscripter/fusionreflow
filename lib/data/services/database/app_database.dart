import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:fusionreflow/data/services/database/books_table.dart';
import 'package:fusionreflow/data/services/database/reader_settings_table.dart';
import 'package:fusionreflow/domain/models/book_format.dart';
import 'package:fusionreflow/domain/models/cover_status.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_database.g.dart';

/// The app's SQLite database.
@DriftDatabase(tables: [Books, ReaderSettingsTable])
class AppDatabase extends _$AppDatabase {
  /// Opens the database on the query executor [e].
  new(super.e);

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(books, books.description);
        await m.addColumn(books, books.sourceSize);
      }
      if (from < 3) {
        await m.addColumn(books, books.coverStatus);
      }
      if (from < 4) {
        await m.createTable(readerSettingsTable);
      }
    },
  );
}

/// Provides the database; created on first use and closed on dispose.
@Riverpod(keepAlive: true)
AppDatabase appDatabase(Ref ref) {
  final database = AppDatabase(driftDatabase(name: 'fusionreflow'));
  ref.onDispose(database.close);
  return database;
}
