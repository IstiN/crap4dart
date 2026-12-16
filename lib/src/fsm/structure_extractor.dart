import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;

import '../analysis/dart_parser.dart';

/// One file of the whole-code structure map.
class StructureNode {
  /// Project-relative file path (viewer id).
  final String file;

  /// Project-internal files this file imports/exports.
  final Set<String> dependencies = {};

  /// Files importing this file (filled by the builder).
  final Set<String> dependents = {};

  /// Whether the file declares `main()`.
  final bool hasMain;

  /// FSM machine ids declared in this file.
  final List<String> machines = [];

  /// Creates a node.
  StructureNode(this.file, {this.hasMain = false});

  /// Top-level grouping directory (first two path segments).
  String get group {
    final segments = p.split(file);
    return segments.take(segments.length > 2 ? 2 : 1).join('/');
  }

  /// Short label (basename).
  String get label => p.basename(file);
}

/// Whole-code file graph (imports/exports, deterministic from AST).
class StructureGraph {
  /// Nodes by file path.
  final Map<String, StructureNode> nodes = {};

  /// Total import/export edges.
  int get edgeCount =>
      nodes.values.fold(0, (sum, n) => sum + n.dependencies.length);

  /// Entry files: `main()` or nothing imports them.
  List<StructureNode> get entries =>
      nodes.values.where((n) => n.hasMain || n.dependents.isEmpty).toList();

  /// Exit files: no project-internal dependencies.
  List<StructureNode> get leaves =>
      nodes.values.where((n) => n.dependencies.isEmpty).toList();
}

/// Builds the file-level import graph from parsed units.
class StructureExtractor {
  /// Builds the graph; [machinesByFile] attaches FSM machines to files.
  StructureGraph build(
    List<ParsedUnit> units, {
    Map<String, List<String>> machinesByFile = const {},
  }) {
    final graph = StructureGraph();
    for (final unit in units) {
      graph.nodes[unit.path] = StructureNode(
        unit.path,
        hasMain: _hasMain(unit),
      )..machines.addAll(machinesByFile[unit.path] ?? const []);
    }
    for (final unit in units) {
      _linkUnit(unit, graph);
    }
    return graph;
  }

  void _linkUnit(ParsedUnit unit, StructureGraph graph) {
    final node = graph.nodes[unit.path]!;
    for (final directive in unit.unit.directives) {
      final uri = switch (directive) {
        ImportDirective d => d.uri.stringValue,
        ExportDirective d => d.uri.stringValue,
        _ => null,
      };
      final target = _resolve(uri, unit.path, graph.nodes);
      if (target == null || target == unit.path) continue;
      node.dependencies.add(target);
      graph.nodes[target]!.dependents.add(unit.path);
    }
  }

  String? _resolvePackage(
    String uri,
    String fromFile,
    Map<String, StructureNode> nodes,
  ) {
    final slash = uri.indexOf('/');
    if (slash < 0) return null;
    final libIndex = fromFile.indexOf('/lib/');
    final ownPrefix = libIndex >= 0 ? fromFile.substring(0, libIndex + 1) : '';
    final segments = p.split(fromFile);
    final candidates = <String>{
      '${ownPrefix}lib/${uri.substring(slash + 1)}',
      if (segments.length > 1) '${segments[0]}/lib/${uri.substring(slash + 1)}',
      if (segments.length > 2)
        '${segments[0]}/${segments[1]}/lib/${uri.substring(slash + 1)}',
      'lib/${uri.substring(slash + 1)}',
    };
    for (final candidate in candidates) {
      if (nodes.containsKey(candidate)) return candidate;
    }
    return null;
  }

  bool _hasMain(ParsedUnit unit) => unit.unit.declarations.any(
        (d) => d is FunctionDeclaration && d.name.lexeme == 'main',
      );

  String? _resolve(
    String? uri,
    String fromFile,
    Map<String, StructureNode> nodes,
  ) {
    if (uri == null || uri.startsWith('dart:')) return null;
    if (uri.startsWith('package:')) {
      return _resolvePackage(uri, fromFile, nodes);
    }
    final candidate = p.normalize(p.join(p.dirname(fromFile), uri));
    return nodes.containsKey(candidate) ? candidate : null;
  }
}
