import 'coverage_overlay.dart';
import 'fsm_model.dart';

const _groupNodes = 'nodes';
const _classUnknown = 'unknown';

/// Renders ALL machines as one combined Mermaid `stateDiagram-v2`
/// (namespaced aliases) with an optional LCOV overlay: uncovered states
/// are filled red, unknown ones grey, uncovered transitions get a ❌
/// label suffix.
class FsmCombinedRenderer {
  /// Renders the combined diagram.
  String render(FsmMap map, FsmCoverageOverlay coverage) {
    final buffer = StringBuffer('stateDiagram-v2\n');
    buffer.writeln('    classDef uncovered fill:#ffcccc,stroke:#cc0000,'
        'color:#660000');
    buffer.writeln('    classDef unknown fill:#eeeeee,stroke:#999999');
    for (var i = 0; i < map.machines.length; i++) {
      _renderMachine(i, map.machines[i], buffer, coverage);
    }
    return buffer.toString();
  }

  /// Coverage counts: (covered, uncovered, unknown) state totals.
  ({int covered, int uncovered, int unknown}) counts(
    FsmMap map,
    FsmCoverageOverlay coverage,
  ) {
    var covered = 0, uncovered = 0, unknown = 0;
    for (final machine in map.machines) {
      for (final state in machine.states) {
        switch (coverage.stateCovered(machine, state)) {
          case true:
            covered++;
          case false:
            uncovered++;
          case null:
            unknown++;
        }
      }
    }
    return (covered: covered, uncovered: uncovered, unknown: unknown);
  }

  /// Cytoscape elements (compound machine frames + state nodes + edges)
  /// for the interactive viewer.
  List<Map<String, Object?>> cytoscapeElements(
    FsmMap map,
    FsmCoverageOverlay coverage,
  ) {
    final elements = <Map<String, Object?>>[];
    for (var i = 0; i < map.machines.length; i++) {
      final machine = map.machines[i];
      elements.add(_machineNode(machine));
      for (final state in _declaredStates(machine)) {
        elements.add(_stateNode(i, machine, state, coverage));
      }
      _addPseudoNodes(i, machine, elements);
      _addEdges(i, machine, elements, coverage);
    }
    return elements;
  }

  Map<String, Object?> _machineNode(FsmMachine machine) => {
        'group': _groupNodes,
        'data': {
          'id': machine.key,
          'label': '${machine.key} (${machine.kind})',
          'machine': true,
        },
        'classes': 'machine',
      };

  Map<String, Object?> _stateNode(
    int index,
    FsmMachine machine,
    String state,
    FsmCoverageOverlay coverage,
  ) {
    final covered = coverage.stateCovered(machine, state);
    final classes = <String>[
      if (covered == false) 'uncovered',
      if (covered == null && coverage.hasData) _classUnknown,
      if (state == machine.initialState) 'initial',
    ];
    return {
      'group': _groupNodes,
      'data': {
        'id': _alias(index, state),
        'parent': machine.key,
        'label': state,
      },
      'classes': classes.join(' '),
    };
  }

  void _addPseudoNodes(
    int index,
    FsmMachine machine,
    List<Map<String, Object?>> elements,
  ) {
    void pseudo(String id, String label) {
      elements.add({
        'group': _groupNodes,
        'data': {'id': id, 'parent': machine.key, 'label': label},
        'classes': 'pseudo',
      });
    }

    if (machine.transitions.any((t) => t.from == null)) {
      pseudo(_alias(index, 'any'), 'any');
    }
    if (machine.dynamicEmits > 0) {
      pseudo(_alias(index, '(expression)'), '(dynamic)');
    }
    if (machine.initialState != null) {
      pseudo(_alias(index, 'entry'), 'IN');
    }
    if (machine.deadEnds.isNotEmpty) {
      pseudo(_alias(index, 'exit'), 'OUT');
    }
  }

  void _addEdges(
    int index,
    FsmMachine machine,
    List<Map<String, Object?>> elements,
    FsmCoverageOverlay coverage,
  ) {
    var n = 0;
    void edge(String source, String target, String label) {
      elements.add({
        'group': 'edges',
        'data': {
          'id': 'e${index}_${n++}',
          'source': source,
          'target': target,
          'label': label,
        },
      });
    }

    final initial = machine.initialState;
    if (initial != null) {
      edge(_alias(index, 'entry'), _alias(index, initial), '');
    }
    for (final transition in machine.transitions) {
      final mark = coverage.lineCovered(transition.anchor) == false ? ' ❌' : '';
      edge(_alias(index, transition.from ?? 'any'),
          _alias(index, transition.to), '${transition.event}$mark');
    }
    for (final exit in machine.deadEnds) {
      edge(_alias(index, exit), _alias(index, 'exit'), '');
    }
  }

