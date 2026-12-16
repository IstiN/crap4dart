import 'package:crap4dart/src/analysis/dart_parser.dart';
import 'package:crap4dart/src/fsm/class_index.dart';
import 'package:crap4dart/src/fsm/enum_fsm_extractor.dart';
import 'package:test/test.dart';

void main() {
  test('equality guards become source states (if/else-if/else)', () {
    final parsed = DartParser().parse(content: '''
enum Mode { off, on, broken }
class Switcher {
  Mode _mode = Mode.off;
  void enable() {
    if (_mode == Mode.off) {
      _mode = Mode.on;
    } else if (_mode == Mode.on) {
      _mode = Mode.broken;
    } else {
      _mode = Mode.off;
    }
  }
  void disable() {
    if (_mode != Mode.broken) {
      _mode = Mode.off;
    }
  }
}
''', path: 'lib/switcher.dart');
    final machines = EnumFsmExtractor().extract(
      parsed,
      'lib/switcher.dart',
      ProjectIndex.build([parsed]),
    );
    final transitions = machines.single.transitions;
    expect(transitions, hasLength(4));
    expect(transitions[0].from, 'off');
    expect(transitions[0].to, 'on');
    expect(transitions[1].from, 'on');
    expect(transitions[1].to, 'broken');
    // The trailing else of a == chain has no constant guard.
    expect(transitions[2].from, isNull);
    // != guards do not pin a source state either.
    expect(transitions[3].from, isNull);
  });

  test('assignments inside setState closures are found', () {
    final parsed = DartParser().parse(content: '''
enum Step { start, waiting }
class Sheet {
  Step _step = Step.start;
  void signIn() {
    setState(() {
      _step = Step.waiting;
    });
  }
}
''', path: 'lib/sheet.dart');
    final machines = EnumFsmExtractor().extract(
      parsed,
      'lib/sheet.dart',
      ProjectIndex.build([parsed]),
    );
    expect(machines, hasLength(1));
    expect(machines.single.transitions.single.to, 'waiting');
    expect(machines.single.transitions.single.event, 'signIn');
  });
}
