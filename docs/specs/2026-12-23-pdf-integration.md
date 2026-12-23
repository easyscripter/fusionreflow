# Интеграция PDF-чтения в читалку (Задача B): спека

**Задача плана:** 9.2 (Задача B интеграции PDF) — подключение закрытого `flow-pdf` за фичей `pdf`, упаковка нативных артефактов вне git, ленивая загрузка `egret_medium_int8.onnx` и реальный прогресс импорта PDF
**Стек:** оба (Rust `rust/bridge`, `rust/flow-pdf-stub` + Flutter `lib/` + Android Kotlin/Gradle)
**Ветка:** `feat/pdf-integration`

## Цель
Подключить закрытый PDF-конвертер `flow-pdf` (`docling-layout-egret-medium`) в проприетарную сборку Android APK (`FUSIONREFLOW_CONVERTER_DIR`) так, чтобы пользователь мог выбрать PDF-книгу, видеть реальный прогресс обработки страниц в `ImportingBookCard`, отменять импорт и читать сконвертированную книгу в читалке — при полной сохранности чистой открытой сборки (GPL-3.0-only) и зелёного публичного CI без приватного репозитория.

## Границы
В задаче:
- **Open-core связка в Rust (без копирования закрытого кода в `fusionreflow`):**
  - Публичный крейт-заглушка `rust/flow-pdf-stub` (`name = "flow-pdf"`, `version = "0.1.0"`, GPL-3.0-only) с минимальным контрактом `LayoutModel::load_default(&[u8])` и `PdfConverter::new()` / `PdfConverter::with_model(Arc<LayoutModel>)` (возвращает `ImportError::Unsupported(SourceKind::Pdf)`, `IS_STUB = true`).
  - В `rust/bridge/Cargo.toml`: `pdf = ["dep:flow-pdf"]`, `flow-pdf = { version = "0.1.0", optional = true }` + дефолтный патч `patch.crates-io.flow-pdf.path` на `flow-pdf-stub` (через `rust/.cargo/config.toml`), переопределяемый при проприетарной сборке через `--config patch.crates-io.flow-pdf.path=...`.
- **Расширение API моста (`rust/bridge/src/api/import.rs`, согласовано с человеком):**
  - `pub fn pdf_supported() -> bool` — `true` только при сборке с реальным `flow-pdf` (`feature = "pdf"` и `!flow_pdf::IS_STUB` / наличие реальной реализации); `false` в открытой сборке и со stub.
  - `pub fn init_pdf_model(bytes: Vec<u8>) -> Result<(), String>` — загружает `LayoutModel::load_default(&bytes)` один раз в `OnceLock<Arc<LayoutModel>>` (лениво, при первом импорте PDF; повторный вызов — no-op; без фичи `pdf` — `Ok(())`).
  - `converter_for(SourceKind::Pdf)`: при `feature = "pdf"` возвращает `PdfConverter::with_model(arc)` (если модель инициализирована) или `PdfConverter::new()` (fallback в heuristic); без `feature = "pdf"` — `StubConverter`.
  - Перегенерация моста (`flutter_rust_bridge_codegen generate`).
- **Сборка проприетарного APK (только в `build/`, ничего в `src/` и в git):**
  - При заданной переменной окружения `FUSIONREFLOW_CONVERTER_DIR` (например, `../fusionreflow-converter`):
    - `rust_builder` / cargokit передаёт `--features pdf` и `--config patch.crates-io.flow-pdf.path=<abs>/flow-pdf` в `cargo build`;
    - `android/app/build.gradle.kts` копирует из `$FUSIONREFLOW_CONVERTER_DIR/third_party/` в сборочную директорию `build/generated/pdf_converter/`:
      - `pdfium/android-arm64/lib/libpdfium.so` → `jniLibs/arm64-v8a/libpdfium.so`
      - `onnxruntime/android-arm64/libonnxruntime.so` → `jniLibs/arm64-v8a/libonnxruntime.so`
      - `models/egret_medium_int8.onnx` → `assets/models/egret_medium_int8.onnx`
      и подключает эти директории к `android.sourceSets["main"]` (только в памяти Gradle на время сборки).
  - Без `FUSIONREFLOW_CONVERTER_DIR` собирается чистая открытая сборка без `.so` и `.onnx`.
