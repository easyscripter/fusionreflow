import 'package:flutter/material.dart';

/// Semi-transparent scrim that closes the reading settings overlay when tapped.
class ReaderSettingsScrim extends StatelessWidget {
  const new({required this.onTap, super.key});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0x40000000),
    child: GestureDetector(
      key: const Key('reader_settings_scrim'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: const SizedBox.expand(),
    ),
  );
}
