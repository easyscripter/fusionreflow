import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/data/repositories/reader_settings_repository.dart';
import 'package:fusionreflow/data/services/database/app_database.dart';
import 'package:fusionreflow/domain/models/book_format.dart';
import 'package:fusionreflow/domain/models/cover_status.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('migrates v1 to v2', () async {
    final dir = Directory.systemTemp.createTempSync('db_v1_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/db.sqlite');

    // Schema v1: the books table without `description` and `sourceSize`.
    final v1 = NativeDatabase(
      file,
      setup: (raw) {
        raw
          ..execute('''
CREATE TABLE books (
  id TEXT NOT NULL, title TEXT NOT NULL, authors TEXT NOT NULL,
  language TEXT NULL, format INTEGER NOT NULL, source_hash TEXT NOT NULL UNIQUE,
  converter_version TEXT NOT NULL, added_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL, last_read_at INTEGER NULL,
  chapter INTEGER NOT NULL DEFAULT 0, "offset" INTEGER NOT NULL DEFAULT 0,
  progress REAL NOT NULL DEFAULT 0, deleted_at INTEGER NULL,
  PRIMARY KEY (id)
)''')
          ..execute(
            'INSERT INTO books (id, title, authors, format, source_hash, '
            'converter_version, added_at, updated_at, progress) VALUES '
            "('a', 'Old', '[\"X\"]', 1, 'h', 'v', 0, 0, 0.5)",
          )
          ..execute('PRAGMA user_version = 1');
      },
    );
    await v1.ensureOpen(_NoUser());
    await v1.close();

    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final rows = await db.select(db.books).get();

    expect(db.schemaVersion, 4);
    expect(rows.single.title, 'Old');
    expect(rows.single.format, BookFormat.epub);
    expect(rows.single.progress, 0.5);
    expect(rows.single.description, isNull);
    expect(rows.single.sourceSize, isNull);
    expect(rows.single.coverStatus, CoverStatus.unknown);
  });

  test('migrates v2 to v3 with coverStatus unknown', () async {
    final dir = Directory.systemTemp.createTempSync('db_v2_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/db.sqlite');

    final v2 = NativeDatabase(
      file,
      setup: (raw) {
        raw
          ..execute('''
CREATE TABLE books (
  id TEXT NOT NULL, title TEXT NOT NULL, authors TEXT NOT NULL,
  language TEXT NULL, format INTEGER NOT NULL, source_hash TEXT NOT NULL UNIQUE,
  converter_version TEXT NOT NULL, added_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL, last_read_at INTEGER NULL,
  chapter INTEGER NOT NULL DEFAULT 0, "offset" INTEGER NOT NULL DEFAULT 0,
  progress REAL NOT NULL DEFAULT 0, description TEXT NULL,
  source_size INTEGER NULL, deleted_at INTEGER NULL,
  PRIMARY KEY (id)
)''')
          ..execute(
            'INSERT INTO books (id, title, authors, format, source_hash, '
            'converter_version, added_at, updated_at, description, '
            'source_size) VALUES '
            "('b', 'V2', '[\"Y\"]', 2, 'h2', 'v2', 0, 0, 'Desc', 1024)",
          )
          ..execute('PRAGMA user_version = 2');
      },
    );
    await v2.ensureOpen(_NoUser(2));
    await v2.close();

    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final rows = await db.select(db.books).get();

    expect(db.schemaVersion, 4);
    expect(rows.single.id, 'b');
    expect(rows.single.description, 'Desc');
    expect(rows.single.sourceSize, 1024);
    expect(rows.single.coverStatus, CoverStatus.unknown);
  });

  test('drift_migration_v3_to_v4_creates_settings_table', () async {
    final dir = Directory.systemTemp.createTempSync('db_v3_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/db.sqlite');

    final v3 = NativeDatabase(
      file,
      setup: (raw) {
        raw
          ..execute('''
CREATE TABLE books (
  id TEXT NOT NULL, title TEXT NOT NULL, authors TEXT NOT NULL,
  language TEXT NULL, format INTEGER NOT NULL, source_hash TEXT NOT NULL UNIQUE,
  converter_version TEXT NOT NULL, added_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL, last_read_at INTEGER NULL,
  chapter INTEGER NOT NULL DEFAULT 0, "offset" INTEGER NOT NULL DEFAULT 0,
  progress REAL NOT NULL DEFAULT 0, description TEXT NULL,
  source_size INTEGER NULL, cover_status INTEGER NOT NULL DEFAULT 0,
  deleted_at INTEGER NULL,
  PRIMARY KEY (id)
)''')
          ..execute(
            'INSERT INTO books (id, title, authors, format, source_hash, '
            'converter_version, added_at, updated_at) VALUES '
            "('c', 'V3', '[\"Z\"]', 1, 'h3', 'v3', 0, 0)",
          )
          ..execute('PRAGMA user_version = 3');
      },
    );
    await v3.ensureOpen(_NoUser(3));
    await v3.close();

    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final rows = await db.select(db.books).get();
    final repo = DriftReaderSettingsRepository(db);

    expect(db.schemaVersion, 4);
    expect(rows.single.id, 'c');
    expect(rows.single.title, 'V3');
    expect(await repo.load(), ReaderSettings.defaults);

    const updated = ReaderSettings(theme: ReaderTheme.black, fontSize: 22);
    await repo.save(updated);
    expect(await repo.load(), updated);
  });
}

class _NoUser extends QueryExecutorUser {
  new([this.schemaVersion = 1]);

  @override
  final int schemaVersion;

  @override
  Future<void> beforeOpen(
    QueryExecutor executor,
    OpeningDetails details,
  ) async {}
}
