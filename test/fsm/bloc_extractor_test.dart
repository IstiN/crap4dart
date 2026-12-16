import 'package:crap4dart/src/analysis/dart_parser.dart';
import 'package:crap4dart/src/fsm/bloc_extractor.dart';
import 'package:crap4dart/src/fsm/class_index.dart';
import 'package:test/test.dart';

const blocSource = '''
sealed class CartState {}
class CartInitial extends CartState {}
class CartLoading extends CartState {}
class CartFilled extends CartState {}
class CartError extends CartState {}
class CartNeverUsed extends CartState {}
class CartEvent {}
class CartLoadRequested extends CartEvent {}
class CartBloc extends Bloc<CartEvent, CartState> {
  CartBloc() : super(CartInitial()) {
    on<CartLoadRequested>(_onLoad);
  }
  Future<void> _onLoad(CartLoadRequested event, Emitter<CartState> emit) async {
    emit(CartLoading());
    if (state is CartFilled) {
      emit(CartFilled());
    } else {
      emit(CartError());
    }
    emit(nextState());
  }
}
''';

const cubitSource = '''
class AuthState {}
class AuthIdle extends AuthState {}
class AuthLoading extends AuthState {}
class AuthCubit extends Cubit<AuthState> {
  AuthCubit() : super(AuthIdle());
  void submit() {
    emit(AuthLoading());
  }
}
''';

List<ParsedUnit> parseAll() => [
      DartParser().parse(content: blocSource, path: 'lib/cart_bloc.dart'),
      DartParser().parse(content: cubitSource, path: 'lib/auth_cubit.dart'),
    ];

void main() {
  test('extracts bloc transitions with guards, initial and dynamic emit', () {
    final units = parseAll();
    final machines = BlocExtractor().extract(
      units[0],
      'lib/cart_bloc.dart',
      ProjectIndex.build(units),
    );
    expect(machines, hasLength(1));
    final machine = machines.single;
    expect(machine.kind, 'bloc');
    expect(machine.id, 'CartBloc');
    expect(machine.stateType, 'CartState');
    expect(machine.initialState, 'CartInitial');
    expect(machine.transitions, hasLength(4));
    final unguarded = machine.transitions[0];
    expect(unguarded.from, isNull);
    expect(unguarded.to, 'CartLoading');
    expect(unguarded.event, 'CartLoadRequested');
    final guarded = machine.transitions[1];
    expect(guarded.from, 'CartFilled');
    expect(guarded.to, 'CartFilled');
    expect(machine.transitions[2].from, isNull);
    expect(machine.transitions[2].to, 'CartError');
    expect(machine.transitions[3].to, '(expression)');
    expect(machine.dynamicEmits, 1);
    expect(
      machine.states,
      containsAll([
        'CartInitial',
        'CartLoading',
        'CartFilled',
        'CartError',
        'CartNeverUsed'
      ]),
    );
    expect(machine.neverEmitted, ['CartNeverUsed']);
    expect(machine.file, 'lib/cart_bloc.dart');
    expect(machine.line, greaterThan(0));
  });

  test('extracts cubit methods as events', () {
    final units = parseAll();
    final machines = BlocExtractor().extract(
      units[1],
      'lib/auth_cubit.dart',
      ProjectIndex.build(units),
    );
    final machine = machines.single;
    expect(machine.kind, 'cubit');
    expect(machine.initialState, 'AuthIdle');
    expect(machine.transitions.single.event, 'submit');
    expect(machine.transitions.single.to, 'AuthLoading');
    expect(machine.neverEmitted, isEmpty);
  });

  test('ignores classes that are not blocs', () {
    final parsed = DartParser().parse(
      content: 'class Foo extends Bar {}',
      path: 'lib/foo.dart',
    );
    final machines = BlocExtractor().extract(
      parsed,
      'lib/foo.dart',
      ProjectIndex.build([parsed]),
    );
    expect(machines, isEmpty);
  });
}
