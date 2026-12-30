import 'package:flutter/material.dart';
import 'package:fusionreflow/ui/core/theme/app_dimens.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_body.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_header.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_overlay_data.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_scrim.dart';

/// Half-height bottom overlay for reading settings on narrow screens
/// (`< 840 dp`), leaving the top ~45% of the page visible for live preview.
class ReaderSettingsSheet extends StatelessWidget {
  const new({required this.data, super.key});

  final ReaderSettingsOverlayData data;

  static const double _heightFactor = 0.55;

  @override
  Widget build(BuildContext context) {
    final palette = data.palette;
    return Column(
      children: [
        Expanded(
          flex: ((1 - _heightFactor) * 100).round(),
          child: ReaderSettingsScrim(onTap: data.onClose),
        ),
        Expanded(
          flex: (_heightFactor * 100).round(),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.sheet),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 16,
                  offset: Offset(0, -4),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: Padding(
                padding: EdgeInsets.only(bottom: data.bottomInset),
                child: Column(
                  children: [
                    ReaderSettingsHeader(data: data),
                    Expanded(child: ReaderSettingsBody(data: data)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
