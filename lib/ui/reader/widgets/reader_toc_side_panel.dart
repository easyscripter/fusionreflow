import 'package:flow_render/flow_render.dart';
import 'package:flutter/material.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/ui/core/theme/app_dimens.dart';
import 'package:fusionreflow/ui/core/theme/app_icons.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/core/widgets/app_icon.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_toc_list.dart';

/// Width of the side TOC panel on wide screens (`>= 840 dp`).
const double readerTocSidePanelWidth = 320;

/// Side table of contents overlay for wide screens (`>= 840 dp`). Placed over
/// the page so the text does not relayout when opened.
class ReaderTocSidePanel extends StatelessWidget {
  const new({
    required this.bookTitle,
    required this.entries,
    required this.currentSection,
    required this.exactStartPage,
    required this.palette,
    required this.topInset,
    required this.bottomInset,
    required this.onClose,
    required this.onSelectSection,
    super.key,
  });

  final String bookTitle;
  final List<FlowTocEntry> entries;
  final int currentSection;
  final int? Function(int sectionIndex) exactStartPage;
  final ReaderPalette palette;
  final double topInset;
  final double bottomInset;
  final VoidCallback onClose;
  final ValueChanged<int> onSelectSection;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final title = bookTitle.trim().isEmpty ? l10n.libraryUntitled : bookTitle;
    return Row(
      children: [
        SizedBox(
          width: readerTocSidePanelWidth,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: palette.surface,
              border: Border(right: BorderSide(color: palette.outlineVariant)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 16,
                  offset: Offset(4, 0),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: Padding(
                padding: EdgeInsets.only(top: topInset, bottom: bottomInset),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(
                        left: AppSpacing.s16,
                        right: AppSpacing.s4,
                        top: AppSpacing.s8,
                        bottom: AppSpacing.s8,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  l10n.readerToc,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                    color: palette.pageText,
                                  ),
                                ),
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: palette.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: onClose,
                            tooltip: l10n.readerTocClose,
                            constraints: const BoxConstraints(
                              minWidth: AppSizes.touchTarget,
                              minHeight: AppSizes.touchTarget,
                            ),
                            icon: AppIcon(
                              AppIcons.close,
                              color: palette.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: palette.outlineVariant),
                    Expanded(
                      child: ReaderTocList(
                        entries: entries,
                        currentSection: currentSection,
                        exactStartPage: exactStartPage,
                        palette: palette,
                        onSelectSection: onSelectSection,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onClose,
            child: const ColoredBox(color: Color(0x40000000)),
          ),
        ),
      ],
    );
  }
}
