import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fusionreflow/data/repositories/book_exceptions.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/routing/app_routes.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/reader/reader_layout_snapshot.dart';
import 'package:fusionreflow/ui/reader/reader_page_metrics.dart';
import 'package:fusionreflow/ui/reader/reader_viewport_scheduler.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_settings_view_model.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_state.dart';
import 'package:fusionreflow/ui/reader/view_models/reader_view_model.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_bottom_bar.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_footer.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_header.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_loading_view.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_message_view.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_page_turner.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_overlay_data.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_sheet.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_side_panel.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_toc_body.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_toc_screen.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_toc_side_panel.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_top_bar.dart';
import 'package:fusionreflow/utils/window_size_class.dart';
import 'package:go_router/go_router.dart';

const double _minEdgeGestureExclusion = 20;

/// The reading screen of book [bookId]: page, header, footer, overlay
/// controls, table of contents, and reading settings; system bars are hidden
/// while reading.
class ReaderScreen extends ConsumerStatefulWidget {
  const new({required this.bookId, super.key});

  final String bookId;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  // Late because the callbacks capture `ref`, `widget.bookId`, and `mounted`.
  late final ReaderViewportScheduler _viewportScheduler =
      ReaderViewportScheduler(
        onDispatch: (size, style) {
          ref.read(readerLayoutSnapshotProvider.notifier).update(size, style);
          return ref
              .read(readerViewModelProvider(widget.bookId).notifier)
              .setViewport(size, style);
        },
        onRelayoutingChanged: ({required isRelayouting}) {
          if (mounted) setState(() => _isRelayouting = isRelayouting);
        },
      );
  bool? _lastPaletteIsDark;
  bool _isRelayouting = false;
  bool _controlsVisible = false;
  bool _tocOpen = false;
  bool _settingsOpen = false;

  @override
  void initState() {
    super.initState();
    _syncSystemUi();
  }

