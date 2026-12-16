# Свой разрыв строк (5.B): спека

**Задача плана:** 5.B «Свой разрыв строк» (план 5.1) — второй срез блока 5 «Читалка» (план 2)
**Стек:** Flutter (`packages/flow_render/`, точечная правка тестовых хелперов приложения)
**Ветка:** `feat/reader-line-breaker`
**Статус:** утверждена человеком 2026-12-16.

## Цель

Текст книги в читалке переносится по слогам с видимым дефисом `-` на `U+00AD`, равномерно выравнивается по ширине, соблюдает типографические ограничения (не более 2 переносов подряд, фрагмент не короче 2 букв) и корректно сдвигает верхние и нижние индексы (`sup` / `sub`) без искажения интерлиньяжа.

## Границы

В задаче:
- `FlowStyle.hyphenate` (`bool`, по умолчанию `true`) в `packages/flow_render/lib/src/style/flow_style.dart`;
- реализация `GreedyLineBreaker implements LineBreaker` в `packages/flow_render/` (жадный разрыв строк, видимый дефис на `U+00AD`, явные дефисы `-` / `U+2010`, ограничение ≤ 2 переносов подряд, фрагмент ≥ 2 букв, выравнивание по ширине, центрирование, отступ первой строки, жёсткий перенос `\n`, встроенные картинки `FlowImageSpan`, явный сдвиг `sup` / `sub`);
- обновление структуры `FlowLine`, `FlowLineItem` и отрисовки в `FlowPagePainter` для пофрагментного рисования строки (без клиппинга общего `TextPainter` на весь абзац);
- перевод `FlowPaginator` по умолчанию на `GreedyLineBreaker`, удаление `EngineLineBreaker` и замена его упоминаний в тестах и хелперах;
- юнит-, виджет- и golden-тесты в `packages/flow_render/test/` и прогон всех тестов приложения.

Не в задаче (и где это делается):
- оптимальный разрыв по всему абзацу Кнута–Пласса — после 5.B или план 3 (встанет в тот же интерфейс `LineBreaker`);
- перенос строк в ячейках таблиц (`FlowTable`) — остаётся на `TextPainter` (решение человека);
- экран настроек чтения и переключатель переносов в UI — 6.1 (использует `FlowStyle.hyphenate`);
- панель управления, оглавление, сквозная нумерация страниц — 5.C;
- изменения в `rust/flow-core` и `rust/bridge` — не требуются (`flow-core` уже расставляет `U+00AD` при импорте).

## Интерфейсы

### `packages/flow_render/lib/src/style/flow_style.dart`

В `FlowStyle` добавляется поле:
```dart
class FlowStyle {
  const FlowStyle({
    required this.fontFamily,
    required this.codeFontFamily,
    required this.fontSize,
    required this.lineHeight,
    required this.padding,
    required this.justify,
    required this.textColor,
    required this.mutedColor,
    required this.accentColor,
    this.hyphenate = true,
  });

  final bool hyphenate;
  // остальные поля без изменений; == и hashCode включают hyphenate
}
```

### `packages/flow_render/lib/src/layout/line_breaker.dart`

Интерфейс `LineBreaker` сохраняет сигнатуру из 5.A. `EngineLineBreaker` удаляется.

```dart
/// Один отрисовываемый фрагмент строки: готовый TextPainter и его смещение
/// внутри прямоугольника строки.
class FlowLineRun {
  const FlowLineRun({required this.painter, required this.offset});

  final TextPainter painter;
  final Offset offset;
}

class FlowLine {
  const FlowLine({
    required this.start,
    required this.end,
    required this.height,
    required this.runs,
    required this.inlineImages,
    this.hyphenated = false,
  });

  /// Диапазон UTF-16 смещений в блоке [start, end), включая U+00AD и пробелы.
  final int start;
  final int end;
  final double height;
  final List<FlowLineRun> runs;
  final List<FlowInlineImage> inlineImages;

  /// Заканчивается ли строка переносом (мягким U+00AD или явным дефисом).
  final bool hyphenated;
}

abstract interface class LineBreaker {
  List<FlowLine> breakLines(
    FlowText block,
    double width,
    FlowStyle style, {
    Map<Uint8List, double> imageRatios,
  });
}
```
(*решение аналитика*: `FlowLineRun` с `Offset` вместо общего `TextPainter` + `top` позволяет рисовать выровненные слова, видимый дефис и сдвинутые `sup`/`sub` за один проход без обрезки `clipRect` и без удержания в памяти огромного `TextPainter` на весь абзац.)

