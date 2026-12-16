import 'package:crap4dart/src/analysis/dart_parser.dart';
import 'package:crap4dart/src/fsm/class_index.dart';
import 'package:crap4dart/src/fsm/enum_fsm_extractor.dart';
import 'package:test/test.dart';

const enumSource = '''
enum ConnectionState { idle, connecting, connected, failed }
class Connection {
  ConnectionState _state = ConnectionState.idle;
  void connect() {
    switch (_state) {
      case ConnectionState.idle:
        _state = ConnectionState.connecting;
      case ConnectionState.connecting:
        _state = ConnectionState.connected;
      case ConnectionState.connected:
        break;
      case ConnectionState.failed:
        this._state = ConnectionState.connecting;
    }
  }
  void fail() {
    _state = ConnectionState.failed;
  }
}
''';

void main() {
  test('extracts enum FSM transitions from switch cases', () {
    final parsed = DartParser().parse(
      content: enumSource,
      path: 'lib/connection.dart',
    );
    final machines = EnumFsmExtractor().extract(
      parsed,
      'lib/connection.dart',
      ProjectIndex.build([parsed]),
    );
    expect(machines, hasLength(1));
    final machine = machines.single;
    expect(machine.kind, 'enum');
    expect(machine.id, 'Connection._state');
    expect(machine.stateType, 'ConnectionState');
    expect(machine.initialState, 'idle');
    expect(machine.states, hasLength(4));
    expect(machine.transitions, hasLength(4));
    expect(machine.transitions[0].from, 'idle');
    expect(machine.transitions[0].to, 'connecting');
    expect(machine.transitions[0].event, 'connect');
    expect(machine.transitions[1].to, 'connected');
    expect(machine.transitions[2].from, 'failed');
    expect(machine.transitions[2].to, 'connecting');
    expect(machine.transitions[3].from, isNull);
    expect(machine.transitions[3].to, 'failed');
    expect(machine.transitions[3].event, 'fail');
    expect(machine.neverEmitted, isEmpty);
  });

  test('ignores enum fields without switch transitions', () {
    final parsed = DartParser().parse(
      content: '''
enum Mode { a, b }
class Settings {
  Mode mode = Mode.a;
}
''',
      path: 'lib/settings.dart',
    );
    final machines = EnumFsmExtractor().extract(
      parsed,
      'lib/settings.dart',
      ProjectIndex.build([parsed]),
    );
    expect(machines, isEmpty);
  });
}
