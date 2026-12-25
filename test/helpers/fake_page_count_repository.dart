import 'package:fusionreflow/data/repositories/page_count_repository.dart';
import 'package:fusionreflow/domain/models/page_count_key.dart';

/// In-memory fake [PageCountRepository] for unit and widget tests.
class FakePageCountRepository implements PageCountRepository {
  final Map<String, (PageCountKey key, List<int> counts)> _data = {};

  int readCalls = 0;
  int writeCalls = 0;

  @override
  Future<List<int>?> read(String bookId, PageCountKey key) async {
    readCalls++;
    final entry = _data[bookId];
    if (entry == null || entry.$1 != key) return null;
    return List<int>.from(entry.$2);
  }

  @override
  Future<void> write(String bookId, PageCountKey key, List<int> counts) async {
    writeCalls++;
    _data[bookId] = (key, List<int>.from(counts));
  }

  @override
  Future<void> delete(String bookId) async {
    _data.remove(bookId);
  }
}
