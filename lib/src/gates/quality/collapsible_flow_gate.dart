import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/source/line_info.dart';

import '../gate_ids.dart';
import 'flow_scan_gate.dart';

/// The `collapsible_flow` gate: flags control-flow nesting that a
/// semantics-preserving mechanical rewrite can flatten.
///
/// One check:
///
/// 1. **Collapsible if** — `if (a) { if (b) X }` with no `else` on
///    either level merges into `if (a && b) X`. Short-circuit `&&`
///    preserves evaluation order, so the merge is always equivalent
///    (including `await`ed or side-effecting conditions). Pattern
///    conditions (`if (x case P)`) are never merged — a pattern cannot
///    be expressed as a `&&` operand.
///
/// The former redundant-else check lives in the separate
/// `redundant_else` gate since issue #40: style flattening rather
/// than complexity reduction, and its guidance produced control-flow
/// regressions inside loop walks. The chain-flattening hint was
/// dropped entirely (else-if chains are idiomatic and are not
/// flagged by design).
///
/// Every finding is correct code — this gate trades flatness, not
/// bugs. Default severity is therefore `warning`. Independently
/// validated by DCM's `avoid-collapsible-if`.
class CollapsibleFlowGate extends FlowScanGate {
  /// Creates a [CollapsibleFlowGate].
  const CollapsibleFlowGate();

  @override
  String get id => GateIds.collapsibleFlow;

  @override
  String get cleanSummary => 'no collapsible flow';

  @override
  String get findingNoun => 'collapsible-flow findings';

  @override
  FindingScanner scannerFor(LineInfo lineInfo) => _Scanner(lineInfo);
}

class _Scanner extends FindingScanner {
  _Scanner(super.lineInfo);

  @override
  void visitIfStatement(IfStatement node) {
    constructs++;
    _checkCollapsibleIf(node);
    super.visitIfStatement(node);
  }

  /// Check 1: `if (a) { if (b) X }` — no `else`, no pattern condition
  /// on either level, the then-branch contains only the inner if.
  void _checkCollapsibleIf(IfStatement node) {
    if (node.elseStatement != null || node.caseClause != null) return;
    final inner = _singleInnerIf(node.thenStatement);
    if (inner == null) return;
    if (inner.elseStatement != null || inner.caseClause != null) return;
    add(
      node,
      'nested if can be merged into a single condition with `&&`',
    );
  }

  /// The single inner `if` of a collapsible then-branch: either an
  /// unbraced if, or a block whose only statement is an if. `null`
  /// when the branch has any other shape.
  IfStatement? _singleInnerIf(Statement then) {
    if (then is IfStatement) return then;
    if (then is Block && then.statements.length == 1) {
      final only = then.statements.first;
      return only is IfStatement ? only : null;
    }
    return null;
  }
}
