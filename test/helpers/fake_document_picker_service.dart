import 'dart:async';
import 'dart:typed_data';

import 'package:fusionreflow/data/services/document_picker_service.dart';

/// [DocumentPickerService] without a channel.
class FakeDocumentPickerService extends DocumentPickerService {
  /// Creates the fake.
  new({this.picked, this.openFdError});

  /// Result of [pick].
  ({String uri, String name, int? size})? picked;

  /// Thrown by [openFd] when set.
  Object? openFdError;

  /// Thrown by [pick] when set.
  Object? pickError;

  /// URIs passed to [openFd].
  final List<String> opened = [];

  /// Result of [loadPdfModel].
  Uint8List? pdfModelBytes;

  /// When set, [loadPdfModel] waits on this gate before returning.
  Completer<Uint8List?>? loadPdfModelGate;

  /// Thrown by [loadPdfModel] when set.
  Object? loadPdfModelError;

  /// Number of [loadPdfModel] calls.
  int loadPdfModelCalls = 0;

  @override
  Future<({String uri, String name, int? size})?> pick() async {
    final error = pickError;
    // ignore: only_throw_errors (tests throw Errors and Exceptions alike)
    if (error != null) throw error;
    return picked;
  }

  @override
  Future<int> openFd(String uri) async {
    opened.add(uri);
    final error = openFdError;
    // ignore: only_throw_errors (tests throw Errors and Exceptions alike)
    if (error != null) throw error;
    return 42;
  }

  @override
  Future<Uint8List?> loadPdfModel() async {
    loadPdfModelCalls++;
    final error = loadPdfModelError;
    // ignore: only_throw_errors (tests throw Errors and Exceptions alike)
    if (error != null) throw error;
    final gate = loadPdfModelGate;
    if (gate != null) return await gate.future;
    return pdfModelBytes;
  }
}
