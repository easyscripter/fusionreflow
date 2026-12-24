import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/domain/models/book_format.dart';
import 'package:fusionreflow/domain/models/import_source.dart';

void main() {
  test('format by extension', () {
    expect(bookFormatOfFileName('a.EPUB'), BookFormat.epub);
    expect(bookFormatOfFileName('a.fb2'), BookFormat.fb2);
    expect(bookFormatOfFileName('a.fb2.zip'), BookFormat.fb2Zip);
    expect(bookFormatOfFileName('a.FB2.ZIP'), BookFormat.fb2Zip);
    expect(bookFormatOfFileName('a.pdf'), BookFormat.pdf);
    expect(bookFormatOfFileName('a.zip'), isNull);
    expect(bookFormatOfFileName('a.docx'), isNull);
    expect(bookFormatOfFileName('a'), isNull);
  });

  test('title of file name drops the format extension', () {
    expect(bookTitleOfFileName('War.and.Peace.epub'), 'War.and.Peace');
    expect(bookTitleOfFileName('b.FB2.zip'), 'b');
    expect(bookTitleOfFileName('noext'), 'noext');
    expect(bookTitleOfFileName('.hidden'), '.hidden');
  });

  test('bookMetaOfFileName extracts author and title from common patterns', () {
    void expectMeta(String name, String title, List<String> authors) {
      final meta = bookMetaOfFileName(name);
      expect(meta.title, title);
      expect(meta.authors, authors);
    }

    expectMeta(
      'Иванов А. - Архитектура систем - 2026.pdf',
      'Архитектура систем',
      ['Иванов А.'],
    );
    expectMeta('Лев Толстой - Анна Каренина.pdf', 'Анна Каренина', [
      'Лев Толстой',
    ]);
    expectMeta('Robert Martin - Clean Code.pdf', 'Clean Code', [
      'Robert Martin',
    ]);
    expectMeta('Modern Web Guide - Jane Smith[2024].pdf', 'Modern Web Guide', [
      'Jane Smith',
    ]);
    expectMeta('Салтыков-Щедрин М.Е. — Сказки.fb2.zip', 'Сказки', [
      'Салтыков-Щедрин М.Е.',
    ]);
    expectMeta('Jean-Luc Picard – Starfleet Manual.pdf', 'Starfleet Manual', [
      'Jean-Luc Picard',
    ]);
    expectMeta(
      'Иванов А., Петров Б. (eds.) - Сборник статей - 2025.pdf',
      'Сборник статей',
      ['Иванов А.', 'Петров Б.'],
    );
    expectMeta(
      'Один А., Два Б., Три В., Четыре Г., Пять Д. - Сборник.pdf',
      'Один А., Два Б., Три В., Четыре Г., Пять Д. - Сборник',
      const [],
    );
    expectMeta(
      '[Пётр Петров] Основы программирования.pdf',
      'Основы программирования',
      ['Пётр Петров'],
    );
    expectMeta('А.Б. Сидоров. Справочник инженера.pdf', 'Справочник инженера', [
      'А.Б. Сидоров',
    ]);
    expectMeta('BOARD-650M-P.pdf', 'BOARD-650M-P', const []);
    expectMeta(
      'Путь_разработчика_к_мастерству_2023.pdf',
      'Путь разработчика к мастерству 2023',
      const [],
    );
    expectMeta('   ', '', const []);
  });
}
