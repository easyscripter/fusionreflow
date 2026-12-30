import 'package:flutter/material.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_body.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_header.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_overlay_data.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_settings_scrim.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_side_panel_shell.dart';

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
        ReaderSidePanelShell(
          width: readerSettingsSidePanelWidth,
          palette: palette,
          topInset: data.topInset,
          bottomInset: data.bottomInset,
          border: Border(left: BorderSide(color: palette.outlineVariant)),
          shadowOffsetX: -4,
          child: Column(
            children: [
              ReaderSettingsHeader(data: data),
              Expanded(child: ReaderSettingsBody(data: data)),
            ],
          ),
        ),
      ],
    );
  }
}
