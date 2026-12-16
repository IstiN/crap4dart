import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../analysis/dart_parser.dart';
import '../files/source_finder.dart';
import '../fsm/combined_renderer.dart';
import '../fsm/coverage_overlay.dart';
import '../fsm/fsm_model.dart';
import '../fsm/map_analyzer.dart';
import '../fsm/cycles.dart';
import '../fsm/structure_extractor.dart';
import '../fsm/structure_renderer.dart';
import '../fsm/viewer_template.dart';
import 'exit_codes.dart';

/// The `map` command: deterministic AST-first extraction of explicit
/// state machines (bloc/cubit `emit` graphs and enum-backed FSMs) into a
/// Mermaid storyboard + JSON graph. Informational: always exits 0 on
/// success; no LLM calls are made.
class MapCommand extends Command<int> {
  /// Project root override (default: the current working directory).
  final String? projectRoot;

  List<ImportCycle> _cycles = const [];
  Set<String> _cycleMembers = const {};

  @override
  final String name = 'map';

  @override
  final String description = 'Extract explicit state machines (BLoC, Cubit, '
      'enum FSMs) into a Mermaid map + JSON graph (AST-first).';

  /// Creates a [MapCommand].
  MapCommand({this.projectRoot}) {
    argParser.addOption(
      'output',
      defaultsTo: 'build/fsm_map',
      help: 'Directory for map.md, map.json and map.html.',
    );
  }

  @override
  Future<int> run() async {
    final root = projectRoot ?? Directory.current.path;
    final finder = const SourceFinder();
    final List<String> files;
    try {
      files = argResults!.rest.isEmpty
          ? finder.findDefaultSources(root)
          : finder.expandPaths(argResults!.rest
              .map((r) => p.isAbsolute(r) ? r : p.join(root, r))
              .toList());
    } on FileSystemException catch (e) {
      stderr.writeln('map: ${e.message}');
      return ExitCodes.usageError;
    }
    final units = _parseAll(files, root);
    final map = FsmMapAnalyzer().analyze(units);
    final coverage = _buildCoverage(root, argResults!.rest);
    final renderer = FsmCombinedRenderer();
    final combined = renderer.render(map, coverage);
    final counts = renderer.counts(map, coverage);
    final structure = StructureExtractor().build(units, machinesByFile: {
      for (final m in map.machines) m.file: [m.id],
    });
    final structureRenderer = StructureRenderer();
    _cycles = ImportCycles().compute(structure);
    _cycleMembers = {for (final c in _cycles) ...c.files};
    final outDir = Directory(p.join(root, argResults!['output'] as String))
      ..createSync(recursive: true);
    _writeOutputs(outDir, map, combined, coverage, counts, renderer, structure,
        structureRenderer);
    _printSummary(map, outDir);
    _printCoverage(counts, coverage);
    final fileCounts = _fileCounts(structure, coverage);
    _printCycles(_cycles);
    stdout.writeln('Structure: ${structure.nodes.length} files, '
        '${structure.edgeCount} import edges, '
        '${structure.entries.length} entry points, '
        '${structure.leaves.length} leaves');
    if (coverage.hasData) {
      stdout.writeln('File coverage: ${fileCounts.$1} covered, '
          '${fileCounts.$2} partial, ${fileCounts.$3} uncovered (red), '
          '${fileCounts.$4} unknown');
    }
    return ExitCodes.success;
  }

  List<ParsedUnit> _parseAll(List<String> files, String root) {
    final parser = DartParser();
    final units = <ParsedUnit>[];
    final aliases = _repoAliases(root, argResults!.rest);
    for (final file in files) {
      final repoRoot = _repoRootFor(file, root, aliases);
      final rel = p.relative(file, from: repoRoot.$1);
      final alias = repoRoot.$2;
      final anchor = alias.isEmpty ? rel : '$alias:$rel';
      try {
        units.add(parser.parse(
          content: File(file).readAsStringSync(),
          path: anchor,
        ));
      } on DartParseException catch (e) {
        stderr.writeln('map: skipping ${e.path} (parse error)');
      }
    }
    return units;
  }

  /// Repo roots and their aliases: (absolute repoRoot, alias). Alias is
  /// the pubspec package name (fallback: directory basename); '' for the
  /// default single-project run.
  List<(String, String)> _repoAliases(String root, List<String> rest) {
    if (rest.isEmpty) return [(root, '')];
    final seen = <String>{};
    final aliases = <(String, String)>[];
    const containers = {'lib', 'bin', 'packages', 'sdk', 'tool', 'test'};
    for (final arg in rest) {
      final abs = p.isAbsolute(arg) ? arg : p.join(root, arg);
      final repoRoot =
          containers.contains(p.basename(abs)) ? p.dirname(abs) : abs;
      if (!seen.add(repoRoot)) continue;
      var alias = _aliasFor(repoRoot);
      if (aliases.any((a) => a.$2 == alias)) {
        // Same pubspec name in two repos (app vendors the harness):
        // disambiguate with the repository directory name.
        alias = p.basename(repoRoot);
      }
      aliases.add((repoRoot, alias));
    }
    return aliases;
  }

