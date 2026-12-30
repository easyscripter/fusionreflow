import 'package:flutter/material.dart';
import 'package:fusionreflow/domain/models/reader_settings.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';

/// Data passed to reader settings overlays (`ReaderSettingsSheet` /
/// `ReaderSettingsSidePanel`) and `ReaderSettingsBody`.
class ReaderSettingsOverlayData {
  const new({
    required this.settings,
    required this.palette,
    required this.systemBrightness,
    required this.topInset,
    required this.bottomInset,
    required this.onClose,
    required this.onReset,
    required this.onThemeChanged,
    required this.onFontChanged,
    required this.onFontSizeStep,
    required this.onLineHeightStep,
    required this.onMarginChanged,
    required this.onJustifyChanged,
    required this.onHyphenateChanged,
    this.isRelayouting = false,
  });

  final ReaderSettings settings;
  final ReaderPalette palette;
  final Brightness systemBrightness;
  final double topInset;
  final double bottomInset;
  final VoidCallback onClose;
  final VoidCallback onReset;
  final ValueChanged<ReaderTheme> onThemeChanged;
  final ValueChanged<ReaderFont> onFontChanged;
  final ValueChanged<int> onFontSizeStep;
  final ValueChanged<int> onLineHeightStep;
  final ValueChanged<ReaderMargin> onMarginChanged;
  final ValueChanged<bool> onJustifyChanged;
  final ValueChanged<bool> onHyphenateChanged;
  final bool isRelayouting;
}
