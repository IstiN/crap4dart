import 'package:crap4dart/src/analysis/dart_parser.dart';
import 'package:crap4dart/src/fsm/bloc_extractor.dart';
import 'package:crap4dart/src/fsm/class_index.dart';
import 'package:test/test.dart';

void main() {
  test('walks expression bodies, loops, try/catch and this.state guards', () {
    final parsed = DartParser().parse(content: '''
class S {}
class A extends S {}
class B extends S {}
class C extends S {}
class E {}
class Go extends E {}
class Go2 extends E {}
class MyBloc extends Bloc<E, S> {
  MyBloc() : super(A()) {
    on<Go>((event, emit) => emit(B()));
    on<Go2>(_onGo2);
  }
  void _onGo2(Go2 event, Emitter<S> emit) {
    if (this.state is A) {
      for (var i = 0; i < 2; i++) {
        emit(C());
      }
    }
    try {
      emit(B());
    } catch (e) {
      emit(C());
    }
    if (state is! A) {
      emit(B());
    }
  }
}
''', path: 'lib/my_bloc.dart');
    final machines = BlocExtractor().extract(
      parsed,
      'lib/my_bloc.dart',
      ProjectIndex.build([parsed]),
    );
    final machine = machines.single;
    expect(machine.transitions, hasLength(5));
    expect(machine.transitions[0].to, 'B');
    expect(machine.transitions[0].from, isNull);
    final loopEmit = machine.transitions.firstWhere((t) => t.to == 'C');
    expect(loopEmit.from, 'A');
    expect(loopEmit.event, 'Go2');
    expect(
      machine.transitions.where((t) => t.from == null),
      hasLength(4),
    );
  });
}
