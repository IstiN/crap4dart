import 'package:test/test.dart';

import 'redundant_else_gate_test.dart' show runOn;

void main() {
  test('the redundant-else finding carries the loop-context caveat', () async {
    final result = await runOn('''
String? next(Iterator<String> it) {
  if (!it.moveNext()) {
    return null;
  } else {
    return it.current;
  }
}
''');
    final message = result.violations.single.message;
    expect(message, contains('fall-through proof'));
    expect(message, contains('same conditions as the removed else'));
    expect(message, contains('inside a loop'));
    expect(message, contains('after the loop, not in the body'));
  });

  test('the chain finding carries the loop-context caveat', () async {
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
    final message = result.violations.single.message;
    expect(message, contains('fall-through proof'));
    expect(message, contains('same conditions as the removed else'));
    expect(message, contains('inside a loop'));
    expect(message, contains('after the loop, not in the body'));
  });

  test('summary counts findings and checked ifs', () async {
    final result = await runOn('''
String f(bool c) {
  if (c) {
    return 'a';
  } else {
    return 'b';
  }
}
''');
    expect(result.summary, contains('1 redundant-else findings'));
    expect(result.summary, contains('1 if statements checked'));
  });

  test('clean file passes with a checked-ifs summary', () async {
    final result = await runOn('''
void f(bool a) {
  if (a) {
    print('x');
  }
}
''');
    expect(result.passed, isTrue, reason: result.summary);
    expect(result.summary, contains('no redundant else'));
  });
}
