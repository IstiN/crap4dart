import 'package:test/test.dart';

import 'redundant_else_gate_test.dart' show runOn;

void main() {
  test('an else-if chain after an always-exiting then is NOT flagged',
      () async {
    // Owner review on issue #40: else-if chains are idiomatic —
    // flattening them into guard clauses is taste, not a defect.
    final result = await runOn('''
String f(int x) {
  if (x < 0) {
    return 'neg';
  } else if (x == 0) {
    return 'zero';
  }
  return 'pos';
}
''');
    expect(result.passed, isTrue, reason: result.summary);
    expect(result.violations, isEmpty);
  });

  test('an all-returning else-if chain is NOT flagged', () async {
    final result = await runOn('''
String pick(bool a, bool b) {
  if (a) {
    return 'a';
  } else if (b) {
    return 'b';
  } else {
    return 'c';
  }
}
''');
    expect(result.passed, isTrue, reason: result.summary);
    expect(result.violations, isEmpty);
  });

  test('a plain else after a terminal then is still flagged', () async {
    final result = await runOn('''
String f(bool c) {
  if (c) {
    return 'a';
  } else {
    if (c) {
      return 'x';
    }
    return 'y';
  }
}
''');
    expect(result.violations.single.line, 2);
    expect(result.violations.single.message, contains('dedent'));
  });
}
