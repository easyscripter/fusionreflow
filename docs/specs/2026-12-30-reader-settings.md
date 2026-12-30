# Настройки чтения (6.1): спека

**Задача плана:** 6.1 «Настройки чтения» — первый срез блока 6 «Настройки чтения» (план 2)
**Стек:** Flutter (`lib/domain/models`, `lib/data/services/database`, `lib/data/repositories`, `lib/ui/reader`, `lib/ui/core/theme`, `lib/config`, `lib/l10n`, `packages/flow_render`, `assets/fonts`)
**Ветка:** `feat/reader-settings` (от `main`)
**Статус:** утверждена человеком (2026-12-30).

## Цель

Читатель может прямо из панели управления читалки менять шрифт, кегль, интерлиньяж, поля, выравнивание, переносы слов и тему страницы (системная, светлая, сепия, тёмная, чёрная OLED). Изменения сохраняются локально в SQLite, применяются сразу с живым превью страницы и не сбрасывают текущую позицию чтения.

## Границы

### В задаче
- **Шрифты (`assets/fonts/`, `pubspec.yaml`, `README.md`):**
  - добавить `PT Serif` (Regular, Bold, Italic, BoldItalic + `OFL.txt`) и `PT Sans` (Regular, Bold, Italic, BoldItalic + `OFL.txt`);
  - зарегистрировать семейства `PTSerif` и `PTSans` в `pubspec.yaml` и `AppFonts`.
- **Пакет `packages/flow_render`:**
  - `text_build.dart`: при пустой строке `FlowStyle.fontFamily` передавать `null` в `TextStyle.fontFamily` (использование системного шрифта платформы без поиска несуществующего семейства `''`).
- **Доменная модель (`lib/domain/models/`):**
  - неизменяемая `freezed`-модель `ReaderSettings` и перечисления `ReaderTheme`, `ReaderFont`, `ReaderMargin`.
- **Хранение в SQLite (`lib/data/services/database/`, `lib/data/repositories/`):**
  - таблица Drift `ReaderSettingsTable` (единственная строка с `id = 0`) и миграция `AppDatabase` `schemaVersion` `3 → 4`;
  - `ReaderSettingsRepository` (абстрактный интерфейс + реализация на Drift) с реактивным `watch()`, `load()`, `save(ReaderSettings)` и `reset()`.
- **Управление состоянием (`lib/ui/reader/view_models/`, `lib/config/`):**
  - `ReaderSettingsViewModel` (`@Riverpod(keepAlive: true)`) — загрузка, обновление отдельных полей с валидацией/зажимом в допустимые границы, сброс к значениям по умолчанию;
  - прогрев `readerSettingsViewModelProvider` в `appStartupProvider`, чтобы при открытии книги не было мигания дефолтных настроек;
  - передача `ReaderSettings` в `readerLayoutSnapshotOf(...)` (в `LibraryScreen`, `AddBookSheet`) и в `ReaderScreen`, чтобы фоновый подсчёт страниц сразу строил кэш под актуальные настройки читателя.
- **UI настроек чтения (`lib/ui/reader/widgets/`):**
  - `ReaderBottomBar`: добавить кнопку «Настройки» (`AppIcons.tune`) рядом с кнопкой «Оглавление» (`AppIcons.toc`);
  - `ReaderSettingsBody`: содержимое панели настроек (тема, шрифт, кегль, интерлиньяж, поля, выравнивание, переносы);
  - `ReaderSettingsSheet` (`< 840 dp`): нижний оверлей высотой ~55% экрана с полупрозрачным фоном сверху (видно живое превью страницы, тап по верхней области закрывает лист), заголовком, кнопкой «Сбросить» и кнопкой закрытия;
  - `ReaderSettingsSidePanel` (`≥ 840 dp`): боковая панель справа шириной `320 dp` поверх страницы без перекладки под неё (аналогично `ReaderTocSidePanel`, но справа);
  - `ReaderScreen`: состояние `_settingsOpen`, взаимоисключение с `_tocOpen`, дебаунс `150 ms` для перекладки при быстрой смене параметров, `PopScope` (настройки → оглавление → панель управления → выход), переключение `SystemUiMode` и `SystemUiOverlayStyle` (цвет иконок статус-бара по яркости активной `ReaderPalette`).
