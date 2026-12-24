import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:fusionreflow/domain/models/book_format.dart';

part 'import_source.freezed.dart';

/// Файл, выбранный для импорта.
@freezed
abstract class ImportSource with _$ImportSource {
  const factory({
    /// content:// от системного выбора.
    required String uri,

    /// Имя файла для показа.
    required String name,

    /// По расширению; null — формат не поддерживается.
    BookFormat? format,
    int? sizeBytes,
  }) = _ImportSource;
}

/// Формат по расширению имени без учёта регистра; `.fb2.zip` раньше `.zip`.
BookFormat? bookFormatOfFileName(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.fb2.zip')) return BookFormat.fb2Zip;
  if (lower.endsWith('.epub')) return BookFormat.epub;
  if (lower.endsWith('.fb2')) return BookFormat.fb2;
  if (lower.endsWith('.pdf')) return BookFormat.pdf;
  return null;
}

/// Имя файла без расширения формата: название, пока книги ещё нет.
String bookTitleOfFileName(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.fb2.zip')) return name.substring(0, name.length - 8);
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}

final _yearTagPattern = RegExp(r'\s*[\[\(]\d{4}[\]\)]\s*$');
final _yearOnlyPattern = RegExp(r'^\d{4}$');
final _dashSepPattern = RegExp(r'\s+[-—–]\s+');
final _bracketAuthorPattern = RegExp(r'^\[([^\]]+)\]\s+(.+)$');
final _initialsPrefixPattern = RegExp(
  r'^([А-ЯЁA-Z]\.\s*[А-ЯЁA-Z]\.\s+[А-ЯЁA-Z][а-яёa-z-]+)\.\s+(.+)$',
);
final _initialTokenPattern = RegExp(r'(?:^|\s)[А-ЯЁA-Z]\.');
final _editorsSuffixPattern = RegExp(
  r'\s*\(eds?\.?\)\s*$',
  caseSensitive: false,
);
final _whitespacePattern = RegExp(r'\s+');
final _disallowedAuthorCharsPattern = RegExp(r'[\d:?!()\[\]]');
final _capitalStartPattern = RegExp('^[А-ЯЁA-Z]');
final _authorWordPattern = RegExp(
  r'^(?:(?:[А-ЯЁA-Z]\.)+|[А-ЯЁA-Z][а-яёa-z]+(?:-[А-ЯЁA-Z]?[а-яёa-z]+)*|[а-яёa-z]{2,3})$',
);

/// Извлекает название и авторов из имени файла, если метаданные книги пустые.
({String title, List<String> authors}) bookMetaOfFileName(String name) {
  var stem = bookTitleOfFileName(name).trim();
  if (stem.isEmpty) return (title: '', authors: const []);
  if (!stem.contains(' ') && '_'.allMatches(stem).length >= 2) {
    stem = stem.replaceAll('_', ' ').replaceAll(_whitespacePattern, ' ').trim();
  }

  final bracket = _bracketAuthorPattern.firstMatch(stem);
  if (bracket != null) {
    final cand = (bracket.group(1) ?? '').trim();
    final rest = (bracket.group(2) ?? '').trim();
    if (rest.isNotEmpty && _looksLikeAuthors(cand)) {
      return (title: rest, authors: _splitAuthors(cand));
    }
  }

  final parts = stem
      .split(_dashSepPattern)
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.length >= 2) {
    if (parts.length >= 3 && _yearOnlyPattern.hasMatch(parts.last)) {
      parts.removeLast();
    }
    final first = parts.first;
    final lastRaw = parts.last;
    final lastClean = lastRaw.replaceFirst(_yearTagPattern, '').trim();
    final firstIsAuthor = _looksLikeAuthors(first);
    final lastIsAuthor = _looksLikeAuthors(lastClean);
    final lastHasAuthorCue =
        _yearTagPattern.hasMatch(lastRaw) ||
        _initialTokenPattern.hasMatch(lastClean) ||
        _editorsSuffixPattern.hasMatch(lastClean) ||
        lastClean.contains(',');
    final preferLast =
        lastIsAuthor &&
        (!firstIsAuthor ||
            (!_initialTokenPattern.hasMatch(first) && lastHasAuthorCue));
    if (preferLast) {
      final title = parts.sublist(0, parts.length - 1).join(' - ').trim();
      if (title.isNotEmpty) {
        return (title: title, authors: _splitAuthors(lastClean));
      }
    } else if (firstIsAuthor) {
      final title = parts.sublist(1).join(' - ').trim();
      if (title.isNotEmpty) {
        return (title: title, authors: _splitAuthors(first));
      }
    }
  }

  final initMatch = _initialsPrefixPattern.firstMatch(stem);
  if (initMatch != null) {
    final author = (initMatch.group(1) ?? '').trim();
    final title = (initMatch.group(2) ?? '').trim();
    if (title.isNotEmpty) return (title: title, authors: [author]);
  }

  return (title: stem, authors: const []);
}

bool _looksLikeAuthors(String raw) {
  final cleaned = raw.replaceFirst(_editorsSuffixPattern, '').trim();
  if (cleaned.isEmpty || _disallowedAuthorCharsPattern.hasMatch(cleaned)) {
    return false;
  }
  final entries = _splitAuthors(cleaned);
  if (entries.isEmpty || entries.length > 4) return false;
  for (final entry in entries) {
    final words = entry
        .split(_whitespacePattern)
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.length < 2 || words.length > 3) return false;
    var hasCapitalized = false;
    for (final w in words) {
      if (!_authorWordPattern.hasMatch(w)) return false;
      if (_capitalStartPattern.hasMatch(w)) hasCapitalized = true;
    }
    if (!hasCapitalized) return false;
  }
  return true;
}

List<String> _splitAuthors(String raw) => raw
    .replaceFirst(_editorsSuffixPattern, '')
    .split(',')
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty)
    .toList();
