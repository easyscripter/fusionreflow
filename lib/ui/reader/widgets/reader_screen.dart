import 'dart:async';
import 'dart:math' as math;

import 'package:flow_render/flow_render.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fusionreflow/data/repositories/book_exceptions.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/routing/app_routes.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/reader/reader_layout_snapshot.dart';
import 'package:fusionreflow/ui/reader/reader_page_metrics.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_state.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_view_model.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_bottom_bar.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_footer.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_header.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_loading_view.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_message_view.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_page_turner.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_toc_screen.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_toc_side_panel.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_top_bar.dart';
import 'package:fusionreflow/utils/window_size_class.dart';
import 'package:go_router/go_router.dart';

const double _minEdgeGestureExclusion = 20;

/// The reading screen of book [bookId]: page, header, footer, overlay
/// controls, and table of contents; system bars are hidden while reading.
class ReaderScreen extends ConsumerStatefulWidget {
  const new({required this.bookId, super.key});

  final String bookId;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  Size? _requestedSize;
  FlowStyle? _requestedStyle;
  bool _controlsVisible = false;
  bool _tocOpen = false;

  @override
  void initState() {
    super.initState();
    _syncSystemUi();
  }

  @override
  void dispose() {
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  void _syncSystemUi() {
    final mode = _controlsVisible || _tocOpen
        ? SystemUiMode.edgeToEdge
        : SystemUiMode.immersiveSticky;
    unawaited(SystemChrome.setEnabledSystemUIMode(mode));
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    _syncSystemUi();
  }

  void _setTocOpen({required bool open}) {
    setState(() => _tocOpen = open);
    _syncSystemUi();
  }

  void _selectSection(int sectionIndex) {
    setState(() {
      _tocOpen = false;
      _controlsVisible = false;
    });
    _syncSystemUi();
    unawaited(
      ref
          .read(readerViewModelProvider(widget.bookId).notifier)
          .jumpToSection(sectionIndex),
    );
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.library);
    }
  }

  void _handlePop(bool didPop) {
    if (didPop) return;
    if (_tocOpen) {
      _setTocOpen(open: false);
    } else if (_controlsVisible) {
      _toggleControls();
    }
  }

  /// Tells the view model the size of the page text, once per change.
  void _reportViewport(Size size, FlowStyle style) {
    if (size == _requestedSize && style == _requestedStyle) return;
    _requestedSize = size;
    _requestedStyle = style;
    final model = readerViewModelProvider(widget.bookId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(readerLayoutSnapshotProvider.notifier).update(size, style);
      unawaited(ref.read(model.notifier).setViewport(size, style));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = Theme.of(context).brightness == Brightness.dark
        ? ReaderPalette.dark
        : ReaderPalette.light;
    final provider = readerViewModelProvider(widget.bookId);
    final media = MediaQuery.of(context);
    final topInset = readerTopInsetOf(media);
    final bottomInset = math.max(
      media.padding.bottom,
      media.viewPadding.bottom,
    );
    final edgeGestureExclusion = math.max(
      _minEdgeGestureExclusion,
      math.max(media.systemGestureInsets.left, media.systemGestureInsets.right),
    );
    ref.listen(provider.select((s) => s.value?.saveFailures ?? 0), (
      before,
      after,
    ) {
      if (after > (before ?? 0)) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.readerSavePositionFailed)));
      }
    });
    return PopScope(
      canPop: !_tocOpen && !_controlsVisible,
      onPopInvokedWithResult: (didPop, _) => _handlePop(didPop),
      child: Scaffold(
        backgroundColor: palette.pageBackground,
        body: ref
            .watch(provider)
            .when(
              loading: () => ReaderLoadingView(palette: palette),
              error: (error, _) => ReaderMessageView(
                message: error is BookNotFoundException
                    ? l10n.readerBookNotFound
                    : l10n.readerOpenFailed,
                palette: palette,
                onBack: _back,
              ),
              data: (state) => _page(
                context,
                state,
                palette,
                topInset,
                bottomInset,
                edgeGestureExclusion,
              ),
            ),
      ),
    );
  }

  Widget _page(
    BuildContext context,
    ReaderState state,
    ReaderPalette palette,
    double topInset,
    double bottomInset,
    double edgeGestureExclusion,
  ) {
    final l10n = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final metrics = ReaderPageMetrics.of(constraints.maxWidth);
        final style = metrics.style(palette);
        final isWide =
            windowSizeClassOf(constraints.maxWidth) == WindowSizeClass.expanded;
        _reportViewport(
          readerViewportOf(
            Size(constraints.maxWidth, constraints.maxHeight),
            topInset,
          ),
          style,
        );
        final page = state.currentPage;
        if (page == null) return ReaderLoadingView(palette: palette);
        final title = state.chapterTitle;
        final chunk = state.book.sections[state.chapterIndex].chunk;
        final pageLabel = state.isTotalExact
            ? l10n.readerPageOf(state.globalPage, state.totalPages)
            : l10n.readerPageOfApprox(state.globalPage, state.totalPages);
        return Stack(
          fit: StackFit.expand,
          children: [
            Column(
              children: [
                ReaderHeader(
                  title: title,
                  color: palette.onSurfaceVariant,
                  topInset: topInset,
                ),
                Expanded(
                  child: ReaderPageTurner(
                    current: page,
                    previous: state.previousPage,
                    next: state.nextPage,
                    style: style,
                    controlsOpen: _controlsVisible,
                    edgeGestureExclusion: edgeGestureExclusion,
                    onCenterTap: _toggleControls,
                    onTurn: (delta) => unawaited(
                      ref
                          .read(readerViewModelProvider(widget.bookId).notifier)
                          .showPage(delta),
                    ),
                  ),
                ),
                ReaderFooter(
                  chapter: chunk
                      ? null
                      : l10n.readerChapterOf(
                          state.chapterIndex + 1,
                          state.chapterCount,
                        ),
                  page: pageLabel,
                  percent: l10n.readerPercent(state.percent),
                  color: palette.onSurfaceVariant,
                ),
              ],
            ),
            if (_controlsVisible && !(isWide && _tocOpen)) ...[
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: ReaderTopBar(
                  title: state.book.title,
                  chapterTitle: title,
                  palette: palette,
                  topInset: topInset,
                  onBack: _back,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ReaderBottomBar(
                  pageMetrics: state.pageMetrics,
                  currentGlobalPage: state.globalPage,
                  chapterIndex: state.chapterIndex,
                  chapterCount: state.chapterCount,
                  percent: state.percent,
                  isChunk: chunk,
                  chapterTicks: state.sliderChapterTicks,
                  palette: palette,
                  bottomInset: bottomInset,
                  tocOpen: _tocOpen,
                  onJumpToPage: (target) => unawaited(
                    ref
                        .read(readerViewModelProvider(widget.bookId).notifier)
                        .jumpToGlobalPage(target),
                  ),
                  onOpenToc: () => _setTocOpen(open: true),
                ),
              ),
            ],
            if (_tocOpen)
              if (isWide)
                Positioned.fill(
                  child: ReaderTocSidePanel(
                    bookTitle: state.book.title,
                    entries: state.book.toc,
                    currentSection: state.chapterIndex,
                    exactStartPage: state.sectionExactStartPage,
                    palette: palette,
                    topInset: topInset,
                    bottomInset: bottomInset,
                    onClose: () => _setTocOpen(open: false),
                    onSelectSection: _selectSection,
                  ),
                )
              else
                Positioned.fill(
                  child: ReaderTocScreen(
                    bookTitle: state.book.title,
                    entries: state.book.toc,
                    currentSection: state.chapterIndex,
                    exactStartPage: state.sectionExactStartPage,
                    palette: palette,
                    topInset: topInset,
                    bottomInset: bottomInset,
                    onClose: () => _setTocOpen(open: false),
                    onSelectSection: _selectSection,
                  ),
                ),
          ],
        );
      },
    );
  }
}
