import 'dart:math' as math;

import 'package:flow_render/flow_render.dart';
import 'package:flutter/foundation.dart';

/// Maximum visual nesting depth used for indentation in the TOC list.
const int maxTocIndentDepth = 4;

/// A node in the flattened, parent-linked table of contents tree.
@immutable
class TocNode {
  const new({
    required this.index,
    required this.entry,
    required this.depth,
    required this.parentIndex,
    required this.hasChildren,
  });

  /// Index in the flat `FlowBook.toc` list.
  final int index;
  final FlowTocEntry entry;

  /// Visual nesting depth (`0` = root, clamped to max [maxTocIndentDepth]).
  final int depth;

  /// Parent node index in `FlowBook.toc`, or null for root nodes.
  final int? parentIndex;
  final bool hasChildren;
}

/// Builds a flat parent-linked tree from [entries] using `entry.level`.
/// An entry's parent is the nearest preceding entry with strictly smaller
/// `level`.
List<TocNode> buildTocTree(List<FlowTocEntry> entries) {
  if (entries.isEmpty) return const [];
  final stack = <({int index, int level, int rawDepth})>[];
  final parents = List<int?>.filled(entries.length, null);
  final depths = List<int>.filled(entries.length, 0);
  final hasChildren = List<bool>.filled(entries.length, false);

  for (var i = 0; i < entries.length; i++) {
    final level = entries[i].level;
    while (stack.isNotEmpty && stack.last.level >= level) {
      stack.removeLast();
    }
    if (stack.isNotEmpty) {
      final parent = stack.last;
      parents[i] = parent.index;
      hasChildren[parent.index] = true;
      final rawDepth = parent.rawDepth + 1;
      depths[i] = math.min(rawDepth, maxTocIndentDepth);
      stack.add((index: i, level: level, rawDepth: rawDepth));
    } else {
      stack.add((index: i, level: level, rawDepth: 0));
    }
  }

  return [
    for (var i = 0; i < entries.length; i++)
      TocNode(
        index: i,
        entry: entries[i],
        depth: depths[i],
        parentIndex: parents[i],
        hasChildren: hasChildren[i],
      ),
  ];
}

/// Index in [nodes] that represents the active entry for [currentSection]:
/// the last node with `sectionIndex <= currentSection` (or null if empty).
int? activeTocNodeIndex(List<TocNode> nodes, int currentSection) {
  int? active;
  for (final node in nodes) {
    if (node.entry.sectionIndex <= currentSection) {
      active = node.index;
    }
  }
  return active;
}

/// Default expanded set of node indices (with `hasChildren == true`):
/// only ancestors of the active node (and the active node itself if it has
/// children).
Set<int> initialExpandedTocNodes(List<TocNode> nodes, int currentSection) {
  final active = activeTocNodeIndex(nodes, currentSection);
  if (active == null) return const {};
  final expanded = <int>{};
  int? cursor = active;
  while (cursor != null && cursor >= 0 && cursor < nodes.length) {
    final node = nodes[cursor];
    if (node.hasChildren) expanded.add(node.index);
    cursor = node.parentIndex;
  }
  return expanded;
}

/// Visible nodes given [expanded] parent indices: a node is visible iff every
/// ancestor is in [expanded].
List<TocNode> visibleTocNodes(List<TocNode> nodes, Set<int> expanded) {
  final visible = <TocNode>[];
  for (final node in nodes) {
    var shown = true;
    var parent = node.parentIndex;
    while (parent != null && parent >= 0 && parent < nodes.length) {
      if (!expanded.contains(parent)) {
        shown = false;
        break;
      }
      parent = nodes[parent].parentIndex;
    }
    if (shown) visible.add(node);
  }
  return visible;
}