### `packages/flow_render/lib/src/layout/greedy_line_breaker.dart`

Экспортируется из `package:flow_render/flow_render.dart`:
```dart
class GreedyLineBreaker implements LineBreaker {
  const GreedyLineBreaker();
}
```

#### Правила разрыва и вёрстки в `GreedyLineBreaker`

1. **Смещения (offsets) 1:1.**
   - `[start, end)` каждой строки покрывают `[0, block.length)` подряд без дыр и перекрытий (`lines.first.start == 0`, `lines[i].end == lines[i + 1].start`, `lines.last.end == block.length`).
   - `U+00AD` и пробелы в конце строки входят в `[start, end)`, но в отрисовке не участвуют: `U+00AD` в середине строки удаляется перед измерением/рисованием, пробелы на месте разрыва не рисуются, а добавленный на разрыве дефис `-` является только глифом отрисовки и не сдвигает смещения.
2. **Где включены переносы.**
   - Переносы по `U+00AD` активны только когда `style.hyphenate == true` и `block.role` ∈ `{FlowTextRole.body, FlowTextRole.footnote}`.
   - В `heading`, `caption`, `code` и при `style.hyphenate == false` точки `U+00AD` игнорируются (невидимы и не являются точками разрыва).
3. **Кандидаты разрыва и минимальный фрагмент.**
   - **Пробел** (`' '`, `'\t'`): точка разрыва между словами; хвостовые пробелы строки не учитываются в ширине строки и не рисуются. Неразрывный пробел `U+00A0` точкой разрыва не является.
   - **Жёсткий перенос** (`'\n'`): принудительно завершает текущую строку (строка не выравнивается по ширине, счётчик подряд идущих переносов сбрасывается в 0).
   - **Мягкий перенос (`U+00AD`)**: разрешён, если включены переносы для блока И в текущем слове (непрерывной последовательности букв с возможными `U+00AD` внутри, даже если слово разбито на несколько `FlowTextSpan` разными стилями) **до** этого `U+00AD` не меньше **2 букв** и **после** него не меньше **2 букв** (считаются именно буквы, без знаков пунктуации и `U+00AD`). При разрыве в конце строки рисуется дефис `'-'` (`U+002D`) стилем спана перед `U+00AD`; ширина дефиса учитывается при проверке, влезает ли фрагмент в `width`.
   - **Явный дефис (`'-'`, `U+2010`)**: разрыв разрешён сразу *после* символа (внутри слова, если после дефиса есть непробельный символ); дополнительный дефис не добавляется.
   - **Встроенная картинка (`FlowImageSpan`)**: атомарный элемент шириной `min(width, heightEm * size * ratio)` и высотой с сохранением пропорций (как в 5.A); примыкающая без пробела пунктуация/текст движется вместе с ней, разрыв возможен по пробелам вокруг.
4. **Ограничение «≤ 2 переноса подряд».**
   - Поддерживается счётчик `consecutiveHyphens`: увеличивается на 1 для каждой строки, завершившейся разрывом на `U+00AD` или на явном дефисе (`'-'` / `U+2010`), и сбрасывается в 0 на любой другой строке (разрыв по пробелу, жёсткий `\n`, последняя строка абзаца).
   - Когда `consecutiveHyphens == 2`, разрывы по `U+00AD` и явному дефису на текущей строке запрещены, **если** на этой строке есть хотя бы одна допустимая более ранняя точка разрыва по пробелу.
   - Если слово — единственное на строке и целиком не влезает в доступную ширину, запрет «≤ 2» снимается для этой строки, чтобы не резать слово посимвольно без дефиса.
5. **Слово шире строки (переполнение).**
   - Если даже с учётом переносов (или когда переносы выключены / в слове нет допустимых точек разрыва) первый фрагмент строки шире доступной ширины, он рвётся посимвольно (по графемам / UTF-16 с защитой от разрыва суррогатной пары — *решение аналитика*) так, чтобы каждая строка помещалась в доступную ширину и продвигалась минимум на 1 символ (без бесконечного цикла при `width = 1`).
