import 'package:crap4dart/src/gates/gate.dart';
import 'package:crap4dart/src/gates/quality/redundant_else_gate.dart';
import 'package:test/test.dart';

import 'gate_test_utils.dart';

/// Runs [RedundantElseGate] over [source] in a temp project.
Future<GateResult> runOn(String source) async {
  final root = createTempProject();
  addTearDown(() => root.deleteSync(recursive: true));
  writeFile(root, 'lib/main.dart', source);
  final context = makeContext(root, ['lib/main.dart']);
  return const RedundantElseGate().run(context);
}

void main() {
  test('flags a redundant else after a returning then', () async {
    final result = await runOn('''
String f(bool c) {
  if (c) {
    return 'a';
  } else {
    return 'b';
  }
}
''');
    expect(result.passed, isFalse);
    expect(result.violations.single.line, 2);
    expect(result.violations.single.message, contains('dedent'));
  });

  test('break, continue, throw and rethrow count as exiting', () async {
    for (final body in <String>[
      "if (c) { break; } else { print('x'); }",
      "if (c) { continue; } else { print('x'); }",
      "if (c) { throw StateError('x'); } else { print('x'); }",
      "if (c) { rethrow; } else { print('x'); }",
    ]) {
      final result = await runOn('''
void f(bool c) {
  while (true) {
    $body
  }
}
''');
      expect(
        result.violations.single.message,
        contains('dedent'),
        reason: body,
      );
    }
  });

  test('a block ending in an exiting if-chain counts as exiting', () async {
    final result = await runOn('''
String f(bool c, int x) {
  if (x > 0) {
    if (c) {
      return 'a';
    } else {
      return 'b';
    }
  } else {
    return 'c';
  }
}
''');
    // the inner if-chain (line 3) and the outer if whose then-block
    // ends with it (line 2) are both flagged.
    expect(result.violations, hasLength(2));
    expect(result.violations.map((v) => v.line), [2, 3]);
  });
}