- **Локализация (`lib/l10n/app_ru.arb`, `lib/l10n/app_en.arb`):**
  - все новые строки интерфейса для настроек чтения на русском и английском.

### Не в задаче (и где это делается)
- Наполнение вкладки «Настройки» в нижней навигации (`SettingsScreen` остаётся заглушкой — вне Плана 2).
- Смена темы всего приложения (`MaterialApp.themeMode`) из настроек чтения — выбор темы в 6.1 влияет только на экран чтения (`ReaderScreen`, его панели, оглавление и лист настроек).
- Аудит всех остальных экранов на строки вне ARB — задача 6.2 «Локализация».
- Настройка шрифта/размера кода, красной строки / отбивки абзацев, яркости жестом по краю — вне Плана 2 (последующие планы).
- Изменение формата блоков `flow-core` и API моста Rust — не требуется.

## Интерфейсы

### 1. Шрифты (`lib/ui/core/theme/app_text_theme.dart`)

Расширение `AppFonts`:
```dart
abstract final class AppFonts {
  static const ui = 'GolosText';
  static const book = 'Literata';
  static const ptSerif = 'PTSerif';
  static const ptSans = 'PTSans';
  static const code = 'JetBrainsMono';
}
```
Ассеты шрифтов:
- `assets/fonts/pt_serif/`: `PTSerif-Regular.ttf`, `PTSerif-Bold.ttf`, `PTSerif-Italic.ttf`, `PTSerif-BoldItalic.ttf`, `OFL.txt`
- `assets/fonts/pt_sans/`: `PTSans-Regular.ttf`, `PTSans-Bold.ttf`, `PTSans-Italic.ttf`, `PTSans-BoldItalic.ttf`, `OFL.txt`

### 2. Доменная модель (`lib/domain/models/reader_settings.dart`)

```dart
/// Палитра экрана чтения.
enum ReaderTheme { system, light, sepia, dark, black }

/// Шрифт основного текста книги.
enum ReaderFont { literata, ptSerif, ptSans, system }

/// Пресет боковых полей страницы.
enum ReaderMargin { narrow, medium, wide }

@freezed
sealed class ReaderSettings with _$ReaderSettings {
  const new._();

  const factory ReaderSettings({
    @Default(ReaderTheme.system) ReaderTheme theme,
    @Default(ReaderFont.literata) ReaderFont font,
    @Default(18) int fontSize,
    @Default(1.5) double lineHeight,
    @Default(ReaderMargin.medium) ReaderMargin margin,
    @Default(true) bool justify,
    @Default(true) bool hyphenate,
  }) = _ReaderSettings;

  static const int minFontSize = 12;
  static const int maxFontSize = 32;
  static const double minLineHeight = 1.1;
  static const double maxLineHeight = 2.2;
  static const double lineHeightStep = 0.1;

  static const ReaderSettings defaults = ReaderSettings();

  /// Возвращает копию с зажатыми в допустимые границы значениями
  /// (округление [lineHeight] до десятых).
  ReaderSettings sanitized();
}
```
*Решение аналитика:* `fontSize` хранится как `int` (шаг 1 pt: `12..32`), `lineHeight` — `double` с округлением до 1 знака после запятой (`1.1..2.2`, шаг `0.1`), чтобы исключить дрейф `1.5000000000000002` в UI и в `PageCountKey`.

### 3. Соответствие настроек стилю и палитре (`lib/ui/reader/reader_page_metrics.dart`, `lib/ui/core/theme/reader_palette.dart`)

В `ReaderPalette`:
```dart
/// Яркость фона страницы (для цвета иконок системного статус-бара).
bool get isDark; // true для dark и black, false для light и sepia

/// Разрешает [ReaderTheme] в конкретную палитру с учётом системной [brightness].
static ReaderPalette resolve(ReaderTheme theme, Brightness brightness);
```

