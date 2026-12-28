import 'package:flutter/material.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/ui/core/theme/app_dimens.dart';
import 'package:fusionreflow/ui/core/theme/app_icons.dart';
import 'package:fusionreflow/ui/core/widgets/app_icon.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_toc_body.dart';

/// Fullscreen table of contents overlay for narrow screens (`< 840 dp`).
class ReaderTocScreen extends StatelessWidget {
  const new({required this.data, super.key});

  final ReaderTocOverlayData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Material(
      color: data.palette.surface,
      child: Padding(
        padding: EdgeInsets.only(top: data.topInset, bottom: data.bottomInset),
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
                    onPressed: data.onClose,
                    tooltip: l10n.readerTocClose,
                    constraints: const BoxConstraints(
                      minWidth: AppSizes.touchTarget,
                      minHeight: AppSizes.touchTarget,
                    ),
                    icon: AppIcon(
                      AppIcons.chevronLeft,
                      color: data.palette.pageText,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s4),
                  Expanded(
                    child: Text(
                      data.displayTitle(l10n),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: data.palette.pageText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ReaderTocBody(data: data),
          ],
        ),
      ),
    );
  }
}
