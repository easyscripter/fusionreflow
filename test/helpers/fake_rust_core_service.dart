import 'dart:async';
import 'dart:typed_data';

import 'package:flow_render/flow_render.dart';
import 'package:fusionreflow/data/services/bridge_import_event.dart';
import 'package:fusionreflow/data/services/rust_core_service.dart';
import 'package:fusionreflow/domain/models/book_format.dart';
import 'package:fusionreflow/src/rust/api/book.dart';

/// Bytes that [FakeRustCoreService.bookMeta] rejects like a corrupt book.
final Uint8List badBookBytes = Uint8List.fromList([0xFF]);

/// Bridge-free [RustCoreService]: bytes `[n]` describe book `n`
/// (`title 'T$n'`, `sourceHash 'h$n'`); [badBookBytes] throw a `FormatError`.
class FakeRustCoreService implements RustCoreService {
  /// Creates the fake; [log] (if given) receives `rust.init` on every [init].
  new({this.log, this.initError});

  /// Shared call journal of a test (see `app_startup_test`).
  final List<String>? log;

  /// Thrown by [init] when set.
  final Exception? initError;

  /// Number of [init] calls.
  int initCalls = 0;

  /// Texts passed to [hyphenate].
  final List<String> hyphenated = [];

  @override
  Future<void> init() async {
    initCalls++;
    log?.add('rust.init');
    final error = initError;
    if (error != null) throw error;
  }

  @override
  String hyphenate(String text) {
    hyphenated.add(text);
    return 'hyphenated:$text';
  }

  /// `description` that [bookMeta] reports for book `n`; absent means none.
  final Map<int, String> descriptions = {};

  /// Optional `title` override that [bookMeta] reports for book `n`.
  final Map<int, String> titles = {};

  /// Optional `authors` override that [bookMeta] reports for book `n`.
  final Map<int, List<String>> authors = {};

  /// Optional `cover` bytes that [bookMeta] and [bookCover] report for book
  /// `n`.
  final Map<int, Uint8List> covers = {};

  /// Number of [bookCover] calls.
  int bookCoverCalls = 0;

  /// Optional custom handler for [bookCover] (e.g. a [Completer] in race
  /// tests).
  Future<Uint8List?> Function(Uint8List bytes)? onBookCover;

  @override
  Future<BookMeta> bookMeta(Uint8List bytes) async {
    final n = bytes.first;
    if (n == 0xFF) throw const FormatError.corrupt('bad bytes');
    return BookMeta(
      title: titles[n] ?? 'T$n',
      authors: authors[n] ?? ['A$n'],
      sourceHash: 'h$n',
      converterVersion: 'test',
      description: descriptions[n],
      cover: covers[n],
    );
  }

  @override
  Future<Uint8List?> bookCover(Uint8List bytes) async {
    bookCoverCalls++;
    final hook = onBookCover;
    if (hook != null) return await hook(bytes);
    final n = bytes.first;
    if (n == 0xFF) throw const FormatError.corrupt('bad bytes');
    return covers[n];
  }

  /// First bytes of books that [bookContent] rejects as corrupt.
  final Set<int> badContent = {};

  /// Books [bookContent] returns by the first byte; others get one chapter.
  final Map<int, FlowBook> contents = {};

  @override
  Future<FlowBook> bookContent(Uint8List bytes) async {
    final n = bytes.first;
    if (n == 0xFF || badContent.contains(n)) {
      throw const FormatError.corrupt('bad bytes');
    }
    return contents[n] ??
        FlowBook('T$n', const [
          FlowSection([
            FlowText([FlowTextSpan('text')]),
          ]),
        ]);
  }

  /// Events [importBook] emits; a test feeds and closes it.
  StreamController<BridgeImportEvent> importEvents =
      StreamController<BridgeImportEvent>();

  /// `(fd, format)` of every [importBook] call.
  final List<(int, BookFormat)> importCalls = [];

  /// Job ids passed to [cancelImport].
  final List<int> cancelled = [];

  /// Thrown by [importBook] when set.
  Object? importError;

  @override
  Stream<BridgeImportEvent> importBook(int fd, BookFormat format) {
    importCalls.add((fd, format));
    final error = importError;
    // ignore: only_throw_errors (tests throw Errors and Exceptions alike)
    if (error != null) throw error;
    return importEvents.stream;
  }

  /// Return value of [pdfSupported].
  bool pdfSupportedValue = false;

  /// Bytes passed to [initPdfModel].
  final List<Uint8List> initPdfModelCalls = [];

  /// Thrown by [initPdfModel] when set.
  Object? initPdfModelError;

  @override
  bool pdfSupported() => pdfSupportedValue;

  @override
  Future<void> initPdfModel(Uint8List bytes) async {
    initPdfModelCalls.add(bytes);
    final error = initPdfModelError;
    // ignore: only_throw_errors (tests throw Errors and Exceptions alike)
    if (error != null) throw error;
  }

  @override
  Future<void> cancelImport(int jobId) async => cancelled.add(jobId);
}