В `lib/ui/reader/reader_page_metrics.dart`:
- `ReaderMargin` → базовый отступ, dp: `narrow = 16`, `medium = 24`, `wide = 36`.
- `ReaderFont` → `FlowStyle.fontFamily`:
  - `literata` → `AppFonts.book` (`'Literata'`)
  - `ptSerif` → `AppFonts.ptSerif` (`'PTSerif'`)
  - `ptSans` → `AppFonts.ptSans` (`'PTSans'`)
  - `system` → `''` (в `flow_render` преобразуется в `null`)
- Новая функция / фабрика построения `FlowStyle` из настроек и ширины окна:
```dart
/// Вычисляет боковой отступ для окна шириной [width] с учётом выбранного
/// пресета [margin] и ограничения максимальной ширины колонки на широких
/// экранах (`_maxColumn = 560 dp`).
double readerMarginFor(double width, ReaderMargin margin);

/// Строит [FlowStyle] из пользовательских [settings], ширины окна [width]
/// и разрешённой [palette].
FlowStyle flowStyleOf(
  ReaderSettings settings,
  double width,
  ReaderPalette palette,
);

/// Обновлённая сигнатура: учитывает [settings] (по умолчанию
/// `ReaderSettings.defaults`).
ReaderLayoutSnapshot readerLayoutSnapshotOf(
  MediaQueryData media,
  Brightness brightness, [
  ReaderSettings settings = ReaderSettings.defaults,
]);
```
*Решение аналитика:* на широких экранах (`windowSizeClassOf(width) != WindowSizeClass.compact`) фактический отступ равен `math.max(presetDp, (width - _maxColumn) / 2)`, где `_maxColumn = 560` — так на планшете текст не растягивается на всю ширину, а при выборе широких полей на узком окне отступ увеличивается.

### 4. База данных Drift (`lib/data/services/database/`)

Новый файл `lib/data/services/database/reader_settings_table.dart`:
```dart
@DataClassName('ReaderSettingsRow')
class ReaderSettingsTable extends Table {
  IntColumn get id => integer().withDefault(const Constant(0))();
  IntColumn get theme => intEnum<ReaderTheme>().withDefault(const Constant(0))();
  IntColumn get font => intEnum<ReaderFont>().withDefault(const Constant(0))();
  IntColumn get fontSize => integer().withDefault(const Constant(18))();
  RealColumn get lineHeight => real().withDefault(const Constant(1.5))();
  IntColumn get margin => intEnum<ReaderMargin>().withDefault(const Constant(1))();
  BoolColumn get justify => boolean().withDefault(const Constant(true))();
  BoolColumn get hyphenate => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
```
Обновление `lib/data/services/database/app_database.dart`:
- добавить `ReaderSettingsTable` в `@DriftDatabase(tables: [Books, ReaderSettingsTable])`;
- поднять `schemaVersion` с `3` до `4`;
- в `onUpgrade`: `if (from < 4) { await m.createTable(readerSettingsTable); }`.

*Решение аналитика:* при чтении строки из БД значения прогоняются через `ReaderSettings.sanitized()`, а некорректный индекс enum (при повреждённой БД) безопасно откатывается на значение по умолчанию без исключения.

### 5. Репозиторий (`lib/data/repositories/reader_settings_repository.dart`)

```dart
abstract class ReaderSettingsRepository {
  /// Реактивный поток текущих настроек (всегда отдаёт валидные настройки,
  /// при отсутствии строки в БД — [ReaderSettings.defaults]).
  Stream<ReaderSettings> watch();

  /// Однократная загрузка текущих настроек.
  Future<ReaderSettings> load();

  /// Сохраняет [settings] (с нормализацией через `sanitized()`).
  Future<void> save(ReaderSettings settings);

  /// Сбрасывает настройки к [ReaderSettings.defaults].
  Future<void> reset();
}

@Riverpod(keepAlive: true)
ReaderSettingsRepository readerSettingsRepository(Ref ref);
```
Реализация: `DriftReaderSettingsRepository(AppDatabase db)` с `insertOnConflictUpdate` по `id = 0`.

