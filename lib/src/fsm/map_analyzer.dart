import '../analysis/dart_parser.dart';
import 'bloc_extractor.dart';
import 'class_index.dart';
import 'enum_fsm_extractor.dart';
import 'fsm_model.dart';

/// Runs all deterministic FSM extractors over the parsed project units
/// and returns the combined map (AST-first, no LLM involved).
class FsmMapAnalyzer {
  /// Analyzes [units] (paths must be project-relative) and returns the
  /// extracted machines sorted by id.
  FsmMap analyze(List<ParsedUnit> units) {
    final index = ProjectIndex.build(units);
    final bloc = BlocExtractor();
    final enumFsm = EnumFsmExtractor();
    final machines = <FsmMachine>[];
    for (final parsed in units) {
      machines.addAll(bloc.extract(parsed, parsed.path, index));
      machines.addAll(enumFsm.extract(parsed, parsed.path, index));
    }
    for (final machine in machines) {
      final seen = <String>{};
      machine.transitions
          .retainWhere((t) => seen.add('${t.from}|${t.to}|${t.event}'));
    }
    machines.sort((a, b) => a.id.compareTo(b.id));
    return FsmMap(machines, units.length);
  }
}