6. **Отступ первой строки и выравнивание.**
   - Первая строка блока с `hasFirstLineIndent(block)` (`body`, `marker == null`, `indent == 0`) смещена вправо на `firstLineIndentEm * fontSize` (`1.3 × fontSize`), доступная ширина этой строки уменьшается на ту же величину.
   - Выравнивание по роли (`roleAlign`):
     - `heading`, `caption`: по центру (`x = (width - contentWidth) / 2`).
     - `code` и `style.justify == false`: по левому краю (`x = indent`).
     - `body`, `footnote` при `style.justify == true`: последняя строка абзаца, строка перед `'\n'` и строка с 0 пробельных зазоров — по левому краю; остальные строки — свободное место `(availableWidth - contentWidth)` делится поровну между всеми пробельными зазорами строки. Межбуквенный интервал не растягивается, порога отключения justify нет.
7. **Верхний и нижний индексы (`FlowScript.sup`, `FlowScript.sub`).**
   - Размер шрифта: `baseFontSize × 0.7`, без `FontFeature.superscripts()` / `subscripts()`.
   - Вертикальное смещение относительно базовой линии обычного текста строки:
     - `sup`: вверх на `0.35 × baseFontSize`;
     - `sub`: вниз на `0.15 × baseFontSize`.
   - Индексы не увеличивают высоту строки (`lineHeight` определяется базовым стилем блока и высотой `FlowImageSpan` на строке, если картинка выше базовой строки).
8. **Стилизация и производительность.**
   - Жирный шрифт (вариативный `Literata`) задаётся через `fontWeight` и `fontVariations: [FontVariation('wght', ...)]`, как в `text_build.dart` (общая функция построения `TextStyle` выносится и переиспользуется, не дублируется).
   - Измерение ширины фрагментов и дефиса кэшируется в рамках вызова `breakLines` (ключ — стиль + текст фрагмента) — *решение аналитика*, чтобы длинные абзацы не переизмеряли повторяющиеся слова и пробелы.

### `packages/flow_render/lib/src/layout/flow_page.dart` и `flow_page_painter.dart`

- `FlowLineItem` хранит `List<FlowLineRun> runs` вместо `TextPainter painter` и `double top` (остальные поля — `rect`, `start`, `end`, `paragraphStart`, `paragraphLines`, `isHeading`, `inlineImages`, `text` — без изменений).
- `FlowPagePainter._paintLine` сдвигает канву в `item.rect.topLeft`, рисует каждый `run.painter.paint(canvas, run.offset)` и встроенные картинки в координатах строки (без `clipRect` по общему `TextPainter`).

### `packages/flow_render/lib/src/layout/flow_paginator.dart` и приложение

- `FlowPaginator({this.lineBreaker = const GreedyLineBreaker(), this.pause = yieldToEventLoop})`.
- В `test/helpers/fake_paginators.dart` все три ссылки на `EngineLineBreaker` заменяются на `GreedyLineBreaker`.
- В `packages/flow_render/test/page_golden_test.dart`: тест `soft_hyphen_not_visible` заменяется на `soft_hyphen_draws_visible_hyphen` (и обновляются golden-тесты `page_light`, `page_dark`, `bold` + добавляется `sup_sub_shift`).

## Тесты

Сначала каждый тест падает (RED), затем пишется код (GREEN). Фикстуры создаются в тестах (не из корпуса книг).

### Пакет (`packages/flow_render/test/greedy_line_breaker_test.dart`)