### 6. ViewModel (`lib/ui/reader/view_models/reader_settings_view_model.dart`)

```dart
@Riverpod(keepAlive: true, retry: noRetry)
class ReaderSettingsViewModel extends _$ReaderSettingsViewModel {
  @override
  Future<ReaderSettings> build();

  Future<void> setTheme(ReaderTheme theme);
  Future<void> setFont(ReaderFont font);
  Future<void> setFontSize(int size);
  Future<void> stepFontSize(int delta);
  Future<void> setLineHeight(double lineHeight);
  Future<void> stepLineHeight(int deltaSteps);
  Future<void> setMargin(ReaderMargin margin);
  Future<void> setJustify({required bool justify});
  Future<void> setHyphenate({required bool hyphenate});
  Future<void> reset();
}
```
*Решение аналитика:* каждый сеттер обновляет `state = AsyncData(next)` оптимистично (чтобы UI и превью реагировали мгновенно), затем сохраняет `next` в `ReaderSettingsRepository`; при ошибке записи откатывает `state` к предыдущему значению и пробрасывает/логирует ошибку через состояние (без проглатывания). Подписка на `watch()` не дублирует состояние — источником правды в памяти выступает `AsyncNotifier`, синхронизированный с репозиторием.

### 7. Виджеты (`lib/ui/reader/widgets/`)

- `ReaderBottomBar`: добавить параметры `required bool settingsOpen` и `required VoidCallback onOpenSettings`. В нижней строке панели две равноправные кнопки: «Оглавление» (`AppIcons.toc`) и «Настройки» (`AppIcons.tune`), активная подсвечена `palette.accentContainer` + `palette.accent`.
- `ReaderSettingsBody`: принимает `ReaderSettings`, `ReaderPalette`, колбэки на изменение каждого поля. Вертикальный прокручиваемый список секций:
  1. **Тема:** 5 круглых/скруглённых превью-чипов (`Системная`, `Светлая`, `Сепия`, `Тёмная`, `Чёрная`) с подписью и активной обводкой `palette.accent`.
  2. **Шрифт:** `Wrap` из 4 `ChoiceChip` (`Literata`, `PT Serif`, `PT Sans`, `Системный`), название каждого чипа отображается соответствующим шрифтом.
  3. **Размер шрифта:** строка с подписью, кнопкой `−`, текущим значением (`18`), кнопкой `+` (кнопки неактивны на границах `12` / `32`).
  4. **Межстрочный интервал:** строка с подписью, кнопкой `−`, текущим значением (`1.5`), кнопкой `+` (кнопки неактивны на границах `1.1` / `2.2`).
  5. **Поля:** `SegmentedButton<ReaderMargin>` (`Узкие`, `Средние`, `Широкие`).
  6. **Выравнивание:** `SegmentedButton<bool>` (`По ширине`, `По левому краю`).
  7. **Переносы слов:** строка с подписью и `Switch`.
- `ReaderSettingsSheet`: оверлей для `< 840 dp` — сверху полупрозрачная область (`GestureDetector` на закрытие, оставляет ~45% страницы видимой для живого превью), снизу панель высотой ~55% экрана с заголовком «Настройки чтения», кнопкой «Сбросить», кнопкой закрытия (`AppIcons.close`) и `ReaderSettingsBody`.
- `ReaderSettingsSidePanel`: оверлей для `≥ 840 dp` — слева полупрозрачная область на закрытие, справа панель шириной `320 dp` с теми же заголовком, «Сбросить», закрытием и `ReaderSettingsBody`.
- `ReaderScreen`:
  - слушает `readerSettingsViewModelProvider` (до загрузки — `ReaderSettings.defaults`);
  - при изменении параметров раскладки (`font`, `fontSize`, `lineHeight`, `margin`, `justify`, `hyphenate`) применяет дебаунс `150 ms` перед вызовом `setViewport` (смена `theme` и первый рендер / поворот экрана применяются сразу без задержки);
  - при закрытии `ReaderSettingsSheet` / `ReaderSettingsSidePanel` нераскрытый таймер дебаунса сбрасывается и перекладка запускается немедленно;
  - синхронизирует `SystemUiOverlayStyle` (`statusBarIconBrightness`: `Brightness.dark` при `!palette.isDark`, `Brightness.light` при `palette.isDark`).

