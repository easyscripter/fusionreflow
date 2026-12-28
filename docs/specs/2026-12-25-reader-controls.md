# Панель управления и оглавление (5.C): спека

**Задача плана:** 5.C (5.4) «Панель управления и оглавление» — третий и заключительный срез блока 5 «Читалка» (план 2)
**Стек:** Flutter (`packages/flow_render`, `lib/data/services`, `lib/ui/reader`, `lib/ui/core/theme`, `lib/l10n`)
**Ветка:** `feat/reader-controls` (от `main`)
**Статус:** на валидации человеком (2026-12-25).

## Цель

Читатель может по тапу в центр страницы открыть панель управления с выходом в библиотеку, сквозной нумерацией страниц, ползунком прогресса с метками глав и сворачиваемым оглавлением; на широком экране оглавление открывается боковой панелью без перекладки текста, а системные жесты «Назад» от края экрана не конфликтуют с перелистыванием страниц.

## Границы

### В задаче
- `packages/flow_render`: модель записи оглавления `FlowTocEntry` и поле `FlowBook.toc` (по умолчанию пустой список — обратная совместимость).
- `lib/data/services/flow_book_mapper.dart`: заполнение `FlowBook.toc` из `rb.Book.toc` с сохранением уровней вложенности `level` и привязкой к `sectionIndex`, либо из заголовков `H1–H2`, если `rb.Book.toc` пуст.
- `lib/ui/reader/view_models/`:
  - фоновый подсчёт точного числа страниц всех глав (`chapterPageCounts`) после раскладки текущей главы ± 1, без хранения лишних `FlowPage` в памяти;
  - сквозная нумерация страниц (`globalPage`, `totalPages`, `isTotalExact`, `sectionStartPage`) с оценкой по длине текста до завершения фонового подсчёта;
  - переходы `jumpToGlobalPage(int page)` (ползунок) и `jumpToSection(int sectionIndex)` (оглавление) с раскладкой целевой главы ± 1 и сохранением позиции.
- `lib/ui/reader/`: чистая логика сворачиваемого дерева оглавления (`toc_tree.dart`) и сквозной нумерации (`book_page_metrics.dart`).
- `lib/ui/reader/widgets/`:
  - `ReaderPageTurner`: тап в центральной зоне (`onCenterTap`), блокировка перелистывания при открытой панели (`controlsOpen`), защита краевой зоны системного жеста «Назад» Android;
  - `ReaderTopBar`: кнопка «Назад», название книги и текущая глава;
  - `ReaderBottomBar` + `ReaderProgressSlider`: номера страниц слева/справа, ползунок с метками глав и превью при перетаскивании, строка статуса, кнопка «Оглавление»;
  - `ReaderTocList`, `ReaderTocScreen` (`< 840 dp`) и `ReaderTocSidePanel` (`≥ 840 dp`, ширина `320 dp` поверх страницы);
  - `ReaderFooter`: сквозная нумерация страниц (`~14 из ~412` во время подсчёта → `14 из 412` после завершения);
  - `ReaderScreen`: переключение `SystemUiMode.edgeToEdge` / `immersiveSticky`, `PopScope` (оглавление → панель → выход).
- Ассет иконки `assets/icons/toc.svg` и константа `AppIcons.toc`.
- Строки локализации `ru` и `en` в `lib/l10n/app_ru.arb` и `lib/l10n/app_en.arb`.

### Не в задаче (и где это делается)
- Кнопки «Настройки» и «Тема» в панели управления — задача 6.1 «Настройки чтения».
- «Поиск по книге», «Добавить закладку», кнопка «Закладки» и вкладка «Закладки · N» в оглавлении — вне плана 2 (закладки в плане 2 — заглушка, поиска в плане 2 нет).
- Кнопка отката случайного прыжка по ползунку — не входит (отсутствует в макетах).
- Изменение формата блоков `flow-core`, API моста Rust, схемы БД — не требуется.
- Загиб страницы шейдером — план 3.

## Интерфейсы

### 1. Пакет `packages/flow_render/`

Новый файл `packages/flow_render/lib/src/model/flow_toc_entry.dart` (экспортируется из `package:flow_render/flow_render.dart`):
```dart
@immutable
class FlowTocEntry {
  const new({
    required this.title,
    required this.level,
    required this.sectionIndex,
  });

  /// Заголовок пункта оглавления (без мягких переносов U+00AD).
  final String title;

  /// Уровень вложенности (1 = верхний уровень, 2 = подраздел и глубже; >= 1).
  final int level;

  /// Индекс секции в [FlowBook.sections], с которой начинается пункт.
  final int sectionIndex;
}
```