- **Android Kotlin (`MainActivity.kt`, `DocumentChannel.kt`) и Flutter сервисы:**
  - Новый метод `loadPdfModel` в `DocumentChannel` (`app.fusionreflow/documents`): читает `assets/models/egret_medium_int8.onnx` через `assets.open(...).readBytes()`, возвращает `Uint8List?` (`null`, если asset отсутствует в открытой сборке).
  - В `DocumentPickerService`: `Future<Uint8List?> loadPdfModel()`.
  - В `RustCoreService`: `bool pdfSupported()`, `Future<void> initPdfModel(Uint8List bytes)`, маппинг стадий прогресса:
    - `Stage.sampling` → `BridgeImportProgress(done: 0, total: 0)` (неопределённый индикатор в `ImportingBookCard`, без скачка с 100% на 0%);
    - `Stage.pages` → реальные `done` и `total` (страницы книги);
    - `Stage.assembling` → не сбрасывает прогресс назад (сохраняет `100%` / `done == total`).
  - В `BridgeImportRepository`: при первом импорте `BookFormat.pdf` (если `pdfSupported()` и модель ещё не загружена) лениво вызывает `_picker.loadPdfModel()` → `_rust.initPdfModel(bytes)` (при отсутствии asset или ошибке загрузки модели — не роняет импорт, продолжается fallback в heuristic-режим); также `bool get pdfSupported`.
- **Минимальное обновление UI по существующему дизайну:**
  - В `LibraryEmptyView` и `AddBookSheet` (и ARB `app_ru.arb` / `app_en.arb`): когда `pdfSupported == true`, показывать `PDF · EPUB · FB2 · FB2.ZIP` / `PDF, EPUB, FB2, FB2.ZIP`; когда `false` (открытая сборка) — прежние строки без PDF.
- **QA на Pixel 7:** сборка проприетарного APK, установка на Pixel 7, импорт реального PDF-файла, проверка живого прогресса по страницам, отмены импорта, сохранения в библиотеке и чтения в читалке (включая рисунки/заголовки/листание).