  @override
  void dispose() {
    _viewportScheduler.dispose();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  void _syncSystemUi({bool? isDark}) {
    final mode = _controlsVisible || _tocOpen || _settingsOpen
        ? SystemUiMode.edgeToEdge
        : SystemUiMode.immersiveSticky;
    unawaited(SystemChrome.setEnabledSystemUIMode(mode));
    final resolvedIsDark = isDark ?? _lastPaletteIsDark;
    if (resolvedIsDark != null) _syncOverlayStyle(resolvedIsDark);
  }

  void _syncOverlayStyle(bool isDark) {
    _lastPaletteIsDark = isDark;
    final iconBrightness = isDark ? Brightness.light : Brightness.dark;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarIconBrightness: iconBrightness,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarIconBrightness: iconBrightness,
      ),
    );
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    _syncSystemUi();
  }

  void _setTocOpen({required bool open}) {
    if (open) _viewportScheduler.flush();
    setState(() {
      _tocOpen = open;
      if (open) _settingsOpen = false;
    });
    _syncSystemUi();
  }

  void _setSettingsOpen({required bool open}) {
    if (!open) _viewportScheduler.flush();
    setState(() {
      _settingsOpen = open;
      if (open) _tocOpen = false;
    });
    _syncSystemUi();
  }

  void _selectSection(int sectionIndex) {
    setState(() {
      _tocOpen = false;
      _settingsOpen = false;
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
    if (_settingsOpen) {
      _setSettingsOpen(open: false);
    } else if (_tocOpen) {
      _setTocOpen(open: false);
    } else if (_controlsVisible) {
      _toggleControls();
    }
  }

  void _runSettingUpdate(Future<void> Function() action) {
    final l10n = AppLocalizations.of(context);
    unawaited(
      action().catchError((Object _) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(l10n.readerSettingsSaveFailed)),
          );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final systemBrightness = Theme.of(context).brightness;
    final settings =
        ref.watch(readerSettingsViewModelProvider).value ??
        ReaderSettings.defaults;
    final palette = ReaderPalette.resolve(settings.theme, systemBrightness);
    if (_lastPaletteIsDark != palette.isDark) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncOverlayStyle(palette.isDark);
      });
    }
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
      canPop: !_settingsOpen && !_tocOpen && !_controlsVisible,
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
                settings,
                palette,
                systemBrightness,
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
    ReaderSettings settings,
    ReaderPalette palette,
    Brightness systemBrightness,
    double topInset,
    double bottomInset,
    double edgeGestureExclusion,
  ) {
    final l10n = AppLocalizations.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final style = flowStyleOf(settings, constraints.maxWidth, palette);
        final isWide =
            windowSizeClassOf(constraints.maxWidth) == WindowSizeClass.expanded;
        _viewportScheduler.report(
          readerViewportOf(
            Size(constraints.maxWidth, constraints.maxHeight),
            topInset,
          ),
          style,
          scheduleImmediate: (cb) =>
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) cb();
              }),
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
            if (_controlsVisible && !(isWide && (_tocOpen || _settingsOpen)))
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
            if (_controlsVisible && !_settingsOpen && !(isWide && _tocOpen))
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
                  settingsOpen: _settingsOpen,
                  onJumpToPage: (target) => unawaited(
                    ref
                        .read(readerViewModelProvider(widget.bookId).notifier)
                        .jumpToGlobalPage(target),
                  ),
                  onOpenToc: () => _setTocOpen(open: true),
                  onOpenSettings: () => _setSettingsOpen(open: true),
                ),
              ),
            if (_tocOpen)
              Positioned.fill(
                child: _buildTocOverlay(
                  isWide: isWide,
                  data: ReaderTocOverlayData(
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
              ),
            if (_settingsOpen)
              Positioned.fill(
                child: _buildSettingsOverlay(
                  isWide: isWide,
                  data: _settingsOverlayData(
                    settings: settings,
                    palette: palette,
                    systemBrightness: systemBrightness,
                    topInset: topInset,
                    bottomInset: bottomInset,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  ReaderSettingsOverlayData _settingsOverlayData({
    required ReaderSettings settings,
    required ReaderPalette palette,
    required Brightness systemBrightness,
    required double topInset,
    required double bottomInset,
  }) {
    final settingsVm = ref.read(readerSettingsViewModelProvider.notifier);
    return ReaderSettingsOverlayData(
      settings: settings,
      palette: palette,
      systemBrightness: systemBrightness,
      topInset: topInset,
      bottomInset: bottomInset,
      onClose: () => _setSettingsOpen(open: false),
      onReset: () => _runSettingUpdate(settingsVm.reset),
      onThemeChanged: (v) => _runSettingUpdate(() => settingsVm.setTheme(v)),
      onFontChanged: (v) => _runSettingUpdate(() => settingsVm.setFont(v)),
      onFontSizeStep: (d) =>
          _runSettingUpdate(() => settingsVm.stepFontSize(d)),
      onLineHeightStep: (d) =>
          _runSettingUpdate(() => settingsVm.stepLineHeight(d)),
      onMarginChanged: (v) => _runSettingUpdate(() => settingsVm.setMargin(v)),
      onJustifyChanged: (v) =>
          _runSettingUpdate(() => settingsVm.setJustify(justify: v)),
      onHyphenateChanged: (v) =>
          _runSettingUpdate(() => settingsVm.setHyphenate(hyphenate: v)),
      isRelayouting: _isRelayouting,
    );
  }

  Widget _buildTocOverlay({
    required bool isWide,
    required ReaderTocOverlayData data,
  }) => isWide ? ReaderTocSidePanel(data: data) : ReaderTocScreen(data: data);

  Widget _buildSettingsOverlay({
    required bool isWide,
    required ReaderSettingsOverlayData data,
  }) => isWide
      ? ReaderSettingsSidePanel(data: data)
      : ReaderSettingsSheet(data: data);
}
