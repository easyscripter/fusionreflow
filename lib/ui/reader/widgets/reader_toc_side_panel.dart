import 'package:flutter/material.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/ui/core/theme/app_dimens.dart';
import 'package:fusionreflow/ui/core/theme/app_icons.dart';
import 'package:fusionreflow/ui/core/widgets/app_icon.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_side_panel_shell.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_toc_body.dart';

/// Width of the side TOC panel on wide screens (`>= 840 dp`).
const double readerTocSidePanelWidth = 320;

/// Side table of contents overlay for wide screens (`>= 840 dp`). Placed over
/// the page so the text does not relayout when opened.
class ReaderTocSidePanel extends StatelessWidget {
  const new({required this.data, super.key});

  final ReaderTocOverlayData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = data.palette;
    final title = data.displayTitle(l10n);
    return Row(
      children: [
        ReaderSidePanelShell(
          width: readerTocSidePanelWidth,
          palette: palette,
          topInset: data.topInset,
          bottomInset: data.bottomInset,
          border: Border(right: BorderSide(color: palette.outlineVariant)),
          shadowOffsetX: 4,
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
                      onPressed: data.onClose,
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
              ReaderTocBody(data: data),
            ],
          ),
        ),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: data.onClose,
            child: const ColoredBox(color: Color(0x40000000)),
          ),
        ),
      ],
    );
  }
}