| Имя | Что проверяет | Вход → ожидаемый результат |
|---|---|---|
| `empty_block_returns_no_lines` | пустой блок | `FlowText([])`, ширина 280 → `[]` |
| `offsets_cover_block_without_gaps_with_soft_hyphens` | инвариант смещений 1:1 | абзац с `U+00AD`, пробелами, `FlowImageSpan`, ширина 200 → `first.start == 0`, `lines[i].end == lines[i+1].start`, `last.end == block.length` |
| `breaks_at_soft_hyphen_and_draws_hyphen` | видимый дефис на `U+00AD` | «электро­энце­фало­графия» на узкой ширине → `lines.length > 1`, `lines.first.hyphenated == true`, последний run первой строки заканчивается на `'-'`, в середине строки `U+00AD` отсутствует |
| `respects_min_two_letters_on_both_sides` | фрагмент ≥ 2 букв | «о­браз» (1 буква слева) и «сто­л» (1 буква справа) с `U+00AD` на узкой ширине → разрыв в этих `U+00AD` не происходит |
| `limits_consecutive_hyphens_to_two` | ≤ 2 переноса подряд | абзац из длинных слов с `U+00AD`, где жадно выходит ≥ 4 переноса подряд → нигде нет 3 подряд строк с `hyphenated == true` |
| `counts_explicit_hyphen_in_consecutive_limit` | явный дефис в счётчике | 2 строки с переносом по `U+00AD` + строка с «что-то» и пробелом перед ним → третья строка рвётся по пробелу, а не после `-` |
| `explicit_hyphen_breaks_without_double_hyphen` | явный дефис не дублируется | «светло-зелёный» на ширине, где влезает «светло-» → разрыв после `-`, строка заканчивается на один `'-'`, `hyphenated == true` |
| `allows_third_hyphen_when_single_word_overflows` | защита от переполнения | 2 строки с переносами + одиночное длинное слово с `U+00AD` шире строки → слово переносится по `U+00AD` (а не режется посимвольно) |
| `no_hyphenation_when_style_disabled` | флаг `FlowStyle.hyphenate` | текст с `U+00AD`, `hyphenate: false` → `lines.every((l) => !l.hyphenated)`, ни один run не добавляет `'-'` |
| `no_hyphenation_in_heading_caption_code` | роли без переносов | текст с `U+00AD` с ролями `heading`, `caption`, `code` → ни одного переноса по `U+00AD` |
| `justifies_non_last_lines_to_exact_width` | выравнивание по ширине | многострочный `body`, `justify: true` → у каждой строки, кроме последней, правый край последнего run равен `width` (±0.5 px); последняя строка выровнена по левому краю |
| `left_aligns_single_word_line_and_hard_newline` | исключения justify | строка с 0 пробелов и строка перед `\n` при `justify: true` → выровнены по левому краю, смещение первого run на x = 0 (или indent на первой строке) |
| `centers_heading_and_caption` | центрирование | короткий `heading` и `caption` → левый и правый отступы равны `(width - contentWidth) / 2` (±0.5 px) |
| `indents_first_line_of_body_only` | отступ первой строки | 2-строчный `body` (`indent: 0`, `marker: null`) → `lines[0].runs.first.offset.dx ≈ 1.3 * fontSize`, `lines[1].runs.first.offset.dx == 0`; у `marker != null` и `indent > 0` отступа нет |
| `shifts_sup_up_and_sub_down_without_growing_line_height` | сдвиг `sup` / `sub` | строка «a» + `sup('2')` + `sub('i')` → `sup.offset.dy < normal.offset.dy`, `sub.offset.dy > normal.offset.dy`, `line.height == normalLineHeight` (±0.5 px) |
| `breaks_long_word_without_hyphens_inside_width` | слово шире строки | 300 символов `'а'` без `U+00AD`, ширина 200 → несколько строк, правый край каждой ≤ 200, сумма длин = 300 |
| `handles_mixed_inline_styles_inside_single_word` | смешанные стили в слове | `FlowTextSpan('при', bold: true)` + `FlowTextSpan('­вет')` → `U+00AD` учитывает буквы из обоих спанов; слово не разрывается на стыке спанов без пробела |
| `handles_surrogate_pairs_and_nbsp` | юникод и `U+00A0` | строка с эмодзи (суррогатная пара) на узкой ширине и «А\u00A0Б» → суррогатная пара не рвётся пополам; на `U+00A0` разрыва нет |
| `places_inline_image_with_text` | `FlowImageSpan` в строке | текст + `FlowImageSpan(bytes, 1.5)` + текст → `inlineImages` содержит 1 элемент внутри `width`, высота строки вмещает картинку |

### Обновлённые тесты и golden (`packages/flow_render/test/` и `test/`)

| Имя | Что проверяет | Вход → ожидаемый результат |
|---|---|---|
| `paginator_test`: существующие тесты | совместимость с `FlowPaginator` | все тесты `paginator_test.dart` зелёные с `GreedyLineBreaker` по умолчанию; прямая проверка `EngineLineBreaker` переведена на `GreedyLineBreaker` |
| `page_golden_test`: `soft_hyphen_draws_visible_hyphen` | видимый дефис на 280 и 360 px | абзац с `U+00AD`, ширины 280 и 360 → на концах перенесённых строк виден `-`, в середине слов `U+00AD` не виден |
| `page_golden_test`: `sup_sub_shift` | визуальный сдвиг `sup` / `sub` | строка с «H₂O», «x²», «текст[1]» → `sup` выше, `sub` ниже, шаг строк ровный |
| `page_golden_test`: `page_golden_light`, `page_golden_dark`, `bold_is_visible` | вид страницы | обновлены под `GreedyLineBreaker` |

## Критерии приёмки

