import 'package:flow_render/flow_render.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_toc_list.dart';

void main() {
  testWidgets('chevron_toggles_branch_and_row_tap_selects_section', (
    tester,
  ) async {
    int? selected;
    const entries = [
      FlowTocEntry(title: 'Часть 1', level: 1, sectionIndex: 0),
      FlowTocEntry(title: 'Глава 1', level: 2, sectionIndex: 1),
      FlowTocEntry(title: 'Часть 2', level: 1, sectionIndex: 2),
      FlowTocEntry(title: 'Глава 2', level: 2, sectionIndex: 3),
    ];

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ru'),
        home: Scaffold(
          body: ReaderTocList(
            entries: entries,
            currentSection: 1,
            exactStartPage: (i) => i + 1,
            palette: ReaderPalette.light,
            onSelectSection: (i) => selected = i,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Active branch (Part 1) is expanded; Part 2 is collapsed.
    expect(find.text('Глава 1'), findsOneWidget);
    expect(find.text('Глава 2'), findsNothing);

    // Tap chevron of Part 2 to expand it.
    await tester.tap(find.byTooltip('Развернуть раздел'));
    await tester.pumpAndSettle();
    expect(find.text('Глава 2'), findsOneWidget);

    // Tap chevron of Part 1 to collapse it.
    await tester.tap(find.byTooltip('Свернуть раздел').first);
    await tester.pumpAndSettle();
    expect(find.text('Глава 1'), findsNothing);

    // Tap row title to select section.
    await tester.tap(find.text('Глава 2'));
    await tester.pumpAndSettle();
    expect(selected, 3);
  });
}
