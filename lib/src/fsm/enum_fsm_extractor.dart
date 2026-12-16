import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import '../analysis/dart_parser.dart';
import 'class_index.dart';
import 'fsm_model.dart';

/// Extracts enum-backed state machines: a class field typed as a project
/// enum plus `switch (field)` statements whose cases assign a new enum
/// constant to the same field (`case Enum.a: field = Enum.b`).
class EnumFsmExtractor {
  /// Extracts enum machines from [parsed] (one machine per enum field).
  List<FsmMachine> extract(
    ParsedUnit parsed,
    String relFile,
    ProjectIndex index,
  ) {
    final machines = <FsmMachine>[];
    for (final declaration in parsed.unit.declarations) {
      if (declaration is! ClassDeclaration) continue;
      for (final member in declaration.body.members) {
        if (member is! FieldDeclaration) continue;
        final machine =
            _machineForField(member, declaration, parsed, relFile, index);
        if (machine == null) continue;
        _readTransitions(declaration, machine, parsed, relFile);
        if (machine.transitions.isNotEmpty) machines.add(machine);
      }
    }
    return machines;
  }

  FsmMachine? _machineForField(
    FieldDeclaration field,
    ClassDeclaration declaration,
    ParsedUnit parsed,
    String relFile,
    ProjectIndex index,
  ) {
    final type = field.fields.type;
    if (type is! NamedType) return null;
    final enumName = type.name.lexeme;
    final constants = index.enumConstants[enumName];
    if (constants == null) return null;
    final variable = field.fields.variables.first;
    final machine = FsmMachine(
      id: '${declaration.namePart.typeName.lexeme}.${variable.name.lexeme}',
      kind: kFsmKindEnum,
      file: relFile,
      line: parsed.lineInfo.getLocation(field.offset).lineNumber,
      stateType: enumName,
      states: constants.toSet(),
    );
    machine.initialState =
        _constantName(variable.initializer, enumName, constants.toSet());
    return machine;
  }

  void _readTransitions(
    ClassDeclaration declaration,
    FsmMachine machine,
    ParsedUnit parsed,
    String relFile,
  ) {
    final fieldName = machine.id.split('.').last;
    for (final member in declaration.body.members) {
      if (member is! MethodDeclaration) continue;
      final collector = _SwitchCollector();
      member.body.accept(collector);
      final handled = <AssignmentExpression>{};
      for (final switchNode in collector.switches) {
        if (!_isFieldReference(switchNode.expression, fieldName)) continue;
        _readSwitchCases(switchNode, machine, member.name.lexeme, parsed,
            relFile, fieldName, handled);
      }
      _readDirectAssignments(
          member, machine, parsed, relFile, fieldName, handled);
    }
  }

  void _readDirectAssignments(
    MethodDeclaration member,
    FsmMachine machine,
    ParsedUnit parsed,
    String relFile,
    String fieldName,
    Set<AssignmentExpression> handled,
  ) {
    _walkForAssignments(member.body, null, machine, member.name.lexeme, parsed,
        relFile, fieldName, handled);
  }

  /// Walks statements tracking `if (field == Enum.constant)` guards (and
  /// `else` branches): guarded assignments get the constant as their
  /// source state instead of the `any` pseudo-state.
  void _walkForAssignments(
    AstNode node,
    String? guard,
    FsmMachine machine,
    String event,
    ParsedUnit parsed,
    String relFile,
    String fieldName,
    Set<AssignmentExpression> handled,
  ) {
    if (node is IfStatement) {
      _walkIfStatement(
          node, guard, machine, event, parsed, relFile, fieldName, handled);
      return;
    }
    if (node is ExpressionStatement || node is ExpressionFunctionBody) {
      // Arrow closures `setState(() => _state = X)` land here too.
      final expression = node is ExpressionStatement
          ? node.expression
          : (node as ExpressionFunctionBody).expression;
      _recordAssignment(expression, guard, machine, event, parsed, relFile,
          fieldName, handled);
      // Do NOT return: assignments also live inside closures such as
      // `setState(() { _step = ...; })` — descend into the expression.
    }
    for (final child in node.childEntities) {
      if (child is AstNode) {
        _walkForAssignments(
            child, guard, machine, event, parsed, relFile, fieldName, handled);
      }
    }
  }

  void _walkIfStatement(
    IfStatement node,
    String? guard,
    FsmMachine machine,
    String event,
    ParsedUnit parsed,
    String relFile,
    String fieldName,
    Set<AssignmentExpression> handled,
  ) {
    final equality = _equalityGuard(node.expression, fieldName, machine);
    _walkForAssignments(node.thenStatement, equality.$1 ? equality.$2 : guard,
        machine, event, parsed, relFile, fieldName, handled);
    final otherwise = node.elseStatement;
    if (otherwise != null) {
      _walkForAssignments(otherwise, equality.$1 ? guard : equality.$2 ?? guard,
          machine, event, parsed, relFile, fieldName, handled);
    }
  }

