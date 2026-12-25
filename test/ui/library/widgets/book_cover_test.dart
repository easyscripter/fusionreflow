import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/domain/models/book_entry.dart';
import 'package:fusionreflow/domain/models/book_format.dart';
import 'package:fusionreflow/domain/models/reading_position.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/ui/book_details/widgets/book_details_header.dart';
import 'package:fusionreflow/ui/library/widgets/book_actions_dialog.dart';
import 'package:fusionreflow/ui/library/widgets/book_card.dart';
import 'package:fusionreflow/ui/library/widgets/book_cover.dart';
import 'package:fusionreflow/ui/library/widgets/continue_reading_card.dart';

// Valid 1x1 transparent PNG.
final Uint8List _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8'
  'AAAAASUVORK5CYII=',
);

Future<void> _pump(
  WidgetTester tester, {
  String? coverPath,
  bool showPlaceholderText = true,
}) => tester.pumpWidget(
  MaterialApp(
    home: Center(
      child: SizedBox(
        width: 150,
        child: BookCover(
          title: 'Дюна',
          author: 'Фрэнк',
          color: Colors.blue,
          coverPath: coverPath,
          showPlaceholderText: showPlaceholderText,
        ),
      ),
    ),
  ),
);

BookEntry _entry(String? coverPath) => BookEntry(
  id: 'id1',
  title: 'Дюна',
  authors: const ['Фрэнк'],
  format: BookFormat.epub,
  sourceHash: 'h1',
  converterVersion: '1',
  addedAt: DateTime(2026),
  position: ReadingPosition.start,
  progress: 0.25,
  coverPath: coverPath,
);

void main() {
  testWidgets('author is at the top and title at the bottom', (tester) async {
    await _pump(tester);

    final cover = tester.getRect(find.byType(BookCover));
    final author = tester.getRect(find.text('Фрэнк'));
    final title = tester.getRect(find.text('Дюна'));
    expect(author.top - cover.top, lessThan(16));
    expect(cover.bottom - title.bottom, lessThan(16));
  });

  testWidgets('hides placeholder text when showPlaceholderText is false', (
    tester,
  ) async {
    await _pump(tester, showPlaceholderText: false);

    expect(find.text('Дюна'), findsNothing);
    expect(find.text('Фрэнк'), findsNothing);
  });

  testWidgets(
    'renders image when coverPath exists and falls back on missing file',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('book_cover_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final valid = File('${dir.path}/ok.png')..writeAsBytesSync(_pngBytes);

      await _pump(tester, coverPath: valid.path);
      expect(find.byType(Image), findsOneWidget);

      await _pump(tester, coverPath: '${dir.path}/missing.png');
      final image = tester.widget<Image>(find.byType(Image));
      final errBuilder = image.errorBuilder;
      expect(errBuilder, isNotNull);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => errBuilder!(
              context,
              const FileSystemException('missing'),
              StackTrace.empty,
            ),
          ),
        ),
      );
      expect(find.text('Дюна'), findsOneWidget);
    },
  );

  testWidgets(
    'BookCard, ContinueReadingCard, BookDetailsHeader, BookActionsDialog '
    'pass coverPath',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('cover_widgets_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final cover = File('${dir.path}/c.png')..writeAsBytesSync(_pngBytes);
      final book = _entry(cover.path);

      for (final widget in [
        SizedBox(width: 160, child: BookCard(book: book)),
        ContinueReadingCard(book: book),
        BookDetailsHeader(book: book),
        BookActionsDialog(book: book),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: SingleChildScrollView(child: widget)),
          ),
        );
        final found = tester.widget<BookCover>(find.byType(BookCover));
        expect(found.coverPath, cover.path);
      }
    },
  );
}