Обновление `FlowBook` (`packages/flow_render/lib/src/model/flow_book.dart`):
```dart
@immutable
class FlowBook {
  const new(this.title, this.sections, {this.toc = const []});

  final String title;
  final List<FlowSection> sections;
  final List<FlowTocEntry> toc;
}
```
`==` и `hashCode` `FlowBook` включают `listEquals(toc, other.toc)`.

### 2. Маппер `lib/data/services/flow_book_mapper.dart`

`flowBookOf(rb.Book book)` дополнительно заполняет `FlowBook.toc`:
- Строится отображение `blockStart -> sectionIndex` по `starts`.
- Если `book.toc` содержит хотя бы одну запись с валидным `block` (`0 <= block < book.blocks.length`):
  - в `toc` попадают все валидные записи `book.toc` в исходном порядке;
  - `title` = `entry.title.replaceAll(_softHyphen, '').trim()` (если пустой — запись пропускается);
  - `level` = `entry.level < 1 ? 1 : entry.level`;
  - `sectionIndex` = индекс секции для `entry.block.toInt()`.
  - Две записи на один блок (например, «Часть первая» `level: 1` и «Глава 1» `level: 2` на блоке 0) обе сохраняются в `toc` и указывают на один `sectionIndex`.
- Иначе, если книга разбита по заголовкам `H1–H2` (`chunks == false`):
  - для каждой секции `i`, чей первый блок — `Block_Heading` уровня `1..2`, создаётся `FlowTocEntry(title: ..., level: headingLevel, sectionIndex: i)` (если текст непустой).
- Иначе (`chunks == true` — чанки по 200 блоков или пустая книга): `toc = const []`.

### 3. Чистая логика сквозной нумерации (`lib/ui/reader/book_page_metrics.dart`)

*Решение аналитика: вынести математику сквозной нумерации и оценок в чистый файл без Flutter-виджетов для 100% юнит-покрытия и переиспользования в ViewModel и ползунке.*

```dart
/// Default characters per page used only when all laid-out chapters are empty.
const double defaultCharsPerPage = 1500;

/// Snapshot of page counts across all chapters of a book.
@immutable
class BookPageMetrics {
  const new({
    required this.chapterLengths,
    required this.chapterPageCounts,
  });

  /// Character length of each chapter.
  final List<int> chapterLengths;

  /// Exact page count per chapter; null until that chapter is laid out.
  final List<int?> chapterPageCounts;

  /// True when every chapter has an exact page count.
  bool get isExact => chapterPageCounts.every((c) => c != null);

  /// Exact page count of [chapter], or length-based estimate (>= 1).
  int pagesOf(int chapter);

  /// Total pages across the whole book (>= 1).
  int get totalPages;

  /// 1-based global page number of the first page of [chapter].
  int chapterStartPage(int chapter);

  /// Exact 1-based start page of [chapter], or null if any chapter in
  /// `0..chapter-1` is not laid out yet.
  int? exactChapterStartPage(int chapter);

  /// 1-based global page number for ([chapter], [pageIndex] 0-based).
  int globalPageOf(int chapter, int pageIndex);

  /// Maps a 1-based [globalPage] (clamped to `1..totalPages`) to
  /// `(chapter, pageIndex)` where `pageIndex` is 0-based within `chapter`.
  ({int chapter, int pageIndex}) locate(int globalPage);

  /// Normalized positions in `0..1` of chapter start ticks for the slider.
  /// If [toc] has > 30 entries, only entries with `level == 1` are used
  /// (falling back to all sections if no `level == 1` exists and sections <= 30).
  /// Excludes 0.0 and 1.0 (edges of the track).
  List<double> chapterTicks(List<FlowTocEntry> toc);
}
```

Правило оценки `pagesOf(chapter)` при `chapterPageCounts[chapter] == null`:
- Суммируем `laidOutChars = sum(chapterLengths[i])` и `laidOutPages = sum(chapterPageCounts[i]!)` по всем главам `i`, где `chapterPageCounts[i] != null && chapterLengths[i] > 0`.
- `charsPerPage = laidOutPages > 0 ? laidOutChars / laidOutPages : defaultCharsPerPage`.
- Оценка = `math.max(1, (chapterLengths[chapter] / charsPerPage).round())`.

### 4. Чистая логика дерева оглавления (`lib/ui/reader/toc_tree.dart`)

*Решение аналитика: дерево оглавления строится и сворачивается чистыми функциями, чтобы легко тестировать вложенность любой глубины и авто-раскрытие активной ветки.*

