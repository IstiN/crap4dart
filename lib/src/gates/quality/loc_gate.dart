import 'dart:io';

import 'package:glob/glob.dart';
import 'package:path/path.dart' as p;

import '../../config/config.dart';
import '../../files/part_families.dart';
import '../gate.dart';
import '../gate_context.dart';
import '../gate_ids.dart';

/// One `entries` rule: a path glob and the line limit it sets.
typedef _LocEntry = ({Glob glob, int maxLines});

/// The `loc` gate: fails files longer than `gates.loc.max_lines`.
/// Per-path overrides may relax or tighten the limit via `entries`.
///
/// With `is_aggregate_parts: true` a library and its `part` files are one
/// unit: the gate sums the parent with its non-excluded parts and applies
/// the parent's limit, reporting at the parent's first `part` directive.
class LocGate implements Gate {
  /// Creates a [LocGate].
  const LocGate();

  @override
  String get id => GateIds.loc;

  @override
  Future<GateResult> run(GateContext context) async {
    final config = context.config.gates.loc;
    final globs = [
      for (final entry in config.entries)
        for (final path in entry.paths)
          (glob: Glob(path), maxLines: entry.maxLines),
    ];
    final families = config.isAggregateParts
        ? PartFamilies.of(context.files)
        : const <String, PartFamily>{};
    final memberOf = <String, PartFamily>{
      for (final family in families.values)
        for (final part in family.parts) p.normalize(p.absolute(part)): family,
    };
    final violations = <GateViolation>[];
    var checked = 0;
    for (final file in context.files) {
      if (context.matchesAnyGlob(file, config.exclude)) continue;
      final key = p.normalize(p.absolute(file));
      final family = families[key] ?? memberOf[key];
      if (family != null) {
        if (file != family.parent) continue; // counted via its parent
        checked += _checkFamily(context, config, globs, family, violations);
        continue;
      }
      checked += _checkStandalone(context, config, globs, file, violations);
    }
    final summary = violations.isEmpty
        ? '$checked files within $checked limits'
        : '${violations.length}/$checked files over their limit';
    return violations.isEmpty
        ? GateResult.pass(id, summary: summary)
        : GateResult.fail(id, violations, summary: summary);
  }

  /// Checks one standalone (non-member) file; returns 1 for the counted
  /// unit and appends a violation when it exceeds its limit.
  int _checkStandalone(
    GateContext context,
    LocGateConfig config,
    List<_LocEntry> globs,
    String file,
    List<GateViolation> violations,
  ) {
    final relative = context.relativePath(file);
    final maxLines = _limitFor(relative, config.maxLines, globs);
    final lines = _lineCount(File(file).readAsStringSync());
    if (lines > maxLines) {
      violations.add(
        GateViolation(
          file: relative,
          message: '$lines lines > max $maxLines',
        ),
      );
    }
    return 1;
  }

  /// Checks [family] as one aggregate unit; appends at most one violation
  /// (at the parent) and returns 1 for the counted unit.
  int _checkFamily(
    GateContext context,
    LocGateConfig config,
    List<_LocEntry> globs,
    PartFamily family,
    List<GateViolation> violations,
  ) {
    var total = 0;
    var fileCount = 0;
    for (final file in [family.parent, ...family.parts]) {
      if (context.matchesAnyGlob(file, config.exclude)) continue;
      total += _lineCount(File(file).readAsStringSync());
      fileCount++;
    }
    final relative = context.relativePath(family.parent);
    final maxLines = _limitFor(relative, config.maxLines, globs);
    if (total > maxLines) {
      violations.add(
        GateViolation(
          file: relative,
          line: family.firstPartLine,
          message: '$total lines across $fileCount files > max $maxLines',
        ),
      );
    }
    return 1;
  }

  /// The effective limit for [relative]: the first matching entry's
  /// threshold, or [defaultMax].
  int _limitFor(
    String relative,
    int defaultMax,
    List<_LocEntry> globs,
  ) {
    for (final entry in globs) {
      if (entry.glob.matches(relative)) return entry.maxLines;
    }
    return defaultMax;
  }

  int _lineCount(String content) {
    if (content.isEmpty) return 0;
    final newlines = '\n'.allMatches(content).length;
    return content.endsWith('\n') ? newlines : newlines + 1;
  }
}
