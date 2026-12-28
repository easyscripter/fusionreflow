import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/data/repositories/page_count_repository.dart';
import 'package:fusionreflow/data/services/book_file_service.dart';
import 'package:fusionreflow/domain/models/page_count_key.dart';

void main() {
  late Directory dir;
  late BookFileService files;
  late FilePageCountRepository repo;

  const key = PageCountKey(
    width: 390,
    height: 714,
    fontSize: 18,
    lineHeight: 1.55,
    fontFamily: 'Literata',
    paddingHorizontal: 48,
    justify: true,
    hyphenate: true,
    chapterCount: 3,
    chapterLengthsHash: 123456,
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('page_counts_test_');
    files = BookFileService(() async => dir);
    repo = FilePageCountRepository(files);
  });

  tearDown(() async {
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('writes_and_reads_matching_counts', () async {
    await repo.write('b1', key, const [3, 5, 2]);
    expect(await repo.read('b1', key), const [3, 5, 2]);
  });

  test('returns_null_when_missing_or_key_differs', () async {
    expect(await repo.read('missing', key), isNull);
    await repo.write('b1', key, const [3, 5, 2]);
    const other = PageCountKey(
      width: 390,
      height: 714,
      fontSize: 20,
      lineHeight: 1.55,
      fontFamily: 'Literata',
      paddingHorizontal: 48,
      justify: true,
      hyphenate: true,
      chapterCount: 3,
      chapterLengthsHash: 123456,
    );
    expect(await repo.read('b1', other), isNull);
  });

  test('returns_null_on_corrupt_json_or_length_mismatch', () async {
    await files.writePageCountsBytes(
      'bad',
      Uint8List.fromList('{not-json'.codeUnits),
    );
    expect(await repo.read('bad', key), isNull);

    await repo.write('short', key, const [3, 5]);
    expect(await repo.read('short', key), isNull);
  });

  test('delete_removes_file_and_ignores_missing', () async {
    await repo.write('b1', key, const [3, 5, 2]);
    await repo.delete('b1');
    expect(await repo.read('b1', key), isNull);
    await repo.delete('b1'); // no throw
  });

  test('keeps_both_portrait_and_landscape_keys_for_same_book', () async {
    const landscapeKey = PageCountKey(
      width: 844,
      height: 260,
      fontSize: 21,
      lineHeight: 1.55,
      fontFamily: 'Literata',
      paddingHorizontal: 48,
      justify: true,
      hyphenate: true,
      chapterCount: 3,
      chapterLengthsHash: 123456,
    );
    await repo.write('b1', key, const [3, 5, 2]);
    await repo.write('b1', landscapeKey, const [2, 3, 1]);

    expect(await repo.read('b1', key), const [3, 5, 2]);
    expect(await repo.read('b1', landscapeKey), const [2, 3, 1]);
  });

  test('page_count_key_equality_hash_and_try_from_json', () {
    final copy = PageCountKey.tryFromJson(key.toJson());
    expect(copy, key);
    expect(copy.hashCode, key.hashCode);
    expect(PageCountKey.tryFromJson(const {'width': 'bad'}), isNull);
  });
}
