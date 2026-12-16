import 'coverage_overlay.dart';
import 'structure_extractor.dart';

/// Renders the whole-code file graph as cytoscape elements with
/// per-file LCOV coverage classes and tooltip payloads.
class StructureRenderer {
  /// Cytoscape elements: directory compounds + file nodes + import edges.
  List<Map<String, Object?>> cytoscapeElements(
    StructureGraph graph,
    FsmCoverageOverlay coverage, {
    Set<String> cycleMembers = const {},
  }) {
    final elements = <Map<String, Object?>>[];
    final groups = graph.nodes.values.map((n) => n.group).toSet().toList()
      ..sort();
    for (final group in groups) {
      elements.add({
        'group': 'nodes',
        'data': {'id': 'dir:$group', 'label': group, 'machine': true},
        'classes': 'machine',
      });
    }
    for (final node in graph.nodes.values) {
      elements.add(_fileNode(node, coverage, cycleMembers.contains(node.file)));
    }
    var edgeId = 0;
    for (final node in graph.nodes.values) {
      for (final dep in node.dependencies) {
        elements.add({
          'group': 'edges',
          'data': {
            'id': 'imp${edgeId++}',
            'source': node.file,
            'target': dep,
            'label': '',
          },
        });
      }
    }
    return elements;
  }

  Map<String, Object?> _fileNode(
    StructureNode node,
    FsmCoverageOverlay coverage,
    bool inCycle,
  ) {
    final stats = coverage.fileStats(node.file);
    final classes = <String>[
      if (stats == null && coverage.hasData) 'unknown',
      if (stats != null && stats.covered == 0) 'uncovered',
      if (stats != null && stats.covered > 0 && stats.covered < stats.total)
        'partial',
      if (node.hasMain) 'initial',
      if (inCycle) 'cycle',
    ];
    return {
      'group': 'nodes',
      'data': {
        'id': node.file,
        'parent': 'dir:${node.group}',
        'label': node.label,
      },
      'classes': classes.join(' '),
    };
  }

  /// Deterministic layout positions for cytoscape's `preset` layout:
  /// layered by import depth (Kahn from roots; cyclic leftovers in one
  /// trailing layer), capped columns so the map is not a horizontal
  /// strip. Computed in Dart — no expensive browser layout.
  Map<String, Map<String, double>> positions(StructureGraph graph) {
    final depth = _importDepths(graph);
    final byDepth = <int, List<StructureNode>>{};
    for (final node in graph.nodes.values) {
      byDepth.putIfAbsent(depth[node.file]!, () => []).add(node);
    }
    final positions = <String, Map<String, double>>{};
    const columns = 24;
    for (final entry in byDepth.entries) {
      final nodes = entry.value
        ..sort((a, b) {
          final byGroup = a.group.compareTo(b.group);
          return byGroup != 0 ? byGroup : a.file.compareTo(b.file);
        });
      for (var i = 0; i < nodes.length; i++) {
        positions[nodes[i].file] = {
          'x': (i % columns) * 170.0,
          'y': entry.key * 160.0 + (i ~/ columns) * 70.0,
        };
      }
    }
    return positions;
  }

  Map<String, int> _importDepths(StructureGraph graph) {
    // Kahn topological layering, each node processed exactly once
    // (O(V+E)); longest-path-by-relaxation would never terminate on
    // import cycles.
    final pending = {
      for (final node in graph.nodes.values) node.file: node.dependents.length,
    };
    final depth = <String, int>{};
    var queue = [
      for (final e in pending.entries)
        if (e.value == 0) e.key
    ];
    while (queue.isNotEmpty) {
      final next = <String>[];
      for (final file in queue) {
        final fileDepth = depth.putIfAbsent(file, () => 0);
        for (final dep in graph.nodes[file]!.dependencies) {
          final candidate = fileDepth + 1;
          if (candidate > (depth[dep] ?? -1)) depth[dep] = candidate;
          final remaining = pending[dep]! - 1;
          pending[dep] = remaining;
          if (remaining == 0) next.add(dep);
        }
      }
      queue = next;
    }
    // Import cycles: unvisited nodes land in one trailing layer.
    final maxDepth = depth.values.fold(0, (a, b) => a > b ? a : b);
    for (final node in graph.nodes.values) {
      depth.putIfAbsent(node.file, () => maxDepth + 1);
    }
    return depth;
  }

  /// Tooltip payloads keyed by file path.
  Map<String, Object?> nodeInfo(
    StructureGraph graph,
    FsmCoverageOverlay coverage,
  ) {
    final info = <String, Object?>{};
    for (final node in graph.nodes.values) {
      final stats = coverage.fileStats(node.file);
      final coverageLabel = stats == null
          ? (coverage.hasData ? 'unknown' : 'no data')
          : stats.total == 0
              ? 'no executable lines'
              : '${stats.covered}/${stats.total} lines '
                  '(${(100 * stats.covered / stats.total).round()}%)'
                  '${stats.covered == 0 ? ' — UNCOVERED' : ''}';
      info[node.file] = {
        'label': node.file,
        'anchor': node.file,
        'coverage': coverageLabel,
        'initial': node.hasMain,
        'neverEmitted': false,
        'entry': [
          if (node.hasMain) 'main()',
          if (node.dependents.isEmpty) 'no importers (root)',
        ],
        'incoming': node.dependents.take(12).toList(),
        'outgoing': [
          ...node.dependencies.take(12),
          if (node.machines.isNotEmpty) 'FSM: ${node.machines.join(', ')}',
        ],
      };
    }
    return info;
  }
}
