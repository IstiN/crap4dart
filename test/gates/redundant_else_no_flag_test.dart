import 'package:test/test.dart';

import 'redundant_else_gate_test.dart' show runOn;

void main() {
  test('try/finally shapes that keep the else', () async {
    // body exits, finally falls through -> no flag
    final r4 = await runOn('''
String f4(bool c) {
  if (c) {
    try {
      return 'a';
    } finally {
      log('done');
    }
  } else {
    return 'b';
  }
  return 'x';
}
''');
    expect(r4.passed, isTrue,
        reason: 'non-exiting finally can absorb '
            'the exit — the else must stay');

    // body does not exit -> no flag
    final r5 = await runOn('''
String f5(bool c) {
  if (c) {
    try {
      log('a');
    } finally {
      return 'z';
    }
  } else {
    return 'b';
  }
  return 'x';
}
''');
    expect(r5.passed, isTrue, reason: 'non-exiting body blocks the flag');
  });

  test('an if without else never counts as exiting (fall-through)', () async {
    final result = await runOn('''
String f(bool c) {
  if (c) {
    print('work');
  } else {
    return 'b';
  }
  return 'c';
}
''');
    expect(result.passed, isTrue,
        reason: 'the then-branch does not '
            'exit — plain statement, no return/break/continue/throw');
  });

  test('the source_instrumenter trap: inner bare if blocks the flag', () async {
    final result = await runOn('''
String f(Object node) {
  if (node is String) {
    final s = node;
    if (s.isEmpty) return '';
  } else {
    return 'other';
  }
  return 'x';
}
''');
    expect(result.passed, isTrue,
        reason: 'the then-branch ends with '
            'an if without else — control falls through when s is not empty');
  });
}
