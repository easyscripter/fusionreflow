import 'package:flow_render/flow_render.dart';
import 'package:flutter/material.dart';
import 'package:fusionreflow/l10n/app_localizations.dart';
import 'package:fusionreflow/ui/core/theme/app_dimens.dart';
import 'package:fusionreflow/ui/core/theme/app_icons.dart';
import 'package:fusionreflow/ui/core/theme/reader_palette.dart';
import 'package:fusionreflow/ui/core/widgets/app_icon.dart';
import 'package:fusionreflow/ui/reader/toc_tree.dart';

const double _indentStep = 18;
const double _chevronTarget = 44;
const double _estimatedRowHeight = 50;

/// Collapsible tree list of table of contents entries.
class ReaderTocList extends StatefulWidget {
  const new({
    required this.entries,
    required this.currentSection,
    required this.exactStartPage,
    required this.palette,
    required this.onSelectSection,
    super.key,
  });

  final List<FlowTocEntry> entries;
  final int currentSection;
  final int? Function(int sectionIndex) exactStartPage;
  final ReaderPalette palette;
  final ValueChanged<int> onSelectSection;

  @override
  State<ReaderTocList> createState() => _ReaderTocListState();
}

class _ReaderTocListState extends State<ReaderTocList> {
  final ScrollController _controller = ScrollController();
  // Initialized immediately in initState via _rebuildTree.
  late List<TocNode> _nodes;
  late Set<int> _expanded;
  late bool _hasAnyParent;

  @override
  void initState() {
    super.initState();
    _rebuildTree(resetExpanded: true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToActive());
  }

  @override
  void didUpdateWidget(ReaderTocList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entries != widget.entries) {
      _rebuildTree(resetExpanded: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _rebuildTree({required bool resetExpanded}) {
    _nodes = buildTocTree(widget.entries);
    _hasAnyParent = _nodes.any((n) => n.hasChildren);
    if (resetExpanded) {
      _expanded = initialExpandedTocNodes(_nodes, widget.currentSection);
    }
  }

  void _scrollToActive() {
    if (!mounted || !_controller.hasClients) return;
    final activeIndex = activeTocNodeIndex(_nodes, widget.currentSection);
    if (activeIndex == null) return;
    final visible = visibleTocNodes(_nodes, _expanded);
    final position = visible.indexWhere((n) => n.index == activeIndex);
    if (position <= 0) return;
    final maxExtent = _controller.position.maxScrollExtent;
    final target = (position * _estimatedRowHeight - _estimatedRowHeight * 2)
        .clamp(0.0, maxExtent);
    _controller.jumpTo(target);
  }

  void _toggle(int nodeIndex) {
    setState(() {
      if (!_expanded.remove(nodeIndex)) {
        _expanded.add(nodeIndex);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (widget.entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.s24),
          child: Text(
            l10n.readerTocEmpty,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              color: widget.palette.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final activeIndex = activeTocNodeIndex(_nodes, widget.currentSection);
    final visible = visibleTocNodes(_nodes, _expanded);
    return ListView.builder(
      controller: _controller,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s8,
      ),
      itemCount: visible.length,
      itemBuilder: (context, i) {
        final node = visible[i];
        final isActive = node.index == activeIndex;
        final isExpanded = _expanded.contains(node.index);
        final page = widget.exactStartPage(node.entry.sectionIndex);
        final textColor = isActive
            ? widget.palette.accent
            : widget.palette.pageText;
        final leadingWidth = node.hasChildren
            ? _chevronTarget
            : (node.depth == 0 && _hasAnyParent ? _chevronTarget : 0.0);

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Material(
            color: isActive
                ? widget.palette.accentContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.dialog),
            child: InkWell(
              onTap: () => widget.onSelectSection(node.entry.sectionIndex),
              borderRadius: BorderRadius.circular(AppRadius.dialog),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppSizes.touchTarget,
                ),
                child: Padding(
                  padding: EdgeInsets.only(
                    left: node.depth * _indentStep + AppSpacing.s4,
                    right: AppSpacing.s12,
                    top: AppSpacing.s4,
                    bottom: AppSpacing.s4,
                  ),
                  child: Row(
                    children: [
                      if (node.hasChildren)
                        IconButton(
                          onPressed: () => _toggle(node.index),
                          tooltip: isExpanded
                              ? l10n.readerTocCollapse
                              : l10n.readerTocExpand,
                          constraints: const BoxConstraints(
                            minWidth: _chevronTarget,
                            minHeight: _chevronTarget,
                          ),
                          padding: EdgeInsets.zero,
                          icon: AppIcon(
                            isExpanded
                                ? AppIcons.chevronDown
                                : AppIcons.chevronRight,
                            size: 18,
                            color: isActive
                                ? widget.palette.accent
                                : widget.palette.onSurfaceVariant,
                          ),
                        )
                      else if (leadingWidth > 0)
                        SizedBox(width: leadingWidth)
                      else
                        const SizedBox(width: AppSpacing.s8),
                      Expanded(
                        child: Text(
                          node.entry.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: node.depth == 0
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: textColor,
                          ),
                        ),
                      ),
                      if (page != null) ...[
                        const SizedBox(width: AppSpacing.s8),
                        Text(
                          '$page',
                          style: TextStyle(
                            fontSize: 13,
                            color: isActive
                                ? widget.palette.accent
                                : widget.palette.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