  String _aliasFor(String repoRoot) {
    final pubspec = File(p.join(repoRoot, 'pubspec.yaml'));
    if (pubspec.existsSync()) {
      final match = RegExp(r'^name:\s*(\S+)', multiLine: true)
          .firstMatch(pubspec.readAsStringSync());
      if (match != null) return match.group(1)!;
    }
    return p.basename(repoRoot);
  }

  (String, String) _repoRootFor(
    String file,
    String root,
    List<(String, String)> aliases,
  ) {
    (String, String) best = aliases.first;
    for (final candidate in aliases) {
      if (p.isWithin(candidate.$1, file) || file == candidate.$1) {
        final bestMatches = p.isWithin(best.$1, file) || file == best.$1;
        if (!bestMatches || candidate.$1.length > best.$1.length) {
          best = candidate;
        }
      }
    }
    return best;
  }

  void _writeOutputs(
    Directory outDir,
    FsmMap map,
    String combined,
    FsmCoverageOverlay coverage,
    ({int covered, int uncovered, int unknown}) counts,
    FsmCombinedRenderer renderer,
    StructureGraph structure,
    StructureRenderer structureRenderer,
  ) {
    final legend = 'Red = no covered incoming transition (LCOV), '
        'grey = not measured, ❌ = uncovered transition line. '
        'States: ${counts.covered} covered, ${counts.uncovered} uncovered, '
        '${counts.unknown} without data.';
    final combinedSection = '# Combined FSM map\n\n$legend\n\n'
        '```mermaid\n$combined```\n\n';
    File(p.join(outDir.path, 'map.md'))
        .writeAsStringSync(combinedSection + map.toMarkdown());
    File(p.join(outDir.path, 'map.json'))
        .writeAsStringSync(_structureJson(map, structure));
    final viewerData = {
      'nodeInfo': {
        ...renderer.nodeInfo(map, coverage),
        ...structureRenderer.nodeInfo(structure, coverage),
      },
      'codeElements': structureRenderer.cytoscapeElements(structure, coverage,
          cycleMembers: _cycleMembers),
      'codePositions': structureRenderer.positions(structure),
      'fsmElements': renderer.cytoscapeElements(map, coverage),
      'machineList': [
        for (final m in map.machines) {'id': m.key, 'label': m.key}
      ],
      'groupList': [
        for (final g in structure.nodes.values.map((n) => n.group).toSet())
          {'id': 'dir:$g', 'label': g}
      ],
    };
    File(p.join(outDir.path, 'map.html'))
        .writeAsStringSync(_toHtml(map, legend, jsonEncode(viewerData)));
  }

  String _structureJson(FsmMap map, StructureGraph structure) {
    final base = map.toJsonString();
    final structurePart = ',"structure": {'
        '"files": ${structure.nodes.length},'
        '"edges": ${structure.edgeCount},'
        '"cycles": ['
        '${_cycles.map((c) => '{"size": ${c.size}, "files": ${c.files}}').join(',')}'
        ']}';
    return '${base.substring(0, base.length - 1)}$structurePart}';
  }

  FsmCoverageOverlay _buildCoverage(String root, List<String> rest) {
    final overlay = FsmCoverageOverlay();
    final candidates = <String, String>{
      for (final (repoRoot, alias) in _repoAliases(root, rest))
        repoRoot: alias.isEmpty ? '' : '$alias:',
    };
    for (final entry in candidates.entries) {
      final file = File(p.join(entry.key, 'coverage', 'lcov.info'));
      if (file.existsSync()) {
        overlay.addLcov(entry.value, file.readAsStringSync(),
            projectRoot: entry.key);
      }
    }
    return overlay;
  }

  void _printCycles(List<ImportCycle> cycles) {
    if (cycles.isEmpty) {
      stdout.writeln('Import cycles: none');
      return;
    }
    stdout.writeln('Import cycles: ${cycles.length} groups '
        '(largest: ${cycles.first.size} files)');
    for (final cycle in cycles.take(3)) {
      stdout.writeln('  ${cycle.size} files: '
          '${cycle.files.take(3).join(', ')}'
          '${cycle.size > 3 ? ', …' : ''}');
    }
  }

