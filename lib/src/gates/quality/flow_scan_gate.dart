import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/line_info.dart';

import '../gate.dart';
import '../gate_context.dart';

/// A finding ready to become a violation: message plus 1-based line.
typedef FlowFinding = ({String message, int line});

/// Shared scanner base for the flow-shape gates: counts every visited
/// `if` statement (reported in the gate summary) and collects
/// [FlowFinding]s with their source lines.
abstract class FindingScanner extends RecursiveAstVisitor<void> {
  /// Line info used to resolve finding lines.
  final LineInfo lineInfo;

  /// Findings collected so far.
  final findings = <FlowFinding>[];

  /// Number of `if` statements visited.
  var constructs = 0;

  /// Creates a [FindingScanner].
  FindingScanner(this.lineInfo);

  /// Records [message] at [node]'s source line.
  void add(AstNode node, String message) {
    findings.add(
      (
        message: message,
        line: lineInfo.getLocation(node.offset).lineNumber,
      ),
    );
  }
}

/// Shared run loop for the flow-shape gates (`collapsible_flow`,
/// `redundant_else`): scans every configured file with a
/// [FindingScanner], reports the findings as violations and summarizes
/// the checked construct count.
///
/// Extracted from the two gates so the scan/report scaffolding lives
/// exactly once — the repo's own `duplication` gate flags copies.
abstract class FlowScanGate implements Gate {
  /// Creates a [FlowScanGate].
  const FlowScanGate();

  /// Summary fragment for a clean run, e.g. `no collapsible flow`.
  String get cleanSummary;

  /// Noun phrase for findings, e.g. `collapsible-flow findings`.
  String get findingNoun;

  /// Builds the scanner for one file.
  FindingScanner scannerFor(LineInfo lineInfo);

  @override
  Future<GateResult> run(GateContext context) async {
    final violations = <GateViolation>[];
    var checked = 0;
    for (final file in context.files) {
      final parsed = context.parsed(file);
      final scanner = scannerFor(parsed.lineInfo);
      parsed.unit.accept(scanner);
      checked += scanner.constructs;
      for (final (message: message, line: line) in scanner.findings) {
        violations.add(
          GateViolation(
            file: context.relativePath(file),
            line: line,
            message: message,
          ),
        );
      }
    }
    final summary = violations.isEmpty
        ? '$checked if statements checked, $cleanSummary'
        : '${violations.length} $findingNoun '
            '($checked if statements checked)';
    return violations.isEmpty
        ? GateResult.pass(id, summary: summary)
        : GateResult.fail(id, violations, summary: summary);
  }
}
