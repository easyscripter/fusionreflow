import 'package:flutter/material.dart';
import 'package:fusionreflow/ui/core/theme/app_dimens.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';

/// Stepper control row (label, `-`, value, `+`) used in reading settings.
class ReaderSettingsStepperRow extends StatelessWidget {
  const new({
    required this.label,
    required this.value,
    required this.decreaseTooltip,
    required this.increaseTooltip,
    required this.canDecrease,
    required this.canIncrease,
    required this.palette,
    required this.onDecrease,
    required this.onIncrease,
    super.key,
  });

  final String label;
  final String value;
  final String decreaseTooltip;
  final String increaseTooltip;
  final bool canDecrease;
  final bool canIncrease;
  final ReaderPalette palette;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;

  @override
  Widget build(BuildContext context) {
    final disabledColor = palette.onSurfaceVariant.withValues(alpha: 0.4);
    final buttonStyle = IconButton.styleFrom(
      backgroundColor: palette.surfaceVariant,
      disabledBackgroundColor: palette.surfaceVariant.withValues(alpha: 0.45),
      foregroundColor: palette.pageText,
      disabledForegroundColor: disabledColor,
      side: BorderSide(color: palette.outlineVariant),
    );
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: 15, color: palette.pageText),
          ),
        ),
        IconButton(
          onPressed: canDecrease ? onDecrease : null,
          tooltip: decreaseTooltip,
          constraints: const BoxConstraints(
            minWidth: AppSizes.touchTarget,
            minHeight: AppSizes.touchTarget,
          ),
          style: buttonStyle,
          icon: Text(
            '−',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w500,
              color: canDecrease ? palette.pageText : disabledColor,
            ),
          ),
        ),
        SizedBox(
          width: 44,
          child: Text(
            value,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: palette.pageText,
            ),
          ),
        ),
        IconButton(
          onPressed: canIncrease ? onIncrease : null,
          tooltip: increaseTooltip,
          constraints: const BoxConstraints(
            minWidth: AppSizes.touchTarget,
            minHeight: AppSizes.touchTarget,
          ),
          style: buttonStyle,
          icon: Text(
            '+',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w500,
              color: canIncrease ? palette.pageText : disabledColor,
            ),
          ),
        ),
      ],
    );
  }
}