```dart
@immutable
class TocNode {
  const new({
    required this.index,
    required this.entry,
    required this.depth,
    required this.parentIndex,
    required this.hasChildren,
  });

  /// Index in the flat [FlowBook.toc] list.
  final int index;
  final FlowTocEntry entry;

  /// Visual nesting depth (0 = root, 1 = child of root, clamped to max 4 for indent).
  final int depth;

  /// Parent node index in [FlowBook.toc], or null for root nodes.
  final int? parentIndex;
  final bool hasChildren;
}

/// Builds a flat parent-linked tree from [entries] using `entry.level`.
/// An entry's parent is the nearest preceding entry with strictly smaller `level`.
List<TocNode> buildTocTree(List<FlowTocEntry> entries);

/// Index in [nodes] that represents the active entry for [currentSection]:
/// the last node with `sectionIndex <= currentSection` (or null if empty).
int? activeTocNodeIndex(List<TocNode> nodes, int currentSection);

/// Default expanded set of node indices (with `hasChildren == true`):
/// only ancestors of the active node (and the active node itself if it has children).
Set<int> initialExpandedTocNodes(List<TocNode> nodes, int currentSection);

/// Visible nodes given [expanded] parent indices: a node is visible iff every
/// ancestor is in [expanded].
List<TocNode> visibleTocNodes(List<TocNode> nodes, Set<int> expanded);
```

### 5. ViewModel и State (`lib/ui/reader/view_models/`)

Обновление `ReaderState` (`reader_state.dart`):
- Добавить поле `@Default([]) List<int?> chapterPageCounts` (инициализируется списком `List<int?>.filled(book.sections.length, null)` в `build` и сбрасывается при каждом `setViewport`).
- В `ReaderStateView` добавить:
  - `BookPageMetrics get pageMetrics`
  - `int get globalPage => pageMetrics.globalPageOf(chapterIndex, pageIndex)`
  - `int get totalPages => pageMetrics.totalPages`
  - `bool get isTotalExact => pageMetrics.isExact`
  - `int? sectionExactStartPage(int sectionIndex) => pageMetrics.exactChapterStartPage(sectionIndex)`
  - `List<double> get sliderChapterTicks => pageMetrics.chapterTicks(book.toc)`

Обновление `ReaderViewModel` (`reader_view_model.dart`):
- **Фоновый подсчёт (`_countRemainingChapters(int token)`):**
  - Запускается в конце `_relayout(token, size, style)` после `_layoutNeighbours(token)` (не блокирует `setViewport` — можно запускать через `unawaited` после готовности `current ± 1`, проверяя `_current(token)` перед и после каждой главы).
  - Также при записи любой разложенной главы (`current` или `neighbour`) сразу обновляет `chapterPageCounts[chapter] = laidOut.length`.
  - В цикле проходит по всем главам `0..chapterCount - 1`, у которых `chapterPageCounts[i] == null`:
    - делает паузу `await Future<void>.delayed(Duration.zero)` перед каждой главой, чтобы не блокировать кадры UI и жесты;
    - проверяет `_current(token)`; если устарело — выходит;
    - раскладывает главу `_layout(i, size, style)`, сохраняет только `laidOut.length` в `chapterPageCounts[i]` (сами `FlowPage` не сохраняет в `pages`, если `(i - latest.chapterIndex).abs() > 1`);
    - если при раскладке фоновой главы возникла ошибка — ставит `chapterPageCounts[i] = 1` и запоминает `_failed[i]`, не роняя экран чтения.
- **Новые публичные методы:**
  - `Future<void> jumpToSection(int sectionIndex)`:
    - прижимает `sectionIndex` к `[0, chapterCount - 1]`;
    - устанавливает `position = ReadingPosition(chapter: target, offset: 0)`, раскладывает `target` (если ещё не в `pages`), обновляет `pages` (только `target ± 1`), `pageIndex = 0`, обновляет `chapterPageCounts[target]`, вызывает `_save`, запускает `_layoutNeighbours` (если не перекрыто новым запросом).
    - если `jumpToSection` вызван во время другой раскладки, использует отдельный счётчик навигации или обновляет `_generation` и перезапускает `_countRemainingChapters` для оставшихся `null` в `chapterPageCounts` (не сбрасывая уже посчитанные `chapterPageCounts`, так как `viewport`/`style` не менялись!).
  - `Future<void> jumpToGlobalPage(int globalPage)`:
    - вычисляет `(:chapter, :pageIndex) = current.pageMetrics.locate(globalPage)`;
    - если `chapter == current.chapterIndex` и `current.currentPages != null`: мгновенно переключает `pageIndex` в пределах `currentPages`, обновляет `position` на `currentPages[clampedIndex].start`, сохраняет позицию;
    - иначе раскладывает `chapter`, прижимает `pageIndex` к `[0, laidOut.length - 1]`, обновляет `position`, `pageIndex`, `pages` (`chapter ± 1`), `chapterPageCounts[chapter]`, вызывает `_save` и `_layoutNeighbours`.

