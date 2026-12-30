import 'dart:async';

import 'package:fusionreflow/data/repositories/reader_settings_repository.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';

/// In-memory fake of [ReaderSettingsRepository] for tests.
class FakeReaderSettingsRepository implements ReaderSettingsRepository {
  new([ReaderSettings initial = ReaderSettings.defaults])
    : _current = initial.sanitized();

  ReaderSettings _current;
  final _controller = StreamController<ReaderSettings>.broadcast();

  /// When set, [save] throws this error instead of updating state.
  Error? saveError;

  /// Number of [save] calls received.
  int saveCalls = 0;

  @override
  Stream<ReaderSettings> watch() async* {
    yield _current;
    yield* _controller.stream;
  }

  @override
  Future<ReaderSettings> load() async => _current;

  @override
  Future<void> save(ReaderSettings settings) async {
    saveCalls++;
    final error = saveError;
    if (error != null) throw error;
    _current = settings.sanitized();
    _controller.add(_current);
  }

  @override
  Future<void> reset() => save(ReaderSettings.defaults);

  Future<void> dispose() => _controller.close();
}