### 8. Ключи локализации (`lib/l10n/app_ru.arb`, `lib/l10n/app_en.arb`)

| Ключ | `ru` | `en` |
|---|---|---|
| `readerSettings` | `Настройки` | `Settings` |
| `readerSettingsTitle` | `Настройки чтения` | `Reading settings` |
| `readerSettingsClose` | `Закрыть настройки` | `Close settings` |
| `readerSettingsReset` | `Сбросить` | `Reset` |
| `readerSettingsTheme` | `Тема` | `Theme` |
| `readerThemeSystem` | `Системная` | `System` |
| `readerThemeLight` | `Светлая` | `Light` |
| `readerThemeSepia` | `Сепия` | `Sepia` |
| `readerThemeDark` | `Тёмная` | `Dark` |
| `readerThemeBlack` | `Чёрная` | `Black` |
| `readerSettingsFont` | `Шрифт` | `Font` |
| `readerFontSystem` | `Системный` | `System` |
| `readerSettingsFontSize` | `Размер шрифта` | `Font size` |
| `readerSettingsFontSizeDecrease` | `Уменьшить шрифт` | `Decrease font size` |
| `readerSettingsFontSizeIncrease` | `Увеличить шрифт` | `Increase font size` |
| `readerSettingsLineHeight` | `Межстрочный интервал` | `Line spacing` |
| `readerSettingsLineHeightDecrease` | `Уменьшить интервал` | `Decrease line spacing` |
| `readerSettingsLineHeightIncrease` | `Увеличить интервал` | `Increase line spacing` |
| `readerSettingsMargins` | `Поля` | `Margins` |
| `readerMarginNarrow` | `Узкие` | `Narrow` |
| `readerMarginMedium` | `Средние` | `Medium` |
| `readerMarginWide` | `Широкие` | `Wide` |
| `readerSettingsAlignment` | `Выравнивание` | `Alignment` |
| `readerAlignJustify` | `По ширине` | `Justify` |
| `readerAlignLeft` | `По левому краю` | `Left` |
| `readerSettingsHyphenation` | `Переносы слов` | `Hyphenation` |
| `readerSettingsSaveFailed` | `Не удалось сохранить настройки` | `Could not save settings` |

*(Названия шрифтов `Literata`, `PT Serif`, `PT Sans` — имена собственные, одинаковы для `ru` и `en`.)*

## Тесты

Сначала пишется падающий тест (RED), затем код (GREEN). Фейки: `FakeReaderSettingsRepository` в `test/helpers/`, in-memory `AppDatabase(NativeDatabase.memory())` для тестов БД и миграции.

