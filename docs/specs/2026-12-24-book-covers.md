# Обложки книг в библиотеке и карточке: спека

**Задача плана:** Отображение обложек книг (EPUB, FB2, PDF) в библиотеке, карточке книги и диалоге действий
**Стек:** оба (Rust `bridge` + Flutter)
**Ветка:** `feat/book-covers`

## Цель
Пользователь видит реальные обложки книг (извлечённые при импорте или подтянутые из уже сохранённых `.cbor`) в сетке библиотеки, карточке «Продолжить чтение», карточке книги и диалоге долгого нажатия; при отсутствии или повреждении картинки отображается текущая цветная заглушка.

## Границы
В задаче:
- Расширение API Rust-моста (`rust/bridge/src/api/book.rs`): поле `cover: Option<Vec<u8>>` в `BookMeta` и функция `book_cover(bytes: Vec<u8>) -> Result<Option<Vec<u8>>, FormatError>` с ограничением размера ресурса.
- Перегенерация `flutter_rust_bridge` и обновление `RustCoreService`.
- Миграция Drift-БД с `schemaVersion = 2` на `schemaVersion = 3`: колонка `coverStatus` (`CoverStatus`: `unknown`, `present`, `absent`, по умолчанию `unknown` для существующих строк).
- Файловое хранилище обложек `<root>/covers/<id>` в `BookFileService` (атомарная запись, чтение пути, удаление, зачистка временных файлов и сирот).
- Сохранение обложки при `BookRepository.add(...)`, удаление при `BookRepository.delete(...)`, зачистка сирот в `_removeOrphans()`, а также фоновая однократная подтяжка обложек для уже импортированных книг со статусом `CoverStatus.unknown`.
- Поле `coverPath: String?` в `BookEntry` и отрисовка обложки в `BookCover`, `BookCard`, `ContinueReadingCard`, `BookDetailsHeader`, `BookActionsDialog`.

Не в задаче (и где это делается):
- Извлечение обложки из PDF-файлов — делается в приватном репозитории `fusionreflow-converter` (спека `docs/specs/2026-12-24-pdf-cover-annotation.md`).
- Изменение формата блоков `flow-core` (`FORMAT_VERSION`) — не требуется, `Meta.cover` и `Book.resources` уже существуют.
- Редактирование/замена обложки пользователем вручную — вне текущей задачи.

## Интерфейсы

### 1. Rust-мост (`rust/bridge/src/api/book.rs`)
- Константа `MAX_COVER_BYTES: usize = 10 * 1024 * 1024` (10 МиБ, решение аналитика: защита от OOM на битых/огромных ресурсах).
- Вспомогательная функция `extract_cover_bytes(book: &Book) -> Option<Vec<u8>>`:
  - берёт `id = book.meta.cover?`;
  - ищет `res` в `book.resources` с `res.id == id`;
  - возвращает `Some(res.data.clone())`, если `!res.data.is_empty() && res.data.len() <= MAX_COVER_BYTES`, иначе `None`.
- Структура `BookMeta` дополняется полем:
  ```rust
  pub cover: Option<Vec<u8>>,
  ```
- Функция `book_meta(bytes: Vec<u8>) -> Result<BookMeta, FormatError>`: заполняет `cover: extract_cover_bytes(&book)`.
- Новая публичная функция:
  ```rust
  pub fn book_cover(bytes: Vec<u8>) -> Result<Option<Vec<u8>>, FormatError>
  ```
  Декодирует `bytes` через `flow_core::decode(&bytes)?` и возвращает `Ok(extract_cover_bytes(&book))`.

### 2. Сервис Rust (`lib/data/services/rust_core_service.dart`)
- Добавить метод:
  ```dart
  Future<Uint8List?> bookCover(Uint8List bytes) =>
      rust_book.bookCover(bytes: bytes);
  ```

### 3. Доменные модели
- Новый файл `lib/domain/models/cover_status.dart`:
  ```dart
  enum CoverStatus { unknown, present, absent }
  ```
  (`unknown` = индекс 0, `present` = 1, `absent` = 2; порядок фиксирован для `intEnum<CoverStatus>()`).