### 6. Виджеты экрана чтения (`lib/ui/reader/widgets/`)

Все публичные виджеты — по одному на файл (`AGENTS.md`, раздел 5):

1. **`ReaderPageTurner`** (`reader_page_turner.dart`):
   - Новые параметры:
     - `VoidCallback? onCenterTap` — вызывается при тапе в центральной зоне `[width * 0.3, width * 0.7]`;
     - `bool controlsOpen = false` — когда `true`, тап в **любой** точке области страницы вызывает `onCenterTap` (закрывает панель, не листает), горизонтальный драг не листает страницу;
     - `double edgeGestureExclusion = 20` — ширина левой и правой краевых зон (в `ReaderScreen` передаётся `math.max(20, math.max(media.systemGestureInsets.left, media.systemGestureInsets.right))`): если `onHorizontalDragStart` начался при `localPosition.dx < edgeGestureExclusion` или `> width - edgeGestureExclusion`, текущий жест драга игнорируется и не листает страницу (чтобы системный жест «Назад» Android не конфликтовал с листанием).
2. **`ReaderFooter`** (`reader_footer.dart`):
   - Вместо страницы в главе показывает сквозную нумерацию:
     - пока `!state.isTotalExact`: `l10n.readerPageOfApprox(state.globalPage, state.totalPages)` (`~14 из ~412`);
     - когда `state.isTotalExact`: `l10n.readerPageOf(state.globalPage, state.totalPages)` (`14 из 412`).
   - Левая часть («Глава N из M», скрыта для чанков) и правая («P%») сохраняются без изменений.
3. **`ReaderTopBar`** (`reader_top_bar.dart`):
   - Позиционируется сверху поверх страницы (`surface` из `ReaderPalette`, тень, отступ сверху `topInset`).
   - Кнопка «Назад» (`AppIcons.chevronLeft`, цель касания `48×48`, tooltip/semantics `l10n.readerBackToLibrary`), название книги (`15–16 sp`, `FontWeight.w600`, 1 строка, ellipsis; если пустое — `l10n.libraryUntitled`) и подзаголовок текущей главы (`12 sp`, `onSurfaceVariant`, 1 строка, ellipsis; скрыт если `chapterTitle == null`).
   - Кнопок Поиска, Закладок, Настроек нет (решение 2).
4. **`ReaderProgressSlider`** (`reader_progress_slider.dart`):
   - Горизонтальный ряд: номер текущей страницы слева (с `~` при `!isTotalExact`, `tabularFigures`), дорожка ползунка (`Slider` или кастомный трек в цветах `ReaderPalette`: `surfaceVariant` трек, `accent` активная часть, ручка `accent` с рамкой `surface`, вертикальные риски `outlineVariant` по `chapterTicks`), общее число страниц справа (с `~` при `!isTotalExact`).
   - При перетаскивании вызывает `onPreviewChanged(int? page)` (обновляет цифры и строку статуса в `ReaderBottomBar` без вызова ViewModel); при отпускании вызывает `onCommit(int page)` → `ReaderViewModel.jumpToGlobalPage(page)`.
   - Если `totalPages <= 1`, ползунок отключён (`onChanged: null`).
5. **`ReaderBottomBar`** (`reader_bottom_bar.dart`):
   - Позиционируется снизу поверх страницы (`surface`, верхние радиусы `AppRadius.sheet = 14`, тень, отступ снизу `bottomInset`).
   - Внутри:
     - `ReaderProgressSlider`;
     - строка статуса по центру (`12 sp`, `onSurfaceVariant`): при превью ползунка показывает данные превью-страницы (`locate(previewPage)`), иначе текущей позиции:
       - если `!chunk`: `l10n.readerControlsStatus(chapterIndex + 1, chapterCount, percent)` («Глава 1 из 27 · прочитано 34%»);
       - если `chunk`: `l10n.readerControlsStatusPercent(percent)` («Прочитано 34%»);
     - ряд действий: одна кнопка «Оглавление» (`AppIcons.toc` + `l10n.readerToc`, минимальная цель касания `≥ 48 dp`; на планшете `≥ 840 dp` подсвечена `accentContainer`/`accent`, когда боковая панель открыта).