| Имя теста | Что проверяет | Вход → ожидаемый результат |
|---|---|---|
| `reader_settings_sanitized_clamps_bounds` | Нормализация границ и округление интерлиньяжа | `fontSize: 5, lineHeight: 3.14` → `fontSize: 12, lineHeight: 2.2`; `fontSize: 99, lineHeight: 0.5` → `fontSize: 32, lineHeight: 1.1`; `1.5000000000000002` → `1.5` |
| `reader_palette_resolve_all_themes` | Разрешение всех 5 тем с учётом `Brightness` | `system + light` → `ReaderPalette.light`; `system + dark` → `ReaderPalette.dark`; `sepia + dark` → `ReaderPalette.sepia`; `black + light` → `ReaderPalette.black` |
| `flow_style_of_maps_settings_and_tablet_column_cap` | Маппинг всех полей `ReaderSettings` в `FlowStyle` и ограничение колонки на планшете | `width: 390, narrow` → `padding.horizontal == 32`; `width: 1000, narrow` → `padding.left == (1000 - 560) / 2`; `font: system` → `fontFamily == ''` |
| `flow_render_empty_font_family_uses_null` | `packages/flow_render`: пустой `fontFamily` передаётся в `TextStyle` как `null` | `FlowStyle(fontFamily: '')` → `blockBaseStyle(...).fontFamily == null` и `spanTextStyle(...).fontFamily == null` |
| `drift_reader_settings_defaults_and_roundtrip` | Чтение дефолтов при пустой таблице, сохранение и повторное чтение | пустая БД → `ReaderSettings.defaults`; `save(custom)` → `load() == custom` и `watch()` эмитит `custom`; `reset()` → `defaults` |
| `drift_migration_v3_to_v4_creates_settings_table` | Миграция БД с версии 3 на версию 4 без потери книг | БД v3 с 1 книгой → апгрейд до v4 → книга сохранена, `ReaderSettingsRepository.load()` возвращает `defaults` и позволяет `save` |
| `reader_settings_vm_updates_and_clamps` | Все методы `ReaderSettingsViewModel` | `stepFontSize(-100)` → `12`; `stepLineHeight(1)` → `1.6`; `setTheme(sepia)`, `setFont(ptSerif)`, `setMargin(wide)`, `setJustify(false)`, `setHyphenate(false)` → сохраняются в репозиторий; `reset()` → `defaults` |
| `reader_settings_vm_reverts_on_save_error` | Откат состояния при ошибке сохранения | репозиторий бросает ошибку на `save` → состояние возвращается к предыдущему значению |
| `reader_relayout_preserves_position_on_font_size_and_font_change` | **Review Focus 4:** смена кегля и шрифта посреди главы | книга на позиции `(chapter: 0, offset: N)` → `setViewport` с новым `fontSize: 26, fontFamily: 'PTSerif'` → `pageIndex` указывает на страницу, содержащую `offset: N`, а не на страницу `0` |
| `reader_theme_change_hits_page_count_cache` | Смена темы не инвалидирует кэш страниц | посчитанная книга в `light` → смена палитры на `sepia` → `PageCountKey` тот же, `isTotalExact == true` без повторного подсчёта остальных глав |
| `reader_settings_sheet_opens_updates_and_resets` | Виджет-тест на телефоне (`390×844`): открытие листа из `ReaderBottomBar`, изменение параметров, сброс, закрытие тапом по фону | тап «Настройки» → открыт `ReaderSettingsSheet`; тап `+` кегля / `Сепия` / `PT Serif` / `Сбросить` → обновляют ViewModel; тап по верхней области → лист закрыт |
| `reader_settings_side_panel_on_wide_screen` | Виджет-тест на планшете (`1024×768`): открывается боковая панель справа шириной `320 dp`, взаимоисключение с оглавлением | тап «Настройки» → `ReaderSettingsSidePanel` шириной `320`; тап «Оглавление» → настройки закрываются, оглавление открывается |
| `reader_back_closes_settings_then_controls` | Порядок закрытия по кнопке «Назад» | открыты панель + настройки → Back закрывает настройки → Back закрывает панель → Back разрешает выход |

## Критерии приёмки

- **Автоматика зелёная:**
  - `dart format --set-exit-if-changed lib test integration_test test_driver tool packages`
  - `dart analyze --fatal-infos` — 0 замечаний
  - `flutter test` и `(cd packages/flow_render && flutter test)` — все тесты зелёные
  - `dart run tool/check_coverage.dart prepare && flutter test --coverage && (cd packages/flow_render && flutter test --coverage) && dart run tool/check_coverage.dart check` — покрытие слоёв с логикой и нового кода `≥ 85%`
  - кодогенерация (`dart run build_runner build -d`) актуальна и закоммичена.