- `lib/domain/models/book_entry.dart`: добавить опциональное поле `String? coverPath` в `BookEntry` (по умолчанию `null`; заполняется только когда `coverStatus == CoverStatus.present`).

### 4. База данных (`lib/data/services/database/`)
- `books_table.dart`: добавить колонку:
  ```dart
  IntColumn get coverStatus => intEnum<CoverStatus>()
      .withDefault(const Constant(0))();
  ```
  (индекс 0 = `CoverStatus.unknown`, решение аналитика: все уже существующие строки при миграции автоматически получают `unknown`).
- `app_database.dart`:
  - `schemaVersion => 3`;
  - в `onUpgrade`:
    ```dart
    if (from < 3) {
      await m.addColumn(books, books.coverStatus);
    }
    ```

### 5. Файловый сервис (`lib/data/services/book_file_service.dart`)
Расширяется методами для каталога `<root>/covers/`:
- `Future<String> coverDirPath()` — возвращает путь `<root>/covers` (создаёт каталог при первом обращении).
- `String coverPathIn(String coversDir, String id)` — возвращает `'$coversDir/$id'` (без I/O, для синхронного маппинга строк в `BookEntry`).
- `Future<void> writeCover(String id, Uint8List bytes)` — атомарная запись (временный файл `*.tmp` → flush → rename в `<root>/covers/<id>`), переиспользует общую логику атомарной записи с `write(...)` (DRY).
- `Future<void> deleteCover(String id)` — удаляет `<root>/covers/<id>`, `PathNotFoundException` не считается ошибкой.
- `Future<List<String>> coverIds()` — список `id` файлов в `<root>/covers/` (исключая `*.tmp`).
- `Future<void> deleteCoverTemp()` — удаляет `*.tmp` в `<root>/covers/`.

### 6. Репозиторий (`lib/data/repositories/book_repository.dart`)
`LocalBookRepository`:
- В `_ready()` (вместе с `_removeOrphans()`):
  - кеширует `_coversDir = await _files.coverDirPath()`;
  - вызывает `_files.deleteCoverTemp()` и удаляет файлы из `coverIds()`, чьих `id` нет среди живых книг (`deletedAt == null`).
- В `add(...)`:
  - если `meta.cover != null && meta.cover!.isNotEmpty`: вызывает `_files.writeCover(id, meta.cover!)`, ставит `coverStatus: Value(CoverStatus.present)`;
  - иначе: вызывает `_files.deleteCover(id)` (на случай возрождения ранее удалённой книги), ставит `coverStatus: Value(CoverStatus.absent)`;
  - при откате (ошибка записи в БД для новой книги `existing == null`) также пытается удалить записанный файл обложки через `_files.deleteCover(id)`.
- В `delete(id)`:
  - если `updated > 0`, вызывает `_files.delete(id)` и `_files.deleteCover(id)`.
- В `_entry(BookRow row)`:
  - если `row.coverStatus == CoverStatus.unknown`, ставит `id` в очередь фоновой подтяжки `_scheduleCoverBackfill(row.id)` (дедупликация через `Set<String> _backfilling`, последовательная обработка по одной книге в очереди — решение аналитика: не перегружает RAM и CPU при библиотеке из десятков книг);
  - `coverPath`: `row.coverStatus == CoverStatus.present ? _files.coverPathIn(_coversDir, row.id) : null`.
- Логика `_backfillCover(String id)`:
  - читает байты книги через `_files.read(id)` и вызывает `_rust.bookCover(bytes)`;
  - если вернулись непустые байты: `_files.writeCover(id, bytes)`, обновляет `coverStatus = CoverStatus.present` (только если книга всё ещё жива, `deletedAt.isNull()`);
  - если вернулся `null` / пустой массив / `PathNotFoundException` / `FrbException`: обновляет `coverStatus = CoverStatus.absent` (чтобы не повторять чтение `.cbor` на следующем старте);
  - после `UPDATE` Drift-потоки `watchAll()` / `watch(id)` автоматически отдают обновлённый `BookEntry` с `coverPath`.