6. **`ReaderTocList`** (`reader_toc_list.dart`):
   - Принимает `List<FlowTocEntry> entries`, `int currentSection`, `int? Function(int sectionIndex) exactStartPage`, `ReaderPalette palette`, `ValueChanged<int> onSelectSection`.
   - Если `entries.isEmpty` → пустое состояние по центру: `l10n.readerTocEmpty` («В этой книге нет оглавления»).
   - Иначе:
     - строит дерево через `buildTocTree(entries)`, инициализирует `_expanded = initialExpandedTocNodes(...)`;
     - отображает `visibleTocNodes(nodes, _expanded)` в `ListView.builder`;
     - строка пункта (`minHeight: 48`, `borderRadius: 12`, отступ слева `depth * 18`, макс. 4 уровня):
       - если `hasChildren`: кнопка-шеврон (`AppIcons.chevronDown` / `AppIcons.chevronRight`, цель касания `44×44`), тап по шеврону переключает `_expanded`;
       - если `!hasChildren` и `depth == 0` и в списке есть родительские узлы: пустой отступ ширины шеврона для выравнивания (как «Эпилог» в макете `contents`);
       - заголовок пункта (`FontWeight.w600` для `depth == 0`, обычный для дочерних; `maxLines: 2`, ellipsis);
       - справа номер страницы (`exactStartPage(entry.sectionIndex)` — если `null`, ничего не выводится; `tabularFigures`);
       - активный пункт (`activeTocNodeIndex`) выделен фоном `palette.accentContainer` и цветом текста/номера `palette.accent`;
     - при первом открытии автоматически прокручивает список к активному пункту (через `ScrollController` / `Scrollable.ensureVisible` или расчёт смещения по высоте строки, без новых пакетов).
7. **`ReaderTocScreen`** (`reader_toc_screen.dart`):
   - Полноэкранный вид оглавления для ширины `< 840 dp` (открывается поверх страницы внутри `ReaderScreen` или через локальное состояние, без отдельного маршрута, чтобы мгновенно получать обновления `chapterPageCounts` от того же `ReaderViewModel`).
   - Фон `palette.pageBackground` / `palette.surface`, верхняя строка: кнопка «Назад» (`AppIcons.chevronLeft`, закрывает оглавление) + название книги (`17 sp`, `FontWeight.w600`); ниже — `ReaderTocList`. Вкладки «Закладки» нет.
8. **`ReaderTocSidePanel`** (`reader_toc_side_panel.dart`):
   - Боковая панель для ширины `≥ 840 dp`: фиксированная ширина `320 dp` слева поверх страницы (с полупрозрачным скримом справа, тап по скриму закрывает панель), фон `palette.surface`, правая граница `1 dp` `palette.outlineVariant`.
   - Заголовок `l10n.readerToc` + подзаголовок с названием книги + кнопка закрытия `AppIcons.close`, ниже — `ReaderTocList`.
   - Текст страницы под панелью **не перекладывается** (`LayoutBuilder` страницы сохраняет исходную ширину экрана).
9. **`ReaderScreen`** (`reader_screen.dart`):
   - Хранит локальные флаги `_controlsVisible = false`, `_tocOpen = false`.
   - Системные панели: `_controlsVisible || _tocOpen` → `SystemUiMode.edgeToEdge`, иначе → `SystemUiMode.immersiveSticky`.
   - `PopScope(canPop: !_tocOpen && !_controlsVisible, onPopInvokedWithResult: ...)`:
     - если `_tocOpen` → закрывает оглавление;
     - иначе если `_controlsVisible` → скрывает панель управления;
     - иначе → стандартный выход из экрана.
   - При выборе главы в оглавлении: закрывает оглавление и панель управления, вызывает `jumpToSection(sectionIndex)`.
   - Кнопка «Назад» в `ReaderTopBar` всегда вызывает `_back()` (сразу выходит из читалки).

### 7. Ассет иконки и ARB-строки

- Новая иконка `assets/icons/toc.svg` (сетка `24×24`, штрих `1.8`, три линии с точками как в макете `reader-controls.dc.html`) + `AppIcons.toc` в `lib/ui/core/theme/app_icons.dart` (и в `AppIcons.all`).
- Новые ключи в `lib/l10n/app_ru.arb` и `lib/l10n/app_en.arb`:

| Ключ | ru | en |
|---|---|---|
| `readerBackToLibrary` | Назад в библиотеку | Back to library |
| `readerPageOfApprox` | ~{index} из ~{count} | ~{index} of ~{count} |
| `readerPageApprox` | ~{page} | ~{page} |
| `readerControlsStatus` | Глава {index} из {count} · прочитано {percent}% | Chapter {index} of {count} · {percent}% read |
| `readerControlsStatusPercent` | Прочитано {percent}% | {percent}% read |
| `readerToc` | Оглавление | Contents |
| `readerTocEmpty` | В этой книге нет оглавления | This book has no table of contents |
| `readerTocClose` | Закрыть оглавление | Close contents |
| `readerTocExpand` | Развернуть раздел | Expand section |
| `readerTocCollapse` | Свернуть раздел | Collapse section |
| `readerProgressSliderLabel` | Переход по страницам | Jump to page |

