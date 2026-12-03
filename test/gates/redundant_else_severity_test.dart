import 'package:crap4dart/src/gates/gate.dart';
import 'package:crap4dart/src/gates/gate_runner.dart';
import 'package:crap4dart/src/gates/quality/collapsible_flow_gate.dart';
import 'package:crap4dart/src/gates/quality/redundant_else_gate.dart';
import 'package:test/test.dart';

import 'gate_test_utils.dart';

/// A fixture carrying all three former collapsible_flow shapes: a
/// collapsible if (check #1), a redundant else (check #2) and an
/// else-if after a terminal then (check #3).
const String mixedShapes = '''
String pick(int x, bool a, bool b, bool c) {
  if (a) {
    if (b) {
      print('nested');
    }
  }
  if (c) {
    return 'c';
  } else {
    return 'not-c';
  }
  if (x < 0) {
    return 'neg';
  } else if (x == 0) {
    return 'zero';
  }
  return 'pos';
}
''';

/// Results of the two flow gates over the same fixture.
typedef FlowPair = ({GateResult collapsible, GateResult redundant});

Future<FlowPair> runPair(
  String configYaml,
) async {
  final root = createTempProject();
  addTearDown(() => root.deleteSync(recursive: true));
  writeFile(root, 'lib/main.dart', mixedShapes);
  final context = makeContext(root, ['lib/main.dart'], configYaml: configYaml);
  final result = await GateRunner(
    gates: const [CollapsibleFlowGate(), RedundantElseGate()],
  ).run(context);
  return (
    collapsible: result.results.first,
    redundant: result.results.last,
  );
}

void main() {
  test('defaults: redundant_else is enabled, warning, not failing', () async {
    final (:collapsible, :redundant) = await runPair('');
    expect(redundant.passed, isTrue, reason: 'warning never fails the run');
    expect(redundant.warning, isTrue);
    expect(redundant.violations, hasLength(2));
    // collapsible_flow only carries check #1 now; its default is
    // warning too, so nothing fails the run.
    expect(collapsible.passed, isTrue);
    expect(collapsible.warning, isTrue);
    expect(collapsible.violations.single.message, contains('&&'));
  });

  test('collapsible_flow at error fires only check #1, not #2/#3', () async {
    final (:collapsible, :redundant) = await runPair('''
gates:
  collapsible_flow:
    severity: error
''');
    expect(collapsible.passed, isFalse);
    expect(collapsible.violations.single.message, contains('&&'));
    expect(redundant.warning, isTrue);
    expect(redundant.violations, hasLength(2));
  });

  test('explicit opt-in restores error severity for redundant_else', () async {
    final (:collapsible, :redundant) = await runPair('''
gates:
  collapsible_flow:
    severity: error
  redundant_else:
    severity: error
''');
    expect(collapsible.passed, isFalse);
    expect(redundant.passed, isFalse);
    expect(redundant.warning, isFalse);
    expect(redundant.violations, hasLength(2));
  });

  test('redundant_else can be disabled in config', () async {
    final (:collapsible, :redundant) = await runPair('''
gates:
  collapsible_flow:
    severity: error
  redundant_else:
    enabled: false
''');
    expect(collapsible.passed, isFalse);
    expect(redundant.skipped, isTrue);
    expect(redundant.skipReason, contains('disabled'));
  });
}
