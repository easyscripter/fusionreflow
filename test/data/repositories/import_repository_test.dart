import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/data/repositories/import_repository.dart';
import 'package:fusionreflow/data/services/bridge_import_event.dart';
import 'package:fusionreflow/data/services/document_channel.dart';
import 'package:fusionreflow/domain/models/book_format.dart';
import 'package:fusionreflow/domain/models/import_source.dart';
import 'package:fusionreflow/domain/models/import_update.dart';

import '../../helpers/fake_document_picker_service.dart';
import '../../helpers/fake_rust_core_service.dart';

const _epub = ImportSource(
  uri: 'content://a',
  name: 'a.epub',
  format: BookFormat.epub,
);

const _pdf = ImportSource(
  uri: 'content://b',
  name: 'b.pdf',
  format: BookFormat.pdf,
);

void main() {
  late FakeDocumentPickerService picker;
  late FakeRustCoreService rustFake;
  late BridgeImportRepository repo;

  setUp(() {
    picker = FakeDocumentPickerService();
    rustFake = FakeRustCoreService();
    repo = BridgeImportRepository(picker: picker, rust: rustFake);
  });

  Future<List<ImportUpdate>> run(
    void Function(StreamController<BridgeImportEvent>) feed, [
    ImportSource source = _epub,
  ]) async {
    final future = repo.convert(source).toList();
    await pumpEventQueue();
    feed(rustFake.importEvents);
    return await future;
  }

  test('pick maps the file and detects its format', () async {
    expect(await repo.pick(), isNull);
    picker.picked = (uri: 'u', name: 'b.FB2.zip', size: 5);
    expect(
      await repo.pick(),
      const ImportSource(
        uri: 'u',
        name: 'b.FB2.zip',
        format: BookFormat.fb2Zip,
        sizeBytes: 5,
      ),
    );
  });

  test('picker busy means no file, other picker errors propagate', () async {
    picker.pickError = PlatformException(code: DocumentChannel.errorBusy);
    expect(await repo.pick(), isNull);

    picker.pickError = PlatformException(code: DocumentChannel.errorPickFailed);
    await expectLater(repo.pick(), throwsA(isA<PlatformException>()));
  });

  test('unknown format fails without bridge', () async {
    final updates = await repo
        .convert(const ImportSource(uri: 'u', name: 'a.docx'))
        .toList();
    expect(updates, [
      const ImportUpdate.failed(ImportFailure.unsupportedFormat),
    ]);
    expect(picker.opened, isEmpty);
    expect(rustFake.importCalls, isEmpty);
  });

  test('openFd error is noAccess', () async {
    picker.openFdError = PlatformException(code: DocumentChannel.errorNoAccess);
    final updates = await repo.convert(_epub).toList();
    expect(updates, [const ImportUpdate.failed(ImportFailure.noAccess)]);
    expect(rustFake.importCalls, isEmpty);
  });

  test('events map to updates', () async {
    final bytes = Uint8List.fromList([1]);
    final updates = await run((c) {
      c
        ..add(const BridgeImportStarted(7))
        ..add(const BridgeImportProgress(done: 1, total: 3))
        ..add(BridgeImportDone(bytes));
      unawaited(c.close());
    });
    expect(updates, [
      const ImportUpdate.progress(done: 1, total: 3),
      ImportUpdate.converted(bytes),
    ]);
    expect(rustFake.importCalls, [(42, BookFormat.epub)]);
  });

  test('bridge failure becomes a failed update', () async {
    final updates = await run(
      (c) => c.add(const BridgeImportFailed(ImportFailure.pdfNotYet)),
    );
    expect(updates, [const ImportUpdate.failed(ImportFailure.pdfNotYet)]);
  });

  test('stream error ends with unreadable', () async {
    final updates = await run((c) => c.addError(AnyhowException('x')));
    expect(updates.last, const ImportUpdate.failed(ImportFailure.unreadable));
  });

  test('stream closed without a final event is unreadable', () async {
    final updates = await run((c) => c.close());
    expect(updates, [const ImportUpdate.failed(ImportFailure.unreadable)]);
  });

  test('cancel before Started is sent after it', () async {
    final future = repo.convert(_epub).toList();
    await pumpEventQueue();
    await repo.cancel();
    expect(rustFake.cancelled, isEmpty);
    rustFake.importEvents
      ..add(const BridgeImportStarted(7))
      ..add(const BridgeImportFailed(ImportFailure.cancelled));
    await future;
    expect(rustFake.cancelled, [7]);
  });

  test('cancel after Started goes to the bridge at once', () async {
    final future = repo.convert(_epub).toList();
    await pumpEventQueue();
    rustFake.importEvents.add(const BridgeImportStarted(7));
    await pumpEventQueue();
    await repo.cancel();
    expect(rustFake.cancelled, [7]);
    rustFake.importEvents.add(
      const BridgeImportFailed(ImportFailure.cancelled),
    );
    await future;
  });

  test('cancel without import is a no-op', () async {
    await repo.cancel();
    expect(rustFake.cancelled, isEmpty);
  });

  test('cancel after the import finished is a no-op', () async {
    await run((c) => c.add(const BridgeImportFailed(ImportFailure.cancelled)));
    await repo.cancel();
    expect(rustFake.cancelled, isEmpty);
  });

  test('unexpected openFd error is unreadable', () async {
    picker.openFdError = StateError('no engine');
    final updates = await repo.convert(_epub).toList();
    expect(updates, [const ImportUpdate.failed(ImportFailure.unreadable)]);
    expect(rustFake.importCalls, isEmpty);
  });

  test('unexpected stream error is unreadable', () async {
    final updates = await run((c) => c.addError(StateError('boom')));
    expect(updates.last, const ImportUpdate.failed(ImportFailure.unreadable));
  });

  test('importBook throwing before the stream is unreadable', () async {
    rustFake.importError = StateError('bridge is not initialised');
    final updates = await repo.convert(_epub).toList();
    expect(updates, [const ImportUpdate.failed(ImportFailure.unreadable)]);
    // The next import works: the repository is not stuck in "running".
    rustFake
      ..importError = null
      ..importEvents = StreamController<BridgeImportEvent>();
    final next = await run(
      (c) => c.add(const BridgeImportFailed(ImportFailure.cancelled)),
    );
    expect(next, [const ImportUpdate.failed(ImportFailure.cancelled)]);
  });

  test('pdfSupported delegates to rust service and caches result', () {
    expect(repo.pdfSupported, isFalse);
    rustFake.pdfSupportedValue = true;
    expect(repo.pdfSupported, isFalse);
    final freshRepo = BridgeImportRepository(picker: picker, rust: rustFake);
    expect(freshRepo.pdfSupported, isTrue);
  });

  test('pdfSupported false skips model loading for pdf', () async {
    await run(
      (c) => c.add(const BridgeImportFailed(ImportFailure.cancelled)),
      _pdf,
    );
    expect(picker.loadPdfModelCalls, 0);
    expect(rustFake.initPdfModelCalls, isEmpty);
    expect(rustFake.importCalls, [(42, BookFormat.pdf)]);
  });

  test('import_repository_loads_pdf_model_once_before_pdf_import', () async {
    rustFake.pdfSupportedValue = true;
    picker.pdfModelBytes = Uint8List.fromList([1, 2, 3, 4]);

    await run((c) => c.add(const BridgeImportFailed(ImportFailure.cancelled)));
    expect(picker.loadPdfModelCalls, 0);
    expect(rustFake.initPdfModelCalls, isEmpty);

    rustFake.importEvents = StreamController<BridgeImportEvent>();
    await run(
      (c) => c.add(const BridgeImportFailed(ImportFailure.cancelled)),
      _pdf,
    );
    expect(picker.loadPdfModelCalls, 1);
    expect(rustFake.initPdfModelCalls, [picker.pdfModelBytes]);

    rustFake.importEvents = StreamController<BridgeImportEvent>();
    await run(
      (c) => c.add(const BridgeImportFailed(ImportFailure.cancelled)),
      _pdf,
    );
    expect(picker.loadPdfModelCalls, 1);
    expect(rustFake.initPdfModelCalls, hasLength(1));
  });

  test(
    'import_repository_falls_back_when_pdf_model_missing_or_fails',
    () async {
      rustFake.pdfSupportedValue = true;
      picker.pdfModelBytes = null;

      await run(
        (c) => c.add(const BridgeImportFailed(ImportFailure.cancelled)),
        _pdf,
      );
      expect(picker.loadPdfModelCalls, 1);
      expect(rustFake.initPdfModelCalls, isEmpty);
      expect(rustFake.importCalls, [(42, BookFormat.pdf)]);

      // Fresh repo where loadPdfModel throws: falls back and retries next time.
      picker = FakeDocumentPickerService()
        ..loadPdfModelError = StateError('io failed');
      rustFake = FakeRustCoreService()..pdfSupportedValue = true;
      repo = BridgeImportRepository(picker: picker, rust: rustFake);

      await run(
        (c) => c.add(const BridgeImportFailed(ImportFailure.cancelled)),
        _pdf,
      );
      expect(picker.loadPdfModelCalls, 1);
      expect(rustFake.initPdfModelCalls, isEmpty);
      expect(rustFake.importCalls, [(42, BookFormat.pdf)]);

      picker
        ..loadPdfModelError = null
        ..pdfModelBytes = Uint8List.fromList([5, 6]);
      rustFake.importEvents = StreamController<BridgeImportEvent>();
      await run(
        (c) => c.add(const BridgeImportFailed(ImportFailure.cancelled)),
        _pdf,
      );
      expect(picker.loadPdfModelCalls, 2);
      expect(rustFake.initPdfModelCalls, [picker.pdfModelBytes]);

      // Fresh repo where initPdfModel throws.
      picker = FakeDocumentPickerService()
        ..pdfModelBytes = Uint8List.fromList([7, 8]);
      rustFake = FakeRustCoreService()
        ..pdfSupportedValue = true
        ..initPdfModelError = StateError('bad model');
      repo = BridgeImportRepository(picker: picker, rust: rustFake);

      await run(
        (c) => c.add(const BridgeImportFailed(ImportFailure.cancelled)),
        _pdf,
      );
      expect(picker.loadPdfModelCalls, 1);
      expect(rustFake.initPdfModelCalls, [picker.pdfModelBytes]);
      expect(rustFake.importCalls, [(42, BookFormat.pdf)]);
    },
  );

  test('empty pdf model bytes skip initPdfModel', () async {
    rustFake.pdfSupportedValue = true;
    picker.pdfModelBytes = Uint8List(0);

    await run(
      (c) => c.add(const BridgeImportFailed(ImportFailure.cancelled)),
      _pdf,
    );
    expect(picker.loadPdfModelCalls, 1);
    expect(rustFake.initPdfModelCalls, isEmpty);
    expect(rustFake.importCalls, [(42, BookFormat.pdf)]);
  });

  test('assembling progress keeps the last page total', () async {
    final bytes = Uint8List.fromList([1]);
    final updates = await run((c) {
      c
        ..add(const BridgeImportStarted(1))
        ..add(const BridgeImportProgress(done: 0, total: 0))
        ..add(const BridgeImportProgress(done: 5, total: 10))
        ..add(const BridgeImportProgress(done: 10, total: 10))
        ..add(const BridgeImportProgress(done: 1, total: 1, assembling: true))
        ..add(BridgeImportDone(bytes));
      unawaited(c.close());
    }, _pdf);
    expect(updates, [
      const ImportUpdate.progress(done: 0, total: 0),
      const ImportUpdate.progress(done: 5, total: 10),
      const ImportUpdate.progress(done: 10, total: 10),
      const ImportUpdate.progress(done: 10, total: 10),
      ImportUpdate.converted(bytes),
    ]);
  });

  test('assembling progress without prior total emits raw progress', () async {
    final bytes = Uint8List.fromList([1]);
    final updates = await run((c) {
      c
        ..add(const BridgeImportStarted(1))
        ..add(const BridgeImportProgress(done: 1, total: 1, assembling: true))
        ..add(BridgeImportDone(bytes));
      unawaited(c.close());
    }, _pdf);
    expect(updates, [
      const ImportUpdate.progress(done: 1, total: 1),
      ImportUpdate.converted(bytes),
    ]);
  });

  test('cancel during pdf model load skips initPdfModel and openFd', () async {
    final gate = Completer<Uint8List?>();
    rustFake.pdfSupportedValue = true;
    picker.loadPdfModelGate = gate;
    final future = repo.convert(_pdf).toList();
    await pumpEventQueue();
    await repo.cancel();
    gate.complete(Uint8List.fromList([1, 2]));
    final updates = await future;
    expect(updates, [const ImportUpdate.failed(ImportFailure.cancelled)]);
    expect(rustFake.initPdfModelCalls, isEmpty);
    expect(picker.opened, isEmpty);
    expect(rustFake.importCalls, isEmpty);
  });
}
