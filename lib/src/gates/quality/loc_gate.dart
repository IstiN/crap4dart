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
/// Violations are ranked most-over-limit first so the biggest offender
/// leads the report.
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
    final units = _Units.of(context, config);
    final flagged = <_Flagged>[];
    var checked = 0;
    for (final file in context.files) {
      if (context.matchesAnyGlob(file, config.exclude)) continue;
      final entry = units.check(context, config, globs, file);
      if (entry != null) flagged.add(entry);
      checked++;
    }
    flagged.sort(_byExcess);
    final violations = [
      for (final entry in flagged) entry.violation,
    ];
    final summary = violations.isEmpty
        ? '$checked files within $checked limits'
        : '${violations.length}/$checked files over their limit';
    return violations.isEmpty
        ? GateResult.pass(id, summary: summary)
        : GateResult.fail(id, violations, summary: summary);
  }

  /// Most-over-limit first, ties by path — the biggest offender is the
  /// first thing a reader sees.
  static int _byExcess(_Flagged a, _Flagged b) {
    final byExcess = b.excess.compareTo(a.excess);
    return byExcess != 0
        ? byExcess
        : a.violation.file.compareTo(b.violation.file);
  }

  /// Checks one standalone (non-member) file; returns its flagged entry,
  /// or `null` when it is within its limit.
  static _Flagged? _checkStandalone(
    GateContext context,
    LocGateConfig config,
    List<_LocEntry> globs,
    String file,
  ) {
    final relative = context.relativePath(file);
    final maxLines = _limitFor(relative, config.maxLines, globs);
    final lines = _lineCount(File(file).readAsStringSync());
    if (lines > maxLines) {
      return _Flagged(
        violation: GateViolation(
          file: relative,
          message: '$lines lines > max $maxLines',
        ),
        excess: lines - maxLines,
      );
    }
    return null;
  }

  /// Checks [family] as one aggregate unit; returns its flagged entry, or
  /// `null` when the aggregate is within the limit.
  static _Flagged? _checkFamily(
    GateContext context,
    LocGateConfig config,
    List<_LocEntry> globs,
    PartFamily family,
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
      return _Flagged(
        violation: GateViolation(
          file: relative,
          line: family.firstPartLine,
          message: '$total lines across $fileCount files > max $maxLines',
        ),
        excess: total - maxLines,
      );
    }
    return null;
  }

  /// The effective limit for [relative]: the first matching entry's
  /// threshold, or [defaultMax].
  static int _limitFor(String relative, int defaultMax, List<_LocEntry> globs) {
    for (final entry in globs) {
      if (entry.glob.matches(relative)) return entry.maxLines;
    }
    return defaultMax;
  }

  static int _lineCount(String content) {
    if (content.isEmpty) return 0;
    final newlines = '\n'.allMatches(content).length;
    return content.endsWith('\n') ? newlines : newlines + 1;
  }
}

/// A violation over its limit, carrying how far over it is for ranking.
class _Flagged {
  /// The rendered violation.
  final GateViolation violation;

  /// Lines over the limit.
  final int excess;

  /// Creates an entry for [violation] that is [excess] lines over.
  const _Flagged({required this.violation, required this.excess});
}

/// The units the gate checks: part families plus a member lookup.
class _Units {
  /// Families keyed by normalized absolute parent path.
  final Map<String, PartFamily> _families;

  /// Every family member -> its family, normalized absolute paths.
  final Map<String, PartFamily> _memberOf;

  /// Wraps [families] and [memberOf].
  const _Units(this._families, this._memberOf);

  /// Builds the units for [context]: families only when the gate is in
  /// aggregate mode, members indexed for parent-vs-part dispatch.
  static _Units of(GateContext context, LocGateConfig config) {
    final families = config.isAggregateParts
        ? PartFamilies.of(context.files)
        : const <String, PartFamily>{};
    final memberOf = <String, PartFamily>{
      for (final family in families.values)
        for (final part in family.parts) p.normalize(p.absolute(part)): family,
    };
    return _Units(families, memberOf);
  }

  /// Checks [file]: family aggregates go through the parent, everything
  /// else is standalone. Returns the flagged entry, or `null` when the
  /// unit is within its limit (or is a part counted via its parent).
  _Flagged? check(
    GateContext context,
    LocGateConfig config,
    List<_LocEntry> globs,
    String file,
  ) {
    final key = p.normalize(p.absolute(file));
    final family = _families[key] ?? _memberOf[key];
    if (family == null) {
      return LocGate._checkStandalone(context, config, globs, file);
    }
    if (file != family.parent) return null; // counted via its parent
    return LocGate._checkFamily(context, config, globs, family);
  }
}