### 7. UI (`lib/ui/`)
- `lib/ui/library/widgets/book_cover.dart`:
  - новые опциональные параметры:
    - `final String? coverPath;`
    - `final bool showPlaceholderText;` (по умолчанию `true`; для 48 dp миниатюры в `BookActionsDialog` передаётся `false`, чтобы не дублировать вёрстку обложки);
    - `final int? cacheWidth;` (опционально для ограничения декодирования в памяти, решение аналитика: передаётся `360` по умолчанию при `coverPath != null`, чтобы обложки высокого разрешения не раздували кэш изображений).
  - При `coverPath != null` рендерит `Image.file(File(coverPath), fit: BoxFit.cover, cacheWidth: cacheWidth, errorBuilder: (_, _, _) => placeholder)` поверх цветного фона, с `child` (оверлей прогресса импорта) поверх картинки.
  - При `coverPath == null` или ошибке декодирования/отсутствии файла показывает текущую цветную заглушку (с текстом, если `showPlaceholderText == true`, иначе просто цветной прямоугольник).
- `BookCard`, `ContinueReadingCard`, `BookDetailsHeader`: передают `coverPath: book.coverPath` в `BookCover`.
- `BookActionsDialog`: заменяет ручной `AspectRatio` + `DecoratedBox` на `BookCover(title: ..., color: ..., coverPath: book.coverPath, showPlaceholderText: false)`.

## Тесты

| Имя теста | Что проверяет | Вход → ожидаемый результат |
|---|---|---|
| `book_meta_reads_cover_bytes` (Rust `bridge`) | `book_meta` возвращает байты обложки | фикстура `book_v1.cbor` с `meta.cover = Some(ResourceId(0))` и PNG-ресурсом → `meta.cover == Some(png_bytes)` |
| `book_meta_drops_oversized_or_empty_cover` (Rust `bridge`) | Защита от пустого и > 10 МиБ ресурса обложки | фикстура с пустым ресурсом и с ресурсом `MAX_COVER_BYTES + 1` → `meta.cover == None` |
| `book_cover_reads_and_handles_missing` (Rust `bridge`) | `book_cover` возвращает байты или `None` | фикстура с обложкой → `Ok(Some(bytes))`; без `meta.cover` → `Ok(None)`; битый CBOR → `Err(FormatError::Corrupt(_))` |
| `migration v2 to v3 adds coverStatus unknown` (Dart DB) | Миграция БД v2 → v3 | база версии 2 с 1 книгой → после открытия v3 у книги `coverStatus == CoverStatus.unknown` |
| `BookFileService writeCover/deleteCover/coverIds/deleteCoverTemp` (Dart) | Атомарная запись, удаление и чистка сирот/tmp для обложек | запись байт → файл существует по `coverPathIn`, `coverIds()` содержит `id`; `deleteCover` удаляет файл и не падает при повторном вызове |
| `LocalBookRepository add saves cover and sets present` (Dart) | Сохранение обложки при добавлении книги | `bookMeta` возвращает непустой `cover` → файл создан в `covers/<id>`, `entry.coverPath != null`, в БД `coverStatus == present` |
| `LocalBookRepository add without cover sets absent` (Dart) | Книга без обложки | `bookMeta` возвращает `cover: null` → файла нет, `entry.coverPath == null`, в БД `coverStatus == absent` |
| `LocalBookRepository delete and orphan sweep remove cover` (Dart) | Удаление файла обложки вместе с книгой и при чистке сирот | `delete(id)` удаляет `<id>.cbor` и `covers/<id>`; лишний файл в `covers/` удаляется при `_ready()` |
| `LocalBookRepository backfills unknown cover lazily` (Dart) | Подтяжка обложки для старой книги (`unknown`) | строка в БД со статусом `unknown` + `.cbor` на диске → `watchAll()` сначала отдаёт `coverPath == null`, затем после фонового `bookCover` отдаёт `coverPath != null` и статус `present`; при `bookCover == null` статус меняется на `absent` и повторного вызова `bookCover` нет |
| `BookCover renders image when coverPath exists and falls back on missing or broken file` (Dart widget) | Отрисовка картинки и fallback на заглушку | валидный PNG во временном файле → виджет `Image` в дереве; несуществующий/битый файл → отображается заглушка с названием/автором без исключений |
| `BookCard / ContinueReadingCard / BookDetailsHeader / BookActionsDialog pass coverPath` (Dart widget) | Все 4 экрана прокидывают `book.coverPath` в `BookCover` | `BookEntry` с `coverPath` → `BookCover.coverPath == book.coverPath` во всех 4 виджетах |