- **Сценарии QA на Pixel 7 (скриншоты и отчёт в PR):**
  1. Открыть книгу посреди главы → открыть панель управления → тапнуть «Настройки» → проверить, что сверху видно живое превью страницы.
  2. Переключить все 5 тем (`Системная`, `Светлая`, `Сепия`, `Тёмная`, `Чёрная`) — меняются страница, колонтитулы, панели и цвет иконок статус-бара; библиотека после выхода остаётся в системной теме.
  3. Сменить шрифт (`Literata` → `PT Serif` → `PT Sans` → `Системный`), увеличить кегль до 26, поменять интерлиньяж, поля, выравнивание и выключить переносы — шрифты визуально отличаются, текст перевёрстывается, остаётся открыт тот же фрагмент текста (не начало главы).
  4. Закрыть и заново запустить приложение — все выбранные настройки сохранились и применяются сразу без мигания.
  5. Повернуть экран в альбомную ориентацию и проверить на широком экране — лист/панель не переполняется, текст сохраняет позицию.
  6. Нажать «Сбросить» — все параметры возвращаются к значениям по умолчанию.

## Review Focus

1. **Review Focus 4 (позиция чтения):** при смене кегля, шрифта, интерлиньяжа, полей, выравнивания или переносов посреди книги открывается страница с тем же `ReadingPosition(chapter, offset)`, а не начало главы; при серии быстрых нажатий `+`/`−` дебаунс не теряет последнее значение и не оставляет «зависших» генераций перекладки.
2. **Кэш страниц и фоновый подсчёт:** смена темы (только цвета) даёт cache hit в `PageCountRepository` и не запускает пересчёт всей книги; новый импорт из библиотеки использует актуальные `ReaderSettings` через `readerLayoutSnapshotOf`.
3. **Устойчивость к битым данным БД:** некорректные значения в таблице `reader_settings` (выход за диапазон `fontSize`/`lineHeight`, неизвестный индекс enum) безопасно нормализуются, приложение не падает.
4. **Изоляция темы читалки и системные бары:** выбор `Сепия` или `Чёрная` не ломает читаемость иконок системного статус-бара и не протекает в тему библиотеки.
5. **Лицензии шрифтов:** `PT Serif` и `PT Sans` добавлены вместе с `OFL.txt`, проверены в `pubspec.yaml` и `README.md`.

## Решения, принятые на гриллинге

- **Точка входа и границы 6.1:** настройки чтения открываются только из нижней панели читалки; вкладка «Настройки» в нижней навигации остаётся заглушкой (вне Плана 2); задача 6.2 (аудит локализации) идёт отдельным PR. *Почему:* соответствует плану и макетам, держит PR компактным.
- **Шрифты:** добавить `PT Serif` и `PT Sans` (SIL OFL) прямо в 6.1; итоговый выбор — `Literata` (по умолчанию), `PT Serif`, `PT Sans`, `Системный`. *Почему:* соответствует составу шрифтов из спеки MVP.
- **Тема читалки:** 5 вариантов (`Системная`, `Светлая`, `Сепия`, `Тёмная`, `Чёрная` OLED), применяются только к экрану чтения, не меняя тему остального приложения. *Почему:* все 4 палитры уже готовы в `ReaderPalette`, независимость позволяет читать в сепии/чёрной при любой системной теме.
- **Хранение:** SQLite через Drift (таблица `reader_settings`, миграция `schemaVersion` `3 → 4`). *Почему:* по спеке MVP 3.6, без новых зависимостей, реактивно и легко тестируется in-memory.
- **Параметры и UX:** кегль `12–32` pt (шаг `1`, дефолт `18`), интерлиньяж `1.1–2.2` (шаг `0.1`, дефолт `1.5`), поля `Узкие 16 / Средние 24 / Широкие 36 dp` (+ кап ширины колонки `560 dp` на планшете), выравнивание `По ширине / По левому краю`, переносы `Switch`, кнопка «Сбросить»; на телефоне полувысотный лист снизу с живым превью страницы, на планшете боковая панель справа `320 dp`, дебаунс перекладки `150 ms` при быстрых нажатиях. *Почему:* быстрый визуальный фидбек без лишних перекладок и без перегруза экрана.