Не в задаче (и где это делается):
- Полноэкранный экран прогресса `import-progress` с этапами, «Свернуть» и уведомлением — отдельная UI-задача строго по макету из Claude Design.
- Отдельная карточка ошибки `ImportFailure.noTextLayer` — отдельная UI-задача по макету `states` из Claude Design.
- Изменение `flow-core` (`model`, `codec`, `import::Converter`, `import::Stage`).
- Изменение `fusionreflow-converter` (задача A уже замержена в PR #20).
- Коммит `.so`, `.onnx`, закрытого кода или файлов корпуса в git (жёсткий запрет `AGENTS.md`, раздел 7).

## Интерфейсы

### 1. `rust/flow-pdf-stub/src/lib.rs` (новый публичный GPL-крейт-заглушка)
```rust
pub struct LayoutModel;
impl LayoutModel {
    pub fn load_default(_model_bytes: &[u8]) -> Result<Self, String> { ... }
}
pub struct PdfConverter;
impl PdfConverter {
    pub const fn new() -> Self { Self }
    pub fn with_model(_model: std::sync::Arc<LayoutModel>) -> Self { Self }
}
impl flow_core::import::Converter for PdfConverter { ... } // returns Err(ImportError::Unsupported(SourceKind::Pdf))
```
*(Решение аналитика: как `bridge` отличает stub от настоящего `flow-pdf` без правки `flow-pdf`? В `rust/bridge` добавляем cfg-флаг `#[cfg(pdf_real)]`, выставляемый через `CARGO_ENCODED_RUSTFLAGS` / `rust/bridge/build.rs` только когда `FUSIONREFLOW_CONVERTER_DIR` задан — так `flow-pdf` в `fusionreflow-converter` вообще не нужно менять!)*

### 2. `rust/bridge/src/api/import.rs`
- `pub fn pdf_supported() -> bool`
- `pub fn init_pdf_model(bytes: Vec<u8>) -> Result<(), String>`
- `converter_for(kind: SourceKind) -> Box<dyn Converter>`:
  - `SourceKind::Pdf` при `#[cfg(feature = "pdf")]`: если `PDF_MODEL.get()` содержит `Arc<LayoutModel>` → `Box::new(flow_pdf::PdfConverter::with_model(Arc::clone(model)))`, иначе `Box::new(flow_pdf::PdfConverter::new())`.
  - `SourceKind::Pdf` при `#[cfg(not(feature = "pdf"))]`: `Box::new(StubConverter)`.

### 3. Android канал (`DocumentChannel.dart` / `DocumentChannel.kt` / `MainActivity.kt`)
- Константа: `methodLoadPdfModel = 'loadPdfModel'` (`METHOD_LOAD_PDF_MODEL = "loadPdfModel"`).
- `MainActivity.kt`: `assets.open("models/egret_medium_int8.onnx").use { it.readBytes() }` → `result.success(bytes)`; при `FileNotFoundException` → `result.success(null)`.

### 4. Dart сервисы и репозиторий
- `DocumentPickerService.loadPdfModel() -> Future<Uint8List?>`
- `RustCoreService`:
  - `bool pdfSupported()`
  - `Future<void> initPdfModel(Uint8List bytes)`
  - `_eventOf(rust_import.ImportEvent)`:
    - `Stage.sampling` → `BridgeImportProgress(done: 0, total: 0)`
    - `Stage.pages` → `BridgeImportProgress(done: p.done, total: p.total)`
    - `Stage.assembling` → сохраняет последний `total` (либо `BridgeImportProgress(done: lastTotal, total: lastTotal)` в `ImportRepository`, чтобы прогресс не сбрасывался на `1 из 1`).
- `ImportRepository`:
  - `bool get pdfSupported;`
  - В `BridgeImportRepository.convert`: ленивая однократная инициализация модели при `format == BookFormat.pdf && pdfSupported` до вызова `_rust.importBook(fd, format)`; сохранение последнего `total` для `Stage.assembling` (если `done == 1 && total == 1` после `Pages`, остаётся `lastTotal / lastTotal`).

### 5. UI и ARB (`lib/l10n/app_ru.arb`, `app_en.arb`)
- Новые ключи ARB (для проприетарной сборки с `pdfSupported == true`):
  - `libraryEmptyFormatsWithPdf`: `"PDF · EPUB · FB2 · FB2.ZIP"` (ru/en)
  - `libraryEmptyMessageWithPdf`: `"Добавьте файл PDF, EPUB или FB2. Книги читаются на устройстве и никуда не отправляются."` / `"Add a PDF, EPUB, or FB2 file. Books stay on your device and are never uploaded."`
  - `importSheetFormatsWithPdf`: `"PDF, EPUB, FB2, FB2.ZIP"` (ru/en)
- `LibraryEmptyView` и `AddBookSheet` читают `ref.watch(importRepositoryProvider).pdfSupported` (или провайдер `pdfSupportedProvider`) и выбирают нужную строку.

## Тесты
Сначала пишутся падающие тесты (RED), затем реализация (GREEN). Все тесты быстрые, детерминированные, без реальной модели и корпуса.

| Имя теста | Что проверяет | Вход → ожидаемый результат |
|---|---|---|
| `pdf_supported_is_false_without_real_converter` (Rust `bridge`) | Открытая сборка и stub возвращают `false` | `pdf_supported()` → `false` |
| `init_pdf_model_rejects_garbage_and_is_safe` (Rust `bridge`) | Без паники на битых байтах модели | `init_pdf_model(b"bad".to_vec())` → `Ok(())` без `pdf` / `Err(_)` со stub |
| `flow_pdf_stub_returns_unsupported_pdf` (Rust `flow-pdf-stub`) | Заглушка реализует контракт `Converter` | `PdfConverter::new().convert(..., Pdf, ...)` → `Err(ImportError::Unsupported(Pdf))` |
| `document_channel_constants_match_kotlin` (существующий `document_channel_test`) | Совпадение `methodLoadPdfModel` в Dart и Kotlin | `DocumentChannel.dart` == `DocumentChannel.kt` |
| `document_picker_load_pdf_model_returns_bytes_or_null` (Dart unit) | Канал `loadPdfModel` | `Uint8List` → байты; `null` → `null` |
| `rust_core_service_maps_sampling_and_pages_progress` (Dart unit) | Маппинг `Stage.sampling` → `(0, 0)`, `Stage.pages` → `(done, total)` | События `Sampling(3/12)`, `Pages(5/200)` → `(0, 0)`, `(5, 200)` |
| `import_repository_loads_pdf_model_once_before_pdf_import` (Dart unit) | Ленивая загрузка модели 1 раз и только для PDF | Импорт EPUB → `loadPdfModel` не вызван; 2 импорта PDF → `loadPdfModel` и `initPdfModel` вызваны 1 раз |
| `import_repository_falls_back_when_pdf_model_missing_or_fails` (Dart unit) | Безопасный fallback в heuristic | `loadPdfModel` вернул `null` или `initPdfModel` бросил → `importBook` всё равно вызывается |
| `library_empty_and_sheet_show_pdf_when_supported` (Dart widget) | Условный показ PDF в форматах | `pdfSupported == true` → текст содержит `PDF`; `false` → прежний текст без `PDF` |

## Критерии приёмки
Все команды в `/Users/mac/developement/pdfreflow` завершаются с кодом `0`:
1. `(cd rust && cargo fmt --all --check && cargo clippy --workspace --all-targets -- -D warnings && cargo test --workspace)`
2. `(cd rust && cargo test -p rust_lib_fusionreflow --features pdf)`
3. `(cd rust && cargo llvm-cov --workspace --ignore-filename-regex 'frb_generated\.rs|[\\/]tests[\\/]' --fail-under-lines 85)`
4. `dart format --set-exit-if-changed lib test integration_test test_driver tool packages && dart analyze --fatal-infos && flutter test && (cd packages/flow_render && flutter test)`
5. `dart run tool/check_coverage.dart prepare && flutter test --coverage --exclude-tags golden && (cd packages/flow_render && flutter test --coverage --exclude-tags golden) && dart run tool/check_coverage.dart check` (≥ 85%)
6. **Проприетарная сборка и QA на Pixel 7:**
   - `FUSIONREFLOW_CONVERTER_DIR="$PWD/../fusionreflow-converter" flutter build apk --flavor github --release` собирает APK, содержащий `lib/arm64-v8a/libpdfium.so`, `lib/arm64-v8a/libonnxruntime.so`, `assets/models/egret_medium_int8.onnx` (при этом `git status` в `fusionreflow` чист!).
   - Установка APK на Pixel 7 (`adb install -r ...`), импорт реального PDF-файла: виден живой прогресс `Конвертация · X из Y`, работает «Отменить», книга сохраняется в библиотеке и открывается/листается в читалке.
7. В `git status` / `git diff` нет `.so`, `.onnx`, закрытого кода и материалов корпуса.

## Review Focus
1. **Граница открытого и закрытого кода (`AGENTS.md` 2.1, 7):** `fusionreflow` собирается и проходит все тесты/CI без папки `../fusionreflow-converter`; ни один файл из `fusionreflow-converter` не копируется в `src/` и не попадает в git.
2. **Отпечаток API FRB (`AGENTS.md` 8):** после изменения `rust/bridge/src/api/import.rs` выполнена перегенерация `flutter_rust_bridge_codegen generate`, а перед QA сделан `flutter clean`.
3. **Нет паники и утечки `fd`:** если `loadPdfModel` / `initPdfModel` падает, `openFd` ещё не был вызван (или `fd` гарантированно закрывается); в библиотечном Rust нет `unwrap`/`expect`/`panic!`.
4. **Монотонность прогресса в UI:** `Stage.sampling` не даёт ложных `100%` перед `Stage.pages`, `Stage.assembling` не сбрасывает прогресс на `1 из 1`.

## Решения, принятые на гриллинге
1. **Open-core сборка** → Вариант 1 (`rust/flow-pdf-stub` + `FUSIONREFLOW_CONVERTER_DIR` + упаковка `.so`/`.onnx` в `build/` через Gradle) → чистый публичный CI без приватного репо, чистый `git status`, полная проверка `#[cfg(feature = "pdf")]`.
2. **API моста и загрузка модели** → `pdf_supported()` + `init_pdf_model(bytes)` в `rust/bridge/src/api/import.rs`, ленивое чтение `assets/models/egret_medium_int8.onnx` через `MainActivity.kt` (`DocumentChannel`) → никаких путей ФС в Rust, 0 копирования на диск, модель не тратит RAM без PDF.
3. **UI и прогресс** → в Задаче B используем существующие `ImportingBookCard` и `ImportMessageDialog` с реальным монотонным прогрессом по страницам (`Sampling` → спиннер, `Pages` → `done/total`, `Assembling` → `100%`) и условным показом `PDF` в форматах; полноэкранный `import-progress` и карточка `NoTextLayer` — отдельной UI-задачей строго по макетам Claude Design.
