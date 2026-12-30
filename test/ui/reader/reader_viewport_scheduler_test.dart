import 'dart:ui' show Size;

import 'package:flow_render/flow_render.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/reader/reader_page_metrics.dart';
import 'package:fusionreflow/ui/reader/reader_viewport_scheduler.dart';

void main() {
  const size = Size(390, 700);
  const rotated = Size(800, 390);

  testWidgets('debounces rapid layout changes and dispatches only the last', (
    tester,
  ) async {
    final dispatched = <(Size, FlowStyle)>[];
    final flags = <bool>[];
    final scheduler = ReaderViewportScheduler(
      onDispatch: (s, style) async => dispatched.add((s, style)),
      onRelayoutingChanged: ({required isRelayouting}) =>
          flags.add(isRelayouting),
    );
    addTearDown(scheduler.dispose);

    final s18 = flowStyleOf(ReaderSettings.defaults, 390, ReaderPalette.light);
    final s19 = flowStyleOf(
      const ReaderSettings(fontSize: 19),
      390,
      ReaderPalette.light,
    );
    final s20 = flowStyleOf(
      const ReaderSettings(fontSize: 20),
      390,
      ReaderPalette.light,
    );

    // First call dispatches immediately.
    scheduler.report(size, s18);
    expect(dispatched, hasLength(1));
    await tester.pump();

    // Rapid layout changes are debounced.
    scheduler
      ..report(size, s19)
      ..report(size, s20);
    expect(dispatched, hasLength(1));
    expect(scheduler.isRelayouting, isTrue);

    // Repeated rebuild with the same pending value must not reset the timer.
    await tester.pump(const Duration(milliseconds: 100));
    scheduler.report(size, s20);
    await tester.pump(const Duration(milliseconds: 50));

    expect(dispatched, hasLength(2));
    expect(dispatched.last.$2.fontSize, 20);
    expect(flags, containsAll([true, false]));
  });

  testWidgets('reverting to current layout cancels pending debounce timer', (
    tester,
  ) async {
    final dispatched = <FlowStyle>[];
    final scheduler = ReaderViewportScheduler(
      onDispatch: (_, style) async => dispatched.add(style),
      onRelayoutingChanged: ({required isRelayouting}) {},
    );
    addTearDown(scheduler.dispose);

    final s18 = flowStyleOf(ReaderSettings.defaults, 390, ReaderPalette.light);
    final s19 = flowStyleOf(
      const ReaderSettings(fontSize: 19),
      390,
      ReaderPalette.light,
    );

    scheduler.report(size, s18);
    await tester.pump();
    expect(dispatched, hasLength(1));

    scheduler
      ..report(size, s19)
      ..report(size, s18);
    expect(scheduler.isRelayouting, isFalse);

    await tester.pump(const Duration(milliseconds: 200));
    expect(dispatched, hasLength(1));
  });

  test('flush dispatches pending layout update immediately', () {
    final dispatched = <FlowStyle>[];
    final scheduler = ReaderViewportScheduler(
      debounceDuration: const Duration(seconds: 5),
      onDispatch: (_, style) async => dispatched.add(style),
      onRelayoutingChanged: ({required isRelayouting}) {},
    );
    addTearDown(scheduler.dispose);

    final s18 = flowStyleOf(ReaderSettings.defaults, 390, ReaderPalette.light);
    final s22 = flowStyleOf(
      const ReaderSettings(fontSize: 22),
      390,
      ReaderPalette.light,
    );

    scheduler
      ..report(size, s18)
      ..report(size, s22);
    expect(dispatched, hasLength(1));

    scheduler.flush();
    expect(dispatched, hasLength(2));
    expect(dispatched.last.fontSize, 22);
  });

  test('theme-only change and resize dispatch immediately', () {
    final dispatched = <(Size, FlowStyle)>[];
    final scheduler = ReaderViewportScheduler(
      debounceDuration: const Duration(seconds: 5),
      onDispatch: (s, style) async => dispatched.add((s, style)),
      onRelayoutingChanged: ({required isRelayouting}) {},
    );
    addTearDown(scheduler.dispose);

    final light = flowStyleOf(
      ReaderSettings.defaults,
      390,
      ReaderPalette.light,
    );
    final sepia = flowStyleOf(
      const ReaderSettings(theme: ReaderTheme.sepia),
      390,
      ReaderPalette.sepia,
    );
    final wide = flowStyleOf(
      const ReaderSettings(theme: ReaderTheme.sepia),
      800,
      ReaderPalette.sepia,
    );

    scheduler
      ..report(size, light)
      ..report(size, sepia)
      ..report(rotated, wide);
    expect(dispatched, hasLength(3));
    expect(dispatched[1].$2.textColor, ReaderPalette.sepia.pageText);
    expect(dispatched[2].$1, rotated);
  });
}