## Тесты

Каждый новый тест сначала пишется и падает (RED), затем реализуется код (GREEN). Фикстуры создаются в тестах без использования файлов корпуса.

### Пакет (`packages/flow_render/test/`)

| Имя теста | Что проверяет | Вход → ожидаемый результат |
|---|---|---|
| `flow_toc_entry_equality_and_book_toc` | модель `FlowTocEntry` и `FlowBook.toc` | два `FlowBook` с одинаковым/разным `toc` → `==` и `hashCode` совпадают / различаются; по умолчанию `toc` пустой |

### Приложение — юнит-тесты (`test/`)

| Файл и имя теста | Что проверяет | Вход → ожидаемый результат |
|---|---|---|
| `flow_book_mapper_test`: `maps_toc_preserving_levels_and_duplicate_blocks` | сохранение дерева `toc` | `book.toc` с `(1, "Часть 1", 0)`, `(2, "Глава 1", 0)`, `(2, "Глава 2", 5)` → 3 `FlowTocEntry` с `level` 1, 2, 2 и `sectionIndex` 0, 0, 1; `U+00AD` удалён |
| `flow_book_mapper_test`: `maps_toc_skips_invalid_and_empty_entries` | кривое оглавление | `block = 999`, пустой `title`, `level = 0` → невалидные отброшены, `level = 0` прижат к `1` |
| `flow_book_mapper_test`: `maps_toc_from_headings_when_book_toc_empty` | fallback на заголовки | `book.toc` пуст, `Heading(1)` на блоке 0, `Heading(2)` на блоке 3 → `toc` из 2 записей с уровнями 1 и 2 |
| `flow_book_mapper_test`: `maps_empty_toc_for_chunked_book` | книга без оглавления и заголовков | 450 абзацев → `FlowBook.toc` пуст |
| `book_page_metrics_test`: `estimates_unlaid_chapters_by_char_density` | оценка до подсчёта | 3 главы по 3000 символов, глава 0 разложена на 3 стр. (`[3, null, null]`) → `isExact == false`, `totalPages == 9`, `globalPageOf(0, 1) == 2` |
| `book_page_metrics_test`: `exact_counts_when_all_chapters_laid_out` | точная нумерация | `[3, 5, 2]` → `isExact == true`, `totalPages == 10`, `chapterStartPage(1) == 4`, `chapterStartPage(2) == 9`, `exactChapterStartPage(2) == 9` |
| `book_page_metrics_test`: `exact_chapter_start_page_null_until_prefix_ready` | точность префикса | `[3, null, 2]` → `exactChapterStartPage(0) == 1`, `exactChapterStartPage(1) == 4`, `exactChapterStartPage(2) == null` |
| `book_page_metrics_test`: `locate_maps_global_page_and_clamps_edges` | обратный маппинг ползунка | `[3, 5, 2]`: `locate(1) == (0, 0)`, `locate(4) == (1, 0)`, `locate(10) == (2, 1)`, `locate(-5) == (0, 0)`, `locate(999) == (2, 1)` |
| `book_page_metrics_test`: `chapter_ticks_filters_deep_levels_above_30` | метки глав на ползунке | 40 записей (`level 1` и `level 2`) → метки только для `level 1`, исключая `0.0` и `1.0` |
| `toc_tree_test`: `builds_nested_parent_links_and_depths` | построение дерева | уровни `[1, 2, 2, 3, 1, 2]` → корректные `parentIndex`, `depth` (0, 1, 1, 2, 0, 1), `hasChildren` |
| `toc_tree_test`: `initial_expanded_opens_only_active_branch` | раскрытие активной ветки | 2 части с главами, `currentSection` в части 1 → раскрыта только часть 1, часть 2 свёрнута |
| `toc_tree_test`: `visible_nodes_hides_descendants_of_collapsed_parent` | сворачивание ветки | удаление родителя из `expanded` → его дети и внуки пропадают из `visibleTocNodes` |
| `toc_tree_test`: `active_node_picks_last_entry_at_or_before_section` | активный пункт при дублирующемся блоке | «Часть 1» (`section 0`) и «Глава 1» (`section 0`), `currentSection == 0` → активна «Глава 1» |
| `reader_view_model_test`: `background_counts_all_chapters_without_keeping_distant_pages` | фоновый подсчёт и RAM | книга из 6 глав → после `setViewport` в фоне `isTotalExact == true`, `chapterPageCounts` заполнены для всех 6, но в `state.pages` только главы `current ± 1` |
| `reader_view_model_test`: `relayout_cancels_stale_background_count` | отмена при повороте | второй `setViewport` во время фонового подсчёта → старый цикл останавливается, `chapterPageCounts` пересчитаны под новый размер |
| `reader_view_model_test`: `jump_to_section_loads_chapter_and_saves_position` | переход из оглавления | `jumpToSection(4)` → `position == (4, 0)`, `pages` содержит `3, 4, 5`, вызван `savePosition`, уже посчитанные `chapterPageCounts` сохранены |
| `reader_view_model_test`: `jump_to_global_page_lands_on_target_page_and_saves` | переход ползунком | `jumpToGlobalPage(7)` → нужная глава и `pageIndex`, `position.offset == page.start`, вызван `savePosition` |
| `reader_view_model_test`: `jump_clamps_out_of_range_values` | защита границ | `jumpToSection(999)` → последняя глава; `jumpToGlobalPage(0)` → страница 1 |

