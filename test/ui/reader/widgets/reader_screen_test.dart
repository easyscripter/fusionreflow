import 'dart:async';

import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flow_render/flow_render.dart';
import 'package:flow_render/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/data/repositories/book_exceptions.dart';
import 'package:fusionreflow/domain/models/reading_position.dart';
import 'package:fusionreflow/routing/app_routes.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_state.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_view_model.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_bottom_bar.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_page_turner.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_screen.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_toc_screen.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_toc_side_panel.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_top_bar.dart';
import 'package:go_router/go_router.dart';

import '../../../helpers/book_entry.dart';
import '../../../helpers/fake_book_repository.dart';
import '../../../helpers/pump_app.dart';
import '../../../helpers/reader_fixtures.dart';

const _id = 'b1';

FakeBookRepository _repo() =>
    FakeBookRepository([bookEntry(id: _id)])..opened[_id] = threeChapters();

Future<void> _open(
  WidgetTester tester,
  FakeBookRepository repo, {
  Size size = const Size(390, 844),
}) =>
    pumpApp(tester, books: repo, size: size, location: AppRoutes.readerOf(_id));

Finder _footerPage() => find.textContaining(RegExp(r'^\d+ из \d+$'));

String _pageLabel(WidgetTester tester) =>
    tester.widget<Text>(_footerPage()).data!;

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(ReaderScreen)));

