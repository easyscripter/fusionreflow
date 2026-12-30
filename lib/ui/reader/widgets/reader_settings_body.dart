import 'package:flutter/material.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/ui/core/theme/app_dimens.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/reader/reader_page_metrics.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_overlay_data.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_stepper_row.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_theme_chip.dart';

/// Scrollable body of the reading settings panel.
class ReaderSettingsBody extends StatelessWidget {
  const new({required this.data, super.key});

  final ReaderSettingsOverlayData data;

  String _themeLabel(AppLocalizations l10n, ReaderTheme theme) =>
      switch (theme) {
        ReaderTheme.system => l10n.readerThemeSystem,
        ReaderTheme.light => l10n.readerThemeLight,
        ReaderTheme.sepia => l10n.readerThemeSepia,
        ReaderTheme.dark => l10n.readerThemeDark,
        ReaderTheme.black => l10n.readerThemeBlack,
      };

  String _fontLabel(AppLocalizations l10n, ReaderFont font) => switch (font) {
    ReaderFont.literata => 'Literata',
    ReaderFont.ptSerif => 'PT Serif',
    ReaderFont.ptSans => 'PT Sans',
    ReaderFont.system => l10n.readerFontSystem,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final s = data.settings;
    final palette = data.palette;
    final labelStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: palette.onSurfaceVariant,
    );
    final segmentStyle = SegmentedButton.styleFrom(
      foregroundColor: palette.pageText,
      selectedForegroundColor: palette.accent,
      selectedBackgroundColor: palette.accentContainer,
      side: BorderSide(color: palette.outlineVariant),
    );

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.s16),
      children: [
        Text(l10n.readerSettingsTheme, style: labelStyle),
        const SizedBox(height: AppSpacing.s8),
        Wrap(
          spacing: AppSpacing.s8,
          runSpacing: AppSpacing.s8,
          children: [
            for (final theme in ReaderTheme.values)
              ReaderSettingsThemeChip(
                label: _themeLabel(l10n, theme),
                swatch: ReaderPalette.resolve(theme, data.systemBrightness),
                selected: s.theme == theme,
                palette: palette,
                onTap: () => data.onThemeChanged(theme),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.s16),
        Text(l10n.readerSettingsFont, style: labelStyle),
        const SizedBox(height: AppSpacing.s8),
        Wrap(
          spacing: AppSpacing.s8,
          runSpacing: AppSpacing.s8,
          children: [
            for (final font in ReaderFont.values)
              Builder(
                builder: (_) {
                  final family = readerFontFamilyOf(font);
                  final selected = s.font == font;
                  return ChoiceChip(
                    label: Text(
                      _fontLabel(l10n, font),
                      style: TextStyle(
                        fontFamily: family.isEmpty ? null : family,
                        color: selected ? palette.accent : palette.pageText,
                      ),
                    ),
                    selected: selected,
                    selectedColor: palette.accentContainer,
                    backgroundColor: palette.surfaceVariant,
                    side: BorderSide(
                      color: selected ? palette.accent : palette.outlineVariant,
                    ),
                    showCheckmark: false,
                    onSelected: (_) => data.onFontChanged(font),
                  );
                },
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.s16),
        ReaderSettingsStepperRow(
          label: l10n.readerSettingsFontSize,
          value: '${s.fontSize}',
          decreaseTooltip: l10n.readerSettingsFontSizeDecrease,
          increaseTooltip: l10n.readerSettingsFontSizeIncrease,
          canDecrease: s.canDecreaseFontSize,
          canIncrease: s.canIncreaseFontSize,
          palette: palette,
          onDecrease: () => data.onFontSizeStep(-1),
          onIncrease: () => data.onFontSizeStep(1),
        ),
        const SizedBox(height: AppSpacing.s8),
        ReaderSettingsStepperRow(
          label: l10n.readerSettingsLineHeight,
          value: s.lineHeight.toStringAsFixed(1),
          decreaseTooltip: l10n.readerSettingsLineHeightDecrease,
          increaseTooltip: l10n.readerSettingsLineHeightIncrease,
          canDecrease: s.canDecreaseLineHeight,
          canIncrease: s.canIncreaseLineHeight,
          palette: palette,
          onDecrease: () => data.onLineHeightStep(-1),
          onIncrease: () => data.onLineHeightStep(1),
        ),
        const SizedBox(height: AppSpacing.s16),
        Text(l10n.readerSettingsMargins, style: labelStyle),
        const SizedBox(height: AppSpacing.s8),
        SegmentedButton<ReaderMargin>(
          showSelectedIcon: false,
          style: segmentStyle,
          segments: [
            ButtonSegment(
              value: ReaderMargin.narrow,
              label: Text(l10n.readerMarginNarrow),
            ),
            ButtonSegment(
              value: ReaderMargin.medium,
              label: Text(l10n.readerMarginMedium),
            ),
            ButtonSegment(
              value: ReaderMargin.wide,
              label: Text(l10n.readerMarginWide),
            ),
          ],
          selected: {s.margin},
          onSelectionChanged: (sel) => data.onMarginChanged(sel.first),
        ),
        const SizedBox(height: AppSpacing.s16),
        Text(l10n.readerSettingsAlignment, style: labelStyle),
        const SizedBox(height: AppSpacing.s8),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          style: segmentStyle,
          segments: [
            ButtonSegment(value: true, label: Text(l10n.readerAlignJustify)),
            ButtonSegment(value: false, label: Text(l10n.readerAlignLeft)),
          ],
          selected: {s.justify},
          onSelectionChanged: (sel) => data.onJustifyChanged(sel.first),
        ),
        const SizedBox(height: AppSpacing.s12),
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.readerSettingsHyphenation,
                style: TextStyle(fontSize: 15, color: palette.pageText),
              ),
            ),
            Switch(
              value: s.hyphenate,
              activeThumbColor: palette.accent,
              activeTrackColor: palette.accentContainer,
              onChanged: data.onHyphenateChanged,
            ),
          ],
        ),
      ],
    );
  }
}