- `dart format --set-exit-if-changed lib test integration_test test_driver tool packages` — 0 правок.
- `dart analyze --fatal-infos` (в корне и в `packages/flow_render`) — 0 замечаний.
- `flutter test` (в корне и в `packages/flow_render`) — все тесты зелёные.
- Покрытие `dart run tool/check_coverage.dart prepare && flutter test --coverage && (cd packages/flow_render && flutter test --coverage) && dart run tool/check_coverage.dart check` — ≥ 85% общий и ≥ 85% для нового кода.
- QA на Pixel 7 (сборка `store`):
  1. Открыть русский и английский EPUB на телефоне в портрете: видны переносы с дефисом `-` на концах строк, нет 3 переносов подряд, правый край абзацев ровный, последняя строка абзаца по левому краю.
  2. Повернуть телефон в альбомную ориентацию: фрагмент сохраняется, переносы пересчитываются.
  3. Открыть книгу со сносками / формулами (`sup`/`sub`): индексы визуально сдвинуты, интервал между строками ровный.
  4. Открыть большую главу (≥ 3 МБ EPUB): без ANR, время открытия первой страницы записать в отчёт (сравнить с 5.A).
  Скриншоты и отчёт — в PR.

## Review Focus

- **Длинный абзац (100 КБ+ текста без переносов строк):** отсутствие O(N²) при поиске точек разрыва и переизмерении строк; память не раздувается из-за лишних `TextPainter`.
- **Пустые и вырожденные входы:** пустой блок, блок из одних пробелов, блок из одних `U+00AD`, множественные `U+00AD` подряд, `width <= 1`, строка только из `\n`.
- **Стык стилей внутри одного слова:** `FlowTextSpan` меняет стиль посреди слова (например, первая буква жирная или `sup` примыкает к слову без пробела) — нет ложного разрыва на границе спанов, подсчёт «≥ 2 букв» идёт по целому слову.
- **Точность смещений (offsets):** `FlowPage.contains(offset)` при повороте экрана и `FlowPage.text` для screen reader не теряют и не дублируют символы из-за `U+00AD`, хвостовых пробелов или нарисованного дефиса.
- **Суррогатные пары UTF-16:** принудительный посимвольный разрыв слова шире строки не режет эмодзи/редкие символы пополам.
- **Соблюдение `AGENTS.md`:** `FlowStyle` неизменяемый (`==`/`hashCode` с `hyphenate`), нет `dynamic`/`!`, нет дублирования логики `TextStyle` между `text_build.dart` и `greedy_line_breaker.dart`.

## Решения, принятые на гриллинге

| Вопрос | Решение | Почему |
|---|---|---|
| Где работают переносы и флаг в `FlowStyle` | Переносы в `body` и `footnote`, в `heading`/`caption`/`code` выключены, таблицы на `TextPainter`; добавить `FlowStyle.hyphenate = true` (человек) | Заголовки и код не переносят; флаг сразу готов для настроек 6.1 |
| Крайние случаи `justify` | Классический жадный justify по пробелам без порога; последняя строка, строка перед `\n` и строка без пробелов — по левому краю (человек) | Ровный правый край важнее; равномерность пробелов решит Кнут–Пласс |
| «≤ 2 переноса подряд» и явные дефисы | Явный дефис (`-`, `U+2010`) считается в лимите ≤ 2; при единственном невлезающем слове правило уступает; правило «≥ 2 букв» проверяется в `LineBreaker` (человек) | Визуально на краю полосы дефисы одинаковы; защита от авторских `&shy;` и посимвольного реза |
| Верхние и нижние индексы (`sup`/`sub`) | Размер `0.7 × fontSize`, без OpenType `sups`/`subs`, сдвиг вверх `0.35 × fontSize` / вниз `0.15 × fontSize`, без роста высоты строки (человек) | Работает для любых символов и шрифтов, сохраняет ровный ритм строк |
| Дефолтный `LineBreaker` и `EngineLineBreaker` | `GreedyLineBreaker` по умолчанию в `FlowPaginator`, `EngineLineBreaker` удалить (человек) | Нет мёртвого кода; интерфейс `LineBreaker` остаётся для Кнута–Пласса |
| Представление строки `FlowLineRun` | Пофрагментные `TextPainter` + `Offset` вместо клиппинга общего `TextPainter` (*решение аналитика*) | Точное позиционирование justify, видимого `-` и `sup`/`sub`, меньше памяти |
| Кэш измерений внутри `breakLines` | Локальный кэш ширин фрагментов на вызов (*решение аналитика*) | Быстрая раскладка длинных абзацев без глобального изменяемого состояния |
