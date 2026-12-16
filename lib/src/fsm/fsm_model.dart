import 'dart:convert';

/// Machine kind for BLoC subclasses.
const kFsmKindBloc = 'bloc';

/// Machine kind for Cubit subclasses.
const kFsmKindCubit = 'cubit';

/// Machine kind for enum-backed FSMs.
const kFsmKindEnum = 'enum';

/// Source anchor of a machine element (file + 1-based line).
class FsmAnchor {
  /// Project-relative file path.
  final String file;

  /// 1-based line number.
  final int line;

  /// Creates an anchor.
  const FsmAnchor(this.file, this.line);

  /// Serializes to JSON.
  Map<String, Object> toJson() => {'file': file, 'line': line};

  @override
  String toString() => '$file:$line';
}

/// One state transition of a machine.
class FsmTransition {
  /// Source state name, or null when the handler is not guarded by a
  /// `state is X` check (rendered as the `any` pseudo-state).
  final String? from;

  /// Target state name, or `(expression)` for non-constructor emits.
  final String to;

  /// Event label (event type for blocs, method name for cubits/enums).
  final String event;

  /// Where the transition was found.
  final FsmAnchor anchor;

  /// Creates a transition.
  const FsmTransition({
    required this.from,
    required this.to,
    required this.event,
    required this.anchor,
  });

  /// Serializes to JSON.
  Map<String, Object?> toJson() => {
        'from': from,
        'to': to,
        'event': event,
        'anchor': anchor.toJson(),
      };
}

/// A single extracted state machine.
class FsmMachine {
  /// Machine identifier (owning class name).
  final String id;

  /// Machine kind: `bloc`, `cubit` or `enum`.
  final String kind;

  /// Project-relative file declaring the machine.
  final String file;

  /// Declared state type (bloc/cubit state class or enum name).
  final String? stateType;

  /// Initial state when statically known (constructor super argument or
  /// field initializer).
  String? initialState;

  /// All known state names (declared subtypes / enum constants plus
  /// emitted types).
  final Set<String> states;

  /// Extracted transitions.
  final List<FsmTransition> transitions;

  /// Class declaration line.
  final int line;

  /// Creates a machine.
  FsmMachine({
    required this.id,
    required this.kind,
    required this.file,
    required this.line,
    this.stateType,
    Set<String>? states,
    List<FsmTransition>? transitions,
  })  : states = states ?? <String>{},
        transitions = transitions ?? <FsmTransition>[];

  /// Repo-qualified machine key: `<alias>:<id>` when the file anchor
  /// carries a repo alias (multi-repo runs), plain id otherwise.
  String get key {
    final colon = file.indexOf(':');
    return colon < 0 ? id : '${file.substring(0, colon)}:$id';
  }

  /// States never used as a transition target (except the initial one).
  List<String> get neverEmitted {
    final targets = transitions.map((t) => t.to).toSet();
    return states
        .where((s) => s != initialState && !targets.contains(s))
        .toList()
      ..sort();
  }

  /// States with no outgoing transitions (terminal candidates). A
  /// guarded transition counts as outgoing for its source; an unguarded
  /// (`any`) transition counts as an escape path for every state except
  /// its own target (for the target it is a self-loop). Dynamic targets
  /// count as escapes for every state.
  List<String> get deadEnds {
    final sources = transitions.map((t) => t.from).whereType<String>().toSet();
    final anyTargets =
        transitions.where((t) => t.from == null).map((t) => t.to).toSet();
    return states.where((state) {
      if (sources.contains(state)) return false;
      final hasEscape = anyTargets.any((target) => target != state);
      return !hasEscape;
    }).toList()
      ..sort();
  }

  /// External entry points: public events/methods that drive
  /// transitions (private helpers like `_transition` are internal).
  List<String> get entryPoints {
    final events = transitions
        .map((t) => t.event)
        .where((e) => !e.startsWith('_') && e != '(event)')
        .toSet()
        .toList()
      ..sort();
    return events;
  }

  /// Count of emits whose target is not a recognizable constructor call.
  int get dynamicEmits =>
      transitions.where((t) => t.to == '(expression)').length;

  /// Serializes to JSON.
  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind,
        'file': file,
        'line': line,
        'stateType': stateType,
        'initialState': initialState,
        'states': states.toList()..sort(),
        'transitions': transitions.map((t) => t.toJson()).toList(),
        'neverEmitted': neverEmitted,
        'deadEnds': deadEnds,
      };

  /// Renders this machine as a Mermaid `stateDiagram-v2` block.
  String toMermaid() {
    final buffer = StringBuffer('stateDiagram-v2\n');
    buffer.writeln('    %% $id ($kind) — $file:$line');
    if (initialState != null) {
      buffer.writeln('    [*] --> $initialState');
    }
    for (final transition in transitions) {
      final from = transition.from ?? 'any';
      buffer.writeln('    $from --> ${transition.to}: ${transition.event}');
    }
    for (final exit in deadEnds) {
      buffer.writeln('    $exit --> [*]');
    }
    return buffer.toString();
  }
}

/// The whole extracted map.
class FsmMap {
  /// Extracted machines, sorted by id.
  final List<FsmMachine> machines;

  /// Number of files scanned.
  final int filesScanned;

  /// Creates a map.
  FsmMap(this.machines, this.filesScanned);

  /// Machines of one kind.
  int countOf(String kind) => machines.where((m) => m.kind == kind).length;

  /// Serializes to a JSON string.
  String toJsonString() => const JsonEncoder.withIndent('  ').convert({
        'filesScanned': filesScanned,
        'machines': machines.map((m) => m.toJson()).toList(),
      });

  /// Renders every machine as a Markdown document with Mermaid blocks.
  String toMarkdown() {
    final buffer = StringBuffer('# FSM map\n\n');
    buffer.writeln('Scanned $filesScanned files; '
        '${machines.length} machines '
        '(${countOf(kFsmKindBloc)} blocs, ${countOf(kFsmKindCubit)} cubits, '
        '${countOf(kFsmKindEnum)} enum FSMs).\n');
    buffer.writeln('`any` = handler without a `state is X` guard; '
        '`(expression)` = emit target is not a constructor call.\n');
    for (final machine in machines) {
      buffer.writeln('## ${machine.id} (${machine.kind})\n');
      buffer.writeln('`${machine.file}:${machine.line}`\n');
      buffer.writeln('```mermaid\n${machine.toMermaid()}```\n');
      if (machine.entryPoints.isNotEmpty) {
        buffer.writeln('- entry: ${machine.entryPoints.join(', ')}');
      }
      if (machine.neverEmitted.isNotEmpty) {
        buffer.writeln(
            '- no constant targets: ${machine.neverEmitted.join(', ')}');
      }
      if (machine.deadEnds.isNotEmpty) {
        buffer.writeln('- dead ends: ${machine.deadEnds.join(', ')}');
      }
      if (machine.dynamicEmits > 0) {
        buffer.writeln('- dynamic emits: ${machine.dynamicEmits}');
      }
      buffer.writeln();
    }
    return buffer.toString();
  }
}
