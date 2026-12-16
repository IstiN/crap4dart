import 'package:crap4dart/src/analysis/dart_parser.dart';
import 'package:crap4dart/src/fsm/class_index.dart';
import 'package:crap4dart/src/fsm/enum_fsm_extractor.dart';
import 'package:test/test.dart';

void main() {
  test('constant on the right side and non-binary conditions', () {
    final parsed = DartParser().parse(content: '''
enum Mode { off, on }
class Switcher {
  Mode _mode = Mode.off;
  void enable() {
    if (Mode.off == _mode) {
      _mode = Mode.on;
    }
    if (_mode == Mode.on && _mode != Mode.off) {
      _mode = Mode.off;
    }
    if (_mode.index > 0) {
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
    expect(transitions[0].from, 'off');
    expect(transitions[0].to, 'on');
    // && conditions are not equality guards; > is not either.
    expect(transitions[1].from, isNull);
    expect(transitions[2].from, isNull);
  });
}
