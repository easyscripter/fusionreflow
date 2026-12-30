import 'package:flutter/material.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/ui/core/theme/app_dimens.dart';
import 'package:fusionreflow/ui/core/theme/app_icons.dart';
import 'package:fusionreflow/ui/core/widgets/app_icon.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_overlay_data.dart';

/// Header row shared by `ReaderSettingsSheet` and `ReaderSettingsSidePanel`.
class ReaderSettingsHeader extends StatelessWidget {
  const new({required this.data, super.key});

  final ReaderSettingsOverlayData data;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final palette = data.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.s16,
            right: AppSpacing.s4,
            top: AppSpacing.s4,
            bottom: AppSpacing.s4,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.readerSettingsTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: palette.pageText,
                  ),
                ),
              ),
              TextButton(
                onPressed: data.onReset,
                style: TextButton.styleFrom(
                  foregroundColor: palette.accent,
                  minimumSize: const Size(0, AppSizes.touchTarget),
                ),
                child: Text(l10n.readerSettingsReset),
              ),
              IconButton(
                onPressed: data.onClose,
                tooltip: l10n.readerSettingsClose,
                constraints: const BoxConstraints(
                  minWidth: AppSizes.touchTarget,
                  minHeight: AppSizes.touchTarget,
                ),
                icon: AppIcon(AppIcons.close, color: palette.onSurfaceVariant),
              ),
            ],
          ),
        ),
        if (data.isRelayouting)
          LinearProgressIndicator(
            minHeight: 2,
            color: palette.accent,
            backgroundColor: palette.outlineVariant,
          )
        else
          Divider(height: 2, thickness: 1, color: palette.outlineVariant),
      ],
    );
  }
}
