import 'package:flutter/material.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_body.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_header.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_overlay_data.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_scrim.dart';

/// Width of the side settings panel on wide screens (`>= 840 dp`).
const double readerSettingsSidePanelWidth = 320;

/// Side reading settings overlay on the right for wide screens (`>= 840 dp`).
class ReaderSettingsSidePanel extends StatelessWidget {
  const new({required this.data, super.key});

  final ReaderSettingsOverlayData data;

  @override
  Widget build(BuildContext context) {
    final palette = data.palette;
    return Row(
      children: [
        Expanded(child: ReaderSettingsScrim(onTap: data.onClose)),
        SizedBox(
          width: readerSettingsSidePanelWidth,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: palette.surface,
              border: Border(left: BorderSide(color: palette.outlineVariant)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 16,
                  offset: Offset(-4, 0),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: Padding(
                padding: EdgeInsets.only(
                  top: data.topInset,
                  bottom: data.bottomInset,
                ),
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
