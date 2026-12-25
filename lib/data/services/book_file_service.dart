import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

part 'book_file_service.g.dart';

const _extension = '.cbor';
const _pageCountExtension = '.json';
const _tmpExtension = '.tmp';

/// Stateless access to the directories with CBOR book files
/// (`<root>/books/<id>.cbor`) and cached cover images (`<root>/covers/<id>`).
class BookFileService {
  /// Creates the service; [_root] resolves the app's storage directory.
  const new(this._root);

  final Future<Directory> Function() _root;

  Future<Directory> _dir() => _subDir('books');

  Future<Directory> _coversDir() => _subDir('covers');

  Future<Directory> _pageCountsDir() => _subDir('page_counts');

  Future<Directory> _subDir(String name) => _root().then(
    (root) =>
        Directory('${root.path}${Platform.pathSeparator}$name')
            .create(recursive: true),
  );

  File _file(Directory dir, String id, [String ext = _extension]) =>
      File('${dir.path}${Platform.pathSeparator}$id$ext');

  Future<void> _writeAtomic(
    Directory dir,
    String id,
    String ext,
    Uint8List bytes,
  ) async {
    final tmp = _file(dir, id, '.${const Uuid().v4()}$_tmpExtension');
    final handle = await tmp.open(mode: FileMode.write);
    try {
      await handle.writeFrom(bytes);
      await handle.flush();
    } finally {
      await handle.close();
    }
    await tmp.rename(_file(dir, id, ext).path);
  }

  Future<void> _deleteFile(File file) async {
    try {
      await file.delete();
    } on PathNotFoundException {
      // Already gone (e.g. removed by hand): nothing to do.
    }
  }

  Future<void> _deleteTempIn(Directory dir) async {
    for (final entity in await dir.list().toList()) {
      if (entity is File && entity.path.endsWith(_tmpExtension)) {
        await entity.delete();
      }
    }
  }

  /// Writes [bytes] atomically: a temp file is flushed, then renamed to
  /// `<id>.cbor`. The temp name is unique, so concurrent writes of the same
  /// [id] do not share a file.
  Future<void> write(String id, Uint8List bytes) async {
    await _writeAtomic(await _dir(), id, _extension, bytes);
  }

  /// Reads the bytes of book [id].
  Future<Uint8List> read(String id) =>
      _dir().then((dir) => _file(dir, id).readAsBytes());

  /// Deletes the file of book [id]; a missing file is not an error.
  Future<void> delete(String id) async {
    await _deleteFile(_file(await _dir(), id));
  }

  /// Ids of all stored books (`*.cbor` files).
  Future<List<String>> ids() async => [
    for (final entity in await (await _dir()).list().toList())
      if (entity is File && entity.path.endsWith(_extension))
        _name(entity.path, _extension),
  ];

  /// Deletes leftovers of interrupted writes (`*.tmp`).
  Future<void> deleteTemp() async {
    await _deleteTempIn(await _dir());
  }

  /// Ensures and returns the covers cache directory path (`<root>/covers`).
  Future<String> coverDirPath() async => (await _coversDir()).path;

  /// Pure path to the cached cover of book [id] inside [coversDir].
  String coverPathIn(String coversDir, String id) =>
      '$coversDir${Platform.pathSeparator}$id';

  /// Atomically writes raw cover image [bytes] for book [id].
  Future<void> writeCover(String id, Uint8List bytes) async {
    await _writeAtomic(await _coversDir(), id, '', bytes);
  }

  /// Deletes the cached cover of book [id]; a missing file is not an error.
  Future<void> deleteCover(String id) async {
    await _deleteFile(_file(await _coversDir(), id, ''));
  }

  /// Ids of all cached cover files (excluding `*.tmp`).
  Future<List<String>> coverIds() async => [
    for (final entity in await (await _coversDir()).list().toList())
      if (entity is File && !entity.path.endsWith(_tmpExtension))
        _name(entity.path, ''),
  ];

  /// Deletes leftover temp cover files (`*.tmp`).
  Future<void> deleteCoverTemp() async {
    await _deleteTempIn(await _coversDir());
  }

  /// Atomically writes serialized page count cache [bytes] for book [id].
  Future<void> writePageCountsBytes(String id, Uint8List bytes) async {
    await _writeAtomic(await _pageCountsDir(), id, _pageCountExtension, bytes);
  }

  /// Reads serialized page count cache bytes for book [id], or null if absent.
  Future<Uint8List?> readPageCountsBytes(String id) async {
    final file = _file(await _pageCountsDir(), id, _pageCountExtension);
    try {
      return await file.readAsBytes();
    } on PathNotFoundException {
      return null;
    }
  }

  /// Deletes the page count cache for book [id]; a missing file is ignored.
  Future<void> deletePageCounts(String id) async {
    await _deleteFile(_file(await _pageCountsDir(), id, _pageCountExtension));
  }

  /// Ids of all cached page count files (`*.json`).
  Future<List<String>> pageCountIds() async => [
    for (final entity in await (await _pageCountsDir()).list().toList())
      if (entity is File && entity.path.endsWith(_pageCountExtension))
        _name(entity.path, _pageCountExtension),
  ];

  /// Deletes leftover temp page count cache files (`*.tmp`).
  Future<void> deletePageCountTemp() async {
    await _deleteTempIn(await _pageCountsDir());
  }

  String _name(String path, String ext) {
    final sep = path.lastIndexOf(Platform.pathSeparator);
    return path.substring(sep + 1, path.length - ext.length);
  }
}

/// Provides the [BookFileService] rooted in the app support directory.
@Riverpod(keepAlive: true)
BookFileService bookFileService(Ref ref) =>
    const BookFileService(getApplicationSupportDirectory);