  (int, int, int, int) _fileCounts(
    StructureGraph structure,
    FsmCoverageOverlay coverage,
  ) {
    var covered = 0, partial = 0, uncovered = 0, unknown = 0;
    for (final node in structure.nodes.values) {
      final stats = coverage.fileStats(node.file);
      if (stats == null) {
        unknown++;
      } else if (stats.covered == 0) {
        uncovered++;
      } else if (stats.covered < stats.total) {
        partial++;
      } else {
        covered++;
      }
    }
    return (covered, partial, uncovered, unknown);
  }

  void _printCoverage(
    ({int covered, int uncovered, int unknown}) counts,
    FsmCoverageOverlay coverage,
  ) {
    if (!coverage.hasData) {
      stdout.writeln('Combined coverage: no coverage/lcov.info found — '
          'states unmarked in the combined map');
      return;
    }
    stdout.writeln('Combined coverage: ${counts.covered} covered, '
        '${counts.uncovered} uncovered (red), ${counts.unknown} without '
        'data (grey = not measured) — lcov: ${coverage.prefixes.join(', ')}');
  }

  void _printSummary(FsmMap map, Directory outDir) {
    stdout.writeln('FSM map: ${map.machines.length} machines '
        '(${map.countOf('bloc')} blocs, ${map.countOf('cubit')} cubits, '
        '${map.countOf('enum')} enum FSMs) '
        'from ${map.filesScanned} files');
    for (final machine in map.machines) {
      _printMachine(machine);
    }
    stdout.writeln('Written: ${outDir.path}/map.md, map.json, map.html');
  }

  void _printMachine(FsmMachine machine) {
    stdout.writeln('  ${machine.id} (${machine.kind}) '
        '${machine.file}:${machine.line} — '
        '${machine.states.length} states, '
        '${machine.transitions.length} transitions'
        '${machine.initialState != null ? ', initial: ${machine.initialState}' : ''}');
    if (machine.entryPoints.isNotEmpty) {
      stdout.writeln('    entry: ${machine.entryPoints.join(', ')}');
    }
    if (machine.deadEnds.isNotEmpty) {
      stdout.writeln('    exit: ${machine.deadEnds.join(', ')}');
    }
    if (machine.neverEmitted.isNotEmpty) {
      stdout.writeln(
          '    no constant targets: ${machine.neverEmitted.join(', ')}');
    }
    if (machine.dynamicEmits > 0) {
      stdout.writeln('    dynamic emits: ${machine.dynamicEmits}');
    }
  }

  String _toHtml(FsmMap map, String legend, String viewerData) {
    final buffer = StringBuffer('<!doctype html>\n<html><head>'
        '<meta charset="utf-8"><title>FSM map</title>\n'
        '$fsmViewerHead</head><body>\n<h1>Combined FSM map</h1>\n');
    buffer.writeln('<p>$legend</p>');
    buffer.writeln('<p>Scroll = zoom, drag = pan, hover a state for '
        'details, click to pin its anchor.</p>');
    buffer.writeln('<div id="fsmToolbar">'
        '<button id="codeTab" onclick="fsmActivate(\'code\')">Code map</button> '
        '<button id="fsmTab" onclick="fsmActivate(\'fsm\')">FSM machines</button> '
        '<button id="fsmFit">Fit all</button> '
        '<button id="fsmZoomIn">+</button>'
        '<button id="fsmZoomOut">−</button> '
        '<select id="fsmScope"><option value="">All</option></select> '
        '<input id="fsmSearch" placeholder="search label" size="14"/> '
        '<button id="fsmUncovered">Highlight uncovered</button> '
        '<span class="fsmLegend">'
        '<span style="background:#ffcccc">uncovered</span>'
        '<span style="background:#fff3cd">partial</span>'
        '<span style="background:#eeeeee">unknown</span>'
        '<span style="background:#ffffff;border:1px solid #667788">covered'
        '</span></span></div>');
    buffer.writeln('<div id="fsmSelected"></div>');
    buffer.writeln('<div id="cyCode" class="cyView"></div>');
    buffer
        .writeln('<div id="cyFsm" class="cyView" style="display:none"></div>');
    buffer.writeln('<div id="fsmTooltip"></div>');
    buffer.writeln('<script>window.viewerData = $viewerData;</script>');
    buffer.writeln(fsmViewerScript);
    buffer.writeln('<h1>Per-machine maps</h1>');
    for (final machine in map.machines) {
      buffer.writeln('<h2>${machine.id} (${machine.kind})</h2>');
      buffer.writeln('<div><code>${machine.file}:${machine.line}</code></div>');
      buffer.writeln('<pre class="mermaid">${machine.toMermaid()}</pre>');
    }
    buffer.writeln('</body></html>');
    return buffer.toString();
  }
}
