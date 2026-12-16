import 'package:crap4dart/src/analysis/dart_parser.dart';
import 'package:crap4dart/src/fsm/map_analyzer.dart';
import 'package:test/test.dart';

void main() {
  test('duplicate transitions are deduplicated after extraction', () {
    final parsed = DartParser().parse(content: '''
sealed class S {}
class A extends S {}
class B extends S {}
class E {}
class Go extends E {}
class MyBloc extends Bloc<E, S> {
  MyBloc() : super(A()) {
    on<Go>((event, emit) {
      if (event.x) {
        emit(B());
      } else {
        emit(B());
      }
    });
  }
}
''', path: 'lib/my_bloc.dart');
    final map = FsmMapAnalyzer().analyze([parsed]);
    expect(map.machines.single.transitions, hasLength(1));
    expect(map.machines.single.transitions.single.to, 'B');
  });
}
