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
  test('renders mermaid with initial and transitions', () {
    final mermaid = fixture().toMermaid();
    expect(mermaid, contains('stateDiagram-v2'));
    expect(mermaid, contains('[*] --> A'));
    expect(mermaid, contains('A --> B: go'));
    expect(mermaid, contains('B --> [*]'));
    expect(mermaid, contains('C --> [*]'));
  });

  test('dead ends are states without outgoing transitions', () {
    expect(fixture().deadEnds, ['B', 'C']);
    expect(fixture().entryPoints, ['go']);
    expect(fixture().neverEmitted, ['C']);
  });

  test('an unguarded transition suppresses dead ends', () {
    final machine = fixture();
    machine.transitions.add(const FsmTransition(
      from: null,
      to: 'A',
      event: 'reset',
      anchor: FsmAnchor('lib/m.dart', 20),
    ));
    expect(machine.deadEnds, isEmpty);
    expect(machine.toMermaid(), contains('any --> A: reset'));
  });

  test('any-transition targets are exit candidates (self-loops)', () {
    final machine = FsmMachine(
      id: 'Lsp',
      kind: kFsmKindEnum,
      file: 'lib/lsp.dart',
      line: 1,
      states: {'connecting', 'ready', 'closed'},
    );
    // Only self-loop targets have no escape: `closed` is terminal,
    // while `ready` can always leave to `closed` on shutdown. Adding
    // `any --> ready` (re-init) would make `closed` non-terminal too.
    machine.transitions.add(const FsmTransition(
      from: null,
      to: 'closed',
      event: 'shutdown',
      anchor: FsmAnchor('lib/lsp.dart', 9),
    ));
    expect(machine.deadEnds, ['closed']);
    expect(machine.toMermaid(), contains('closed --> [*]'));
  });

  test('serializes to JSON with anchors', () {
    final json = fixture().toJson();
    expect(json['id'], 'M');
    final transitions = json['transitions']! as List<Object?>;
    final first = transitions.first! as Map<String, Object?>;
    expect(first['from'], 'A');
    final anchor = first['anchor']! as Map<String, Object?>;
    expect(anchor['file'], 'lib/m.dart');
    expect(anchor['line'], 10);
  });

  test('map renders markdown and json', () {
    final map = FsmMap([fixture()], 5);
    expect(map.countOf('bloc'), 1);
    expect(map.countOf('cubit'), 0);
    expect(map.toMarkdown(), contains('## M (bloc)'));
    expect(map.toMarkdown(), contains('dead ends: B, C'));
    expect(map.toJsonString(), contains('"filesScanned": 5'));
  });
}