Сначала пишутся падающие тесты (RED), затем реализация (GREEN). Фикстуры: существующий `book_v1.cbor` в Rust и синтетический 1×1 PNG в Dart-тестах.

## Критерии приёмки
- Rust (`rust/`): `cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test` — 0 ошибок и предупреждений.
- Rust покрытие: `cargo llvm-cov --workspace --ignore-filename-regex 'frb_generated\.rs|[\\/]tests[\\/]' --fail-under-lines 85` — ≥ 85%.
- Кодогенерация актуальна: `flutter_rust_bridge_codegen generate` и `dart run build_runner build -d` не дают диффа после коммита.
- Dart/Flutter: `dart format --set-exit-if-changed lib test integration_test test_driver tool packages && dart analyze --fatal-infos && flutter test` и `(cd packages/flow_render && flutter test)` — зелёные.
- Dart покрытие: `dart run tool/check_coverage.dart prepare && flutter test --coverage && (cd packages/flow_render && flutter test --coverage) && dart run tool/check_coverage.dart check` — ≥ 85%.
- QA на Pixel 7 (после `flutter clean` из-за изменения `rust/bridge/src/api/`):
  1. Открыть библиотеку с уже добавленными EPUB/FB2 — обложки подтягиваются автоматически без переимпорта.
  2. Импортировать новую EPUB/FB2 и новую PDF-книгу (с обновлённым конвертером) — обложка сразу появляется в сетке, «Продолжить чтение», карточке книги и диалоге долгого нажатия.
  3. Импортировать книгу без обложки — показывается цветная заглушка.
  4. Удалить книгу — книга исчезает, файл обложки удалён.

## Review Focus
- Удаление книги во время её фонового backfill (`_backfillCover` не должен воскрешать удалённый файл или падать при `UPDATE` удалённой строки).
- Возрождение (re-import) ранее удалённой книги: если новая версия книги без обложки, старый файл обложки не должен остаться на диске.
- Повреждённые/невалидные байты картинки (например, сломанный JPEG в EPUB): `Image.file` не должен ронять UI, обязан сработать `errorBuilder` с показом заглушки.
- Битый `ResourceId` в `meta.cover` (ссылается на несуществующий ресурс) или ресурс > `MAX_COVER_BYTES` → в Rust возвращается `None`, без паники.
- Отсутствие `dart:io` / `BookFileService` утечек в `domain/` и соблюдение направлений импортов (`AGENTS.md`, раздел 2.2).
- После правки `rust/bridge/src/api/book.rs` перегенерировать мост и проверить `flutter clean` перед сборкой на Pixel 7.

## Решения, принятые на гриллинге
- **Места отображения обложек** → все 4 места (`BookCard`, `ContinueReadingCard`, `BookDetailsHeader`, `BookActionsDialog`) → единый визуальный вид библиотеки и карточки.
- **Уже импортированные книги** → автоматическая ленивая подтяжка из `.cbor` в фоне → существующие EPUB/FB2 получат обложки без переимпорта.
- **API Rust-моста** → расширить `BookMeta` полем `cover: Option<Vec<u8>>` + добавить `book_cover(bytes)` → без изменения `flow-core` и без двойного декодирования CBOR при импорте.
- **Хранение статуса обложки** → миграция БД v2 → v3 с колонкой `coverStatus` (`unknown`/`present`/`absent`) + файлы в `<root>/covers/<id>` → явный статус в БД без 0-байтовых файлов-маркеров.
- **Лимит размера обложки (`MAX_COVER_BYTES = 10 MiB`) и `cacheWidth = 360`** → решение аналитика → защита от OOM на устройствах с ограниченной памятью.
- **Последовательная очередь backfill** → решение аналитика → избегаем пиковой нагрузки на память/CPU при первом открытии большой библиотеки.
