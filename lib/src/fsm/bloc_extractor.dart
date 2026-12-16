import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import '../analysis/dart_parser.dart';
import 'class_index.dart';
import 'emit_walker.dart';
import 'fsm_model.dart';

/// Extracts state machines from `Bloc<Event, State>` and `Cubit<State>`
/// subclasses: `on<Event>` handlers and `emit(...)` calls become
/// transitions, `state is X` guards become source states.
class BlocExtractor {
  /// Extracts all bloc/cubit machines from [parsed].
  List<FsmMachine> extract(
    ParsedUnit parsed,
    String relFile,
    ProjectIndex index,
  ) {
    final machines = <FsmMachine>[];
    for (final declaration in parsed.unit.declarations) {
      if (declaration is! ClassDeclaration) continue;
      final machine = _machineFor(declaration, parsed, relFile);
      if (machine == null) continue;
      _fill(declaration, machine, parsed, relFile);
      _resolveStates(machine, index);
      if (machine.transitions.isNotEmpty) machines.add(machine);
    }
    return machines;
  }

  FsmMachine? _machineFor(
    ClassDeclaration declaration,
    ParsedUnit parsed,
    String relFile,
  ) {
    final superclass = declaration.extendsClause?.superclass;
    if (superclass == null) return null;
    final kind = _blocKind(superclass);
    if (kind == null) return null;
    final isBloc = kind == kFsmKindBloc;
    final typeArgs = superclass.typeArguments!.arguments;
    final stateArg = typeArgs.last;
    return FsmMachine(
      id: declaration.namePart.typeName.lexeme,
      kind: isBloc ? kFsmKindBloc : kFsmKindCubit,
      file: relFile,
      line: parsed.lineInfo.getLocation(declaration.offset).lineNumber,
      stateType: stateArg is NamedType ? stateArg.name.lexeme : null,
    );
  }

  String? _blocKind(NamedType superclass) {
    final superName = superclass.name.lexeme;
    final typeArgs = superclass.typeArguments?.arguments;
    if (typeArgs == null) return null;
    if (superName == 'Bloc' && typeArgs.length == 2) return kFsmKindBloc;
    if (superName == 'Cubit' && typeArgs.length == 1) return kFsmKindCubit;
    return null;
  }

  void _fill(
    ClassDeclaration declaration,
    FsmMachine machine,
    ParsedUnit parsed,
    String relFile,
  ) {
    for (final member in declaration.body.members) {
      if (member is ConstructorDeclaration) {
        _readInitialState(member, machine);
        if (machine.kind == kFsmKindBloc) {
          _readOnHandlers(declaration, member, machine, parsed, relFile);
        }
      } else if (member is MethodDeclaration && machine.kind == kFsmKindCubit) {
        final walker = EmitWalker(relFile, parsed.lineInfo, member.name.lexeme);
        walker.walk(member.body);
        machine.transitions.addAll(walker.transitions);
      }
    }
  }

  void _readInitialState(ConstructorDeclaration ctor, FsmMachine machine) {
    if (machine.initialState != null) return;
    for (final initializer in ctor.initializers) {
      if (initializer is! SuperConstructorInvocation) continue;
      for (final argument in initializer.argumentList.arguments) {
        if (argument is NamedArgument) continue;
        final name = _constructorName(argument.argumentExpression);
        if (name != null) {
          machine.initialState ??= name;
          machine.states.add(name);
        }
      }
    }
  }

  String? _constructorName(Expression expression) {
    if (expression is InstanceCreationExpression) {
      return expression.constructorName.type.name.lexeme;
    }
    // `super(Initial())` arguments parse as plain method invocations.
    if (expression is MethodInvocation && expression.target == null) {
      final name = expression.methodName.name;
      if (name.isNotEmpty &&
          name[0].toUpperCase() == name[0] &&
          name[0].toLowerCase() != name[0]) {
        return name;
      }
    }
    return null;
  }

  void _readOnHandlers(
    ClassDeclaration declaration,
    ConstructorDeclaration ctor,
    FsmMachine machine,
    ParsedUnit parsed,
    String relFile,
  ) {
    final collector = _OnCallCollector();
    ctor.accept(collector);
    for (final call in collector.calls) {
      final eventType = call.typeArguments?.arguments.firstOrNull;
      final event = eventType is NamedType ? eventType.name.lexeme : '(event)';
      final handler = _handlerBody(declaration, call);
      if (handler == null) continue;
      final walker = EmitWalker(relFile, parsed.lineInfo, event);
      walker.walk(handler);
      machine.transitions.addAll(walker.transitions);
    }
  }

  AstNode? _handlerBody(ClassDeclaration declaration, MethodInvocation call) {
    final args = call.argumentList.arguments;
    if (args.isEmpty) return null;
    final handler = args.first.argumentExpression;
    if (handler is FunctionExpression) return handler.body;
    if (handler is! SimpleIdentifier) return null;
    for (final member in declaration.body.members) {
      if (member is MethodDeclaration && member.name.lexeme == handler.name) {
        return member.body;
      }
    }
    return null;
  }

  void _resolveStates(FsmMachine machine, ProjectIndex index) {
    final stateType = machine.stateType;
    if (stateType != null) {
      machine.states.addAll(index.descendantsOf(stateType));
    }
    for (final transition in machine.transitions) {
      if (transition.to != '(expression)') machine.states.add(transition.to);
    }
  }
}

class _OnCallCollector extends RecursiveAstVisitor<void> {
  final List<MethodInvocation> calls = [];

  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.methodName.name == 'on' &&
        node.target == null &&
        node.typeArguments != null) {
      calls.add(node);
    }
    super.visitMethodInvocation(node);
  }
}