  /// (isEquality, constant) for `field == Enum.constant` /
  /// `field != Enum.constant` conditions (constant on either side).
  (bool, String?) _equalityGuard(
    Expression condition,
    String fieldName,
    FsmMachine machine,
  ) {
    if (condition is! BinaryExpression) return (false, null);
    final operator = condition.operator.lexeme;
    if (operator != '==' && operator != '!=') return (false, null);
    final constant = _constantOnEitherSide(condition, fieldName, machine);
    if (constant == null) return (false, null);
    return (operator == '==', operator == '==' ? constant : null);
  }

  String? _constantOnEitherSide(
    BinaryExpression condition,
    String fieldName,
    FsmMachine machine,
  ) {
    final left = condition.leftOperand;
    final right = condition.rightOperand;
    if (_isFieldReference(left, fieldName)) {
      return _constantName(right, machine.stateType!, machine.states);
    }
    if (_isFieldReference(right, fieldName)) {
      return _constantName(left, machine.stateType!, machine.states);
    }
    return null;
  }

  void _recordAssignment(
    Expression expression,
    String? guard,
    FsmMachine machine,
    String event,
    ParsedUnit parsed,
    String relFile,
    String fieldName,
    Set<AssignmentExpression> handled,
  ) {
    if (expression is! AssignmentExpression) return;
    if (handled.contains(expression)) return;
    _transitionFromAssignment(
        expression, guard, machine, event, parsed, relFile, fieldName);
    handled.add(expression);
  }

  /// Shared switch-case/direct assignment → transition conversion.
  void _transitionFromAssignment(
    AssignmentExpression expression,
    String? guard,
    FsmMachine machine,
    String event,
    ParsedUnit parsed,
    String relFile,
    String fieldName,
  ) {
    if (!_isFieldReference(expression.leftHandSide, fieldName)) return;
    // Non-constant right-hand sides (setter helpers like `_phase =
    // state`) are recorded as dynamic instead of being dropped.
    final to = _constantName(
            expression.rightHandSide, machine.stateType!, machine.states) ??
        '(expression)';
    machine.transitions.add(FsmTransition(
      from: guard,
      to: to,
      event: event,
      anchor: FsmAnchor(
          relFile, parsed.lineInfo.getLocation(expression.offset).lineNumber),
    ));
  }

  void _readSwitchCases(
    SwitchStatement switchNode,
    FsmMachine machine,
    String event,
    ParsedUnit parsed,
    String relFile,
    String fieldName,
    Set<AssignmentExpression> handled,
  ) {
    final enumName = machine.stateType!;
    final constants = machine.states;
    for (final member in switchNode.members) {
      final from = _caseConstant(member, enumName, constants);
      if (from == null) continue;
      final statements = switch (member) {
        SwitchCase c => c.statements,
        SwitchPatternCase c => c.statements,
        _ => const <Statement>[],
      };
      for (final statement in statements) {
        _readCaseStatement(statement, from, machine, event, parsed, relFile,
            fieldName, handled);
      }
    }
  }

  void _readCaseStatement(
    Statement statement,
    String from,
    FsmMachine machine,
    String event,
    ParsedUnit parsed,
    String relFile,
    String fieldName,
    Set<AssignmentExpression> handled,
  ) {
    if (statement is! ExpressionStatement) return;
    final expression = statement.expression;
    if (expression is! AssignmentExpression) return;
    _transitionFromAssignment(
        expression, from, machine, event, parsed, relFile, fieldName);
    handled.add(expression);
  }

  String? _caseConstant(
    SwitchMember member,
    String enumName,
    Set<String> constants,
  ) {
    final expression = switch (member) {
      SwitchCase c => c.expression,
      SwitchPatternCase c => c.guardedPattern.pattern is ConstantPattern
          ? c.guardedPattern.pattern
          : null,
      _ => null,
    };
    if (expression is ConstantPattern) {
      return _constantName(expression.expression, enumName, constants);
    }
    if (expression is Expression) {
      return _constantName(expression, enumName, constants);
    }
    return null;
  }

  String? _constantName(
    Expression? expression,
    String enumName,
    Set<String> constants,
  ) {
    if (expression is PrefixedIdentifier &&
        expression.prefix.name == enumName &&
        constants.contains(expression.identifier.name)) {
      return expression.identifier.name;
    }
    if (expression is SimpleIdentifier && constants.contains(expression.name)) {
      return expression.name;
    }
    return null;
  }

  bool _isFieldReference(Expression expression, String fieldName) {
    if (expression is SimpleIdentifier) return expression.name == fieldName;
    if (expression is PrefixedIdentifier) {
      return expression.prefix.name == 'this' &&
          expression.identifier.name == fieldName;
    }
    if (expression is PropertyAccess) {
      return expression.propertyName.name == fieldName;
    }
    return false;
  }
}

class _SwitchCollector extends RecursiveAstVisitor<void> {
  final List<SwitchStatement> switches = [];

  @override
  void visitSwitchStatement(SwitchStatement node) {
    switches.add(node);
    super.visitSwitchStatement(node);
  }
}
