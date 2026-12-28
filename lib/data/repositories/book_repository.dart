import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flow_render/flow_render.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge.dart';
import 'package:fusionreflow/data/repositories/book_exceptions.dart';
import 'package:fusionreflow/data/services/book_file_service.dart';
import 'package:fusionreflow/data/services/database/app_database.dart';
import 'package:fusionreflow/data/services/rust_core_service.dart';
import 'package:fusionreflow/domain/models/book_entry.dart';
import 'package:fusionreflow/domain/models/book_format.dart';
import 'package:fusionreflow/domain/models/cover_status.dart';
import 'package:fusionreflow/domain/models/import_source.dart';
import 'package:fusionreflow/domain/models/reading_position.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

part 'book_repository.g.dart';

/// The library: converted books, their files and reading positions.
abstract interface class BookRepository {
  /// Live books, newest first (by `addedAt`).
  Stream<List<BookEntry>> watchAll();

  /// Live book [id]; emits null when it is missing or deleted.
  Stream<BookEntry?> watch(String id);

  /// Stores a CBOR-encoded book. [sourceSize] is the source file size, if
  /// known; [sourceName] is the original file name used as a fallback when
  /// the book metadata has an empty title or authors. The same live book (by
  /// source hash) is returned unchanged; a deleted one is revived with the
  /// same id and fresh metadata (title, description, sourceSize …) and
  /// progress.
  ///
  /// Throws [BookFormatException] if [bytes] are not a readable book.
  Future<BookEntry> add(
    Uint8List bytes,
    BookFormat format, {
    int? sourceSize,
    String? sourceName,
  });

  /// CBOR bytes of book [id]; throws [BookNotFoundException] if it is not live.
  Future<Uint8List> load(String id);

  /// The whole book [id] for the reader, split into chapters.
  ///
  /// Throws [BookNotFoundException] if it is not live and
  /// [BookFormatException] if its bytes are not a readable book.
  Future<FlowBook> open(String id);

  /// Remembers where the reader stopped; [progress] must be in `0..1`.
  Future<void> savePosition(
    String id,
    ReadingPosition position,
    double progress,
  );

  /// Deletes book [id] (soft); an unknown or deleted id is not an error.
  Future<void> delete(String id);
}

/// [BookRepository] over Drift (catalog) and files (book bytes).
class LocalBookRepository implements BookRepository {
  /// Creates the repository; the clock is injectable for tests.
  new({
    required AppDatabase database,
    required this._files,
    required this._rust,
    this._uuid = const Uuid(),
    this._clock = DateTime.now,
  }) : _db = database;

  final AppDatabase _db;
  final BookFileService _files;
  final RustCoreService _rust;
  final Uuid _uuid;
  final DateTime Function() _clock;

  Future<void>? _sweep;
  String? _coversDir;
  final Set<String> _backfillScheduled = {};
  final Queue<String> _backfillQueue = Queue<String>();
  bool _backfillRunning = false;

  /// Removes orphan files once, before the first operation of any method.
  Future<void> _ready() =>
      _sweep ??= _removeOrphans().catchError((Object error, StackTrace stack) {
        _sweep = null; // let the next call retry
        Error.throwWithStackTrace(error, stack);
      });

  Future<void> _removeOrphans() async {
    _coversDir = await _files.coverDirPath();
    await _files.deleteTemp();
    await _files.deleteCoverTemp();
    await _files.deletePageCountTemp();
    final live =
        (await (_db.selectOnly(_db.books)
                  ..addColumns([_db.books.id])
                  ..where(_db.books.deletedAt.isNull()))
                .map((row) => row.read(_db.books.id))
                .get())
            .toSet();
    for (final id in await _files.ids()) {
      if (!live.contains(id)) await _files.delete(id);
    }
    for (final id in await _files.coverIds()) {
      if (!live.contains(id)) await _files.deleteCover(id);
    }
    for (final id in await _files.pageCountIds()) {
      if (!live.contains(id)) await _files.deletePageCounts(id);
    }
  }

  SimpleSelectStatement<$BooksTable, BookRow> _live() =>
      _db.select(_db.books)..where((b) => b.deletedAt.isNull());

  Future<BookRow?> _byHash(String hash) => (_db.select(
    _db.books,
  )..where((b) => b.sourceHash.equals(hash))).getSingleOrNull();

  @override
  Stream<List<BookEntry>> watchAll() async* {
    await _ready();
    yield* (_live()..orderBy([(b) => OrderingTerm.desc(b.addedAt)]))
        .watch()
        .map((rows) => rows.map(_entry).toList());
  }