### Приложение — виджет-тесты (`test/ui/reader/`)

| Файл и имя теста | Что проверяет | Вход → ожидаемый результат |
|---|---|---|
| `reader_screen_test`: `center_tap_toggles_controls_and_system_ui` | открытие/закрытие панели | тап в центре → видны `ReaderTopBar` и `ReaderBottomBar`, вызван `SystemUiMode.edgeToEdge`; повторный тап по странице → панели скрыты, вызван `immersiveSticky`, страница не перелистнулась |
| `reader_screen_test`: `edge_tap_closes_controls_instead_of_turning_page` | защита от случайного листания | панель открыта, тап в правых 30% → панель закрылась, номер страницы не изменился |
| `reader_screen_test`: `edge_drag_does_not_turn_page` | защита системного жеста «Назад» | горизонтальный драг, начатый в `dx = 8` (внутри краевой зоны `20 dp`) → страница не перелистнулась; драг из центра (`dx = 150`) → страница перелистнулась |
| `reader_screen_test`: `slider_previews_on_drag_and_jumps_on_release` | превью и прыжок ползунка | перетаскивание ползунка обновляет текст статуса, но не вызывает `savePosition`; отпускание вызывает переход и `savePosition` |
| `reader_screen_test`: `toc_opens_fullscreen_on_phone_and_jumps_to_chapter` | оглавление на телефоне (`390×844`) | тап по «Оглавление» → виден `ReaderTocScreen`, активная глава подсвечена, тап по главе 3 → оглавление и панель закрываются, открыта глава 3 |
| `reader_screen_test`: `toc_opens_side_panel_on_wide_tablet_without_relayout` | боковая панель на планшете (`1180×820`) | тап по «Оглавление» → виден `ReaderTocSidePanel` шириной 320 dp, `setViewport` повторно не вызывается |
| `reader_screen_test`: `toc_empty_state_shown_when_no_toc` | пустое оглавление | книга без `toc` → на экране оглавления текст «В этой книге нет оглавления» |
| `reader_screen_test`: `back_button_closes_toc_then_controls_then_pops` | порядок системного «Назад» | открыто оглавление → Back закрывает оглавление; второй Back закрывает панель; третий Back выходит с экрана |
| `reader_screen_test`: `top_bar_back_exits_reader_directly` | кнопка «Назад» в верхней панели | тап по кнопке «Назад» в `ReaderTopBar` → немедленный выход из читалки |
| `reader_toc_list_test`: `chevron_toggles_branch_and_row_tap_selects_section` | сворачивание и выбор | тап по шеврону сворачивает/разворачивает дочерние пункты; тап по названию вызывает `onSelectSection` |

## Критерии приёмки

- `dart format --set-exit-if-changed lib test integration_test test_driver tool packages`, `dart analyze --fatal-infos`, `flutter test` (в корне и в `packages/flow_render`) — зелёные.
- `dart run build_runner build -d` не оставляет незакоммиченных изменений.
- Покрытие `check_coverage.dart`: общее ≥ 85%, новый код в `lib/ui/reader/view_models/`, `lib/ui/reader/book_page_metrics.dart`, `lib/ui/reader/toc_tree.dart`, `lib/data/services/flow_book_mapper.dart`, `packages/flow_render/lib/src/` ≥ 85%.
- `test/architecture_test.dart` зелёный (ViewModel не импортирует `flow_render/widgets.dart`; все иконки `AppIcons.all` присутствуют в сборке).
- QA на Pixel 7 (EPUB, FB2 и PDF с многоуровневым оглавлением и книга без оглавления):
  1. Открытие книги → внизу сначала `~N из ~M`, через короткое время точные `N из M` без лагов листания.
  2. Тап в центр → появляются верхняя и нижняя панели + системный статус-бар (часы/батарея); тап в любое место страницы → панели и статус-бар скрываются, страница не перелистывается.
  3. Свайп «Назад» от левого/правого края экрана → срабатывает системный жест «Назад» (закрывает оглавление → панель → читалку), не вызывая случайного перелистывания страницы.
  4. Перетаскивание ползунка → плавно меняются цифры, глава и процент; при отпускании открывается целевая страница, позиция сохраняется при выходе.
  5. Кнопка «Оглавление» → открывается дерево, ветка с текущей главой раскрыта и прокручена к ней, видны точные номера страниц; сворачивание/разворачивание ветки работает; тап по главе переходит в неё.
  6. Книга без оглавления → показывается «В этой книге нет оглавления», в строке статуса только «Прочитано P%».
  7. Поворот экрана на 90° → номера страниц пересчитываются под новую раскладку, открыт тот же фрагмент; при ширине ≥ 840 dp (или симуляция широкого окна) оглавление открывается боковой панелью 320 dp слева без перекладки текста.
  8. Светлая и тёмная темы → контраст панелей, ползунка и подсветки активной главы соответствует макетам.

