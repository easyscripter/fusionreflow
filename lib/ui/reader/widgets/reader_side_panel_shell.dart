import 'package:flutter/material.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';

/// Shared chrome container for side overlay panels (`TOC` and `Settings`)
/// on wide screens (`>= 840 dp`).
class ReaderSidePanelShell extends StatelessWidget {
  const new({
    required this.width,
    required this.palette,
    required this.topInset,
    required this.bottomInset,
    required this.border,
    required this.shadowOffsetX,
    required this.child,
    super.key,
  });

  final double width;
  final ReaderPalette palette;
  final double topInset;
  final double bottomInset;
  final Border border;
  final double shadowOffsetX;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        border: border,
        boxShadow: [
          BoxShadow(
            color: const Color(0x22000000),
            blurRadius: 16,
            offset: Offset(shadowOffsetX, 0),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Padding(
          padding: EdgeInsets.only(top: topInset, bottom: bottomInset),
          child: child,
        ),
      ),
    ),
  );
}