  @override
  Stream<BookEntry?> watch(String id) async* {
    await _ready();
    yield* (_live()..where((b) => b.id.equals(id))).watchSingleOrNull().map(
      (row) => row == null ? null : _entry(row),
    );
  }

  @override
  Future<BookEntry> add(
    Uint8List bytes,
    BookFormat format, {
    int? sourceSize,
    String? sourceName,
  }) async {
    await _ready();
    // shortcut: any bridge error counts as bad bytes (a Rust panic too);
    // narrow to FormatError if the bridge starts failing for other reasons.
    final meta = await _rust
        .bookMeta(bytes)
        .onError<FrbException>(
          (error, _) => throw BookFormatException(error.toString()),
        );
    final existing = await _byHash(meta.sourceHash);
    if (existing != null && existing.deletedAt == null) return _entry(existing);

    final fallback = sourceName == null ? null : bookMetaOfFileName(sourceName);
    final title = meta.title.trim().isNotEmpty
        ? meta.title
        : (fallback?.title ?? meta.title);
    final hasAuthors = meta.authors.any((a) => a.trim().isNotEmpty);
    final authors = hasAuthors
        ? meta.authors
        : (fallback != null && fallback.authors.isNotEmpty
              ? fallback.authors
              : meta.authors);

    final now = _clock();
    final id = existing?.id ?? _uuid.v4();
    // A negative size is a broken answer of the file provider.
    final size = sourceSize != null && sourceSize >= 0 ? sourceSize : null;
    final coverBytes = meta.cover;
    final hasCover = coverBytes != null && coverBytes.isNotEmpty;
    final coverStatus = hasCover ? CoverStatus.present : CoverStatus.absent;
    final values = BooksCompanion(
      id: Value(id),
      title: Value(title),
      authors: Value(authors),
      language: Value(meta.language),
      description: Value(meta.description),
      sourceSize: Value(size),
      coverStatus: Value(coverStatus),
      format: Value(format),
      sourceHash: Value(meta.sourceHash),
      converterVersion: Value(meta.converterVersion),
      addedAt: Value(now),
      updatedAt: Value(now),
      lastReadAt: const Value(null),
      chapter: const Value(0),
      offset: const Value(0),
      progress: const Value(0),
      deletedAt: const Value(null),
    );
    // The files go first, so a row never points to a missing file.
    await _files.write(id, bytes);
    if (hasCover) {
      await _files.writeCover(id, coverBytes);
    } else {
      await _files.deleteCover(id);
    }
    try {
      await _db.into(_db.books).insertOnConflictUpdate(values);
    } on Object {
      // A revived id may be shared with a concurrent `add` that succeeded, so
      // its files stay; with a deleted row they are swept on the next start.
      if (existing == null) {
        try {
          await _files.delete(id);
          await _files.deleteCover(id);
        } on Object {
          // Keep the original insert error; a leftover file is swept later.
        }
      }
      // Lost a race with another `add` of the same book: return the winner.
      final winner = await _byHash(meta.sourceHash);
      if (winner != null && winner.deletedAt == null && winner.id != id) {
        return _entry(winner);
      }
      rethrow;
    }
    return BookEntry(
      id: id,
      title: title,
      authors: authors,
      language: meta.language,
      description: meta.description,
      sourceSize: size,
      coverPath: _coverPathFor(id, coverStatus),
      format: format,
      sourceHash: meta.sourceHash,
      converterVersion: meta.converterVersion,
      addedAt: now,
      position: ReadingPosition.start,
      progress: 0,
    );
  }

  @override
  Future<Uint8List> load(String id) async {
    await _ready();
    await _require(id);
    try {
      return await _files.read(id);
    } on PathNotFoundException {
      // The file was removed by hand: for the reader the book is gone.
      throw BookNotFoundException(id);
    }
  }

  @override
  Future<FlowBook> open(String id) async {
    final bytes = await load(id);
    try {
      return await _rust.bookContent(bytes);
    } on FrbException catch (error) {
      throw BookFormatException(error.toString());
    }
  }

  @override
  Future<void> savePosition(
    String id,
    ReadingPosition position,
    double progress,
  ) async {
    if (progress.isNaN || progress < 0 || progress > 1) {
      throw ArgumentError.value(progress, 'progress', 'must be in 0..1');
    }
    await _ready();
    final now = _clock();
    final updated =
        await (_db.update(
          _db.books,
        )..where((b) => b.id.equals(id) & b.deletedAt.isNull())).write(
          BooksCompanion(
            chapter: Value(position.chapter),
            offset: Value(position.offset),
            progress: Value(progress),
            lastReadAt: Value(now),
            updatedAt: Value(now),
          ),
        );
    if (updated == 0) throw BookNotFoundException(id);
  }