## Review Focus

- **Большая книга (50+ глав, > 1000 страниц):** фоновый подсчёт страниц не должен блокировать UI-поток (проверка `Future.delayed(Duration.zero)` между главами) и не должен накапливать `FlowPage` в `state.pages` (в RAM всегда максимум `current ± 1`).
- **Поворот экрана / закрытие книги во время фонового подсчёта:** старый цикл немедленно останавливается по `_current(token)` и не записывает устаревшие `chapterPageCounts` в новое состояние.
- **Прыжок ползунком или из оглавления, пока фоновый подсчёт ещё идёт:** уже посчитанные главы не сбрасываются, целевая глава раскладывается сразу, фоновый подсчёт корректно доходит до оставшихся глав.
- **Кривое оглавление:** пропущенные уровни (`level: 1` → `level: 3`), повторяющиеся `block`, ссылки за пределы `blocks`, пустые заголовки — дерево строится без падений, активный пункт выбирается корректно.
- **Конфликт краевого жеста Android и листания:** свайп из краевой зоны (`systemGestureInsets`, минимум `20 dp`) не перехватывается `ReaderPageTurner` как листание.
- **Нет логики в виджетах и один виджет — один файл:** математика нумерации в `book_page_metrics.dart`, дерево оглавления в `toc_tree.dart`, каждый публичный виджет в отдельном файле.

## Решения, принятые на гриллинге (2026-12-25)

1. **Сквозная нумерация страниц → фоновый подсчёт точных страниц (вариант А):** после мгновенного открытия `current ± 1` остальные главы считаются в фоне (хранятся только `int` счётчики страниц на главу, без удержания `FlowPage` в памяти); до завершения показывается оценка по длине текста (`~`). Почему: быстрое открытие больших книг, минимум RAM и точные номера страниц в колонтитуле, ползунке и оглавлении.
2. **Состав кнопок панели и оглавления → только рабочие элементы 5.C (вариант А):** сверху — «Назад», название книги и текущая глава; снизу — ползунок, строка статуса и «Оглавление»; в оглавлении без вкладки «Закладки». Кнопки «Настройки» и «Тема» добавятся в 6.1, «Поиск» и «Закладки» — вне плана 2. Почему: без мёртвых кнопок и заглушек (по аналогии с карточкой книги 3.3).
3. **Оглавление → сворачиваемое дерево по `level` (вариант А):** отступ по глубине, шеврон сворачивает/разворачивает ветку, тап по строке переходит к главе, при открытии раскрыта ветка с текущей главой и список прокручен к ней; без `book.toc` — fallback на заголовки H1–H2, для чанков — пустое состояние. Почему: соответствует макету `contents` и удобно для книг с глубокой структурой.
4. **Ползунок прогресса → превью при перетаскивании, переход по отпусканию (вариант А):** метки глав на дорожке (при > 30 главах — только `level == 1`), без кнопки отката прыжка. Почему: плавные 60 fps без лишней перекладки и записей в БД во время движения пальца.
5. **Адаптив оглавления → полноэкранно на `< 840 dp`, боковая панель `320 dp` поверх страницы на `≥ 840 dp` (вариант А):** соответствует `contents` и `reader-wide`, при этом на планшете чтение остаётся полноэкранным и открытие оглавления не вызывает перекладку страниц.
6. **Системные панели и жесты → `edgeToEdge` при открытой панели/оглавлении, `immersiveSticky` при чтении + защита краевого жеста (вариант А + правка пользователя):** при открытой панели тап по странице закрывает панель без листания, `PopScope` закрывает оглавление → панель → экран; горизонтальный драг из краевой зоны (`≥ 20 dp` / `systemGestureInsets`) игнорируется в `ReaderPageTurner`, чтобы системный жест «Назад» не приводил к случайному перелистыванию страницы.