  /// Tooltip payload per state alias for the interactive viewer.
  Map<String, Object?> nodeInfo(FsmMap map, FsmCoverageOverlay coverage) {
    final info = <String, Object?>{};
    for (var i = 0; i < map.machines.length; i++) {
      final machine = map.machines[i];
      for (final state in _declaredStates(machine)) {
        info[_alias(i, state)] = _stateInfo(i, machine, state, coverage);
      }
    }
    return info;
  }

  Map<String, Object?> _stateInfo(
    int index,
    FsmMachine machine,
    String state,
    FsmCoverageOverlay coverage,
  ) {
    final covered = coverage.stateCovered(machine, state);
    final coverageLabel = covered == null
        ? (coverage.hasData ? _classUnknown : 'no data')
        : (covered ? 'covered' : 'UNCOVERED');
    final incoming = machine.transitions
        .where((t) => t.to == state)
        .map((t) => '${t.from ?? 'any'} --${t.event}--> '
            '(${t.anchor.file}:${t.anchor.line})')
        .toList();
    final outgoing = machine.transitions
        .where((t) => t.from == state || t.from == null)
        .map((t) => '--${t.event}--> ${t.to}')
        .toList();
    return {
      'label': '${machine.key}.$state (${machine.kind})',
      'anchor': '${machine.file}:${machine.line}',
      'coverage': coverageLabel,
      'initial': state == machine.initialState,
      'neverEmitted': machine.neverEmitted.contains(state),
      'entry': machine.entryPoints,
      'incoming': incoming,
      'outgoing': outgoing,
    };
  }

  String _alias(int machineIndex, String state) =>
      'm${machineIndex}_${state.replaceAll(RegExp('[^a-zA-Z0-9_]'), '_')}';

  Iterable<String> _declaredStates(FsmMachine machine) {
    final declared = <String>{...machine.states};
    for (final transition in machine.transitions) {
      final from = transition.from;
      if (from != null) declared.add(from);
    }
    return declared;
  }

  void _renderMachine(
    int index,
    FsmMachine machine,
    StringBuffer buffer,
    FsmCoverageOverlay coverage,
  ) {
    for (final state in _declaredStates(machine)) {
      buffer.writeln('    state "${machine.key}.$state" '
          'as ${_alias(index, state)}');
    }
    if (machine.transitions.any((t) => t.from == null)) {
      buffer
          .writeln('    state "${machine.key}.any" as ${_alias(index, 'any')}');
    }
    if (machine.dynamicEmits > 0) {
      buffer.writeln('    state "${machine.key}.(dynamic)" '
          'as ${_alias(index, '(expression)')}');
    }
    _renderTransitions(index, machine, buffer, coverage);
    for (final exit in machine.deadEnds) {
      buffer.writeln('    ${_alias(index, exit)} --> [*]');
    }
    _renderCoverage(index, machine, buffer, coverage);
  }

  void _renderTransitions(
    int index,
    FsmMachine machine,
    StringBuffer buffer,
    FsmCoverageOverlay coverage,
  ) {
    final initial = machine.initialState;
    if (initial != null) {
      buffer.writeln('    [*] --> ${_alias(index, initial)}');
    }
    for (final transition in machine.transitions) {
      final from = _alias(index, transition.from ?? 'any');
      final to = _alias(index, transition.to);
      final mark = coverage.lineCovered(transition.anchor) == false ? ' ❌' : '';
      buffer.writeln('    $from --> $to: ${transition.event}$mark');
    }
  }

  void _renderCoverage(
    int index,
    FsmMachine machine,
    StringBuffer buffer,
    FsmCoverageOverlay coverage,
  ) {
    for (final state in _declaredStates(machine)) {
      final covered = coverage.stateCovered(machine, state);
      final cssClass = covered == null
          ? (coverage.hasData ? _classUnknown : null)
          : (covered ? null : 'uncovered');
      if (cssClass != null) {
        buffer.writeln('    class ${_alias(index, state)} $cssClass');
      }
    }
  }
}
