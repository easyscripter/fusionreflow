import 'package:flutter/material.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/ui/core/theme/app_dimens.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';

/// Horizontal progress slider with page labels and chapter tick marks.
class ReaderProgressSlider extends StatelessWidget {
  const new({
    required this.currentPage,
    required this.totalPages,
    required this.isTotalExact,
    required this.chapterTicks,
    required this.palette,
    required this.onPreviewChanged,
    required this.onCommit,
    super.key,
  });

  final int currentPage;
  final int totalPages;
  final bool isTotalExact;
  final List<double> chapterTicks;
  final ReaderPalette palette;
  final ValueChanged<int?> onPreviewChanged;
  final ValueChanged<int> onCommit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final enabled = totalPages > 1;
    final clampedPage = currentPage.clamp(1, totalPages);
    final leftLabel = isTotalExact
        ? '$clampedPage'
        : l10n.readerPageApprox(clampedPage);
    final rightLabel = isTotalExact
        ? '$totalPages'
        : l10n.readerPageApprox(totalPages);
    final numberStyle = TextStyle(
      fontSize: 12,
      color: palette.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Row(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 36),
          child: Text(leftLabel, style: numberStyle),
        ),
        const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: Semantics(
            label: l10n.readerProgressSliderLabel,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: AppSizes.trackHeight,
                activeTrackColor: palette.accent,
                inactiveTrackColor: palette.surfaceVariant,
                thumbColor: palette.accent,
                overlayColor: palette.accent.withValues(alpha: 0.16),
                disabledActiveTrackColor: palette.surfaceVariant,
                disabledInactiveTrackColor: palette.surfaceVariant,
                disabledThumbColor: palette.outlineVariant,
                trackShape: _TickTrackShape(
                  ticks: chapterTicks,
                  tickColor: palette.outlineVariant,
                ),
                thumbShape: _BorderedThumbShape(borderColor: palette.surface),
              ),
              child: Slider(
                value: clampedPage.toDouble(),
                min: 1,
                max: enabled ? totalPages.toDouble() : 2,
                onChanged: enabled
                    ? (value) => onPreviewChanged(value.round())
                    : null,
                onChangeEnd: enabled
                    ? (value) {
                        onPreviewChanged(null);
                        onCommit(value.round());
                      }
                    : null,
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.s8),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 36),
          child: Text(rightLabel, style: numberStyle, textAlign: TextAlign.end),
        ),
      ],
    );
  }
}

class _TickTrackShape extends RoundedRectSliderTrackShape {
  const new({required this.ticks, required this.tickColor});

  final List<double> ticks;
  final Color tickColor;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 0,
  }) {
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      textDirection: textDirection,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isDiscrete: isDiscrete,
      isEnabled: isEnabled,
      additionalActiveTrackHeight: additionalActiveTrackHeight,
    );
    if (ticks.isEmpty) return;
    final trackRect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final paint = Paint()
      ..color = tickColor
      ..strokeWidth = 1.5;
    for (final tick in ticks) {
      if (tick <= 0 || tick >= 1) continue;
      final x = trackRect.left + trackRect.width * tick;
      context.canvas.drawLine(
        Offset(x, trackRect.top - 3),
        Offset(x, trackRect.bottom + 3),
        paint,
      );
    }
  }
}

class _BorderedThumbShape extends RoundSliderThumbShape {
  const new({required this.borderColor});

  final Color borderColor;

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    context.canvas.drawCircle(
      center,
      enabledThumbRadius + 2,
      Paint()..color = borderColor,
    );
    super.paint(
      context,
      center,
      activationAnimation: activationAnimation,
      enableAnimation: enableAnimation,
      isDiscrete: isDiscrete,
      labelPainter: labelPainter,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      textDirection: textDirection,
      value: value,
      textScaleFactor: textScaleFactor,
      sizeWithOverflow: sizeWithOverflow,
    );
  }
}
