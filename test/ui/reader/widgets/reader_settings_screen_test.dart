import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';
import 'package:fusionreflow/routing/app_routes.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_settings_view_model.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_view_model.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_bottom_bar.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_screen.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_sheet.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_side_panel.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_toc_side_panel.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_top_bar.dart';
import 'package:go_router/go_router.dart';

import '../../../helpers/book_entry.dart';
import '../../../helpers/fake_book_repository.dart';
import '../../../helpers/fake_reader_settings_repository.dart';
import '../../../helpers/pump_app.dart';
import '../../../helpers/reader_fixtures.dart';

const _id = 'b1';

FakeBookRepository _bookRepo() =>
    FakeBookRepository([bookEntry(id: _id)])..opened[_id] = threeChapters();

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(ReaderScreen)));

void main() {
  testWidgets('reader_settings_sheet_opens_updates_and_resets', (tester) async {
    final settingsRepo = FakeReaderSettingsRepository();
    await pumpApp(
      tester,
      books: _bookRepo(),
      settings: settingsRepo,
      location: AppRoutes.readerOf(_id),
    );

    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderBottomBar), findsOneWidget);

    await tester.tap(find.text('Настройки'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderSettingsSheet), findsOneWidget);

    await tester.tap(find.text('Сепия'));
    await tester.tap(find.text('PT Serif'));
    await tester.tap(find.byTooltip('Увеличить шрифт'));
    await tester.pumpAndSettle();

    final updated = _container(tester)
        .read(readerSettingsViewModelProvider)
        .value;
    expect(updated?.theme, ReaderTheme.sepia);
    expect(updated?.font, ReaderFont.ptSerif);
    expect(updated?.fontSize, 19);

    await tester.tap(find.text('Сбросить'));
    await tester.pumpAndSettle();
    expect(
      _container(tester).read(readerSettingsViewModelProvider).value,
      ReaderSettings.defaults,
    );

    // Tap the top scrim area to close the sheet (live preview area).
    await tester.tap(find.byKey(const Key('reader_settings_scrim')));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderSettingsSheet), findsNothing);
    expect(find.byType(ReaderBottomBar), findsOneWidget);
  });

  testWidgets('reader_settings_side_panel_on_wide_screen', (tester) async {
    final settingsRepo = FakeReaderSettingsRepository();
    await pumpApp(
      tester,
      books: _bookRepo(),
      settings: settingsRepo,
      size: const Size(1024, 768),
      location: AppRoutes.readerOf(_id),
    );

    await tester.tapAt(const Offset(512, 384));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Настройки'));
    await tester.pumpAndSettle();

    expect(find.byType(ReaderSettingsSidePanel), findsOneWidget);
    final panelBox = find.descendant(
      of: find.byType(ReaderSettingsSidePanel),
      matching: find.byWidgetPredicate(
        (w) => w is SizedBox && w.width == readerSettingsSidePanelWidth,
      ),
    );
    expect(panelBox, findsOneWidget);

    // Close settings and open TOC to verify mutual exclusion.
    await tester.tap(find.byKey(const Key('reader_settings_scrim')));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderSettingsSidePanel), findsNothing);

    await tester.tap(find.text('Оглавление'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderTocSidePanel), findsOneWidget);
    expect(find.byType(ReaderSettingsSidePanel), findsNothing);
  });

  testWidgets('reader_back_closes_settings_then_controls', (tester) async {
    final settingsRepo = FakeReaderSettingsRepository();
    await pumpApp(tester, books: _bookRepo(), settings: settingsRepo);
    final libraryElement = tester.element(
      find.byKey(const Key('library_screen')),
    );
    unawaited(GoRouter.of(libraryElement).push(AppRoutes.readerOf(_id)));
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Настройки'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderSettingsSheet), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ReaderSettingsSheet), findsNothing);
    expect(find.byType(ReaderTopBar), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ReaderTopBar), findsNothing);
    expect(find.byType(ReaderScreen), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsNothing);
  });

  testWidgets('reader_settings_stepper_text_uses_palette_color', (
    tester,
  ) async {
    final settingsRepo = FakeReaderSettingsRepository(
      const ReaderSettings(theme: ReaderTheme.light),
    );
    await pumpApp(
      tester,
      books: _bookRepo(),
      settings: settingsRepo,
      location: AppRoutes.readerOf(_id),
    );

    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Настройки'));
    await tester.pumpAndSettle();

    final minusTexts = tester
        .widgetList<Text>(find.text('−'))
        .toList(growable: false);
    final plusTexts = tester
        .widgetList<Text>(find.text('+'))
        .toList(growable: false);
    expect(minusTexts, hasLength(2));
    expect(plusTexts, hasLength(2));
    for (final text in [...minusTexts, ...plusTexts]) {
      expect(text.style?.color, isNotNull);
    }
  });

  testWidgets('reader_settings_rapid_taps_debounce_and_flush_on_close', (
    tester,
  ) async {
    final settingsRepo = FakeReaderSettingsRepository();
    await pumpApp(
      tester,
      books: _bookRepo(),
      settings: settingsRepo,
      location: AppRoutes.readerOf(_id),
    );

    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Настройки'));
    await tester.pumpAndSettle();

    final inc = find.byTooltip('Увеличить шрифт');
    await tester.tap(inc);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(inc);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(inc);
    await tester.pump();

    expect(
      _container(tester).read(readerSettingsViewModelProvider).value?.fontSize,
      21,
    );
    // Debounce has not elapsed yet: reader layout still uses the initial size.
    expect(
      _container(tester)
          .read(readerViewModelProvider(_id))
          .value
          ?.style
          ?.fontSize,
      18,
    );

    // Closing the sheet flushes the pending debounced relayout immediately.
    await tester.tap(find.byTooltip('Закрыть настройки'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderSettingsSheet), findsNothing);
    expect(
      _container(tester)
          .read(readerViewModelProvider(_id))
          .value
          ?.style
          ?.fontSize,
      21,
    );
  });

  testWidgets('reader_settings_revert_within_debounce_does_not_throw', (
    tester,
  ) async {
    final settingsRepo = FakeReaderSettingsRepository();
    await pumpApp(
      tester,
      books: _bookRepo(),
      settings: settingsRepo,
      location: AppRoutes.readerOf(_id),
    );

    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Настройки'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Увеличить шрифт'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byTooltip('Уменьшить шрифт'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(tester.takeException(), isNull);
    expect(
      _container(tester)
          .read(readerViewModelProvider(_id))
          .value
          ?.style
          ?.fontSize,
      18,
    );
  });
}
