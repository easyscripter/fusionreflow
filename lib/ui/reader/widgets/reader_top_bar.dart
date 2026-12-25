import 'package:flutter/material.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/ui/core/theme/app_dimens.dart';
import 'package:fusionreflow/ui/core/theme/app_icons.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/core/widgets/app_icon.dart';

/// Top overlay bar for the reader: back to library, book title, and current
/// chapter subtitle.
class ReaderTopBar extends StatelessWidget {
  const new({
    required this.title,
    required this.chapterTitle,
    required this.palette,
    required this.topInset,
    required this.onBack,
    super.key,
  });

  final String title;
  final String? chapterTitle;
  final ReaderPalette palette;
  final double topInset;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final bookTitle = title.trim().isEmpty ? l10n.libraryUntitled : title;
    final subtitle = chapterTitle?.trim();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.only(
          top: topInset,
          left: AppSpacing.s4,
          right: AppSpacing.s16,
          bottom: AppSpacing.s8,
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: onBack,
              tooltip: l10n.readerBackToLibrary,
              constraints: const BoxConstraints(
                minWidth: AppSizes.touchTarget,
                minHeight: AppSizes.touchTarget,
              ),
              icon: AppIcon(AppIcons.chevronLeft, color: palette.pageText),
            ),
            const SizedBox(width: AppSpacing.s4),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bookTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: palette.pageText,
                    ),
                  ),
                  if (subtitle != null && subtitle.isNotEmpty)
                    Text(
                      subtitle,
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
          ],
        ),
      ),
    );
  }
}
