import 'package:crap4dart/src/fsm/fsm_model.dart';
import 'package:test/test.dart';

FsmMachine fixture() {
  final machine = FsmMachine(
    id: 'M',
    kind: 'bloc',
    file: 'lib/m.dart',
    line: 3,
    states: {'A', 'B', 'C'},
  );
  machine.initialState = 'A';
  machine.transitions.add(const FsmTransition(
    from: 'A',
    to: 'B',
    event: 'go',
    anchor: FsmAnchor('lib/m.dart', 10),
  ));
  return machine;
}

void main() {
  test('key prefixes the repo alias from the file anchor', () {
    final machine = fixture();
    expect(machine.key, 'M');
    final aliased = FsmMachine(
      id: 'M',
      kind: kFsmKindBloc,
      file: 'repo_a:lib/m.dart',
      line: 1,
    );
    expect(aliased.key, 'repo_a:M');
  });
}
