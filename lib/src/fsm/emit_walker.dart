import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/source/line_info.dart';

import 'fsm_model.dart';

const _stateName = 'state';

/// Walks a handler/method body and collects `emit(...)` transitions,
/// tracking `state is X` guards as the source state.
class EmitWalker {
  final String _file;
  final LineInfo _lineInfo;
  final String _event;
  final List<FsmTransition> _transitions = [];

  /// Creates a walker for one event handler.
  EmitWalker(this._file, this._lineInfo, this._event);

  /// Collected transitions.
  List<FsmTransition> get transitions => _transitions;

  /// Walks [body] (a function body or a single statement).
  void walk(AstNode body) {
    _walkNode(body, null);
  }

  void _walkNode(AstNode node, String? guard) {
    if (node is IfStatement) {
      _walkIf(node, guard);
      return;
    }
    _walkSimple(node, guard);
  }

  void _walkIf(IfStatement node, String? guard) {
    final branchGuard = _stateIsGuard(node.expression) ?? guard;
    _walkNode(node.thenStatement, branchGuard);
    final otherwise = node.elseStatement;
    if (otherwise != null) _walkNode(otherwise, guard);
  }

  void _walkSimple(AstNode node, String? guard) {
    if (node is ExpressionStatement) {
      _recordEmit(node.expression, guard);
      // Keep descending: emits can live inside closures (`.then((_) {
      // emit(...); })`) nested in the expression.
    }
    if (node is ExpressionFunctionBody) {
      _recordEmit(node.expression, guard);
      return;
    }
    if (node is Block) {
      for (final statement in node.statements) {
        _walkNode(statement, guard);
      }
      return;
    }
    if (node is BlockFunctionBody) {
      _walkNode(node.block, guard);
      return;
    }
    for (final child in node.childEntities) {
      if (child is AstNode) _walkNode(child, guard);
    }
  }

  void _recordEmit(Expression expression, String? guard) {
    if (expression is! MethodInvocation) return;
    if (expression.methodName.name != 'emit' || expression.target != null) {
      return;
    }
    final args = expression.argumentList.arguments;
    final positional = args.where((a) => a is! NamedArgument).toList();
    final target = positional.isEmpty
        ? '(expression)'
        : _targetName(positional.first.argumentExpression);
    _transitions.add(FsmTransition(
      from: guard,
      to: target,
      event: _event,
      anchor:
          FsmAnchor(_file, _lineInfo.getLocation(expression.offset).lineNumber),
    ));
  }

  String _targetName(Expression argument) {
    if (argument is InstanceCreationExpression) {
      return argument.constructorName.type.name.lexeme;
    }
    // Unresolved `emit(CartLoading())` parses as a method invocation;
    // uppercase names are constructor calls, lowercase are helpers.
    if (argument is MethodInvocation && argument.target == null) {
      final name = argument.methodName.name;
      if (name.isNotEmpty &&
          name[0].toUpperCase() == name[0] &&
          name[0].toLowerCase() != name[0]) {
        return name;
      }
    }
    return '(expression)';
  }

  String? _stateIsGuard(Expression expression) {
    if (expression is! IsExpression || expression.notOperator != null) {
      return null;
    }
    final subject = expression.expression;
    final type = expression.type;
    if (type is! NamedType) return null;
    return _isStateSubject(subject) ? type.name.lexeme : null;
  }

  bool _isStateSubject(Expression subject) {
    if (subject is SimpleIdentifier) return subject.name == _stateName;
    if (subject is PrefixedIdentifier) {
      return subject.identifier.name == _stateName;
    }
    // `this.state` parses as a property access on `this`.
    if (subject is PropertyAccess) {
      return subject.target is ThisExpression &&
          subject.propertyName.name == _stateName;
    }
    return false;
  }
}
