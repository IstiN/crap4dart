import '../../analysis/dart_parser.dart';
import '../../fsm/cycles.dart';
import '../../fsm/structure_extractor.dart';
import '../gate.dart';
import '../gate_context.dart';
import '../gate_ids.dart';

/// The `import_cycles` gate: reports strongly connected import groups
/// larger than `max_cycle_size`. Cyclic facade libraries (file exports
/// the facade, the facade imports the file back) hide the real module
/// size behind per-file limits and make units untestable in isolation;
/// the remedy is `part`/`part of` or a one-directional module split.
class ImportCyclesGate implements Gate {
  /// Creates the gate.
  const ImportCyclesGate();

  @override
  String get id => GateIds.importCycles;

  @override
  Future<GateResult> run(GateContext context) async {
    final settings = context.config.gates.quality.importCycles;
    final units = <ParsedUnit>[
      for (final file in context.files)
        ParsedUnit(
          unit: context.parsed(file).unit,
          lineInfo: context.parsed(file).lineInfo,
          path: context.relativePath(file),
        ),
    ];
    final graph = StructureExtractor().build(units);
    final cycles = ImportCycles().compute(graph);
    final violations = [
      for (final cycle in cycles)
        if (cycle.size > settings.maxCycleSize)
          GateViolation(
            file: cycle.files.first,
            line: 1,
            message: 'import cycle of ${cycle.size} files: '
                '${cycle.files.take(3).join(', ')}'
                '${cycle.size > 3 ? ', …' : ''} — convert facade libraries '
                'to part/part of or split the module',
          ),
    ];
    return violations.isEmpty
        ? GateResult.pass(id,
            summary: 'no import cycles above ${settings.maxCycleSize} files')
        : GateResult.fail(
            id,
            violations,
            summary: '${violations.length} import cycle groups above '
                '${settings.maxCycleSize} files',
          );
  }
}
