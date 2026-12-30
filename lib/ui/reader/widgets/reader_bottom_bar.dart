import 'package:flutter/material.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/ui/core/theme/app_dimens.dart';
import 'package:fusionreflow/ui/core/theme/app_icons.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/core/widgets/app_icon.dart';
import 'package:fusionreflow/ui/reader/book_page_metrics.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_progress_slider.dart';

/// Bottom overlay bar for the reader: progress slider with drag preview,
/// reading status line, and the Table of Contents / Settings buttons.
class ReaderBottomBar extends StatefulWidget {
  const new({
    required this.pageMetrics,
    required this.currentGlobalPage,
    required this.chapterIndex,
    required this.chapterCount,
    required this.percent,
    required this.isChunk,
    required this.chapterTicks,
    required this.palette,
    required this.bottomInset,
    required this.tocOpen,
    required this.settingsOpen,
    required this.onJumpToPage,
    required this.onOpenToc,
    required this.onOpenSettings,
    super.key,
  });

  final BookPageMetrics pageMetrics;
  final int currentGlobalPage;
  final int chapterIndex;
  final int chapterCount;
  final int percent;
  final bool isChunk;
  final List<double> chapterTicks;
  final ReaderPalette palette;
  final double bottomInset;
  final bool tocOpen;
  final bool settingsOpen;
  final ValueChanged<int> onJumpToPage;
  final VoidCallback onOpenToc;
  final VoidCallback onOpenSettings;

  @override
  State<ReaderBottomBar> createState() => _ReaderBottomBarState();
}

class _ReaderBottomBarState extends State<ReaderBottomBar> {
  int? _previewPage;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final total = widget.pageMetrics.totalPages;
    final shownPage = _previewPage ?? widget.currentGlobalPage;
    final preview = _previewPage;
    final int statusChapter;
    final int statusPercent;
    if (preview != null) {
      final located = widget.pageMetrics.locate(preview);
      statusChapter = located.chapter + 1;
      statusPercent = total <= 1
          ? 0
          : preview >= total
          ? 100
          : (((preview - 1) / (total - 1)) * 100).floor();
    } else {
      statusChapter = widget.chapterIndex + 1;
      statusPercent = widget.percent;
    }
    final statusText = widget.isChunk
        ? l10n.readerControlsStatusPercent(statusPercent)
        : l10n.readerControlsStatus(
            statusChapter,
            widget.chapterCount,
            statusPercent,
          );
    final tocColor = widget.tocOpen
        ? widget.palette.accent
        : widget.palette.pageText;
    final settingsColor = widget.settingsOpen
        ? widget.palette.accent
        : widget.palette.pageText;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: widget.palette.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x18000000),
            blurRadius: 12,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.s16,
          right: AppSpacing.s16,
          top: AppSpacing.s12,
          bottom: widget.bottomInset + AppSpacing.s8,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ReaderProgressSlider(
              currentPage: shownPage,
              totalPages: total,
              isTotalExact: widget.pageMetrics.isExact,
              chapterTicks: widget.chapterTicks,
              palette: widget.palette,
              onPreviewChanged: (page) => setState(() => _previewPage = page),
              onCommit: widget.onJumpToPage,
            ),
            Text(
              statusText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: widget.palette.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.s8),
            Row(
              children: [
                Expanded(
                  child: _buildActionButton(
                    icon: AppIcons.toc,
                    label: l10n.readerToc,
                    color: tocColor,
                    active: widget.tocOpen,
                    onTap: widget.onOpenToc,
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: _buildActionButton(
                    icon: AppIcons.tune,
                    label: l10n.readerSettings,
                    color: settingsColor,
                    active: widget.settingsOpen,
                    onTap: widget.onOpenSettings,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required String icon,
    required String label,
    required Color color,
    required bool active,
    required VoidCallback onTap,
  }) => Material(
    color: active ? widget.palette.accentContainer : Colors.transparent,
    borderRadius: BorderRadius.circular(AppRadius.dialog),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.dialog),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.touchTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s12,
            vertical: AppSpacing.s8,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(icon, size: 20, color: color),
              const SizedBox(width: AppSpacing.s8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
