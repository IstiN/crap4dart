import 'package:test/test.dart';

import 'redundant_else_gate_test.dart' show runOn;

void main() {
  test('flags an else-if after an always-exiting then (chain hint)', () async {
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
    expect(result.passed, isFalse);
    final violation = result.violations.single;
    expect(violation.line, 4);
    expect(violation.message, contains('flatten'));
  });

  test('a plain else after a terminal then is flagged, not the chain',
      () async {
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
