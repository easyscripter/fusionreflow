import 'package:flow_render/flow_render.dart';
import 'package:flutter/material.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/reader/widgets/reader_toc_list.dart';

/// Shared data passed to TOC overlays (`ReaderTocScreen` and
/// `ReaderTocSidePanel`).
@immutable
class ReaderTocOverlayData {
  const new({
    required this.bookTitle,
    required this.entries,
    required this.currentSection,
    required this.exactStartPage,
    required this.palette,
    required this.topInset,
    required this.bottomInset,
    required this.onClose,
    required this.onSelectSection,
  });

  final String bookTitle;
  final List<FlowTocEntry> entries;
  final int currentSection;
  final int? Function(int sectionIndex) exactStartPage;
  final ReaderPalette palette;
  final double topInset;
  final double bottomInset;
  final VoidCallback onClose;
  final ValueChanged<int> onSelectSection;

  String displayTitle(AppLocalizations l10n) =>
      bookTitle.trim().isEmpty ? l10n.libraryUntitled : bookTitle;
}

/// Shared body (`Divider` + [ReaderTocList]) rendered below the header of both
/// narrow and wide TOC overlays.
class ReaderTocBody extends StatelessWidget {
  const new({required this.data, super.key});

  final ReaderTocOverlayData data;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Divider(height: 1, color: data.palette.outlineVariant),
          Expanded(
            child: ReaderTocList(
              entries: data.entries,
              currentSection: data.currentSection,
              exactStartPage: data.exactStartPage,
              palette: data.palette,
              onSelectSection: data.onSelectSection,
            ),
          ),
        ],
      ),
    );
  }
}
