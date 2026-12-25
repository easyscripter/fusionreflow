import 'package:flow_render/flow_render.dart';
import 'package:flutter/material.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/ui/core/theme/app_dimens.dart';
import 'package:fusionreflow/ui/core/theme/app_icons.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/core/widgets/app_icon.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_toc_list.dart';

/// Fullscreen table of contents overlay for narrow screens (`< 840 dp`).
class ReaderTocScreen extends StatelessWidget {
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
    return Material(
      color: palette.surface,
      child: Padding(
        padding: EdgeInsets.only(top: topInset, bottom: bottomInset),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s4,
                vertical: AppSpacing.s4,
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: onClose,
                    tooltip: l10n.readerTocClose,
                    constraints: const BoxConstraints(
                      minWidth: AppSizes.touchTarget,
                      minHeight: AppSizes.touchTarget,
                    ),
                    icon: AppIcon(
                      AppIcons.chevronLeft,
                      color: palette.pageText,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s4),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: palette.pageText,
                      ),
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
    );
  }
}
