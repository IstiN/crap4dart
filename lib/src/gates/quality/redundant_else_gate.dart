import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/source/line_info.dart';

import '../gate_ids.dart';
import 'flow_scan_gate.dart';

/// The loop-context caveat appended to every finding of this gate:
/// the detector proves the *then* exits, but says nothing about what
/// the flattened chain must preserve per iteration.
const String _loopCaveat = 'inside a loop, a trailing terminal return '
    'belongs after the loop, not in the body — verify the moved '
    'statement is reached on the same conditions as the removed else';

/// The `redundant_else` gate: flags an `else` (or `else if`) following
/// an always-exiting then-branch. Split out of `collapsible_flow`
/// (issue #40): these two checks are style flattening, not complexity
/// reduction, and two consumer transforms that followed their guidance
/// inside `while`/`for` walks produced control-flow regressions.
///
/// Two checks:
///
/// 1. **Redundant else** — `if (c) { return X; } else { Y }` where the
///    then-branch *always exits* (`return`, `break`, `continue`,
///    `throw`, `rethrow`, a block ending in one of those, an if-chain
///    whose every branch exits, or a try whose body and non-empty
///    finally exit): the `else` is redundant — dedent its body. An
///    inner `if` *without* an `else` never counts as exiting: control
///    falls through when its condition is false, so dedenting would
///    change behavior.
/// 2. **Chain after terminal then** — an `else if` following an
///    always-exiting then-branch. The whole chain wants a guard
///    sequence or a dispatch table; that rewrite is not mechanical, so
///    this check only points at it (no fix-shaped message).
///
/// Both messages carry the loop-context caveat: a per-iteration
/// fall-through proof is required before any dedent/flatten. Default
/// severity is `warning` (reported, not failing) — every finding is
/// correct code, and the rewrite must be verified per site; raise to
/// `error` only after a campaign has proven the shapes safe.
/// Independently validated by DCM's `avoid-redundant-else`.
class RedundantElseGate extends FlowScanGate {
  /// Creates a [RedundantElseGate].
  const RedundantElseGate();

  @override
  String get id => GateIds.redundantElse;

  @override
  String get cleanSummary => 'no redundant else';

  @override
  String get findingNoun => 'redundant-else findings';

  @override
  FindingScanner scannerFor(LineInfo lineInfo) => _Scanner(lineInfo);
}

class _Scanner extends FindingScanner {
  _Scanner(super.lineInfo);

  @override
  void visitIfStatement(IfStatement node) {
    constructs++;
    _checkAlwaysExitingThen(node);
    super.visitIfStatement(node);
  }

  /// An always-exiting then-branch makes a plain `else` redundant
  /// (dedent) and turns an `else if` into a chain flattening hint.
  /// Both messages carry the loop-context caveat: the detector proves
  /// the then exits, not that the flattened shape preserves the
  /// per-iteration fall-through of the original chain.
  void _checkAlwaysExitingThen(IfStatement node) {
    final elseStatement = node.elseStatement;
    if (elseStatement == null) return;
    if (!_alwaysExits(node.thenStatement)) return;
    if (elseStatement is IfStatement) {
      add(
        elseStatement,
        'else-if follows an always-exiting then branch — flatten the '
        'chain into guard clauses or a dispatch table only after a '
        'per-iteration fall-through proof ($_loopCaveat)',
      );
    } else {
      add(
        node,
        'redundant else after an always-exiting then branch — dedent '
        'the else body only after a fall-through proof ($_loopCaveat)',
      );
    }
  }
}

/// Whether [statement] always exits its enclosing construct (the
/// enclosing `if`/loop/switch/function). Conservative: an `if` without
/// an `else` falls through and never counts; `switch` bodies are not
/// analyzed (case fall-through), so a trailing `switch` never counts.
bool _alwaysExits(Statement? statement) {
  if (statement == null) return false;
  if (_isJump(statement)) return true;
  if (statement is ExpressionStatement) return _exitsByExpression(statement);
  if (statement is Block) return _exitsAsBlock(statement);
  if (statement is IfStatement) return _exitsAsIf(statement);
  if (statement is TryStatement) return _exitsAsTry(statement);
  return false;
}

/// `return`, `break` and `continue` leave their construct in every
/// case.
bool _isJump(Statement statement) =>
    statement is ReturnStatement ||
    statement is BreakStatement ||
    statement is ContinueStatement;

/// `throw e;` and `rethrow;` exit; any other expression statement does
/// not.
bool _exitsByExpression(ExpressionStatement statement) {
  final expression = statement.expression;
  return expression is ThrowExpression || expression is RethrowExpression;
}

/// A block exits when it is non-empty and its last statement exits.
bool _exitsAsBlock(Block statement) {
  final statements = statement.statements;
  return statements.isNotEmpty && _alwaysExits(statements.last);
}

/// An if exits only when both branches exist and both exit — a bare
/// `if` falls through when its condition is false.
bool _exitsAsIf(IfStatement statement) {
  return statement.elseStatement != null &&
      _alwaysExits(statement.thenStatement) &&
      _alwaysExits(statement.elseStatement);
}

/// A try exits when its body exits and its non-empty finally exits
/// (an empty finally does not change the flow).
bool _exitsAsTry(TryStatement statement) {
  final finallyBlock = statement.finallyBlock;
  if (!_alwaysExits(statement.body)) return false;
  return finallyBlock == null ||
      finallyBlock.statements.isEmpty ||
      _alwaysExits(finallyBlock.statements.last);
}
