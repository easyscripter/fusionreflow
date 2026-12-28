# Дробление больших секций и плавная загрузка/фон (дополнение к 5.C)

**Задача плана:** дополнение к 5.C «Панель управления и оглавление»
**Стек:** Flutter (`lib/data/services`, `lib/config`, `lib/ui/reader`)
**Ветка:** `feat/reader-controls`
**Статус:** утверждена человеком (2026-12-25).

## Цель

1. Ускорить открытие больших FB2/EPUB-книг с редким оглавлением (вместо 6–11 с на одну секцию на 334–537 страниц — вёрстка только текущего батча до ~200 блоков).
2. Убрать тормоза индикатора загрузки (`CircularProgressIndicator`) во время открытия книги.
3. Убрать тормоза при чтении одной книги, пока в фоне идёт подсчёт страниц другой книги (или конвертация).

## Причины (по факту кода)

1. **`lib/data/services/flow_book_mapper.dart`:** `_chapterStarts` режет книгу по `_chunkBlocks = 200` блоков **только** когда нет ни оглавления (TOC), ни заголовков H1–H2. При редком оглавлении одна `FlowSection` тянется на тысячи блоков и 334–537 страниц — `FlowPaginator.paginate()` верстает её целиком перед показом первой страницы.
2. **`lib/config/flow_paginator_provider.dart`:** foreground `flowPaginatorProvider` использует `yieldToEventLoop()` (`Future.delayed(Duration.zero)`), который **не** дожидается отрисовки запланированного кадра. Уменьшение `_sliceMs` само по себе не помогает (подтверждено на Pixel 7), потому что таймеры `Duration.zero` продолжают голодать кадр спиннера.
3. **`lib/ui/reader/view_models/page_count_queue_view_model.dart` и `reader_view_model.dart`:** `backgroundLayoutPauseProvider` вызывается только **между** главами, а внутри `paginate()` обе реализации используют быстрый foreground `flowPaginatorProvider`, забивая UI-поток внутри длинных глав.

## Границы

### В задаче
- **`flow_book_mapper.dart`:** дробление любых промежутков длиннее `_chunkBlocks = 200` блоков даже при наличии TOC / заголовков:
  - все исходные границы TOC и H1–H2 сохраняются без изменений (`FlowTocEntry.sectionIndex` по-прежнему точно указывает на стартовую секцию записи);
  - внутри длинного промежутка `[start, nextStart)` приоритетно режем по внутренним заголовкам (`level <= 3`, H2/H3) в окне `(cursor, cursor + _chunkBlocks]`; если подходящего заголовка нет — режем ровно на `cursor + _chunkBlocks`;
  - продолжение разрезанной главы получает `title: null` (первая секция главы сохраняет заголовок и попадает в оглавление); `chunk` остаётся `true` только если во всей книге не было ни TOC, ни H1–H2 (существующая семантика UI не меняется).
- **`flow_paginator_provider.dart`:**
  - уменьшить `_sliceMs` с `8` до `4` мс (под бюджет кадра Pixel 7 120 Гц, обновлено 2026-12-28 по результатам QA на устройстве);
  - вынести общий `frameAwareYield` (`binding.hasScheduledFrame || binding.schedulerPhase != SchedulerPhase.idle ? binding.endOfFrame : yieldToEventLoop()`);
  - перевести **foreground** `flowPaginatorProvider` на `FlowPaginator(pause: _yieldForFrame)`, чтобы Flutter гарантированно отрисовывал кадры спиннера между слайсами при открытии книги;
  - добавить **`backgroundFlowPaginatorProvider`** (`FlowPaginator(pause: backgroundLayoutPause)`), чтобы фоновая вёрстка уступала кадрам **внутри** каждой секции, а не только между ними.
- **`page_count_queue_view_model.dart`:**
  - использовать `backgroundFlowPaginatorProvider` вместо `flowPaginatorProvider`;
  - добавить механизм паузы фонового подсчёта на время активной foreground-работы читалки (`pauseForForeground` / `resumeFromForeground` со счётчиком или `Completer`), чтобы при открытии книги или вёрстке текущей главы фон не конкурировал с UI-потоком.
- **`reader_view_model.dart`:**
  - в `_countRemainingChapters` использовать `backgroundFlowPaginatorProvider` вместо `flowPaginatorProvider`;
  - в `_relayout` / `_jumpTo` (пока верстается текущая глава) сигнализировать очереди `pageCountQueueViewModelProvider` о приоритетной foreground-работе (в `try / finally`, без утечек блокировки при отмене или ошибке).

### Не в задаче
- Изменение схемы БД (Drift), формата блоков, Rust-кода или моста `flutter_rust_bridge` *(в последующей задаче QA на Pixel 7 в `rust/bridge/src/api/import.rs` дополнительно понижен приоритет потока импорта до `THREAD_PRIORITY_BACKGROUND`)*.
- Новые зависимости.
- Миграция старых `ReadingPosition` (кэш `page_counts` инвалидируется сам через `chapterCount` и `chapterLengthsHash`).

## Риски и крайние случаи
- **Существующий кэш `page_counts`:** содержит `chapterCount` и `chapterLengthsHash`, поэтому после дробления секций автоматически считается промахом и пересчитывается без ошибок.
- **Оглавление (`FlowTocEntry`):** все исходные `entry.block` остаются в `starts`, поэтому `startToSection[entry.block.toInt()]` всегда находит секцию 1:1.
- **Сохранённая позиция у уже открытой большой книги:** если число секций выросло, старый `chapter` зажимается в `0..sections.length - 1` (как уже делает `ReaderViewModel.build`), без падений.
- **Конкуренция во время импорта (конвертации):** сама конвертация PDF/EPUB/FB2 идёт в Rust-потоке `flutter_rust_bridge`; тормоза при чтении другой книги после/во время работы библиотеки возникают из-за `PageCountQueueViewModel` на UI-потоке — это устраняется переходом на `backgroundFlowPaginatorProvider` и паузой на время foreground-вёрстки.

## Тесты (TDD)
- `test/data/services/flow_book_mapper_test.dart`:
  - книга с редким TOC и главой > 200 блоков режется на несколько `FlowSection` (≤ 200 блоков каждая);
  - все `FlowTocEntry.sectionIndex` по-прежнему указывают на правильную секцию с нужным первым блоком;
  - внутри длинной главы разрез предпочитает H2/H3, если он попадает в окно `(cursor, cursor + 200]`;
  - у продолжений разрезанной главы `title == null`.
- `test/ui/reader/view_models/page_count_queue_view_model_test.dart`:
  - используется `backgroundFlowPaginatorProvider` (проверяется подменой провайдера в тесте), а не foreground `flowPaginatorProvider`;
  - пока активна foreground-пауза, очередь не начинает новую секцию и возобновляется после снятия паузы.
- `test/ui/reader/view_models/reader_view_model_test.dart`:
  - `_countRemainingChapters` вызывает `backgroundFlowPaginatorProvider`, а текущая глава и соседи — `flowPaginatorProvider`;
  - при ошибке/закрытии экрана foreground-блокировка очереди корректно снимается.