void main() {
  testWidgets('shows_loading_then_page', (tester) async {
    final repo = _repo()..openGate = Completer<void>();
    await pumpApp(
      tester,
      books: repo,
      location: AppRoutes.readerOf(_id),
      settle: false,
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Глава 1 из 3'), findsNothing);

    repo.openGate!.complete();
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Первая'), findsOneWidget);
    expect(find.text('Глава 1 из 3'), findsOneWidget);
    expect(_pageLabel(tester), startsWith('1 из '));
    expect(find.text('0%'), findsOneWidget);
    expect(find.byType(ReaderPageTurner), findsOneWidget);
  });

  testWidgets('tap_right_and_left_turn_pages', (tester) async {
    final repo = _repo();
    await _open(tester, repo);
    final size = tester.view.physicalSize;

    await tester.tapAt(Offset(size.width * 0.9, 400));
    await tester.pumpAndSettle();
    expect(_pageLabel(tester), startsWith('2 из '));
    expect(repo.saved, hasLength(1));

    await tester.tapAt(Offset(size.width * 0.5, 400));
    await tester.pumpAndSettle();
    expect(_pageLabel(tester), startsWith('2 из '));
    // Close controls overlay before turning back via the left tap zone.
    await tester.tapAt(Offset(size.width * 0.5, 400));
    await tester.pumpAndSettle();

    await tester.tapAt(Offset(size.width * 0.1, 400));
    await tester.pumpAndSettle();
    expect(_pageLabel(tester), startsWith('1 из '));
    expect(repo.saved, hasLength(2));

    // The first page of the book: a tap on the left does nothing.
    await tester.tapAt(Offset(size.width * 0.1, 400));
    await tester.pumpAndSettle();
    expect(_pageLabel(tester), startsWith('1 из '));
    expect(repo.saved, hasLength(2));
  });

  testWidgets('swipe_turns_page', (tester) async {
    await _open(tester, _repo());

    await tester.fling(
      find.byType(ReaderPageTurner),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(_pageLabel(tester), startsWith('2 из '));

    // A short drag springs back.
    await tester.drag(find.byType(ReaderPageTurner), const Offset(-40, 0));
    await tester.pumpAndSettle();
    expect(_pageLabel(tester), startsWith('2 из '));

    // A swipe right goes back; a swipe right on the first page does not.
    await tester.fling(
      find.byType(ReaderPageTurner),
      const Offset(300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(_pageLabel(tester), startsWith('1 из '));
    await tester.fling(
      find.byType(ReaderPageTurner),
      const Offset(300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(_pageLabel(tester), startsWith('1 из '));
  });

  testWidgets('drag past the half turns the page without a fling', (
    tester,
  ) async {
    await _open(tester, _repo());

    final gesture = await tester.startGesture(const Offset(300, 400));
    await gesture.moveBy(const Offset(-100, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-100, 0));
    await tester.pump();
    expect(find.byType(ReaderPageTurner), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();

    expect(_pageLabel(tester), startsWith('2 из '));
  });

  testWidgets('book_not_found_and_corrupt', (tester) async {
    await _open(tester, FakeBookRepository([bookEntry(id: _id)]));
    expect(find.text('Книга не найдена'), findsOneWidget);
    expect(find.text('Назад'), findsOneWidget);

    await tester.tap(find.text('Назад'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('library_screen')), findsOneWidget);
  });

  testWidgets('corrupt book says it cannot be opened', (tester) async {
    final repo = _repo()..openError = const BookFormatException('bad');
    await _open(tester, repo);

    expect(find.text('Не удалось открыть книгу'), findsOneWidget);
    expect(find.text('Назад'), findsOneWidget);
  });

  testWidgets('hides_system_ui', (tester) async {
    final modes = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
          modes.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await _open(tester, _repo());
    expect(modes, ['SystemUiMode.immersiveSticky']);

    await tester.pumpWidget(const SizedBox());
    expect(modes, ['SystemUiMode.immersiveSticky', 'SystemUiMode.edgeToEdge']);
  });

  testWidgets('rotation_relayouts', (tester) async {
    final repo = _repo();
    await _open(tester, repo);
    final model = readerViewModelProvider(_id);
    expect(_container(tester).read(model).requireValue.viewport?.width, 390);
    final saved = repo.saved.length;

    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();

    final viewport = _container(tester).read(model).requireValue.viewport;
    expect(viewport?.width, 844);
    expect(viewport?.height, 390 - 64 - 66);
    expect(repo.saved, hasLength(saved));
  });

  testWidgets('save failure shows a snack bar', (tester) async {
    final repository = _repo()..saveError = Exception('disk');
    await _open(tester, repository);

    await tester.tapAt(const Offset(370, 400));
    await tester.pumpAndSettle();

    expect(find.text('Не удалось сохранить место чтения'), findsOneWidget);
    expect(_pageLabel(tester), startsWith('2 из '));
  });

  testWidgets('dark theme gives the dark page palette', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await _open(tester, _repo());

    final scaffold = tester.widget<Scaffold>(
      find.descendant(
        of: find.byType(ReaderScreen),
        matching: find.byType(Scaffold),
      ),
    );
    expect(scaffold.backgroundColor, ReaderPalette.dark.pageBackground);
  });

  testWidgets('a chunk of 200 blocks hides the chapter label', (tester) async {
    final chunks = FakeBookRepository([bookEntry(id: _id)])
      ..opened[_id] = FlowBook('B', [
        FlowSection([para(5)], chunk: true),
        FlowSection([para(5)], chunk: true),
      ]);
    await _open(tester, chunks);

    expect(find.textContaining('Глава '), findsNothing);
    expect(_footerPage(), findsOneWidget);
  });

  testWidgets('an untitled preface keeps the chapter label', (tester) async {
    final repository = FakeBookRepository([
      bookEntry(
        id: _id,
        position: const ReadingPosition(chapter: 2, offset: 0),
      ),
    ])..opened[_id] = threeChapters();
    await _open(tester, repository);

    expect(find.text('Глава 3 из 3'), findsOneWidget);
  });

  testWidgets('screen readers turn pages by scrolling', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, _repo());

    tester.semantics.scrollLeft(
      scrollable: find.semantics.byAction(SemanticsAction.scrollLeft),
    );
    await tester.pumpAndSettle();
    expect(_pageLabel(tester), startsWith('2 из '));
    tester.semantics.scrollRight(
      scrollable: find.semantics.byAction(SemanticsAction.scrollRight),
    );
    await tester.pumpAndSettle();
    expect(_pageLabel(tester), startsWith('1 из '));
    semantics.dispose();
  });

  testWidgets('a drag does not rebuild the shown page', (tester) async {
    await _open(tester, _repo());
    final state = tester.state(find.byType(FlowPageView));

    final gesture = await tester.startGesture(const Offset(300, 400));
    await gesture.moveBy(const Offset(-60, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-60, 0));
    await tester.pump();

    expect(find.byType(FlowPageView), findsNWidgets(2));
    expect(tester.stateList(find.byType(FlowPageView)), contains(state));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('last page shows 100 percent', (tester) async {
    final repository = FakeBookRepository([
      bookEntry(
        id: _id,
        position: const ReadingPosition(chapter: 2, offset: 100000),
      ),
    ])..opened[_id] = threeChapters();
    await _open(tester, repository);

    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('rotation after tap paging keeps the first line of the page', (
    tester,
  ) async {
    await _open(tester, _repo());
    final model = readerViewModelProvider(_id);
    for (var i = 0; i < 3; i++) {
      await tester.tapAt(const Offset(370, 400));
      await tester.pumpAndSettle();
    }
    final before = _container(tester).read(model).requireValue;
    final start = before.currentPage!.start;
    expect(before.position.offset, start);

    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();

    final after = _container(tester).read(model).requireValue;
    expect(after.currentPage!.contains(start), isTrue);
    expect(after.position.offset, start);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();

    final back = _container(tester).read(model).requireValue;
    expect(back.currentPage!.start, start);
    expect(back.position.offset, start);
  });

  testWidgets('header stays below a display cutout', (tester) async {
    tester.view
      ..padding = const FakeViewPadding(top: 90)
      ..viewPadding = const FakeViewPadding(top: 90);
    addTearDown(tester.view.reset);
    await _open(tester, _repo());

    final title = tester.getTopLeft(find.text('Первая'));
    expect(title.dy, greaterThanOrEqualTo(90));
    final viewport = _container(tester)
        .read(readerViewModelProvider(_id))
        .requireValue
        .viewport;
    // 98 (inset + 8) + 34 for the title line, instead of the plain 64.
    expect(viewport?.height, 844 - 132 - 66);
  });

  testWidgets('side cutout in landscape does not push the header down', (
    tester,
  ) async {
    tester.view.displayFeatures = const [
      DisplayFeature(
        bounds: Rect.fromLTWH(0, 150, 40, 40),
        type: DisplayFeatureType.cutout,
        state: DisplayFeatureState.unknown,
      ),
    ];
    addTearDown(tester.view.reset);
    await _open(tester, _repo(), size: const Size(844, 390));

    expect(tester.getTopLeft(find.text('Первая')).dy, lessThan(40));
  });

  testWidgets('page number is centered whatever the side labels are', (
    tester,
  ) async {
    await _open(tester, _repo());

    expect(tester.getCenter(_footerPage()).dx, closeTo(195, 0.5));
  });

  FlowBook bookWithToc() => FlowBook(
    'Книга с оглавлением',
    [
      FlowSection([for (var i = 0; i < 6; i++) para(40)], title: 'Глава 1'),
      FlowSection([for (var i = 0; i < 6; i++) para(40)], title: 'Глава 2'),
      FlowSection([for (var i = 0; i < 6; i++) para(40)], title: 'Глава 3'),
    ],
    toc: const [
      FlowTocEntry(title: 'Глава 1', level: 1, sectionIndex: 0),
      FlowTocEntry(title: 'Глава 2', level: 1, sectionIndex: 1),
      FlowTocEntry(title: 'Глава 3', level: 1, sectionIndex: 2),
    ],
  );

  testWidgets('center_tap_toggles_controls_and_system_ui', (tester) async {
    final modes = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
          modes.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await _open(tester, _repo());
    expect(find.byType(ReaderTopBar), findsNothing);
    expect(find.byType(ReaderBottomBar), findsNothing);
    expect(modes, ['SystemUiMode.immersiveSticky']);

    final before = _pageLabel(tester);
    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();

    expect(find.byType(ReaderTopBar), findsOneWidget);
    expect(find.byType(ReaderBottomBar), findsOneWidget);
    expect(modes.last, 'SystemUiMode.edgeToEdge');
    expect(_pageLabel(tester), before);

    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();

    expect(find.byType(ReaderTopBar), findsNothing);
    expect(find.byType(ReaderBottomBar), findsNothing);
    expect(modes.last, 'SystemUiMode.immersiveSticky');
    expect(_pageLabel(tester), before);
  });

  testWidgets('edge_tap_closes_controls_instead_of_turning_page', (
    tester,
  ) async {
    await _open(tester, _repo());
    final before = _pageLabel(tester);

    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderTopBar), findsOneWidget);

    await tester.tapAt(const Offset(360, 400));
    await tester.pumpAndSettle();

    expect(find.byType(ReaderTopBar), findsNothing);
    expect(_pageLabel(tester), before);
  });

  testWidgets('edge_drag_does_not_turn_page', (tester) async {
    await _open(tester, _repo());
    final before = _pageLabel(tester);

    // Drag starting inside the 20 dp left edge zone is ignored.
    final edgeGesture = await tester.startGesture(const Offset(8, 400));
    await edgeGesture.moveBy(const Offset(200, 0));
    await edgeGesture.up();
    await tester.pumpAndSettle();
    expect(_pageLabel(tester), before);

    final rightEdge = await tester.startGesture(const Offset(382, 400));
    await rightEdge.moveBy(const Offset(-200, 0));
    await rightEdge.up();
    await tester.pumpAndSettle();
    expect(_pageLabel(tester), before);

    // Drag starting from center turns the page.
    final centerGesture = await tester.startGesture(const Offset(195, 400));
    await centerGesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    await centerGesture.moveBy(const Offset(-100, 0));
    await tester.pump();
    await centerGesture.up();
    await tester.pumpAndSettle();
    expect(_pageLabel(tester), isNot(before));
  });

  testWidgets('slider_previews_on_drag_and_jumps_on_release', (tester) async {
    final repo = FakeBookRepository([bookEntry(id: _id)])
      ..opened[_id] = bookWithToc();
    await _open(tester, repo);

    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();
    final savedBefore = repo.saved.length;

    final slider = find.byType(Slider);
    final box = tester.getRect(slider);
    final gesture = await tester.startGesture(box.centerLeft);
    await gesture.moveTo(box.centerRight);
    await tester.pump();

    expect(repo.saved, hasLength(savedBefore));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(repo.saved.length, greaterThan(savedBefore));
  });

  testWidgets('toc_opens_fullscreen_on_phone_and_jumps_to_chapter', (
    tester,
  ) async {
    final repo = FakeBookRepository([bookEntry(id: _id)])
      ..opened[_id] = bookWithToc();
    await _open(tester, repo);

    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Оглавление'));
    await tester.pumpAndSettle();

    expect(find.byType(ReaderTocScreen), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(ReaderTocScreen),
        matching: find.text('Глава 3'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ReaderTocScreen), findsNothing);
    expect(find.byType(ReaderTopBar), findsNothing);
    expect(find.text('Глава 3 из 3'), findsOneWidget);
  });

  testWidgets('toc_opens_side_panel_on_wide_tablet_without_relayout', (
    tester,
  ) async {
    final repo = FakeBookRepository([bookEntry(id: _id)])
      ..opened[_id] = bookWithToc();
    await _open(tester, repo, size: const Size(1180, 820));
    final model = readerViewModelProvider(_id);
    final viewportBefore = _container(tester).read(model).requireValue.viewport;

    await tester.tapAt(const Offset(590, 410));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Оглавление'));
    await tester.pumpAndSettle();

    expect(find.byType(ReaderTocSidePanel), findsOneWidget);
    expect(tester.getSize(find.byType(ReaderTocSidePanel)).width, 1180);
    expect(
      _container(tester).read(model).requireValue.viewport,
      viewportBefore,
    );
  });

  testWidgets('toc_empty_state_shown_when_no_toc', (tester) async {
    await _open(tester, _repo());
    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Оглавление'));
    await tester.pumpAndSettle();

    expect(find.text('В этой книге нет оглавления'), findsOneWidget);
  });

  testWidgets('back_button_closes_toc_then_controls_then_pops', (tester) async {
    final repo = _repo();
    await pumpApp(tester, books: repo);
    final libraryElement = tester.element(
      find.byKey(const Key('library_screen')),
    );
    unawaited(GoRouter.of(libraryElement).push(AppRoutes.readerOf(_id)));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsOneWidget);

    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Оглавление'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderTocScreen), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ReaderTocScreen), findsNothing);
    expect(find.byType(ReaderTopBar), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ReaderTopBar), findsNothing);
    expect(find.byType(ReaderScreen), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ReaderScreen), findsNothing);
  });

  testWidgets('top_bar_back_exits_reader_directly', (tester) async {
    await _open(tester, _repo());

    await tester.tapAt(const Offset(195, 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Назад в библиотеку'));
    await tester.pumpAndSettle();

    expect(find.byType(ReaderScreen), findsNothing);
  });
}
