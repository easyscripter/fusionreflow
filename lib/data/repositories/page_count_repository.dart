import 'dart:convert';
import 'dart:typed_data';

import 'package:fusionreflow/data/services/book_file_service.dart';
import 'package:fusionreflow/domain/models/page_count_key.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'page_count_repository.g.dart';

/// Maximum number of layout keys kept per book (e.g. portrait, landscape,
/// font sizes) before evicting the oldest entry.
const int _maxEntriesPerBook = 6;

/// Persistent cache of exact chapter page counts per book and layout key.
abstract interface class PageCountRepository {
  /// Returns exact counts for [bookId] matching [key], or null on miss.
  Future<List<int>?> read(String bookId, PageCountKey key);

  /// Stores exact [counts] for [bookId] under [key], preserving other keys
  /// for the same book (such as portrait and landscape orientations).
  Future<void> write(String bookId, PageCountKey key, List<int> counts);

  /// Removes cached counts for [bookId].
  Future<void> delete(String bookId);
}

/// File-backed [PageCountRepository] stored under `<root>/page_counts/`.
class FilePageCountRepository implements PageCountRepository {
  const new(this._files);

  final BookFileService _files;

  Future<List<Map<String, Object?>>> _readEntries(String bookId) async {
    final bytes = await _files.readPageCountsBytes(bookId);
    if (bytes == null) return const [];
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, Object?>) return const [];
      final entries = decoded['entries'];
      if (entries is List<Object?>) {
        return [
          for (final item in entries)
            if (item is Map<String, Object?>) item,
        ];
      }
      // Backward compatibility with single-entry cache files.
      if (decoded.containsKey('key') && decoded.containsKey('counts')) {
        return [decoded];
      }
      return const [];
    } on FormatException {
      return const [];
    }
  }

  List<int>? _parseCounts(Object? rawCounts, int expectedLength) {
    if (rawCounts is! List<Object?> || rawCounts.length != expectedLength) {
      return null;
    }
    final counts = <int>[];
    for (final item in rawCounts) {
      if (item is! int || item < 1) return null;
      counts.add(item);
    }
    return counts;
  }

  @override
  Future<List<int>?> read(String bookId, PageCountKey key) async {
    for (final entry in await _readEntries(bookId)) {
      final rawKey = entry['key'];
      if (rawKey is! Map<String, Object?>) continue;
      if (PageCountKey.tryFromJson(rawKey) != key) continue;
      final counts = _parseCounts(entry['counts'], key.chapterCount);
      if (counts != null) return counts;
    }
    return null;
  }

  @override
  Future<void> write(String bookId, PageCountKey key, List<int> counts) async {
    final existing = await _readEntries(bookId);
    final kept = <Map<String, Object?>>[
      for (final entry in existing)
        if (entry['key'] case final Map<String, Object?> rawKey
            when PageCountKey.tryFromJson(rawKey) != key)
          entry,
      {'key': key.toJson(), 'counts': counts},
    ];
    final trimmed = kept.length > _maxEntriesPerBook
        ? kept.sublist(kept.length - _maxEntriesPerBook)
        : kept;
    final payload = jsonEncode({'entries': trimmed});
    await _files.writePageCountsBytes(
      bookId,
      Uint8List.fromList(utf8.encode(payload)),
    );
  }

  @override
  Future<void> delete(String bookId) => _files.deletePageCounts(bookId);
}

/// Provides the persistent [PageCountRepository].
@Riverpod(keepAlive: true)
PageCountRepository pageCountRepository(Ref ref) =>
    FilePageCountRepository(ref.watch(bookFileServiceProvider));
