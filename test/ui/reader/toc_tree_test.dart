import 'package:flow_render/flow_render.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/ui/reader/toc_tree.dart';

void main() {
  test('builds_nested_parent_links_and_depths', () {
    const entries = [
      FlowTocEntry(title: 'Part 1', level: 1, sectionIndex: 0),
      FlowTocEntry(title: 'Ch 1', level: 2, sectionIndex: 1),
      FlowTocEntry(title: 'Ch 2', level: 2, sectionIndex: 2),
      FlowTocEntry(title: 'Sec 2.1', level: 3, sectionIndex: 3),
      FlowTocEntry(title: 'Part 2', level: 1, sectionIndex: 4),
      FlowTocEntry(title: 'Ch 3', level: 2, sectionIndex: 5),
    ];
    final nodes = buildTocTree(entries);
    expect(nodes.map((n) => n.parentIndex), [null, 0, 0, 2, null, 4]);
    expect(nodes.map((n) => n.depth), [0, 1, 1, 2, 0, 1]);
    expect(nodes.map((n) => n.hasChildren), [
      true,
      false,
      true,
      false,
      true,
      false,
    ]);
  });

  test('clamps_deep_nesting_depth_to_4', () {
    final entries = [
      for (var i = 1; i <= 7; i++)
        FlowTocEntry(title: 'L$i', level: i, sectionIndex: i - 1),
    ];
    final nodes = buildTocTree(entries);
    expect(nodes.map((n) => n.depth), [0, 1, 2, 3, 4, 4, 4]);
  });

  test('initial_expanded_opens_only_active_branch', () {
    const entries = [
      FlowTocEntry(title: 'Part 1', level: 1, sectionIndex: 0),
      FlowTocEntry(title: 'Ch 1', level: 2, sectionIndex: 1),
      FlowTocEntry(title: 'Part 2', level: 1, sectionIndex: 2),
      FlowTocEntry(title: 'Ch 2', level: 2, sectionIndex: 3),
    ];
    final nodes = buildTocTree(entries);
    expect(initialExpandedTocNodes(nodes, 1), {0});
    expect(initialExpandedTocNodes(nodes, 2), {2});
    expect(initialExpandedTocNodes(nodes, 3), {2});
  });

  test('visible_nodes_hides_descendants_of_collapsed_parent', () {
    const entries = [
      FlowTocEntry(title: 'Part 1', level: 1, sectionIndex: 0),
      FlowTocEntry(title: 'Ch 1', level: 2, sectionIndex: 1),
      FlowTocEntry(title: 'Sec 1.1', level: 3, sectionIndex: 2),
      FlowTocEntry(title: 'Part 2', level: 1, sectionIndex: 3),
    ];
    final nodes = buildTocTree(entries);
    expect(visibleTocNodes(nodes, const {}).map((n) => n.index), [0, 3]);
    expect(visibleTocNodes(nodes, const {0}).map((n) => n.index), [0, 1, 3]);
    expect(visibleTocNodes(nodes, const {0, 1}).map((n) => n.index), [
      0,
      1,
      2,
      3,
    ]);
  });

  test('active_node_picks_last_entry_at_or_before_section', () {
    const entries = [
      FlowTocEntry(title: 'Part 1', level: 1, sectionIndex: 0),
      FlowTocEntry(title: 'Ch 1', level: 2, sectionIndex: 0),
      FlowTocEntry(title: 'Ch 2', level: 2, sectionIndex: 2),
    ];
    final nodes = buildTocTree(entries);
    expect(activeTocNodeIndex(nodes, 0), 1);
    expect(activeTocNodeIndex(nodes, 1), 1);
    expect(activeTocNodeIndex(nodes, 2), 2);
    expect(activeTocNodeIndex(const [], 0), isNull);
  });
}