  @override
  Future<void> delete(String id) async {
    await _ready();
    final now = _clock();
    final updated =
        await (_db.update(
          _db.books,
        )..where((b) => b.id.equals(id) & b.deletedAt.isNull())).write(
          BooksCompanion(deletedAt: Value(now), updatedAt: Value(now)),
        );
    if (updated > 0) {
      await _files.delete(id);
      await _files.deleteCover(id);
      await _files.deletePageCounts(id);
    }
  }

  Future<void> _require(String id) async {
    final row = await (_live()..where((b) => b.id.equals(id)))
        .getSingleOrNull();
    if (row == null) throw BookNotFoundException(id);
  }

  String? _coverPathFor(String id, CoverStatus status) {
    final dir = _coversDir;
    if (status != CoverStatus.present || dir == null) return null;
    return _files.coverPathIn(dir, id);
  }

  void _scheduleCoverBackfill(String id) {
    if (!_backfillScheduled.add(id)) return;
    _backfillQueue.addLast(id);
    if (!_backfillRunning) {
      unawaited(_drainBackfillQueue());
    }
  }

  Future<void> _drainBackfillQueue() async {
    _backfillRunning = true;
    try {
      while (_backfillQueue.isNotEmpty) {
        final id = _backfillQueue.removeFirst();
        await _backfillCover(id);
      }
    } finally {
      _backfillRunning = false;
    }
  }

  Future<void> _backfillCover(String id) async {
    try {
      final bytes = await _files.read(id);
      final cover = await _rust.bookCover(bytes);
      final hasCover = cover != null && cover.isNotEmpty;
      if (hasCover) {
        // Re-check before writing so a book deleted and revived with a fresh
        // cover while `bookCover` was running is never overwritten.
        final current = await (_live()..where((b) => b.id.equals(id)))
            .getSingleOrNull();
        if (current == null || current.coverStatus != CoverStatus.unknown) {
          return;
        }
        await _files.writeCover(id, cover);
      }
      final updated =
          await (_db.update(_db.books)..where(
                (b) =>
                    b.id.equals(id) &
                    b.deletedAt.isNull() &
                    b.coverStatus.equals(CoverStatus.unknown.index),
              ))
              .write(
                BooksCompanion(
                  coverStatus: Value(
                    hasCover ? CoverStatus.present : CoverStatus.absent,
                  ),
                ),
              );
      if (updated == 0 && hasCover) {
        // Only remove the written file if the book is gone or has no cover;
        // if it was revived with a live cover (`present`), keep its file.
        final after = await (_live()..where((b) => b.id.equals(id)))
            .getSingleOrNull();
        if (after == null || after.coverStatus != CoverStatus.present) {
          await _files.deleteCover(id);
        }
      }
    } on PathNotFoundException {
      await _markCoverAbsent(id);
    } on FrbException {
      await _markCoverAbsent(id);
    } on Object {
      // Database may be closed during teardown; ignore silently.
    }
  }

  Future<void> _markCoverAbsent(String id) async {
    try {
      await (_db.update(_db.books)..where(
            (b) =>
                b.id.equals(id) &
                b.deletedAt.isNull() &
                b.coverStatus.equals(CoverStatus.unknown.index),
          ))
          .write(const BooksCompanion(coverStatus: Value(CoverStatus.absent)));
    } on Object {
      // Ignore if DB was closed concurrently.
    }
  }

  BookEntry _entry(BookRow row) {
    if (row.coverStatus == CoverStatus.unknown) {
      _scheduleCoverBackfill(row.id);
    }
    return BookEntry(
      id: row.id,
      title: row.title,
      authors: row.authors,
      language: row.language,
      description: row.description,
      sourceSize: row.sourceSize,
      coverPath: _coverPathFor(row.id, row.coverStatus),
      format: row.format,
      sourceHash: row.sourceHash,
      converterVersion: row.converterVersion,
      addedAt: row.addedAt,
      lastReadAt: row.lastReadAt,
      position: ReadingPosition(chapter: row.chapter, offset: row.offset),
      progress: row.progress,
    );
  }
}

/// Provides the app's [BookRepository].
@Riverpod(keepAlive: true)
BookRepository bookRepository(Ref ref) => LocalBookRepository(
  database: ref.watch(appDatabaseProvider),
  files: ref.watch(bookFileServiceProvider),
  rust: ref.watch(rustCoreServiceProvider),
);
